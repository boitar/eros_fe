import 'dart:async';
import 'dart:ui' as ui;

import 'package:eros_fe/translate/translate.dart';
import 'package:flutter/foundation.dart';

const fakeBuiltinSources = [
  SourceMenuEntry(
    TranslateSourceConfig(
      id: 'system',
      kind: TranslateSourceKind.system,
      displayName: 'System',
      builtin: true,
      cost: TranslateCostTier.offline,
    ),
    SourcePageStatus.notYet,
  ),
  SourceMenuEntry(
    TranslateSourceConfig(
      id: 'google',
      kind: TranslateSourceKind.google,
      displayName: 'Google',
      builtin: true,
      cost: TranslateCostTier.free,
    ),
    SourcePageStatus.notYet,
  ),
];

/// Tests drive engine output via snapshot, setPage and emit. Commands are
/// recorded independently so that a widget test can assert its exact inputs.
class FakeReaderTranslateController extends ReaderTranslateController {
  FakeReaderTranslateController({
    ReaderTranslateSnapshot initial = const ReaderTranslateSnapshot(
      available: true,
      enabled: false,
      activeSourceId: 'system',
      currentSers: [1],
      currentProgress: 0,
      sources: fakeBuiltinSources,
      modelState: ModelDownloadState(ModelPhase.ready),
    ),
  }) : snapshot = ValueNotifier(initial);

  @override
  final ValueNotifier<ReaderTranslateSnapshot> snapshot;
  final calls = <(String, List<Object?>)>[];
  final patches = <(int, String), ui.Image>{};
  final _pages = <int, ValueNotifier<PageTranslateState>>{};
  final _events = StreamController<ReaderTranslateEvent>.broadcast();
  int preloadCount = 0;

  @override
  ValueNotifier<PageTranslateState> page(int ser) => _pages.putIfAbsent(
    ser,
    () => ValueNotifier(
      PageTranslateState(ser: ser, phase: PageTranslatePhase.idle),
    ),
  );

  void setPage(int ser, PageTranslateState state) {
    if (state.ser != ser) {
      throw ArgumentError.value(state.ser, 'state.ser');
    }
    page(ser).value = state;
  }

  @override
  Stream<ReaderTranslateEvent> get events => _events.stream;
  void emit(ReaderTranslateEvent event) => _events.add(event);

  void _update({
    bool? enabled,
    String? sourceId,
    List<int>? sers,
    ReaderTranslateNotice? notice,
    bool clearNotice = false,
  }) {
    final old = snapshot.value;
    snapshot.value = ReaderTranslateSnapshot(
      available: old.available,
      enabled: enabled ?? old.enabled,
      activeSourceId: sourceId ?? old.activeSourceId,
      currentSers: sers ?? old.currentSers,
      currentProgress: old.currentProgress,
      sources: old.sources,
      modelState: old.modelState,
      notice: clearNotice ? null : notice ?? old.notice,
      busy: old.busy,
    );
  }

  void _setEnabled(bool enabled, String? sourceId) {
    final old = snapshot.value;
    _update(enabled: enabled, sourceId: sourceId);
    if (sourceId != null && sourceId != old.activeSourceId) {
      emit(SourceSwitched(old.activeSourceId, sourceId));
    }
    if (enabled != old.enabled) {
      emit(TranslateToggled(enabled));
    }
  }

  @override
  Future<void> toggle() async {
    calls.add(('toggle', []));
    _setEnabled(!snapshot.value.enabled, null);
  }

  @override
  Future<void> setEnabled(
    bool on, {
    String? sourceId,
    bool confirmed = false,
  }) async {
    calls.add(('setEnabled', [on, sourceId, if (confirmed) confirmed]));
    _setEnabled(on, sourceId);
  }

  @override
  Future<void> switchSource(String sourceId, {bool confirmed = false}) async {
    calls.add(('switchSource', [sourceId, if (confirmed) confirmed]));
    _setEnabled(snapshot.value.enabled, sourceId);
  }

  @override
  Future<void> retranslateGallery({bool confirmed = false}) async {
    calls.add(('retranslateGallery', [confirmed]));
    final state = snapshot.value;
    final source = state.sources
        .where((entry) => entry.config.id == state.activeSourceId)
        .firstOrNull;
    if (source?.config.cost == TranslateCostTier.paid && !confirmed) {
      _update(notice: const ConfirmPaidBulkRetranslate(null));
    } else if (state.notice is ConfirmPaidBulkRetranslate) {
      _update(clearNotice: true);
    }
  }

  @override
  Future<void> retranslatePage(
    int ser, {
    String? sourceId,
    bool confirmed = false,
  }) async => calls.add((
    'retranslatePage',
    [ser, if (sourceId != null) sourceId, if (confirmed) confirmed],
  ));
  @override
  Future<void> retranslateBubble(
    int ser,
    String bubbleId, {
    String? sourceId,
    bool confirmed = false,
  }) async => calls.add((
    'retranslateBubble',
    [ser, bubbleId, sourceId, if (confirmed) confirmed],
  ));
  @override
  Future<void> rerecognizeBubble(
    int ser,
    String bubbleId, {
    String? sourceId,
    bool confirmed = false,
  }) async => calls.add((
    'rerecognizeBubble',
    [ser, bubbleId, if (sourceId != null) sourceId, if (confirmed) confirmed],
  ));
  @override
  Future<void> editBubble(int ser, String bubbleId, String text) async =>
      calls.add(('editBubble', [ser, bubbleId, text]));
  @override
  Future<void> restoreBubble(int ser, String bubbleId) async =>
      calls.add(('restoreBubble', [ser, bubbleId]));
  @override
  Future<void> selectVersion(int ser, String bubbleId, int version) async =>
      calls.add(('selectVersion', [ser, bubbleId, version]));

  @override
  BubbleHit? hitTest(int ser, ui.Offset normalizedPoint) {
    if (!snapshot.value.enabled) {
      return null;
    }
    for (final bubble in page(ser).value.bubbles.reversed) {
      if (bubble.textBox.contains(normalizedPoint)) {
        return BubbleHit(ser, bubble, bubble.textBox);
      }
    }
    return null;
  }

  @override
  Future<ui.Image?> patchImage(int ser, String bubbleId) async =>
      patches[(ser, bubbleId)];
  @override
  void onVisibleGroupChanged(List<int> sers, {required bool jump}) {
    final group = List<int>.unmodifiable(sers);
    calls.add(('onVisibleGroupChanged', [group, jump]));
    _update(sers: group);
  }

  @override
  void onForeground(bool foreground) =>
      calls.add(('onForeground', [foreground]));
  @override
  int get requiredPreloadCount => snapshot.value.enabled ? preloadCount : 0;
  @override
  void dismissNotice(String id) {
    calls.add(('dismissNotice', [id]));
    if (snapshot.value.notice?.id == id) {
      _update(clearNotice: true);
    }
  }

  @override
  void markLongPressDiscovered() {
    calls.add(('markLongPressDiscovered', []));
    if (snapshot.value.notice is FirstUseLongPressHint) {
      _update(clearNotice: true);
    }
  }

  @override
  Future<void> dispose() async {
    for (final state in _pages.values) {
      state.dispose();
    }
    _pages.clear();
    patches.clear();
    snapshot.dispose();
    await _events.close();
  }
}
