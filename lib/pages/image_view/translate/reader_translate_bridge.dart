import 'dart:async';
import 'dart:ui' as ui;

import 'package:eros_fe/translate/translate.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/scheduler.dart';

import 'translate_shaders.dart';

/// Animation record for a single bubble on a page.
class BubbleAnimRecord {
  BubbleAnimRecord({
    required this.bubble,
    this.under,
    required this.from,
    required this.to,
    required this.startMs,
    required this.durationMs,
  });

  final BubbleRender bubble;

  /// Previous translated version kept on screen during source switch / retranslate.
  final BubbleRender? under;
  final double from;
  final double to;
  final int startMs;
  final int durationMs;

  double progressAt(int nowMs) {
    if (durationMs <= 0) {
      return to;
    }
    final t = ((nowMs - startMs) / durationMs).clamp(0.0, 1.0);
    return from + (to - from) * t;
  }

  bool get isHiding => to < from;

  bool isAnimatingAt(int nowMs) {
    // Allow 300ms after wipe settles for the #2F6FE0 accent tint to cool down.
    final settleEnd = isHiding
        ? startMs + durationMs
        : startMs + durationMs + 320;
    return nowMs < settleEnd;
  }
}

/// UI-side state coordinator that binds a [ReaderTranslateController] to the
/// reader's painters, button, menus, status capsule, and keyboard/app lifecycle.
class ReaderTranslateBridge extends ChangeNotifier with WidgetsBindingObserver {
  ReaderTranslateBridge({required this.host, required this.controller}) {
    WidgetsBinding.instance.addObserver(this);
    unawaited(TranslateShaders.ensureLiquid());
    unawaited(TranslateShaders.ensureWipe());
    _snapshotListener = _onSnapshotChanged;
    controller.snapshot.addListener(_snapshotListener);
    _eventSub = controller.events.listen(_onEvent);
    _lastEnabled = controller.snapshot.value.enabled;
    _bindVisiblePages(controller.snapshot.value.currentSers);
  }

  final ImageTranslateHost host;
  final ReaderTranslateController controller;

  /// Desktop Alt hold-to-peek original across the entire page.
  final ValueNotifier<bool> peekOriginal = ValueNotifier<bool>(false);

  /// Shows the `✓` confirmation checkmark for 1.5s right after toggling ON.
  final ValueNotifier<bool> confirmCheckmark = ValueNotifier<bool>(false);

  /// True for ~1.6s right after the visible page finishes translating, so the
  /// top-right status capsule can briefly announce completion when bars hide.
  final ValueNotifier<bool> recentlyCompleted = ValueNotifier<bool>(false);

  /// Drives canvas repaints ONLY while bubble wipe animations or shimmer are
  /// active, avoiding idle frame burn.
  final ValueNotifier<int> repaintTick = ValueNotifier<int>(0);

  /// First-use coach mark ("长按「译」可以换来源、重译本页").
  final ValueNotifier<bool> coachMarkVisible = ValueNotifier<bool>(false);

  /// Transient toast hint inside the reader (e.g., source switched / edited).
  final ValueNotifier<String?> transientHint = ValueNotifier<String?>(null);

  final Map<(int, String), BubbleAnimRecord> _bubbleAnims =
      <(int, String), BubbleAnimRecord>{};
  final Map<int, List<BubbleRender>> _retainedBubbles =
      <int, List<BubbleRender>>{};
  final Set<String> _bubbleShowOriginal = <String>{};
  final Map<(int, String), ui.Image> _patchImages = <(int, String), ui.Image>{};
  final Set<(int, String)> _loadingPatches = <(int, String)>{};
  final Map<String, ui.Picture> _pictureCache = <String, ui.Picture>{};
  final Map<int, VoidCallback> _pageListeners = <int, VoidCallback>{};

