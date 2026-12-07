import 'dart:ui' show Offset, Rect;
import 'dart:ui' as ui show Image;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;

import 'engine_ports.dart';
import 'models.dart';
import 'source.dart';

const LogicalKeyboardKey kReaderTranslateShortcut = LogicalKeyboardKey.keyT;

enum PageTranslatePhase {
  idle,
  detecting,
  recognizing,
  translating,
  rendering,
  ready,
  failed,
}

@immutable
class PageTranslateState {
  const PageTranslateState({
    required this.ser,
    required this.phase,
    this.progress = 0,
    this.resultKey,
    this.showingFallbackSource = false,
    this.fromCache = false,
    this.bubbles = const [],
    this.detectedBoxes = const [],
    this.failure,
    this.revision = 0,
  });
  final int ser;
  final PageTranslatePhase phase;
  final double progress;
  final ResultKey? resultKey;
  final bool showingFallbackSource;
  final bool fromCache;
  final List<BubbleRender> bubbles;
  final List<Rect> detectedBoxes;
  final TranslateFailure? failure;
  final int revision;
}

enum SourcePageStatus { showing, cached, notYet, failed }

@immutable
class SourceMenuEntry {
  const SourceMenuEntry(
    this.config,
    this.pageStatus, {
    this.estimateCnyPerPage,
    this.availability,
  });
  final TranslateSourceConfig config;
  final SourcePageStatus pageStatus;
  final double? estimateCnyPerPage;
  final TranslateAvailability? availability;
}

sealed class ReaderTranslateNotice {
  const ReaderTranslateNotice(this.id);
  final String id;
}

final class SuggestSwitchSource extends ReaderTranslateNotice {
  const SuggestSwitchSource(
    this.failedSourceId,
    this.suggestedSourceId, {
    this.reason,
  }) : super('suggest-switch');
  final String failedSourceId, suggestedSourceId;
  final String? reason;
}

final class TranslateErrorNotice extends ReaderTranslateNotice {
  const TranslateErrorNotice({
    required this.isLocalRecognition,
    required this.reason,
    this.sourceId,
    this.canOpenSettings = false,
  }) : super(isLocalRecognition ? 'recognition-error' : 'source-error');

  final bool isLocalRecognition;
  final String reason;
  final String? sourceId;
  final bool canOpenSettings;
}

final class FirstUseLongPressHint extends ReaderTranslateNotice {
  const FirstUseLongPressHint() : super('long-press-hint');
}

final class ModelDownloadRequired extends ReaderTranslateNotice {
  const ModelDownloadRequired(this.bytes) : super('model-download');
  final int bytes;
}

final class LanguagePackRequired extends ReaderTranslateNotice {
  const LanguagePackRequired(this.from, this.to) : super('language-pack');
  final String from, to;
}

final class CloudRecognitionSuggested extends ReaderTranslateNotice {
  const CloudRecognitionSuggested() : super('cloud-ocr');
}

final class ConfirmPaidBulkRetranslate extends ReaderTranslateNotice {
  const ConfirmPaidBulkRetranslate(this.estimateCny) : super('confirm-paid');
  final double? estimateCny;
}

enum PaidConfirmAction {
  enable,
  switchSource,
  retranslatePage,
  retranslateBubble,
  rerecognizeBubble,
}

final class ConfirmPaidTranslate extends ReaderTranslateNotice {
  const ConfirmPaidTranslate({
    required this.sourceId,
    this.estimateCnyPerPage,
    this.suggestedFreeSourceId,
    this.action = PaidConfirmAction.enable,
    this.ser,
    this.bubbleId,
  }) : super('confirm-paid-enable');

  final String sourceId;
  final double? estimateCnyPerPage;
  final String? suggestedFreeSourceId;
  final PaidConfirmAction action;
  final int? ser;
  final String? bubbleId;

  bool get isSwitch => action == PaidConfirmAction.switchSource;
}

