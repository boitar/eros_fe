import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../contract/engine_ports.dart';
import '../contract/source.dart';
import 'model_assets.dart';
import 'ort_session_port.dart';

/// On-device Manga OCR engine backed by `manga-ocr` ViT + autoregressive decoder
/// ONNX models (Apache-2.0) running via [OrtSessionPort].
class OcrMangaOcr implements MangaOcrEngine {
  OcrMangaOcr({
    required this.ortPort,
    required this.assets,
    this.imageSize = 224,
    this.maxTokens = 128,
    this.bosTokenId = 2,
    this.eosTokenId = 3,
    this.noRepeatNgramSize = 3,
  });

  final OrtSessionPort ortPort;
  final ModelAssetsManager assets;
  final int imageSize;
  final int maxTokens;
  final int bosTokenId;
  final int eosTokenId;
  final int noRepeatNgramSize;

  OrtSession? _encoder;
  OrtSession? _decoder;
  List<String>? _vocab;

  @override
  String get id => 'manga-ocr-onnx-v1';

  @override
  bool get loaded => _encoder != null && _decoder != null && _vocab != null;

  @override
  Future<void> load() async {
    if (loaded) {
      return;
    }
    final available = await ortPort.isAvailable();
    if (!available) {
      throw const SourceUnavailable(
        'On-device ONNX Runtime unavailable for OcrMangaOcr',
      );
    }
    final encoderPath = await assets.verifiedFilePathFor('ocr_encoder');
    final decoderPath = await assets.verifiedFilePathFor('ocr_decoder');
    final vocabPath = await assets.verifiedFilePathFor('ocr_vocab');
    final vocabFile = File(vocabPath);
    if (!vocabFile.existsSync()) {
      throw const SourceUnavailable('Manga OCR vocabulary file is missing');
    }
    final rawLines = await vocabFile.readAsLines();
    _vocab = [for (final line in rawLines) line.replaceAll('\r', '')];
    _encoder = await ortPort.openSession(encoderPath);
    try {
      _decoder = await ortPort.openSession(decoderPath);
    } catch (_) {
      await _encoder?.close();
      _encoder = null;
      rethrow;
    }
    assets.markUsed();
  }

  @override
  Future<void> unload() async {
    final enc = _encoder;
    final dec = _decoder;
    _encoder = null;
    _decoder = null;
    _vocab = null;
    await enc?.close();
    await dec?.close();
  }

  @override
  Stream<OcrLine> recognize(List<OcrCrop> crops, {CancelToken? cancel}) async* {
    if (crops.isEmpty) {
      return;
    }
    if (!loaded) {
      await load();
    }
    final encoder = _encoder;
    final decoder = _decoder;
    final vocab = _vocab;
    if (encoder == null || decoder == null || vocab == null) {
      throw const SourceUnavailable('OcrMangaOcr is not loaded');
    }

    for (final crop in crops) {
      if (cancel?.isCancelled == true) {
        throw const TranslateCancelled();
      }
      assets.markUsed();
      final result = await _recognizeSingle(
        crop: crop,
        encoder: encoder,
        decoder: decoder,
        vocab: vocab,
        cancel: cancel,
      );
      yield result;
    }
  }