  late final VoidCallback _snapshotListener;
  StreamSubscription<ReaderTranslateEvent>? _eventSub;
  Ticker? _ticker;
  Timer? _confirmTimer;
  Timer? _completedFlashTimer;
  Timer? _coachDelayTimer;
  Timer? _coachHideTimer;
  Timer? _hintTimer;
  bool _lastEnabled = false;
  bool _coachShownInSession = false;
  bool _disposed = false;
  int _clockMs = 0;

  static const int wipeDurationMs = 760;
  static const int hideDurationMs = 240;
  static const int staggerMs = 70;
  static const int accentFadeMs = 300;

  ReaderTranslateSnapshot get snapshot => controller.snapshot.value;

  int get nowMs =>
      _clockMs > 0 ? _clockMs : DateTime.now().millisecondsSinceEpoch;

  String get fontFamily => host.settings.value.fontFamily;

  bool isBubbleShowingOriginal(int ser, String bubbleId) =>
      _bubbleShowOriginal.contains('$ser:$bubbleId');

  void toggleBubbleShowOriginal(int ser, String bubbleId) {
    final key = '$ser:$bubbleId';
    if (!_bubbleShowOriginal.remove(key)) {
      _bubbleShowOriginal.add(key);
    }
    _bumpRepaint();
    notifyListeners();
  }

  void setPeekOriginal(bool value) {
    if (peekOriginal.value == value) {
      return;
    }
    peekOriginal.value = value;
    _bumpRepaint();
  }

  Future<void> toggleFromShortcut() async {
    if (!snapshot.available) {
      return;
    }
    await controller.toggle();
  }

  void showTransientHint(String text) {
    _hintTimer?.cancel();
    transientHint.value = text;
    _hintTimer = Timer(const Duration(milliseconds: 2000), () {
      if (!_disposed) {
        transientHint.value = null;
      }
    });
  }

  void hideCoachMark({bool discovered = false}) {
    _coachDelayTimer?.cancel();
    _coachHideTimer?.cancel();
    if (coachMarkVisible.value) {
      coachMarkVisible.value = false;
    }
    if (discovered) {
      _coachShownInSession = true;
      controller.markLongPressDiscovered();
    }
  }

  /// Active bubbles to paint for [ser], preserving previous translations while
  /// switching source or retranslating so the page never flashes back to source.
  List<BubbleRender> bubblesToPaint(int ser) {
    final state = controller.page(ser).value;
    if (state.bubbles.isNotEmpty) {
      return state.bubbles;
    }
    if (snapshot.enabled &&
        (state.showingFallbackSource ||
            state.phase == PageTranslatePhase.detecting ||
            state.phase == PageTranslatePhase.recognizing ||
            state.phase == PageTranslatePhase.translating ||
            state.phase == PageTranslatePhase.rendering)) {
      return _retainedBubbles[ser] ?? const <BubbleRender>[];
    }
    // While hiding animation runs, keep retained bubbles until drained.
    final retained = _retainedBubbles[ser];
    if (retained != null && retained.isNotEmpty) {
      final t = nowMs;
      final anyVisible = retained.any((b) {
        final rec = _bubbleAnims[(ser, b.bubbleId)];
        return rec != null && rec.progressAt(t) > 0.005;
      });
      if (anyVisible) {
        return retained;
      }
    }
    return const <BubbleRender>[];
  }

  bool isPageUpdatingExisting(int ser) {
    if (!snapshot.enabled) {
      return false;
    }
    final state = controller.page(ser).value;
    final hasBubbles = bubblesToPaint(ser).isNotEmpty;
    if (!hasBubbles) {
      return false;
    }
    return state.showingFallbackSource ||
        state.phase == PageTranslatePhase.detecting ||
        state.phase == PageTranslatePhase.recognizing ||
        state.phase == PageTranslatePhase.translating ||
        state.phase == PageTranslatePhase.rendering;
  }

  BubbleAnimRecord? animationFor(int ser, String bubbleId) =>
      _bubbleAnims[(ser, bubbleId)];

