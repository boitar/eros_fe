import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../contract/engine_ports.dart';
import '../contract/models.dart';
import '../contract/source.dart';
import '../providers/cancel_token_impl.dart';
import 'detector_ogkalu.dart';
import 'model_assets.dart';
import 'ocr_manga_ocr.dart';

/// Raw tensor outputs returned by the native CoreML RT-DETRv4-S detector.
class CoreMlDetectorRawOutput {
  const CoreMlDetectorRawOutput({required this.normBoxes, required this.probs});

  /// Flattened `[1, 300, 4]` normalized boxes `[x0, y0, x1, y1]` in `[0, 1]`.
  final Float32List normBoxes;

  /// Flattened `[1, 300, 3]` post-sigmoid class probabilities.
  final Float32List probs;
}

/// Raw token sequence and telemetry returned by the native CoreML MangaOCR loop.
class CoreMlOcrRawOutput {
  const CoreMlOcrRawOutput({
    required this.tokenIds,
    required this.decoderSteps,
    required this.confidence,
    this.cancelled = false,
  });

  final Int32List tokenIds;
  final int decoderSteps;
  final double confidence;
  final bool cancelled;
}

/// Transport abstraction over the native `eros_fe/coreml_translate` channel so
/// [CoreMlDetectorOgkalu] and [CoreMlOcrMangaOcr] are cleanly unit-testable.
abstract interface class CoreMlChannelPort {
  Future<bool> isAvailable();

  Future<void> loadDetector(String modelDir);

  Future<CoreMlDetectorRawOutput> runDetector({
    required String modelDir,
    required Float32List images,
  });

  Future<void> loadOcr({
    required String encoderDir,
    required String crossProjDir,
    required String decoderDir,
  });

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
  });

  Future<void> cancelOcr(String requestId);

  Future<void> unloadDetector();

  Future<void> unloadOcr();

  Future<void> unloadAll();
}

/// Production [CoreMlChannelPort] backed by Flutter's `MethodChannel`.
class MethodChannelCoreMlPort implements CoreMlChannelPort {
  MethodChannelCoreMlPort({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('eros_fe/coreml_translate');

  final MethodChannel _channel;

  @override
  Future<bool> isAvailable() async {
    try {
      final result = await _channel.invokeMethod<bool>('isAvailable');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> loadDetector(String modelDir) async {
    try {
      await _channel.invokeMethod<void>('loadDetector', {'modelDir': modelDir});
    } on MissingPluginException catch (e) {
      throw SourceUnavailable('CoreML plugin is not registered: $e');
    } on PlatformException catch (e) {
      throw _mapPlatformException('loadDetector', e);
    }
  }

  @override
  Future<CoreMlDetectorRawOutput> runDetector({
    required String modelDir,
    required Float32List images,
  }) async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'runDetector',
        {'modelDir': modelDir, 'images': images},
      );
      if (raw == null) {
        throw const SourceUnavailable('CoreML detector returned empty output');
      }
      final normBoxes = _asFloat32List(raw['normBoxes']);
      final probs = _asFloat32List(raw['probs']);
      if (normBoxes == null || probs == null) {
        throw const SourceUnavailable(
          'CoreML detector output missing normBoxes/probs',
        );
      }
      return CoreMlDetectorRawOutput(normBoxes: normBoxes, probs: probs);
    } on MissingPluginException catch (e) {
      throw SourceUnavailable('CoreML plugin is not registered: $e');
    } on PlatformException catch (e) {
      throw _mapPlatformException('runDetector', e);
    }
  }

  @override
  Future<void> loadOcr({
    required String encoderDir,
    required String crossProjDir,
    required String decoderDir,
  }) async {
    try {
      await _channel.invokeMethod<void>('loadOcr', {
        'encoderDir': encoderDir,
        'crossProjDir': crossProjDir,
        'decoderDir': decoderDir,
      });
    } on MissingPluginException catch (e) {
      throw SourceUnavailable('CoreML plugin is not registered: $e');
    } on PlatformException catch (e) {
      throw _mapPlatformException('loadOcr', e);
    }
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
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('runOcr', {
        'requestId': requestId,
        'encoderDir': encoderDir,
        'crossProjDir': crossProjDir,
        'decoderDir': decoderDir,
        'pixelValues': pixelValues,
        'maxTokens': maxTokens,
        'bosId': bosId,
        'eosId': eosId,
        'noRepeatNgram': noRepeatNgram,
      });
      if (raw == null) {
        throw const SourceUnavailable('CoreML OCR returned empty output');
      }
      final tokenIds = _asInt32List(raw['tokenIds']) ?? Int32List(0);
      final decoderSteps = (raw['decoderSteps'] as num?)?.toInt() ?? 0;
      final confidence = (raw['confidence'] as num?)?.toDouble() ?? 0.0;
      final cancelled = raw['cancelled'] as bool? ?? false;
      return CoreMlOcrRawOutput(
        tokenIds: tokenIds,
        decoderSteps: decoderSteps,
        confidence: confidence,
        cancelled: cancelled,
      );
    } on MissingPluginException catch (e) {
      throw SourceUnavailable('CoreML plugin is not registered: $e');
    } on PlatformException catch (e) {
      throw _mapPlatformException('runOcr', e);
    }
  }

