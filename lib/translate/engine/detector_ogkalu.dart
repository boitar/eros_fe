import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;

import '../contract/engine_ports.dart';
import '../contract/models.dart';
import '../contract/source.dart';
import 'model_assets.dart';
import 'ort_session_port.dart';

/// Bubble & text detector backed by `ogkalu/comic-text-and-bubble-detector`
/// v4-s int8 (Apache-2.0, 11 MB — the sole license-compliant local detector).
///
/// Implements [BubbleDetector] so callers can swap or fall back cleanly to
/// cloud recognition without ever touching GPL/CC-BY-NC detectors.
class DetectorOgkalu implements BubbleDetector {
  DetectorOgkalu({
    required this.ortPort,
    required this.assets,
    this.scoreThreshold = 0.35,
    this.nmsIouThreshold = 0.45,
  });

  final OrtSessionPort ortPort;
  final ModelAssetsManager assets;
  final double scoreThreshold;
  final double nmsIouThreshold;

  OrtSession? _session;

  @override
  String get id => 'ogkalu-rtdetr-v4s-int8';

  @override
  int get inputSize => 640;

  @override
  bool get loaded => _session != null;

  @override
  Future<void> load() async {
    if (_session != null) {
      return;
    }
    final available = await ortPort.isAvailable();
    if (!available) {
      throw const SourceUnavailable(
        'On-device ONNX Runtime unavailable for DetectorOgkalu',
      );
    }
    final modelPath = await assets.verifiedFilePathFor('detector_ogkalu');
    _session = await ortPort.openSession(modelPath);
    assets.markUsed();
  }

  @override
  Future<void> unload() async {
    final session = _session;
    _session = null;
    if (session != null) {
      await session.close();
    }
  }

  @override
  Future<DetectionResult> detect(DetectorInput input) async {
    final sw = Stopwatch()..start();
    if (!loaded) {
      await load();
    }
    final session = _session;
    if (session == null) {
      throw const SourceUnavailable('DetectorOgkalu session is not loaded');
    }
    assets.markUsed();

    final tensor = preprocessDirectResize(input, inputSize);
    final outputs = await session.run({
      'images': OrtTensor.float32(tensor, [1, 3, inputSize, inputSize]),
      // Verified against real detector-v4-s_int8.onnx on non-square pages:
      // orig_target_sizes order is [width, height], returning boxes in original
      // image pixel space [x0, y0, x1, y1].
      'orig_target_sizes': OrtTensor.int64(
        Int64List.fromList([input.width, input.height]),
        const [1, 2],
      ),
    });

    final rawBoxes = parseOutputs(
      outputs: outputs,
      scale: 1.0,
      padX: 0,
      padY: 0,
      srcWidth: input.width,
      srcHeight: input.height,
      scoreThreshold: scoreThreshold,
    );

    final filtered = applyNms(rawBoxes, iouThreshold: nmsIouThreshold);
    final sorted = sortMangaReadingOrder(filtered);
    sw.stop();
    return DetectionResult(sorted, sw.elapsed);
  }

  /// Directly resizes RGBA input to `[1, 3, size, size]` float32 RGB normalized
  /// `[0, 1]` matching `ogkalu/comic-text-and-bubble-detector`
  /// `preprocessor_config.json` (`do_pad: false, size: 640x640`).
  static Float32List preprocessDirectResize(DetectorInput input, int size) {
    final plane = size * size;
    final tensor = Float32List(3 * plane);
    if (input.width <= 0 || input.height <= 0 || input.rgba.isEmpty) {
      return tensor;
    }
    final rgba = input.rgba;
    for (var dy = 0; dy < size; dy++) {
      final sy = ((dy + 0.5) * input.height / size).floor().clamp(
        0,
        input.height - 1,
      );
      for (var dx = 0; dx < size; dx++) {
        final sx = ((dx + 0.5) * input.width / size).floor().clamp(
          0,
          input.width - 1,
        );
        final srcIdx = (sy * input.width + sx) * 4;
        final dstIdx = dy * size + dx;
        tensor[dstIdx] = rgba[srcIdx] / 255.0;
        tensor[plane + dstIdx] = rgba[srcIdx + 1] / 255.0;
        tensor[2 * plane + dstIdx] = rgba[srcIdx + 2] / 255.0;
      }
    }
    return tensor;
  }