  ui.Image? cachedPatchImage(int ser, String bubbleId) {
    final key = (ser, bubbleId);
    final existing = _patchImages[key];
    if (existing != null) {
      return existing;
    }
    if (!_loadingPatches.contains(key)) {
      _loadingPatches.add(key);
      unawaited(_loadPatch(ser, bubbleId));
    }
    return null;
  }

  Future<void> _loadPatch(int ser, String bubbleId) async {
    final key = (ser, bubbleId);
    try {
      final image = await controller.patchImage(ser, bubbleId);
      if (_disposed) {
        return;
      }
      if (image != null) {
        _patchImages[key] = image;
        _bumpRepaint();
      }
    } finally {
      _loadingPatches.remove(key);
    }
  }

  /// Returns a cached pre-recorded [ui.Picture] for a settled bubble's glyphs.
  ui.Picture getOrRecordGlyphPicture({
    required int ser,
    required BubbleRender bubble,
    required Size destSize,
    required String fontFamily,
    required ui.Picture Function() record,
  }) {
    final key =
        '$ser:${bubble.bubbleId}:${bubble.resultKey}:${bubble.version}:'
        '${bubble.text.hashCode}:${destSize.width.round()}x${destSize.height.round()}:$fontFamily';
    final cached = _pictureCache[key];
    if (cached != null) {
      return cached;
    }
    if (_pictureCache.length > 96) {
      final oldestKey = _pictureCache.keys.first;
      _pictureCache.remove(oldestKey)?.dispose();
    }
    final picture = record();
    _pictureCache[key] = picture;
    return picture;
  }

  void ensurePageWatched(int ser) {
    if (_pageListeners.containsKey(ser)) {
      return;
    }
    void listener() => _onPageStateChanged(ser);
    _pageListeners[ser] = listener;
    controller.page(ser).addListener(listener);
    _syncPageBubbles(ser, animateNew: false);
  }

  void _bindVisiblePages(List<int> sers) {
    sers.forEach(ensurePageWatched);
  }

  void _onSnapshotChanged() {
    if (_disposed) {
      return;
    }
    final snap = controller.snapshot.value;
    _bindVisiblePages(snap.currentSers);

    if (snap.enabled != _lastEnabled) {
      _lastEnabled = snap.enabled;
      _handleToggleVisuals(snap.enabled);
    }

    if (snap.notice is FirstUseLongPressHint &&
        !_coachShownInSession &&
        !host.settings.value.longPressDiscovered) {
      _showCoachMarkNow();
    } else if (snap.notice == null && coachMarkVisible.value) {
      // Keep timer-driven dismissal independent; only hide if already discovered.
      if (host.settings.value.longPressDiscovered) {
        hideCoachMark();
      }
    }

    _updateTickerState();
    _bumpRepaint();
    notifyListeners();
  }

  void _handleToggleVisuals(bool enabled) {
    _confirmTimer?.cancel();
    if (enabled) {
      confirmCheckmark.value = true;
      _confirmTimer = Timer(const Duration(milliseconds: 1500), () {
        if (!_disposed) {
          confirmCheckmark.value = false;
        }
      });
      if (!_coachShownInSession && !host.settings.value.longPressDiscovered) {
        _coachDelayTimer?.cancel();
        _coachDelayTimer = Timer(const Duration(milliseconds: 2600), () {
          if (!_disposed &&
              snapshot.enabled &&
              !host.settings.value.longPressDiscovered) {
            _showCoachMarkNow();
          }
        });
      }
      for (final ser in snapshot.currentSers) {
        _syncPageBubbles(ser, animateNew: true);
      }
    } else {
      confirmCheckmark.value = false;
      _coachDelayTimer?.cancel();
      hideCoachMark();
      final t = nowMs;
      for (final ser in _retainedBubbles.keys) {
        for (final bubble in _retainedBubbles[ser]!) {
          final key = (ser, bubble.bubbleId);
          final prev = _bubbleAnims[key];
          final currentP = prev?.progressAt(t) ?? 1.0;
          _bubbleAnims[key] = BubbleAnimRecord(
            bubble: bubble,
            from: currentP,
            to: 0.0,
            startMs: t,
            durationMs: hideDurationMs,
          );
        }
      }
      _updateTickerState();
      _bumpRepaint();
    }
  }