  @override
  Future<void> cancelOcr(String requestId) async {
    try {
      await _channel.invokeMethod<void>('cancelOcr', {'requestId': requestId});
    } on MissingPluginException {
      // Ignore cancel errors when plugin is unavailable.
    } on PlatformException {
      // Ignore cancel race.
    }
  }

  @override
  Future<void> unloadDetector() async {
    try {
      await _channel.invokeMethod<void>('unloadDetector');
    } on MissingPluginException {
      // No-op when plugin is unavailable.
    } on PlatformException {
      // Best-effort unload.
    }
  }

  @override
  Future<void> unloadOcr() async {
    try {
      await _channel.invokeMethod<void>('unloadOcr');
    } on MissingPluginException {
      // No-op when plugin is unavailable.
    } on PlatformException {
      // Best-effort unload.
    }
  }

  @override
  Future<void> unloadAll() async {
    try {
      await _channel.invokeMethod<void>('unloadAll');
    } on MissingPluginException {
      // No-op when plugin is unavailable.
    } on PlatformException {
      // Best-effort unload.
    }
  }

  static SourceUnavailable _mapPlatformException(
    String op,
    PlatformException e,
  ) {
    final detail = e.message ?? e.code;
    return SourceUnavailable('CoreML $op failed: $detail');
  }

  static Float32List? _asFloat32List(Object? value) {
    if (value is Float32List) {
      return value;
    }
    if (value is List) {
      return Float32List.fromList([
        for (final item in value) (item as num).toDouble(),
      ]);
    }
    return null;
  }

  static Int32List? _asInt32List(Object? value) {
    if (value is Int32List) {
      return value;
    }
    if (value is List) {
      return Int32List.fromList([
        for (final item in value) (item as num).toInt(),
      ]);
    }
    return null;
  }
}

/// Native Apple CoreML implementation of [BubbleDetector] backed by the
/// clean FP16 RT-DETRv4-S bundle (`norm_boxes [1,300,4]` + `probs [1,300,3]`).
class CoreMlDetectorOgkalu implements BubbleDetector {
  CoreMlDetectorOgkalu({
    required this.port,
    required this.assets,
    this.scoreThreshold = 0.35,
    this.nmsIouThreshold = 0.45,
  });

  final CoreMlChannelPort port;
  final ModelAssetsManager assets;
  final double scoreThreshold;
  final double nmsIouThreshold;

  String? _modelDir;

  @override
  String get id => 'ogkalu-rtdetr-v4s-coreml-fp16';

  @override
  int get inputSize => 640;

  @override
  bool get loaded => _modelDir != null;

  @override
  Future<void> load() async {
    if (_modelDir != null) {
      return;
    }
    final available = await port.isAvailable();
    if (!available) {
      throw const SourceUnavailable(
        'On-device CoreML unavailable for CoreMlDetectorOgkalu',
      );
    }
    final dir = await assets.verifiedFilePathFor('detector_coreml');
    await port.loadDetector(dir);
    _modelDir = dir;
    assets.markUsed();
  }

  @override
  Future<void> unload() async {
    _modelDir = null;
    await port.unloadDetector();
  }

  @override
  Future<DetectionResult> detect(DetectorInput input) async {
    final sw = Stopwatch()..start();
    if (!loaded) {
      await load();
    }
    final modelDir = _modelDir;
    if (modelDir == null) {
      throw const SourceUnavailable('CoreMlDetectorOgkalu is not loaded');
    }
    assets.markUsed();

    final images = DetectorOgkalu.preprocessDirectResize(input, inputSize);
    final raw = await port.runDetector(modelDir: modelDir, images: images);

    final parsed = parseRawOutputs(
      normBoxes: raw.normBoxes,
      probs: raw.probs,
      scoreThreshold: scoreThreshold,
    );
    final filtered = DetectorOgkalu.applyNms(
      parsed,
      iouThreshold: nmsIouThreshold,
    );
    final sorted = DetectorOgkalu.sortMangaReadingOrder(filtered);
    sw.stop();
    return DetectionResult(sorted, sw.elapsed);
  }

