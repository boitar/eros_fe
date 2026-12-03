import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:crypto/crypto.dart';
import 'package:eros_fe/translate/engine/detector_ogkalu.dart';
import 'package:eros_fe/translate/engine/image_key.dart';
import 'package:eros_fe/translate/engine/model_assets.dart';
import 'package:eros_fe/translate/engine/ocr_manga_ocr.dart';
import 'package:eros_fe/translate/engine/ort_session_port.dart';
import 'package:eros_fe/translate/native/device_condition_probe.dart';
import 'package:eros_fe/translate/providers/cancel_token_impl.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeOrtSession implements OrtSession {
  _FakeOrtSession(this._handler);

  final Map<String, OrtTensor> Function(Map<String, OrtTensor> inputs) _handler;
  bool closed = false;

  @override
  Future<Map<String, OrtTensor>> run(Map<String, OrtTensor> inputs) async =>
      _handler(inputs);

  @override
  Future<void> close() async {
    closed = true;
  }
}

class _FakeOrtPort implements OrtSessionPort {
  _FakeOrtPort(this._sessions);

  final Map<String, _FakeOrtSession> _sessions;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<OrtSession> openSession(String modelPath) async {
    for (final entry in _sessions.entries) {
      if (modelPath.endsWith(entry.key)) {
        return entry.value;
      }
    }
    throw SourceUnavailable('No fake session for $modelPath');
  }
}