  /// Letterboxes RGBA input to `[1, 3, size, size]` float32 RGB normalized `[0, 1]`.
  static ({Float32List tensor, double scale, int padX, int padY})
  preprocessLetterbox(DetectorInput input, int size) {
    final scale = math.min(size / input.width, size / input.height);
    final newW = math.max(1, (input.width * scale).round());
    final newH = math.max(1, (input.height * scale).round());
    final padX = (size - newW) ~/ 2;
    final padY = (size - newH) ~/ 2;

    final plane = size * size;
    final tensor = Float32List(3 * plane);
    // Fill letterbox padding with neutral gray (114/255).
    const padVal = 114.0 / 255.0;
    for (var i = 0; i < tensor.length; i++) {
      tensor[i] = padVal;
    }

    final rgba = input.rgba;
    for (var dy = 0; dy < newH; dy++) {
      final sy = ((dy + 0.5) / scale).floor().clamp(0, input.height - 1);
      final dstY = dy + padY;
      for (var dx = 0; dx < newW; dx++) {
        final sx = ((dx + 0.5) / scale).floor().clamp(0, input.width - 1);
        final dstX = dx + padX;
        final srcIdx = (sy * input.width + sx) * 4;
        final dstIdx = dstY * size + dstX;
        tensor[dstIdx] = rgba[srcIdx] / 255.0;
        tensor[plane + dstIdx] = rgba[srcIdx + 1] / 255.0;
        tensor[2 * plane + dstIdx] = rgba[srcIdx + 2] / 255.0;
      }
    }

    return (tensor: tensor, scale: scale, padX: padX, padY: padY);
  }