  void _showCoachMarkNow() {
    if (_coachShownInSession || _disposed) {
      return;
    }
    _coachShownInSession = true;
    coachMarkVisible.value = true;
    _coachHideTimer?.cancel();
    _coachHideTimer = Timer(const Duration(seconds: 5), () {
      if (!_disposed) {
        coachMarkVisible.value = false;
      }
    });
  }

  void _onEvent(ReaderTranslateEvent event) {
    if (_disposed) {
      return;
    }
    switch (event) {
      case TranslateToggled(:final enabled):
        if (enabled != _lastEnabled) {
          _lastEnabled = enabled;
          _handleToggleVisuals(enabled);
        }
      case PageRevealed(:final ser, :final animate):
        ensurePageWatched(ser);
        _syncPageBubbles(ser, animateNew: animate);
        _flashCompleted();
      case BubbleRevealed(:final ser, :final bubbleId):
        ensurePageWatched(ser);
        _syncSingleBubble(ser, bubbleId, animate: true);
      case SourceSwitched():
        _updateTickerState();
        _bumpRepaint();
    }
  }

  void _flashCompleted() {
    _completedFlashTimer?.cancel();
    recentlyCompleted.value = true;
    _completedFlashTimer = Timer(const Duration(milliseconds: 1600), () {
      if (!_disposed) {
        recentlyCompleted.value = false;
      }
    });
  }

  void _onPageStateChanged(int ser) {
    if (_disposed) {
      return;
    }
    final state = controller.page(ser).value;
    final animate = !state.fromCache && snapshot.enabled;
    _syncPageBubbles(ser, animateNew: animate);
    if (state.phase == PageTranslatePhase.ready &&
        snapshot.currentSers.contains(ser)) {
      _flashCompleted();
    }
    _updateTickerState();
    _bumpRepaint();
    notifyListeners();
  }

  void _syncPageBubbles(int ser, {required bool animateNew}) {
    final state = controller.page(ser).value;
    if (state.bubbles.isEmpty) {
      return;
    }
    final previousById = <String, BubbleRender>{
      for (final b in _retainedBubbles[ser] ?? const <BubbleRender>[])
        b.bubbleId: b,
    };
    final ordered = List<BubbleRender>.from(state.bubbles)
      ..sort((a, b) => a.order.compareTo(b.order));
    _retainedBubbles[ser] = ordered;

    if (!snapshot.enabled) {
      return;
    }

    final t = nowMs;
    final effectiveAnimate = animateNew && !state.fromCache;
    for (var i = 0; i < ordered.length; i++) {
      final bubble = ordered[i];
      final key = (ser, bubble.bubbleId);
      final existing = _bubbleAnims[key];
      final sameVersion =
          existing != null &&
          existing.to == 1.0 &&
          existing.bubble.resultKey == bubble.resultKey &&
          existing.bubble.version == bubble.version &&
          existing.bubble.text == bubble.text;
      if (sameVersion) {
        continue;
      }
      final prevBubble = existing?.bubble ?? previousById[bubble.bubbleId];
      final under =
          prevBubble != null &&
              (prevBubble.resultKey != bubble.resultKey ||
                  prevBubble.version != bubble.version ||
                  prevBubble.text != bubble.text)
          ? prevBubble
          : null;
      if (!effectiveAnimate) {
        _bubbleAnims[key] = BubbleAnimRecord(
          bubble: bubble,
          from: 1.0,
          to: 1.0,
          startMs: 0,
          durationMs: 0,
        );
      } else {
        _bubbleAnims[key] = BubbleAnimRecord(
          bubble: bubble,
          under: under,
          from: 0.0,
          to: 1.0,
          startMs: t + i * staggerMs,
          durationMs: wipeDurationMs,
        );
      }
    }
    _updateTickerState();
    _bumpRepaint();
  }

