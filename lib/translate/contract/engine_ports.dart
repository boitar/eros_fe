import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

import 'models.dart';
import 'source.dart';

@immutable
class DetectorInput {
  const DetectorInput(this.rgba, this.width, this.height);
  final Uint8List rgba;
  final int width, height;
}

/// Detector coordinates are normalized to the full image.
@immutable
class DetectedBox {
  const DetectedBox(this.rect, this.cls, this.score);
  final Rect rect;
  final DetectedClass cls;
  final double score;
}

@immutable
class DetectionResult {
  const DetectionResult(this.boxes, this.elapsed);
  final List<DetectedBox> boxes;
  final Duration elapsed;
}

abstract interface class BubbleDetector {
  String get id;
  int get inputSize;
  bool get loaded;
  Future<void> load();
  Future<void> unload();
  Future<DetectionResult> detect(DetectorInput input);
}

@immutable
class OcrCrop {
  const OcrCrop(
    this.bubbleId,
    this.gray,
    this.width,
    this.height,
    this.orientation,
  );
  final String bubbleId;
  final Uint8List gray;
  final int width, height;
  final TextOrientation orientation;
}

@immutable
class OcrLine {
  const OcrLine(
    this.bubbleId,
    this.text,
    this.confidence, {
    this.decoderSteps = 0,
  });
  final String bubbleId, text;
  final double confidence;
  final int decoderSteps;
}

abstract interface class MangaOcrEngine {
  String get id;
  bool get loaded;
  Future<void> load();
  Future<void> unload();
  Stream<OcrLine> recognize(List<OcrCrop> crops, {CancelToken? cancel});
}

enum ModelPhase { notDownloaded, downloading, verifying, ready, failed }

@immutable
class ModelDownloadState {
  const ModelDownloadState(
    this.phase, {
    this.received = 0,
    this.total = 0,
    this.error,
  });
  final ModelPhase phase;
  final int received, total;
  final Object? error;
}

abstract interface class NativeTranslateBridge {
  // 系统翻译或 ML Kit 回退
  Future<bool> isSupported();
  Future<TranslateAvailability> availability(String from, String to);
  Future<bool> requestLanguagePack(String from, String to);
  Future<List<String>> translateBatch(
    String from,
    String to,
    List<String> texts, {
    bool Function()? shouldDispatch,
    void Function()? onRequestDispatched,
  });
  Future<void> deleteLanguagePack(String from, String to);
}

enum DeviceThermal { nominal, fair, serious, critical }

@immutable
class DeviceCondition {
  const DeviceCondition(this.thermal, this.lowPower, this.wifi, this.metered);
  final DeviceThermal thermal;
  final bool lowPower, wifi, metered;
}

abstract interface class DeviceConditionProbe {
  // 通道 'eros/device-condition'（EventChannel）
  DeviceCondition get current;
  Stream<DeviceCondition> get changes;
  Future<void> excludeFromBackup(String path);
}
