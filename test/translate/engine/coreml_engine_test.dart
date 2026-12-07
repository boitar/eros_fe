import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:eros_fe/translate/contract/engine_ports.dart';
import 'package:eros_fe/translate/contract/models.dart';
import 'package:eros_fe/translate/contract/settings.dart';
import 'package:eros_fe/translate/contract/source.dart';
import 'package:eros_fe/translate/engine/coreml_engine.dart';
import 'package:eros_fe/translate/engine/detector_ogkalu.dart';
import 'package:eros_fe/translate/engine/model_assets.dart';
import 'package:eros_fe/translate/providers/cancel_token_impl.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _RecordingProbe implements DeviceConditionProbe {
  final List<String> excludedPaths = [];

  @override
  DeviceCondition get current =>
      const DeviceCondition(DeviceThermal.nominal, false, true, false);

  @override
  Stream<DeviceCondition> get changes => const Stream.empty();

  @override
  Future<void> excludeFromBackup(String path) async {
    excludedPaths.add(path);
  }
}

class _FakeCoreMlPort implements CoreMlChannelPort {
  _FakeCoreMlPort({this.onRunDetector, this.onRunOcr});

  bool available = true;
  Future<CoreMlDetectorRawOutput> Function(String modelDir, Float32List images)?
  onRunDetector;
  Future<CoreMlOcrRawOutput> Function({
    required String requestId,
    required String encoderDir,
    required String crossProjDir,
    required String decoderDir,
    required Float32List pixelValues,
    required int maxTokens,
    required int bosId,
    required int eosId,
    required int noRepeatNgram,
  })?
  onRunOcr;

  final List<String> loadedDetectorDirs = [];
  final List<String> cancelledRequestIds = [];
  int loadOcrCalls = 0;
  int unloadDetectorCalls = 0;
  int unloadOcrCalls = 0;
  int unloadAllCalls = 0;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<void> loadDetector(String modelDir) async {
    loadedDetectorDirs.add(modelDir);
  }

  @override
  Future<CoreMlDetectorRawOutput> runDetector({
    required String modelDir,
    required Float32List images,
  }) async {
    final handler = onRunDetector;
    if (handler == null) {
      return CoreMlDetectorRawOutput(
        normBoxes: Float32List(300 * 4),
        probs: Float32List(300 * 3),
      );
    }
    return handler(modelDir, images);
  }

  @override
  Future<void> loadOcr({
    required String encoderDir,
    required String crossProjDir,
    required String decoderDir,
  }) async {
    loadOcrCalls++;
  }

  @override
  Future<CoreMlOcrRawOutput> runOcr({
    required String requestId,
    required String encoderDir,
    required String crossProjDir,
    required String decoderDir,
    required Float32List pixelValues,
    required int maxTokens,
    required int bosId,
    required int eosId,
    required int noRepeatNgram,
  }) async {
    final handler = onRunOcr;
    if (handler == null) {
      return CoreMlOcrRawOutput(
        tokenIds: Int32List.fromList([bosId]),
        decoderSteps: 1,
        confidence: 1.0,
      );
    }
    return handler(
      requestId: requestId,
      encoderDir: encoderDir,
      crossProjDir: crossProjDir,
      decoderDir: decoderDir,
      pixelValues: pixelValues,
      maxTokens: maxTokens,
      bosId: bosId,
      eosId: eosId,
      noRepeatNgram: noRepeatNgram,
    );
  }

  @override
  Future<void> cancelOcr(String requestId) async {
    cancelledRequestIds.add(requestId);
  }

  @override
  Future<void> unloadDetector() async {
    unloadDetectorCalls++;
  }

  @override
  Future<void> unloadOcr() async {
    unloadOcrCalls++;
  }

  @override
  Future<void> unloadAll() async {
    unloadAllCalls++;
  }
}

Uint8List _encodeZip(List<ArchiveFile> files) {
  final archive = Archive();
  files.forEach(archive.addFile);
  final bytes = ZipEncoder().encode(archive);
  if (bytes == null) {
    throw StateError('ZipEncoder returned null');
  }
  return Uint8List.fromList(bytes);
}