  void _syncSingleBubble(int ser, String bubbleId, {required bool animate}) {
    final state = controller.page(ser).value;
    final match = state.bubbles
        .where((b) => b.bubbleId == bubbleId)
        .firstOrNull;
    if (match == null) {
      return;
    }
    final list = List<BubbleRender>.from(
      _retainedBubbles[ser] ?? state.bubbles,
    );
    final idx = list.indexWhere((b) => b.bubbleId == bubbleId);
    if (idx >= 0) {
      list[idx] = match;
    } else {
      list.add(match);
    }
    _retainedBubbles[ser] = list;
    final key = (ser, bubbleId);
    final prev = _bubbleAnims[key]?.bubble;
    final t = nowMs;
    _bubbleAnims[key] = BubbleAnimRecord(
      bubble: match,
      under: prev != null && prev.text != match.text ? prev : null,
      from: animate ? 0.0 : 1.0,
      to: 1.0,
      startMs: t,
      durationMs: animate ? wipeDurationMs : 0,
    );
    _updateTickerState();
    _bumpRepaint();
  }

  bool get _needsFrameTick {
    final t = nowMs;
    if (_bubbleAnims.values.any((rec) => rec.isAnimatingAt(t))) {
      return true;
    }
    if (snapshot.enabled) {
      for (final ser in snapshot.currentSers) {
        final phase = controller.page(ser).value.phase;
        if (phase == PageTranslatePhase.detecting ||
            phase == PageTranslatePhase.recognizing ||
            phase == PageTranslatePhase.translating ||
            phase == PageTranslatePhase.rendering ||
            controller.page(ser).value.showingFallbackSource) {
          return true;
        }
      }
    }
    return false;
  }

  void _updateTickerState() {
    if (_disposed) {
      return;
    }
    final active = _needsFrameTick;
    if (active) {
      _ticker ??= Ticker(_onTick);
      if (!_ticker!.isActive) {
        _clockMs = DateTime.now().millisecondsSinceEpoch;
        _ticker!.start();
      }
    } else if (_ticker?.isActive ?? false) {
      _ticker!.stop();
      _clockMs = 0;
    }
  }

  void _onTick(Duration _) {
    if (_disposed) {
      return;
    }
    _clockMs = DateTime.now().millisecondsSinceEpoch;
    _bumpRepaint();
    if (!_needsFrameTick) {
      _ticker?.stop();
      _clockMs = 0;
    }
  }

  void _bumpRepaint() {
    if (!_disposed) {
      repaintTick.value = repaintTick.value + 1;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) {
      return;
    }
    controller.onForeground(state == AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    controller.snapshot.removeListener(_snapshotListener);
    _eventSub?.cancel();
    for (final entry in _pageListeners.entries) {
      controller.page(entry.key).removeListener(entry.value);
    }
    _pageListeners.clear();
    _ticker?.dispose();
    _confirmTimer?.cancel();
    _completedFlashTimer?.cancel();
    _coachDelayTimer?.cancel();
    _coachHideTimer?.cancel();
    _hintTimer?.cancel();
    for (final pic in _pictureCache.values) {
      pic.dispose();
    }
    _pictureCache.clear();
    _patchImages.clear();
    peekOriginal.dispose();
    confirmCheckmark.dispose();
    recentlyCompleted.dispose();
    repaintTick.dispose();
    coachMarkVisible.dispose();
    transientHint.dispose();
    unawaited(controller.dispose());
    super.dispose();
  }
}