@immutable
class ReaderTranslateSnapshot {
  const ReaderTranslateSnapshot({
    required this.available,
    required this.enabled,
    required this.activeSourceId,
    required this.currentSers,
    required this.currentProgress,
    required this.sources,
    required this.modelState,
    this.notice,
    this.busy = false,
  });
  final bool available;
  final bool enabled;
  final String activeSourceId;
  final List<int> currentSers;
  final double currentProgress;
  final List<SourceMenuEntry> sources;
  final ModelDownloadState modelState;
  final ReaderTranslateNotice? notice;
  final bool busy;
}

sealed class ReaderTranslateEvent {
  const ReaderTranslateEvent();
}

final class TranslateToggled extends ReaderTranslateEvent {
  const TranslateToggled(this.enabled);
  final bool enabled;
}

final class PageRevealed extends ReaderTranslateEvent {
  const PageRevealed(this.ser, {required this.animate});
  final int ser;
  final bool animate;
}

final class BubbleRevealed extends ReaderTranslateEvent {
  const BubbleRevealed(this.ser, this.bubbleId);
  final int ser;
  final String bubbleId;
}

final class SourceSwitched extends ReaderTranslateEvent {
  const SourceSwitched(this.from, this.to);
  final String from, to;
}

@immutable
class BubbleHit {
  const BubbleHit(this.ser, this.bubble, this.rectInImage);
  final int ser;
  final BubbleRender bubble;
  final Rect rectInImage;
}

/// 阅读器适配器。页序号从 1 开始，双页模式下返回同组页序号。
abstract interface class ReaderImageSource {
  int get fileCount;
  List<int> groupOf(int ser);
  Future<TranslateImageRef?> resolve(int ser, {CancelToken? cancel});
}

@immutable
class TranslateImageRef {
  const TranslateImageRef({
    required this.ser,
    required this.imageKey,
    required this.loadBytes,
    this.width,
    this.height,
  });
  final int ser;
  final ImageKey imageKey;
  final Future<Uint8List> Function() loadBytes;
  final int? width, height;
}

@immutable
class ReaderTranslateSession {
  const ReaderTranslateSession({
    required this.gid,
    required this.galleryLanguage,
    required this.images,
  });
  final String gid;
  final String? galleryLanguage;
  final ReaderImageSource images;
}

abstract class ReaderTranslateController {
  ValueListenable<ReaderTranslateSnapshot> get snapshot;
  ValueListenable<PageTranslateState> page(int ser);
  Stream<ReaderTranslateEvent> get events;

  Future<void> toggle();
  Future<void> setEnabled(bool on, {String? sourceId, bool confirmed = false});

  /// Revisited pages may display a cached source while the new one loads.
  Future<void> switchSource(String sourceId, {bool confirmed = false});
  Future<void> retranslatePage(
    int ser, {
    String? sourceId,
    bool confirmed = false,
  });

  /// A paid source requires confirmation before starting the batch.
  Future<void> retranslateGallery({bool confirmed = false});
  Future<void> retranslateBubble(
    int ser,
    String bubbleId, {
    String? sourceId,
    bool confirmed = false,
  });
  Future<void> rerecognizeBubble(
    int ser,
    String bubbleId, {
    String? sourceId,
    bool confirmed = false,
  });
  Future<void> editBubble(int ser, String bubbleId, String text);
  Future<void> restoreBubble(int ser, String bubbleId);
  Future<void> selectVersion(int ser, String bubbleId, int version);

  BubbleHit? hitTest(int ser, Offset normalizedPoint);
  Future<ui.Image?> patchImage(int ser, String bubbleId);
  void onVisibleGroupChanged(List<int> sers, {required bool jump});
  void onForeground(bool foreground);
  int get requiredPreloadCount;
  void dismissNotice(String id);
  void markLongPressDiscovered();
  Future<void> dispose();
}