  /// Parses CoreML `norm_boxes [1,300,4]` and `probs [1,300,3]` using top-K
  /// selection across all `numQueries * 3` flattened probabilities, matching
  /// HuggingFace RT-DETR post-processing (`top_k = 300`).
  static List<DetectedBox> parseRawOutputs({
    required Float32List normBoxes,
    required Float32List probs,
    double scoreThreshold = 0.35,
  }) {
    final numQueries = math.min(normBoxes.length ~/ 4, probs.length ~/ 3);
    if (numQueries <= 0) {
      return const [];
    }
    final totalScores = numQueries * 3;
    final indices = List<int>.generate(totalScores, (i) => i, growable: false)
      ..sort((a, b) => probs[b].compareTo(probs[a]));

    final freeTextFloor = math.min(scoreThreshold, 0.30);
    final result = <DetectedBox>[];

    for (var rank = 0; rank < numQueries; rank++) {
      final flatIdx = indices[rank];
      final score = probs[flatIdx];
      final rawLabel = flatIdx % 3;
      final cls = _mapClass(rawLabel);
      if (cls == null) {
        continue;
      }
      final minScore = cls == DetectedClass.textFree
          ? freeTextFloor
          : scoreThreshold;
      if (score < minScore) {
        // Because indices are sorted descending by score, once score drops
        // below the lower freeTextFloor threshold no remaining entry can pass.
        if (score < freeTextFloor) {
          break;
        }
        continue;
      }

      final boxIdx = flatIdx ~/ 3;
      final base = boxIdx * 4;
      final x0 = normBoxes[base].clamp(0.0, 1.0);
      final y0 = normBoxes[base + 1].clamp(0.0, 1.0);
      final x1 = normBoxes[base + 2].clamp(0.0, 1.0);
      final y1 = normBoxes[base + 3].clamp(0.0, 1.0);
      if (x1 - x0 < 0.01 || y1 - y0 < 0.01) {
        continue;
      }
      result.add(DetectedBox(Rect.fromLTRB(x0, y0, x1, y1), cls, score));
    }
    return result;
  }

  static DetectedClass? _mapClass(int rawLabel) => switch (rawLabel) {
    0 => DetectedClass.bubble,
    1 => DetectedClass.textBubble,
    2 => DetectedClass.textFree,
    _ => null,
  };
}

/// Native Apple CoreML implementation of [MangaOcrEngine] backed by the W8
/// encoder + cross-projection + KV-cache autoregressive decoder bundles.
class CoreMlOcrMangaOcr implements MangaOcrEngine {
  CoreMlOcrMangaOcr({
    required this.port,
    required this.assets,
    this.imageSize = 224,
    this.maxTokens = 128,
    this.bosTokenId = 2,
    this.eosTokenId = 3,
    this.noRepeatNgramSize = 3,
  });

  final CoreMlChannelPort port;
  final ModelAssetsManager assets;
  final int imageSize;
  final int maxTokens;
  final int bosTokenId;
  final int eosTokenId;
  final int noRepeatNgramSize;

  String? _encoderDir;
  String? _crossProjDir;
  String? _decoderDir;
  List<String>? _vocab;
  int _requestSeq = 0;

  @override
  String get id => 'manga-ocr-coreml-w8-v1';

  @override
  bool get loaded =>
      _encoderDir != null &&
      _crossProjDir != null &&
      _decoderDir != null &&
      _vocab != null;