  Future<OcrLine> _recognizeSingle({
    required OcrCrop crop,
    required OrtSession encoder,
    required OrtSession decoder,
    required List<String> vocab,
    CancelToken? cancel,
  }) async {
    final pixels = preprocessCrop(crop, imageSize);
    final encOut = await encoder.run({
      'pixel_values': OrtTensor.float32(pixels, [1, 3, imageSize, imageSize]),
    });
    final hidden = encOut['last_hidden_state'];
    if (hidden == null) {
      return OcrLine(crop.bubbleId, '', 0);
    }

    final tokenIds = <int>[bosTokenId];
    var confidenceSum = 0.0;
    var emittedCount = 0;
    var decoderSteps = 0;

    for (var step = 0; step < maxTokens; step++) {
      if (cancel?.isCancelled == true) {
        throw const TranslateCancelled();
      }
      decoderSteps++;
      final decOut = await decoder.run({
        'input_ids': OrtTensor.int64(Int64List.fromList(tokenIds), [
          1,
          tokenIds.length,
        ]),
        'encoder_hidden_states': hidden,
      });
      final logits = decOut['logits'];
      if (logits == null || logits.shape.length < 3) {
        break;
      }
      final vocabSize = logits.shape.last;
      final data = logits.asFloat32;
      final lastOffset = (tokenIds.length - 1) * vocabSize;
      if (lastOffset + vocabSize > data.length) {
        break;
      }

      final bannedIds = _bannedRepeatTokens(tokenIds, noRepeatNgramSize);
      var bestId = eosTokenId;
      var bestVal = -double.infinity;
      for (var v = 0; v < vocabSize; v++) {
        if (bannedIds.contains(v)) {
          continue;
        }
        final val = data[lastOffset + v];
        if (val > bestVal) {
          bestVal = val;
          bestId = v;
        }
      }
      if (bestId == eosTokenId) {
        break;
      }

      // Compute softmax probability for confidence score.
      var expSum = 0.0;
      for (var v = 0; v < vocabSize; v++) {
        expSum += math.exp(data[lastOffset + v] - bestVal);
      }
      confidenceSum += expSum > 0 ? 1.0 / expSum : 0.0;
      emittedCount++;
      tokenIds.add(bestId);
    }

    final buffer = StringBuffer();
    for (var i = 1; i < tokenIds.length; i++) {
      final tid = tokenIds[i];
      if (tid >= 0 && tid < vocab.length) {
        final token = vocab[tid];
        if (!_isSpecialToken(token)) {
          buffer.write(token.startsWith('##') ? token.substring(2) : token);
        }
      }
    }

    final confidence = emittedCount > 0 ? confidenceSum / emittedCount : 0.0;
    return OcrLine(
      crop.bubbleId,
      buffer.toString().trim(),
      confidence,
      decoderSteps: decoderSteps,
    );
  }

  /// Resizes grayscale crop to `size x size` and replicates to 3 normalized
  /// channels `[-1, 1]` matching ViT (`mean=0.5, std=0.5`).
  static Float32List preprocessCrop(OcrCrop crop, int size) {
    final plane = size * size;
    final out = Float32List(3 * plane);
    if (crop.width <= 0 || crop.height <= 0 || crop.gray.isEmpty) {
      return out;
    }
    for (var y = 0; y < size; y++) {
      final sy = ((y + 0.5) * crop.height / size).floor().clamp(
        0,
        crop.height - 1,
      );
      for (var x = 0; x < size; x++) {
        final sx = ((x + 0.5) * crop.width / size).floor().clamp(
          0,
          crop.width - 1,
        );
        final g = crop.gray[sy * crop.width + sx] / 255.0;
        final norm = (g - 0.5) / 0.5;
        final idx = y * size + x;
        out[idx] = norm;
        out[plane + idx] = norm;
        out[2 * plane + idx] = norm;
      }
    }
    return out;
  }

  static Set<int> _bannedRepeatTokens(List<int> tokenIds, int ngramSize) {
    if (ngramSize <= 1 || tokenIds.length < ngramSize) {
      return const {};
    }
    final prefixLen = ngramSize - 1;
    final prefixStart = tokenIds.length - prefixLen;
    final banned = <int>{};
    for (var i = 0; i <= tokenIds.length - ngramSize; i++) {
      var match = true;
      for (var j = 0; j < prefixLen; j++) {
        if (tokenIds[i + j] != tokenIds[prefixStart + j]) {
          match = false;
          break;
        }
      }
      if (match) {
        banned.add(tokenIds[i + prefixLen]);
      }
    }
    return banned;
  }

  static bool _isSpecialToken(String token) =>
      token.startsWith('[') && token.endsWith(']');
}