void main() {
  test('ImageKeyUtil prefers eh:<imgkey10> and falls back to sha1:<40hex>', () {
    expect(
      ImageKeyUtil.resolve(
        href: 'https://e-hentai.org/s/AbCdEf0123/99999-1',
        bytes: Uint8List.fromList([1, 2, 3]),
      ),
      'eh:abcdef0123',
    );
    final bytes = Uint8List.fromList([10, 20, 30, 40]);
    expect(
      ImageKeyUtil.resolve(href: 'https://example.test/no-match', bytes: bytes),
      'sha1:${sha1.convert(bytes)}',
    );
  });

  test('ModelAssetsManager downloads, verifies SHA256, excludes backup and unloads on idle/memory warning', () async {
    final tempDir = await Directory.systemTemp.createTemp('models_test');
    addTearDown(() => tempDir.delete(recursive: true));

    final goodPayload = Uint8List.fromList(List<int>.generate(128, (i) => i));
    final goodSha = sha256.convert(goodPayload).toString();
    final condition = FakeDeviceConditionProbe();
    addTearDown(condition.dispose);

    var unloadCount = 0;
    final manager = ModelAssetsManager(
      modelsDir: tempDir.path,
      deviceConditionProbe: condition,
      idleUnloadDuration: const Duration(milliseconds: 60),
      onUnloadModels: () async {
        unloadCount++;
      },
      specs: [
        ModelAssetSpec(
          id: 'detector_ogkalu',
          filename: 'det.onnx',
          downloadUrl: 'https://example.test/det.onnx',
          sha256: goodSha,
          expectedBytes: goodPayload.length,
          license: 'Apache-2.0',
        ),
      ],
      downloader:
          ({
            required url,
            required savePath,
            required onProgress,
            cancel,
          }) async {
            await File(savePath).writeAsBytes(goodPayload);
            onProgress(goodPayload.length, goodPayload.length);
          },
    );
    addTearDown(manager.dispose);

    expect(manager.state.value.phase, ModelPhase.notDownloaded);
    await manager.downloadAll();
    expect(manager.state.value.phase, ModelPhase.ready);
    expect(condition.excludedPaths, contains(tempDir.path));

    // Idle auto-unload timer fires cleanly.
    manager.markUsed();
    await Future<void>.delayed(const Duration(milliseconds: 110));
    expect(unloadCount, 1);

    // Explicit memory pressure warning unloads immediately.
    await manager.onMemoryWarning();
    expect(unloadCount, 2);

    // Corrupt SHA-256 fails verification and leaves phase failed.
    await manager.deleteAll();
    expect(manager.state.value.phase, ModelPhase.notDownloaded);

    final badManager = ModelAssetsManager(
      modelsDir: tempDir.path,
      specs: const [
        ModelAssetSpec(
          id: 'detector_ogkalu',
          filename: 'det.onnx',
          downloadUrl: 'https://example.test/det.onnx',
          sha256: '0000000000000000000000000000000000000000000000000000000000000000',
          expectedBytes: 128,
          license: 'Apache-2.0',
        ),
      ],
      downloader:
          ({
            required url,
            required savePath,
            required onProgress,
            cancel,
          }) async {
            await File(savePath).writeAsBytes(goodPayload);
          },
    );
    addTearDown(badManager.dispose);

    await expectLater(badManager.downloadAll(), throwsStateError);
    expect(badManager.state.value.phase, ModelPhase.failed);
  });

  test('ModelAssetsManager defaultSpecs pin immutable commit URLs and valid SHA-256 and reject empty/invalid hashes in production', () async {
    final commitUrlPattern = RegExp(r'/resolve/[0-9a-f]{40}/');
    expect(ModelAssetsManager.defaultSpecs, hasLength(4));
    for (final spec in ModelAssetsManager.defaultSpecs) {
      expect(spec.license, 'Apache-2.0');
      expect(
        spec.downloadUrl,
        isNot(contains('/resolve/main/')),
        reason: '${spec.id} must not point to mutable main branch',
      );
      expect(
        commitUrlPattern.hasMatch(spec.downloadUrl),
        isTrue,
        reason: '${spec.id} URL must pin a 40-char commit SHA',
      );
      expect(
        ModelAssetsManager.isValidSha256(spec.sha256),
        isTrue,
        reason: '${spec.id} must declare a valid 64-char hex SHA-256',
      );
    }

    final tempDir = await Directory.systemTemp.createTemp('strict_sha_test');
    addTearDown(() => tempDir.delete(recursive: true));

    // Empty SHA-256 MUST be rejected before download or load in production mode.
    var downloaderCalled = false;
    final emptyHashManager = ModelAssetsManager(
      modelsDir: tempDir.path,
      specs: const [
        ModelAssetSpec(
          id: 'ocr_encoder',
          filename: 'enc.onnx',
          downloadUrl: 'https://example.test/enc.onnx',
          sha256: '',
          expectedBytes: 10,
          license: 'Apache-2.0',
        ),
      ],
      downloader:
          ({
            required url,
            required savePath,
            required onProgress,
            cancel,
          }) async {
            downloaderCalled = true;
          },
    );
    addTearDown(emptyHashManager.dispose);

    await expectLater(emptyHashManager.downloadAll(), throwsStateError);
    expect(downloaderCalled, isFalse);
    expect(emptyHashManager.state.value.phase, ModelPhase.failed);
    await expectLater(
      emptyHashManager.verifiedFilePathFor('ocr_encoder'),
      throwsStateError,
    );

    // Malformed SHA-256 MUST also be rejected.
    final malformedManager = ModelAssetsManager(
      modelsDir: tempDir.path,
      specs: const [
        ModelAssetSpec(
          id: 'ocr_decoder',
          filename: 'dec.onnx',
          downloadUrl: 'https://example.test/dec.onnx',
          sha256: 'not-a-valid-sha256',
          expectedBytes: 10,
          license: 'Apache-2.0',
        ),
      ],
    );
    addTearDown(malformedManager.dispose);
    await expectLater(malformedManager.downloadAll(), throwsStateError);

    // Tampered file already on disk MUST be rejected by verifiedFilePathFor.
    final payload = Uint8List.fromList([1, 2, 3, 4]);
    final validSha = sha256.convert(payload).toString();
    final file = File('${tempDir.path}/tamper.onnx');
    await file.writeAsBytes(Uint8List.fromList([9, 9, 9, 9]));
    final tamperManager = ModelAssetsManager(
      modelsDir: tempDir.path,
      specs: [
        ModelAssetSpec(
          id: 'detector_ogkalu',
          filename: 'tamper.onnx',
          downloadUrl: 'https://example.test/tamper.onnx',
          sha256: validSha,
          expectedBytes: 4,
          license: 'Apache-2.0',
        ),
      ],
    );
    addTearDown(tamperManager.dispose);
    await expectLater(
      tamperManager.verifiedFilePathFor('detector_ogkalu'),
      throwsStateError,
    );

    // Restoring exact bytes passes verifiedFilePathFor.
    await file.writeAsBytes(payload);
    expect(
      await tamperManager.verifiedFilePathFor('detector_ogkalu'),
      file.path,
    );
  });

  test(
    'FlutterOnnxRuntimePort degrades gracefully when native plugin is absent',
    () async {
      final port = FlutterOnnxRuntimePort();
      expect(await port.isAvailable(), isFalse);
      await expectLater(
        port.openSession('/nonexistent/model.onnx'),
        throwsA(isA<SourceUnavailable>()),
      );
    },
  );

  test('DetectorOgkalu parses RT-DETR outputs, sorts manga order and drops standalone SFX', () async {
    final tempDir = await Directory.systemTemp.createTemp('det_test');
    addTearDown(() => tempDir.delete(recursive: true));

    final detSession = _FakeOrtSession((inputs) {
      // 3 detections in 640x640 letterboxed space (for 640x640 input, scale=1, pad=0):
      // 0: left dialogue bubble, 1: right dialogue bubble, 2: standalone textFree SFX
      return {
        'boxes': OrtTensor.float32(
          Float32List.fromList([
            64, 64, 224, 224, // left bubble
            384, 64, 544, 224, // right bubble (should sort before left!)
            200, 400, 320, 480, // standalone SFX (textFree -> dropped in v1!)
          ]),
          const [1, 3, 4],
        ),
        'scores': OrtTensor.float32(
          Float32List.fromList([0.92, 0.95, 0.88]),
          const [1, 3],
        ),
        'labels': OrtTensor.int64(Int64List.fromList([0, 0, 2]), const [1, 3]),
      };
    });

    await File('${tempDir.path}/det.onnx').writeAsBytes(const [1, 2, 3]);
    final assets = ModelAssetsManager(
      modelsDir: tempDir.path,
      allowUnverifiedForTest: true,
      specs: const [
        ModelAssetSpec(
          id: 'detector_ogkalu',
          filename: 'det.onnx',
          downloadUrl: 'https://example.test/det.onnx',
          sha256: '',
          expectedBytes: 16,
          license: 'Apache-2.0',
        ),
      ],
    );
    addTearDown(assets.dispose);

    final detector = DetectorOgkalu(
      ortPort: _FakeOrtPort({'det.onnx': detSession}),
      assets: assets,
    );
    final res = await detector.detect(
      DetectorInput(Uint8List(640 * 640 * 4), 640, 640),
    );

    expect(res.boxes, hasLength(3));
    // Right bubble comes first in manga right-to-left reading order.
    expect(
      res.boxes.first.rect.center.dx,
      greaterThan(res.boxes[1].rect.center.dx),
    );

    // v1 selection drops standalone SFX (`textFree`) and keeps dialogue bubbles.
    final v1 = DetectorOgkalu.selectV1Bubbles(res.boxes);
    expect(v1, hasLength(2));
    expect(v1.every((b) => b.kind == BubbleKind.dialogue), isTrue);

    await detector.unload();
    expect(detSession.closed, isTrue);
  });

  test(
    'OcrMangaOcr streams decoded text and honors mid-stream cancellation',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('ocr_test');
      addTearDown(() => tempDir.delete(recursive: true));

      await File('${tempDir.path}/vocab.txt')
          .writeAsString('[PAD]\n[UNK]\n[CLS]\n[SEP]\nこ\nん\n');

      final encSession = _FakeOrtSession(
        (_) => {
          'last_hidden_state': OrtTensor.float32(Float32List(4), const [
            1,
            1,
            4,
          ]),
        },
      );
      final decSession = _FakeOrtSession((inputs) {
        final seqLen = inputs['input_ids']!.shape.last;
        // Vocab size = 6: step 1 -> id 4 ('こ'), step 2 -> id 5 ('ん'), step 3 -> id 3 (EOS)
        final logits = Float32List(seqLen * 6);
        final targetId = switch (seqLen) {
          1 => 4,
          2 => 5,
          _ => 3,
        };
        logits[(seqLen - 1) * 6 + targetId] = 10.0;
        return {
          'logits': OrtTensor.float32(logits, [1, seqLen, 6]),
        };
      });

      await File('${tempDir.path}/enc.onnx').writeAsBytes(const [1, 2]);
      await File('${tempDir.path}/dec.onnx').writeAsBytes(const [3, 4]);
      final assets = ModelAssetsManager(
        modelsDir: tempDir.path,
        allowUnverifiedForTest: true,
        specs: const [
          ModelAssetSpec(
            id: 'ocr_encoder',
            filename: 'enc.onnx',
            downloadUrl: '',
            sha256: '',
            expectedBytes: 1,
            license: 'Apache-2.0',
          ),
          ModelAssetSpec(
            id: 'ocr_decoder',
            filename: 'dec.onnx',
            downloadUrl: '',
            sha256: '',
            expectedBytes: 1,
            license: 'Apache-2.0',
          ),
          ModelAssetSpec(
            id: 'ocr_vocab',
            filename: 'vocab.txt',
            downloadUrl: '',
            sha256: '',
            expectedBytes: 1,
            license: 'Apache-2.0',
          ),
        ],
      );
      addTearDown(assets.dispose);

      final ocr = OcrMangaOcr(
        ortPort: _FakeOrtPort({'enc.onnx': encSession, 'dec.onnx': decSession}),
        assets: assets,
        imageSize: 16,
      );

      final crops = [
        OcrCrop('b0', Uint8List(16), 4, 4, TextOrientation.vertical),
        OcrCrop('b1', Uint8List(16), 4, 4, TextOrientation.vertical),
      ];

      final cancel = SimpleCancelToken();
      final lines = <OcrLine>[];
      Object? caught;
      try {
        await for (final line in ocr.recognize(crops, cancel: cancel)) {
          lines.add(line);
          cancel.cancel();
        }
      } catch (e) {
        caught = e;
      }

      expect(lines, hasLength(1));
      expect(lines.first.text, 'こん');
      expect(caught, isA<TranslateCancelled>());

      // Also confirm Rect import stays clean for future geometry assertions.
      expect(const Rect.fromLTRB(0, 0, 1, 1).width, 1.0);
    },
  );
}