  @override
  Future<void> load() async {
    if (loaded) {
      return;
    }
    final available = await port.isAvailable();
    if (!available) {
      throw const SourceUnavailable(
        'On-device CoreML unavailable for CoreMlOcrMangaOcr',
      );
    }
    final encoderDir = await assets.verifiedFilePathFor('ocr_encoder_coreml');
    final crossProjDir = await assets.verifiedFilePathFor(
      'ocr_cross_proj_coreml',
    );
    final decoderDir = await assets.verifiedFilePathFor('ocr_decoder_coreml');
    final vocabPath = await assets.verifiedFilePathFor('ocr_vocab');
    final vocabFile = File(vocabPath);
    if (!vocabFile.existsSync()) {
      throw const SourceUnavailable('Manga OCR vocabulary file is missing');
    }
    final rawLines = await vocabFile.readAsLines();
    final vocab = [for (final line in rawLines) line.replaceAll('\r', '')];

    await port.loadOcr(
      encoderDir: encoderDir,
      crossProjDir: crossProjDir,
      decoderDir: decoderDir,
    );
    _encoderDir = encoderDir;
    _crossProjDir = crossProjDir;
    _decoderDir = decoderDir;
    _vocab = vocab;
    assets.markUsed();
  }

  @override
  Future<void> unload() async {
    _encoderDir = null;
    _crossProjDir = null;
    _decoderDir = null;
    _vocab = null;
    await port.unloadOcr();
  }

  @override
  Stream<OcrLine> recognize(List<OcrCrop> crops, {CancelToken? cancel}) async* {
    if (crops.isEmpty) {
      return;
    }
    if (!loaded) {
      await load();
    }
    final encoderDir = _encoderDir;
    final crossProjDir = _crossProjDir;
    final decoderDir = _decoderDir;
    final vocab = _vocab;
    if (encoderDir == null ||
        crossProjDir == null ||
        decoderDir == null ||
        vocab == null) {
      throw const SourceUnavailable('CoreMlOcrMangaOcr is not loaded');
    }

    for (final crop in crops) {
      if (cancel?.isCancelled == true) {
        throw const TranslateCancelled();
      }
      assets.markUsed();
      final line = await _recognizeSingle(
        crop: crop,
        encoderDir: encoderDir,
        crossProjDir: crossProjDir,
        decoderDir: decoderDir,
        vocab: vocab,
        cancel: cancel,
      );
      yield line;
    }
  }

  Future<OcrLine> _recognizeSingle({
    required OcrCrop crop,
    required String encoderDir,
    required String crossProjDir,
    required String decoderDir,
    required List<String> vocab,
    CancelToken? cancel,
  }) async {
    if (cancel?.isCancelled == true) {
      throw const TranslateCancelled();
    }
    final pixels = OcrMangaOcr.preprocessCrop(crop, imageSize);
    if (cancel?.isCancelled == true) {
      throw const TranslateCancelled();
    }
    final requestId = 'coreml_ocr_${++_requestSeq}_${crop.bubbleId}';

    var cancelSent = false;
    void forwardCancel() {
      if (cancelSent) {
        return;
      }
      cancelSent = true;
      unawaited(port.cancelOcr(requestId));
    }

    Timer? pollTimer;
    if (cancel is SimpleCancelToken) {
      cancel.addListener(forwardCancel);
    } else if (cancel != null) {
      pollTimer = Timer.periodic(const Duration(milliseconds: 25), (_) {
        if (cancel.isCancelled) {
          forwardCancel();
          pollTimer?.cancel();
        }
      });
    }

    try {
      final raw = await port.runOcr(
        requestId: requestId,
        encoderDir: encoderDir,
        crossProjDir: crossProjDir,
        decoderDir: decoderDir,
        pixelValues: pixels,
        maxTokens: maxTokens,
        bosId: bosTokenId,
        eosId: eosTokenId,
        noRepeatNgram: noRepeatNgramSize,
      );
      if (raw.cancelled || cancel?.isCancelled == true) {
        throw const TranslateCancelled();
      }
      final text = decodeTokenIds(raw.tokenIds, vocab);
      return OcrLine(
        crop.bubbleId,
        text,
        raw.confidence,
        decoderSteps: raw.decoderSteps,
      );
    } finally {
      pollTimer?.cancel();
      if (cancel is SimpleCancelToken) {
        cancel.removeListener(forwardCancel);
      }
    }
  }

  /// Decodes MangaOCR token IDs (WordPiece vocabulary) into cleaned Japanese text.
  static String decodeTokenIds(List<int> tokenIds, List<String> vocab) {
    final buffer = StringBuffer();
    for (final tid in tokenIds) {
      if (tid >= 0 && tid < vocab.length) {
        final token = vocab[tid];
        if (!_isSpecialToken(token)) {
          buffer.write(token.startsWith('##') ? token.substring(2) : token);
        }
      }
    }
    return buffer.toString().trim();
  }

  static bool _isSpecialToken(String token) =>
      token.startsWith('[') && token.endsWith(']');
}