ArchiveFile _fileEntry(String name, List<int> data) =>
    ArchiveFile(name, data.length, Uint8List.fromList(data));

ArchiveFile _symlinkEntry(String name, String target) {
  final bytes = utf8.encode(target);
  final entry = ArchiveFile(name, bytes.length, Uint8List.fromList(bytes));
  entry.isFile = false;
  entry.isSymbolicLink = true;
  entry.nameOfLinkedFile = target;
  entry.mode = 0xA1FF;
  return entry;
}

void main() {
  test('ModelAssetsManager.coreMlSpecs pins valid Apache-2.0 CoreML assets and licenses', () async {
    expect(ModelAssetsManager.coreMlSpecs, hasLength(5));
    final archiveSpecs = ModelAssetsManager.coreMlSpecs
        .where((s) => s.isArchive)
        .toList();
    expect(archiveSpecs, hasLength(4));
    for (final spec in ModelAssetsManager.coreMlSpecs) {
      expect(spec.license, 'Apache-2.0');
      expect(
        ModelAssetsManager.isValidSha256(spec.sha256),
        isTrue,
        reason: '${spec.id} must have valid 64-char SHA-256',
      );
      expect(spec.expectedBytes, greaterThan(0));
      if (spec.isArchive) {
        expect(spec.filename, endsWith('.mlmodelc.zip'));
        expect(spec.extractDirName, endsWith('.mlmodelc'));
        expect(
          spec.downloadUrl,
          startsWith(
            'https://github.com/boitar/eros_fe/releases/download/translate-models-coreml-v1/',
          ),
        );
      }
    }
    final totalBytes = ModelAssetsManager.coreMlSpecs.fold<int>(
      0,
      (sum, s) => sum + s.expectedBytes,
    );
    expect(totalBytes, 120372459);

    ModelAssetsManager.registerModelLicenses();
    final entries = await LicenseRegistry.licenses.toList();
    final coreMlDet = entries.firstWhere(
      (e) =>
          e.packages.contains('ogkalu/comic-text-and-bubble-detector (CoreML)'),
    );
    final coreMlOcr = entries.firstWhere(
      (e) => e.packages.contains('manga-ocr (CoreML)'),
    );
    final detText = coreMlDet.paragraphs.map((p) => p.text).join('\n');
    final ocrText = coreMlOcr.paragraphs.map((p) => p.text).join('\n');
    expect(detText, contains(ModelAssetsManager.coreMlSpecs[0].sha256));
    expect(detText, contains('5084e7d2ff'));
    expect(ocrText, contains(ModelAssetsManager.coreMlSpecs[1].sha256));
    expect(ocrText, contains(ModelAssetsManager.coreMlSpecs[2].sha256));
    expect(ocrText, contains(ModelAssetsManager.coreMlSpecs[3].sha256));
  });

  test('ModelAssetsManager safely extracts .mlmodelc.zip, verifies sidecar, cleans legacy ONNX and computes recursive disk size', () async {
    final tempDir = await Directory.systemTemp.createTemp('coreml_assets');
    addTearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    const bundleName = 'detector_v4_s_clean_fp16.mlmodelc';
    final zipBytes = _encodeZip([
      _fileEntry('$bundleName/coremldata.bin', [1, 2, 3, 4, 5, 6, 7, 8]),
      _fileEntry('$bundleName/weights/weight.bin', List.filled(256, 42)),
    ]);
    final zipSha = sha256.convert(zipBytes).toString();

    final vocabBytes = utf8.encode('[PAD]\n[UNK]\n[CLS]\n[SEP]\nあ\n');
    final vocabSha = sha256.convert(vocabBytes).toString();

    // Seed legacy ONNX files that should be auto-removed once CoreML is ready.
    for (final legacy in ModelAssetsManager.legacyOnnxFilenames) {
      await File(p.join(tempDir.path, legacy)).writeAsBytes([9, 9, 9]);
    }

    final probe = _RecordingProbe();
    final manager = ModelAssetsManager(
      modelsDir: tempDir.path,
      deviceConditionProbe: probe,
      specs: [
        ModelAssetSpec(
          id: 'detector_coreml',
          filename: '$bundleName.zip',
          extractDirName: bundleName,
          downloadUrl: 'https://example.test/$bundleName.zip',
          sha256: zipSha,
          expectedBytes: zipBytes.length,
          license: 'Apache-2.0',
        ),
        ModelAssetSpec(
          id: 'ocr_vocab',
          filename: 'manga_ocr_vocab.txt',
          downloadUrl: 'https://example.test/vocab.txt',
          sha256: vocabSha,
          expectedBytes: vocabBytes.length,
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
            final data = url.endsWith('.zip') ? zipBytes : vocabBytes;
            await File(savePath).writeAsBytes(data, flush: true);
            onProgress(data.length, data.length);
          },
    );
    addTearDown(manager.dispose);

    expect(manager.isReadyOnDisk, isFalse);
    await manager.downloadAll();

    expect(manager.state.value.phase, ModelPhase.ready);
    expect(manager.isReadyOnDisk, isTrue);

    final resolvedDir = await manager.verifiedFilePathFor('detector_coreml');
    expect(resolvedDir, p.join(tempDir.path, bundleName));
    expect(File(p.join(resolvedDir, 'coremldata.bin')).existsSync(), isTrue);
    expect(
      File(p.join(resolvedDir, 'weights', 'weight.bin')).existsSync(),
      isTrue,
    );
    // Temporary .part / .zip files must be removed.
    expect(File(p.join(tempDir.path, '$bundleName.zip')).existsSync(), isFalse);
    expect(
      File(p.join(tempDir.path, '$bundleName.zip.part')).existsSync(),
      isFalse,
    );
    // iCloud backup exclusion applied to both modelsDir and extracted bundle.
    expect(probe.excludedPaths, contains(tempDir.path));
    expect(probe.excludedPaths, contains(resolvedDir));
    // Legacy ONNX files must have been auto-cleaned.
    for (final legacy in ModelAssetsManager.legacyOnnxFilenames) {
      expect(File(p.join(tempDir.path, legacy)).existsSync(), isFalse);
    }
    // Recursive totalDiskBytes includes files inside .mlmodelc subdirectories.
    final diskBytes = await manager.totalDiskBytes();
    expect(diskBytes, greaterThanOrEqualTo(8 + 256 + vocabBytes.length));

    // Tampering with sidecar SHA-256 fails closed.
    final marker = File(p.join(tempDir.path, '$bundleName.sha256'));
    await marker.writeAsString('${'0' * 64}\n');
    expect(manager.isReadyOnDisk, isFalse);
    await expectLater(
      manager.verifiedFilePathFor('detector_coreml'),
      throwsStateError,
    );

    // Restoring sidecar but removing coremldata.bin fails closed.
    await marker.writeAsString('$zipSha\n');
    await File(p.join(resolvedDir, 'coremldata.bin')).delete();
    expect(manager.isReadyOnDisk, isFalse);
    await expectLater(
      manager.verifiedFilePathFor('detector_coreml'),
      throwsA(isA<SourceUnavailable>()),
    );

    // deleteAll cleans everything cleanly.
    await manager.deleteAll();
    expect(await manager.totalDiskBytes(), 0);
    expect(manager.state.value.phase, ModelPhase.notDownloaded);
  });

  test('extractMlModelArchiveSafely rejects Zip-Slip, absolute paths, symlinks, foreign roots, and missing coremldata.bin', () async {
    final tempDir = await Directory.systemTemp.createTemp('zip_security');
    addTearDown(() => tempDir.delete(recursive: true));

    const expectedRoot = 'detector_v4_s_clean_fp16.mlmodelc';

    Future<void> expectRejected(
      String caseName,
      List<ArchiveFile> entries,
    ) async {
      final zipPath = p.join(tempDir.path, '$caseName.zip');
      final stagingPath = p.join(tempDir.path, 'staging_$caseName');
      await File(zipPath).writeAsBytes(_encodeZip(entries), flush: true);
      await expectLater(
        ModelAssetsManager.extractMlModelArchiveSafely(
          zipPath: zipPath,
          stagingDirPath: stagingPath,
          expectedRootDir: expectedRoot,
        ),
        throwsStateError,
        reason: 'Case $caseName MUST be rejected',
      );
    }

    await expectRejected('zip_slip', [
      _fileEntry('$expectedRoot/../../escape.txt', [1, 2, 3]),
      _fileEntry('$expectedRoot/coremldata.bin', [1, 2, 3]),
    ]);
    await expectRejected('absolute_path', [
      _fileEntry('/etc/passwd', [1, 2, 3]),
      _fileEntry('$expectedRoot/coremldata.bin', [1, 2, 3]),
    ]);
    await expectRejected('symlink', [
      _symlinkEntry('$expectedRoot/link.bin', '/etc/passwd'),
      _fileEntry('$expectedRoot/coremldata.bin', [1, 2, 3]),
    ]);
    await expectRejected('foreign_root', [
      _fileEntry('other_model.mlmodelc/coremldata.bin', [1, 2, 3]),
    ]);
    await expectRejected('missing_coremldata', [
      _fileEntry('$expectedRoot/metadata.json', utf8.encode('{}')),
    ]);
  });

  test('CoreMlDetectorOgkalu parses top-300 norm_boxes+probs, applies NMS, sorts manga order, and works with selectBubbles', () async {
    final tempDir = await Directory.systemTemp.createTemp('coreml_det');
    addTearDown(() => tempDir.delete(recursive: true));

    final bundleDir = Directory(
      p.join(tempDir.path, 'detector_v4_s_clean_fp16.mlmodelc'),
    );
    await bundleDir.create(recursive: true);
    await File(p.join(bundleDir.path, 'coremldata.bin'))
        .writeAsBytes([1, 2, 3]);

    final assets = ModelAssetsManager(
      modelsDir: tempDir.path,
      allowUnverifiedForTest: true,
      specs: const [
        ModelAssetSpec(
          id: 'detector_coreml',
          filename: 'detector_v4_s_clean_fp16.mlmodelc.zip',
          extractDirName: 'detector_v4_s_clean_fp16.mlmodelc',
          downloadUrl: '',
          sha256: '',
          expectedBytes: 1,
          license: 'Apache-2.0',
        ),
      ],
    );
    addTearDown(assets.dispose);

    final normBoxes = Float32List(300 * 4);
    final probs = Float32List(300 * 3);

    void setQuery(
      int q, {
      required double x0,
      required double y0,
      required double x1,
      required double y1,
      required int cls,
      required double score,
    }) {
      normBoxes[q * 4] = x0;
      normBoxes[q * 4 + 1] = y0;
      normBoxes[q * 4 + 2] = x1;
      normBoxes[q * 4 + 3] = y1;
      probs[q * 3 + cls] = score;
    }

    // Left text_bubble (cls=1)
    setQuery(0, x0: 0.10, y0: 0.10, x1: 0.30, y1: 0.35, cls: 1, score: 0.91);
    // Overlapping duplicate left text_bubble -> suppressed by NMS
    setQuery(1, x0: 0.11, y0: 0.10, x1: 0.30, y1: 0.35, cls: 1, score: 0.72);
    // Right text_bubble (cls=1) -> sorted before left in manga reading order
    setQuery(2, x0: 0.65, y0: 0.10, x1: 0.85, y1: 0.35, cls: 1, score: 0.88);
    // Standalone text_free (cls=2) with score 0.34 (> 0.30 floor, < 0.35 dialogue threshold)
    setQuery(3, x0: 0.40, y0: 0.60, x1: 0.55, y1: 0.75, cls: 2, score: 0.34);
    // Tiny sub-0.01 speckle -> rejected
    setQuery(4, x0: 0.50, y0: 0.50, x1: 0.505, y1: 0.505, cls: 1, score: 0.99);

    final port = _FakeCoreMlPort(
      onRunDetector: (dir, images) async {
        expect(dir, bundleDir.path);
        expect(images.length, 3 * 640 * 640);
        return CoreMlDetectorRawOutput(normBoxes: normBoxes, probs: probs);
      },
    );
    final detector = CoreMlDetectorOgkalu(port: port, assets: assets);

    final res = await detector.detect(
      DetectorInput(Uint8List(640 * 640 * 4), 640, 640),
    );
    expect(res.boxes, hasLength(3));
    // Right bubble first, left bubble second, bottom text_free third.
    expect(res.boxes[0].cls, DetectedClass.textBubble);
    expect(res.boxes[0].rect.left, closeTo(0.65, 1e-4));
    expect(res.boxes[1].cls, DetectedClass.textBubble);
    expect(res.boxes[1].rect.left, closeTo(0.10, 1e-4));
    expect(res.boxes[2].cls, DetectedClass.textFree);

    // Compatible with Phase 1 selectBubbles pre-filter (0.34 < 0.36 dialogue floor).
    final selectedDialogue = DetectorOgkalu.selectBubbles(
      res.boxes,
      freeTextPolicy: FreeTextPolicy.dialogueOnly,
    );
    expect(selectedDialogue, hasLength(2));

    await detector.unload();
    expect(detector.loaded, isFalse);
    expect(port.unloadDetectorCalls, 1);
  });

  test('CoreMlOcrMangaOcr decodes WordPiece tokens and forwards CancelToken to port.cancelOcr', () async {
    final tempDir = await Directory.systemTemp.createTemp('coreml_ocr');
    addTearDown(() => tempDir.delete(recursive: true));

    for (final dirName in const [
      'manga_ocr_encoder_w8.mlmodelc',
      'manga_ocr_cross_proj_w8.mlmodelc',
      'manga_ocr_decoder_kv_cachedcross_w8.mlmodelc',
    ]) {
      final d = Directory(p.join(tempDir.path, dirName));
      await d.create(recursive: true);
      await File(p.join(d.path, 'coremldata.bin')).writeAsBytes([1, 2, 3]);
    }
    await File(p.join(tempDir.path, 'manga_ocr_vocab.txt'))
        .writeAsString('[PAD]\n[UNK]\n[CLS]\n[SEP]\n麗\n##日\nさん\n!\n');

    final assets = ModelAssetsManager(
      modelsDir: tempDir.path,
      allowUnverifiedForTest: true,
      specs: const [
        ModelAssetSpec(
          id: 'ocr_encoder_coreml',
          filename: 'manga_ocr_encoder_w8.mlmodelc.zip',
          extractDirName: 'manga_ocr_encoder_w8.mlmodelc',
          downloadUrl: '',
          sha256: '',
          expectedBytes: 1,
          license: 'Apache-2.0',
        ),
        ModelAssetSpec(
          id: 'ocr_cross_proj_coreml',
          filename: 'manga_ocr_cross_proj_w8.mlmodelc.zip',
          extractDirName: 'manga_ocr_cross_proj_w8.mlmodelc',
          downloadUrl: '',
          sha256: '',
          expectedBytes: 1,
          license: 'Apache-2.0',
        ),
        ModelAssetSpec(
          id: 'ocr_decoder_coreml',
          filename: 'manga_ocr_decoder_kv_cachedcross_w8.mlmodelc.zip',
          extractDirName: 'manga_ocr_decoder_kv_cachedcross_w8.mlmodelc',
          downloadUrl: '',
          sha256: '',
          expectedBytes: 1,
          license: 'Apache-2.0',
        ),
        ModelAssetSpec(
          id: 'ocr_vocab',
          filename: 'manga_ocr_vocab.txt',
          downloadUrl: '',
          sha256: '',
          expectedBytes: 1,
          license: 'Apache-2.0',
        ),
      ],
    );
    addTearDown(assets.dispose);

    final secondCropStarted = Completer<String>();
    final secondCropRelease = Completer<void>();

    final port = _FakeCoreMlPort(
      onRunOcr:
          ({
            required requestId,
            required encoderDir,
            required crossProjDir,
            required decoderDir,
            required pixelValues,
            required maxTokens,
            required bosId,
            required eosId,
            required noRepeatNgram,
          }) async {
            expect(pixelValues.length, 3 * 224 * 224);
            expect(bosId, 2);
            expect(eosId, 3);
            expect(noRepeatNgram, 3);
            if (requestId.endsWith('_b0')) {
              return CoreMlOcrRawOutput(
                tokenIds: Int32List.fromList([2, 4, 5, 6, 7]),
                decoderSteps: 5,
                confidence: 0.96,
              );
            }
            secondCropStarted.complete(requestId);
            await secondCropRelease.future;
            return CoreMlOcrRawOutput(
              tokenIds: Int32List(0),
              decoderSteps: 1,
              confidence: 0.0,
              cancelled: true,
            );
          },
    );

    final ocr = CoreMlOcrMangaOcr(port: port, assets: assets);
    final cancel = SimpleCancelToken();
    final crops = [
      OcrCrop('b0', Uint8List(16), 4, 4, TextOrientation.vertical),
      OcrCrop('b1', Uint8List(16), 4, 4, TextOrientation.vertical),
    ];

    final lines = <OcrLine>[];
    Object? caught;
    final runFuture = () async {
      try {
        await ocr.recognize(crops, cancel: cancel).forEach(lines.add);
      } catch (e) {
        caught = e;
      }
    }();

    final secondReqId = await secondCropStarted.future;
    cancel.cancel();
    expect(port.cancelledRequestIds, contains(secondReqId));
    secondCropRelease.complete();
    await runFuture;

    expect(lines, hasLength(1));
    expect(lines.first.bubbleId, 'b0');
    expect(lines.first.text, '麗日さん!');
    expect(lines.first.decoderSteps, 5);
    expect(lines.first.confidence, closeTo(0.96, 1e-6));
    expect(caught, isA<TranslateCancelled>());

    await ocr.unload();
    expect(ocr.loaded, isFalse);
    expect(port.unloadOcrCalls, 1);
  });

  test('extractMlModelArchiveSafely enforces cumulative extracted byte cap and cleans staging directory on failure', () async {
    final tempDir = await Directory.systemTemp.createTemp('zip_byte_cap');
    addTearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    const expectedRoot = 'detector_v4_s_clean_fp16.mlmodelc';
    final zipPath = p.join(tempDir.path, 'oversized.zip');
    final stagingPath = p.join(tempDir.path, 'staging_oversized');
    await File(zipPath).writeAsBytes(
      _encodeZip([
        _fileEntry('$expectedRoot/coremldata.bin', List.filled(64, 1)),
        _fileEntry('$expectedRoot/weights/w1.bin', List.filled(1024, 2)),
      ]),
      flush: true,
    );

    await expectLater(
      ModelAssetsManager.extractMlModelArchiveSafely(
        zipPath: zipPath,
        stagingDirPath: stagingPath,
        expectedRootDir: expectedRoot,
        maxTotalBytes: 512,
      ),
      throwsStateError,
    );
    expect(
      Directory(stagingPath).existsSync(),
      isFalse,
      reason: 'Failed extraction must clean up its staging directory',
    );
  });

  test('CoreMlOcrMangaOcr pre-cancelled token exits immediately without sending orphan cancelOcr', () async {
    final tempDir = await Directory.systemTemp.createTemp('coreml_pre_cancel');
    addTearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    for (final dirName in const [
      'manga_ocr_encoder_w8.mlmodelc',
      'manga_ocr_cross_proj_w8.mlmodelc',
      'manga_ocr_decoder_kv_cachedcross_w8.mlmodelc',
    ]) {
      final d = Directory(p.join(tempDir.path, dirName));
      await d.create(recursive: true);
      await File(p.join(d.path, 'coremldata.bin')).writeAsBytes([1, 2, 3]);
    }
    await File(p.join(tempDir.path, 'manga_ocr_vocab.txt'))
        .writeAsString('[PAD]\n[UNK]\n[CLS]\n[SEP]\nあ\n');

    final assets = ModelAssetsManager(
      modelsDir: tempDir.path,
      allowUnverifiedForTest: true,
      specs: const [
        ModelAssetSpec(
          id: 'ocr_encoder_coreml',
          filename: 'manga_ocr_encoder_w8.mlmodelc.zip',
          extractDirName: 'manga_ocr_encoder_w8.mlmodelc',
          downloadUrl: '',
          sha256: '',
          expectedBytes: 1,
          license: 'Apache-2.0',
        ),
        ModelAssetSpec(
          id: 'ocr_cross_proj_coreml',
          filename: 'manga_ocr_cross_proj_w8.mlmodelc.zip',
          extractDirName: 'manga_ocr_cross_proj_w8.mlmodelc',
          downloadUrl: '',
          sha256: '',
          expectedBytes: 1,
          license: 'Apache-2.0',
        ),
        ModelAssetSpec(
          id: 'ocr_decoder_coreml',
          filename: 'manga_ocr_decoder_kv_cachedcross_w8.mlmodelc.zip',
          extractDirName: 'manga_ocr_decoder_kv_cachedcross_w8.mlmodelc',
          downloadUrl: '',
          sha256: '',
          expectedBytes: 1,
          license: 'Apache-2.0',
        ),
        ModelAssetSpec(
          id: 'ocr_vocab',
          filename: 'manga_ocr_vocab.txt',
          downloadUrl: '',
          sha256: '',
          expectedBytes: 1,
          license: 'Apache-2.0',
        ),
      ],
    );
    addTearDown(assets.dispose);

    var runOcrCalls = 0;
    final port = _FakeCoreMlPort(
      onRunOcr:
          ({
            required requestId,
            required encoderDir,
            required crossProjDir,
            required decoderDir,
            required pixelValues,
            required maxTokens,
            required bosId,
            required eosId,
            required noRepeatNgram,
          }) async {
            runOcrCalls++;
            return CoreMlOcrRawOutput(
              tokenIds: Int32List.fromList([2, 4]),
              decoderSteps: 2,
              confidence: 0.9,
            );
          },
    );
    final ocr = CoreMlOcrMangaOcr(port: port, assets: assets);
    await ocr.load();

    // Case 1: Pre-cancelled token before recognize starts -> 0 runOcr, 0 cancelOcr.
    final preCancelled = SimpleCancelToken()..cancel();
    await expectLater(
      ocr.recognize([
        OcrCrop('b0', Uint8List(16), 4, 4, TextOrientation.vertical),
      ], cancel: preCancelled).toList(),
      throwsA(isA<TranslateCancelled>()),
    );
    expect(runOcrCalls, 0);
    expect(port.cancelledRequestIds, isEmpty);

    // Case 2: Cancel right after crop 0 yields, before crop 1 calls runOcr -> 0 orphan cancelOcr.
    final betweenCrops = SimpleCancelToken();
    final emitted = <OcrLine>[];
    Object? caught;
    try {
      await for (final line in ocr.recognize([
        OcrCrop('b0', Uint8List(16), 4, 4, TextOrientation.vertical),
        OcrCrop('b1', Uint8List(16), 4, 4, TextOrientation.vertical),
      ], cancel: betweenCrops)) {
        emitted.add(line);
        betweenCrops.cancel();
      }
    } catch (e) {
      caught = e;
    }
    expect(emitted, hasLength(1));
    expect(caught, isA<TranslateCancelled>());
    expect(runOcrCalls, 1);
    expect(port.cancelledRequestIds, isEmpty);
  });
}