  /// Parses RT-DETR `(labels, boxes, scores)` tensors into normalized [DetectedBox]es.
  ///
  /// Class ID mapping for `ogkalu/comic-text-and-bubble-detector`:
  /// - 0 -> `DetectedClass.bubble`
  /// - 1 -> `DetectedClass.textBubble`
  /// - 2 -> `DetectedClass.textFree` (filtered out for v1 SFX policy when standalone)
  static List<DetectedBox> parseOutputs({
    required Map<String, OrtTensor> outputs,
    required double scale,
    required int padX,
    required int padY,
    required int srcWidth,
    required int srcHeight,
    double scoreThreshold = 0.35,
  }) {
    final boxesTensor = outputs['boxes'];
    final scoresTensor = outputs['scores'];
    final labelsTensor = outputs['labels'];
    if (boxesTensor == null || scoresTensor == null || labelsTensor == null) {
      return const [];
    }

    final boxesData = boxesTensor.asFloat32;
    final scoresData = scoresTensor.asFloat32;
    final labelsData = labelsTensor.asInt64;
    final count = math.min(
      scoresData.length,
      math.min(labelsData.length, boxesData.length ~/ 4),
    );

    final result = <DetectedBox>[];
    for (var i = 0; i < count; i++) {
      final score = scoresData[i];
      if (score < scoreThreshold) {
        continue;
      }
      final cls = _mapClass(labelsData[i]);
      if (cls == null) {
        continue;
      }

      final x0 = ((boxesData[i * 4] - padX) / scale / srcWidth).clamp(0.0, 1.0);
      final y0 = ((boxesData[i * 4 + 1] - padY) / scale / srcHeight).clamp(
        0.0,
        1.0,
      );
      final x1 = ((boxesData[i * 4 + 2] - padX) / scale / srcWidth).clamp(
        0.0,
        1.0,
      );
      final y1 = ((boxesData[i * 4 + 3] - padY) / scale / srcHeight).clamp(
        0.0,
        1.0,
      );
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

  /// Per-class greedy Non-Maximum Suppression.
  static List<DetectedBox> applyNms(
    List<DetectedBox> boxes, {
    double iouThreshold = 0.45,
  }) {
    if (boxes.length <= 1) {
      return List.of(boxes);
    }
    final sorted = List<DetectedBox>.of(boxes)
      ..sort((a, b) => b.score.compareTo(a.score));
    final kept = <DetectedBox>[];
    for (final candidate in sorted) {
      var suppressed = false;
      for (final existing in kept) {
        if (existing.cls == candidate.cls &&
            _iou(existing.rect, candidate.rect) > iouThreshold) {
          suppressed = true;
          break;
        }
      }
      if (!suppressed) {
        kept.add(candidate);
      }
    }
    return kept;
  }

  /// Sorts bubbles in Japanese manga reading order (top-to-bottom bands,
  /// right-to-left within overlapping vertical bands).
  static List<DetectedBox> sortMangaReadingOrder(List<DetectedBox> boxes) {
    final sorted = List<DetectedBox>.of(boxes);
    sorted.sort((a, b) {
      final verticalOverlap =
          math.min(a.rect.bottom, b.rect.bottom) -
          math.max(a.rect.top, b.rect.top);
      final minHeight = math.min(a.rect.height, b.rect.height);
      if (minHeight > 0 && verticalOverlap / minHeight >= 0.35) {
        return b.rect.center.dx.compareTo(a.rect.center.dx);
      }
      return a.rect.top.compareTo(b.rect.top);
    });
    return sorted;
  }

  /// Filters detections for v1 policy (dialogue bubbles & narration boxes only;
  /// drops standalone `textFree` SFX detections).
  static List<({Rect textBox, Rect? bubbleBox, BubbleKind kind})>
  selectV1Bubbles(List<DetectedBox> boxes) {
    final bubbleBoxes = boxes
        .where((b) => b.cls == DetectedClass.bubble)
        .toList();
    final textBubbles = boxes
        .where((b) => b.cls == DetectedClass.textBubble)
        .toList();

    final matched = <({Rect textBox, Rect? bubbleBox, BubbleKind kind})>[];
    final usedBubbles = <int>{};

    for (final tb in textBubbles) {
      int? bestBubbleIdx;
      var bestOverlap = 0.0;
      for (var i = 0; i < bubbleBoxes.length; i++) {
        final overlap = _containment(tb.rect, bubbleBoxes[i].rect);
        if (overlap > bestOverlap) {
          bestOverlap = overlap;
          bestBubbleIdx = i;
        }
      }
      if (bestBubbleIdx != null && bestOverlap >= 0.35) {
        usedBubbles.add(bestBubbleIdx);
        matched.add((
          textBox: tb.rect,
          bubbleBox: bubbleBoxes[bestBubbleIdx].rect,
          kind: BubbleKind.dialogue,
        ));
      } else {
        matched.add((
          textBox: tb.rect,
          bubbleBox: null,
          kind: BubbleKind.narration,
        ));
      }
    }

    // Any remaining bubble boxes without an inner textBubble still count as
    // dialogue bubbles (with slightly inset textBox).
    for (var i = 0; i < bubbleBoxes.length; i++) {
      if (usedBubbles.contains(i)) {
        continue;
      }
      final b = bubbleBoxes[i].rect;
      final insetX = b.width * 0.1;
      final insetY = b.height * 0.1;
      matched.add((
        textBox: Rect.fromLTRB(
          b.left + insetX,
          b.top + insetY,
          b.right - insetX,
          b.bottom - insetY,
        ),
        bubbleBox: b,
        kind: BubbleKind.dialogue,
      ));
    }

    return matched;
  }

  static double _iou(Rect a, Rect b) {
    final inter = a.intersect(b);
    if (inter.width <= 0 || inter.height <= 0) {
      return 0;
    }
    final interArea = inter.width * inter.height;
    final unionArea = a.width * a.height + b.width * b.height - interArea;
    return unionArea <= 0 ? 0 : interArea / unionArea;
  }

  static double _containment(Rect inner, Rect outer) {
    final inter = inner.intersect(outer);
    if (inter.width <= 0 || inter.height <= 0) {
      return 0;
    }
    final innerArea = inner.width * inner.height;
    return innerArea <= 0 ? 0 : (inter.width * inter.height) / innerArea;
  }
}
