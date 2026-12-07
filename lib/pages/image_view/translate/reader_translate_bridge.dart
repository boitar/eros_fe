import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:eros_fe/translate/translate.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/scheduler.dart';

import 'translate_shaders.dart';

class _CachedPatchImage {
  _CachedPatchImage(this.image, this.patchFile);

  final ui.Image image;
  final String? patchFile;
  bool disposed = false;
}

class _InFlightPatchLoad {
  const _InFlightPatchLoad({required this.token, required this.patchFile});

  final int token;
  final String? patchFile;
}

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
  final LinkedHashMap<(int, String), _CachedPatchImage> _patchImages =
      LinkedHashMap<(int, String), _CachedPatchImage>();
  final Map<(int, String), _InFlightPatchLoad> _loadingPatchTokens =
      <(int, String), _InFlightPatchLoad>{};
  int _patchLoadSerial = 0;
  final LinkedHashMap<_PictureCacheKey, ui.Picture> _pictureCache =
      LinkedHashMap<_PictureCacheKey, ui.Picture>();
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
  static const int maxCachedPatchImages = 48;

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
    // While hiding animation runs, keep retained bubbles ONLY while a genuine
    // `isHiding` fade-out animation is still active.
    final retained = _retainedBubbles[ser];
    if (retained != null && retained.isNotEmpty) {
      final t = nowMs;
      final anyHiding = retained.any((b) {
        final rec = _bubbleAnims[(ser, b.bubbleId)];
        return rec != null && rec.isHiding && rec.progressAt(t) > 0.005;
      });
      if (anyHiding) {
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

  @visibleForTesting
  int get cachedPatchImageCount => _patchImages.length;

  @visibleForTesting
  ui.Image? debugCachedPatchImage(int ser, String bubbleId) =>
      _patchImages[(ser, bubbleId)]?.image;

  ui.Image? cachedPatchImage(int ser, String bubbleId, {String? patchFile}) {
    if (_disposed) {
      return null;
    }
    final key = (ser, bubbleId);
    final effectivePatchFile = patchFile ?? _currentPatchFileFor(ser, bubbleId);
    final existing = _patchImages[key];
    if (existing != null) {
      if (existing.disposed) {
        _patchImages.remove(key);
      } else if (existing.patchFile != effectivePatchFile) {
        _disposePatchEntry(_patchImages.remove(key));
        _loadingPatchTokens.remove(key);
      } else {
        // Refresh LRU recency.
        _patchImages.remove(key);
        _patchImages[key] = existing;
        return existing.image;
      }
    }
    if (_isSerInPatchWindow(ser)) {
      final inFlight = _loadingPatchTokens[key];
      if (inFlight != null && inFlight.patchFile != effectivePatchFile) {
        _loadingPatchTokens.remove(key);
      }
      if (!_loadingPatchTokens.containsKey(key)) {
        final token = ++_patchLoadSerial;
        _loadingPatchTokens[key] = _InFlightPatchLoad(
          token: token,
          patchFile: effectivePatchFile,
        );
        unawaited(_loadPatch(ser, bubbleId, effectivePatchFile, token));
      }
    }
    return null;
  }

  Future<void> _loadPatch(
    int ser,
    String bubbleId,
    String? expectedPatchFile,
    int token,
  ) async {
    final key = (ser, bubbleId);
    try {
      final image = await controller.patchImage(ser, bubbleId);
      if (_disposed ||
          _loadingPatchTokens[key]?.token != token ||
          image == null ||
          !_isSerInPatchWindow(ser)) {
        return;
      }
      final latestPatchFile = _currentPatchFileFor(ser, bubbleId);
      if (latestPatchFile != expectedPatchFile) {
        return;
      }
      // Clone creates an independent zero-copy GPU handle owned exclusively by
      // this bridge so disposing here never invalidates the controller's cache.
      // Never access `image.debugDisposed` outside asserts: it throws
      // `StateError` in Flutter Release builds!
      final cloned = image.clone();
      _disposePatchEntry(_patchImages.remove(key));
      _patchImages[key] = _CachedPatchImage(cloned, expectedPatchFile);
      _enforcePatchLruLimit();
      _bumpRepaint();
    } catch (e, st) {
      logger.w(
        'ReaderTranslateBridge._loadPatch failed [ser=$ser, bubble=$bubbleId, patch=$expectedPatchFile]: $e',
        error: e,
        stackTrace: st,
      );
    } finally {
      if (_loadingPatchTokens[key]?.token == token) {
        _loadingPatchTokens.remove(key);
      }
    }
  }

  bool _isSerInPatchWindow(int ser) {
    final currentSers = snapshot.currentSers;
    if (currentSers.isEmpty) {
      return true;
    }
    var minSer = currentSers.first;
    var maxSer = currentSers.first;
    for (final s in currentSers.skip(1)) {
      if (s < minSer) {
        minSer = s;
      }
      if (s > maxSer) {
        maxSer = s;
      }
    }
    final groupMargin = math.max(1, currentSers.length);
    return ser >= minSer - groupMargin && ser <= maxSer + groupMargin;
  }

  void _evictPatchImagesOutsideWindow() {
    final outsideKeys = <(int, String)>[
      for (final key in _patchImages.keys)
        if (!_isSerInPatchWindow(key.$1)) key,
    ];
    for (final key in outsideKeys) {
      _disposePatchEntry(_patchImages.remove(key));
    }
    _loadingPatchTokens.removeWhere((key, _) => !_isSerInPatchWindow(key.$1));
  }

  void _enforcePatchLruLimit() {
    while (_patchImages.length > maxCachedPatchImages) {
      final oldestKey = _patchImages.keys.first;
      _disposePatchEntry(_patchImages.remove(oldestKey));
    }
  }

  void _evictIfPatchFileChanged(int ser, BubbleRender bubble) {
    final key = (ser, bubble.bubbleId);
    final existing = _patchImages[key];
    if (existing != null && existing.patchFile != bubble.patchFile) {
      _disposePatchEntry(_patchImages.remove(key));
    }
    final inFlight = _loadingPatchTokens[key];
    if (inFlight != null && inFlight.patchFile != bubble.patchFile) {
      _loadingPatchTokens.remove(key);
    }
  }

  String? _currentPatchFileFor(int ser, String bubbleId) {
    for (final b in controller.page(ser).value.bubbles) {
      if (b.bubbleId == bubbleId) {
        return b.patchFile;
      }
    }
    final retained = _retainedBubbles[ser];
    if (retained != null) {
      for (final b in retained) {
        if (b.bubbleId == bubbleId) {
          return b.patchFile;
        }
      }
    }
    return null;
  }

  static void _disposePatchEntry(_CachedPatchImage? entry) {
    if (entry != null && !entry.disposed) {
      entry.disposed = true;
      entry.image.dispose();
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
    final key = _PictureCacheKey(
      ser: ser,
      bubbleId: bubble.bubbleId,
      resultKey: bubble.resultKey,
      version: bubble.version,
      text: bubble.text,
      inkArgb: bubble.inkArgb,
      outlineArgb: bubble.outlineArgb,
      outlineWidthNorm: bubble.outlineWidthNorm,
      backdropArgb: bubble.backdropArgb,
      overflowFallback: bubble.overflowFallback,
      textBox: bubble.textBox,
      destSize: destSize,
      fontFamily: fontFamily,
      glyphs: List<GlyphPlacement>.unmodifiable(bubble.glyphs),
    );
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
    _evictPatchImagesOutsideWindow();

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
      // When enabled and the page settled to zero visible bubbles (e.g. a
      // free-text-only page after switching `freeText` to `off`), immediately
      // clear any previously retained bubbles and stale animations.
      if (snapshot.enabled && state.phase == PageTranslatePhase.ready) {
        _retainedBubbles.remove(ser);
        _bubbleAnims.removeWhere((key, _) => key.$1 == ser);
        _updateTickerState();
        _bumpRepaint();
      }
      return;
    }
    final previousById = <String, BubbleRender>{
      for (final b in _retainedBubbles[ser] ?? const <BubbleRender>[])
        b.bubbleId: b,
    };
    final ordered = List<BubbleRender>.from(state.bubbles)
      ..sort((a, b) => a.order.compareTo(b.order));
    _retainedBubbles[ser] = ordered;
    for (final bubble in ordered) {
      _evictIfPatchFileChanged(ser, bubble);
      if (bubble.patchFile != null && bubble.patchFile!.isNotEmpty) {
        cachedPatchImage(ser, bubble.bubbleId, patchFile: bubble.patchFile);
      }
    }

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
    _evictIfPatchFileChanged(ser, match);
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
    _patchImages.values.forEach(_disposePatchEntry);
    _patchImages.clear();
    _loadingPatchTokens.clear();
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

/// Exact immutable cache key for pre-recorded settled glyph [ui.Picture]s.
///
/// Compares raw unrounded [Size], [Rect], color/stroke parameters, and every
/// [GlyphPlacement] field so sub-pixel layout or size changes never collide.
@immutable
class _PictureCacheKey {
  const _PictureCacheKey({
    required this.ser,
    required this.bubbleId,
    required this.resultKey,
    required this.version,
    required this.text,
    required this.inkArgb,
    required this.outlineArgb,
    required this.outlineWidthNorm,
    required this.backdropArgb,
    required this.overflowFallback,
    required this.textBox,
    required this.destSize,
    required this.fontFamily,
    required this.glyphs,
  });

  final int ser;
  final String bubbleId;
  final ResultKey resultKey;
  final int version;
  final String text;
  final int inkArgb;
  final int? outlineArgb;
  final double? outlineWidthNorm;
  final int? backdropArgb;
  final bool overflowFallback;
  final Rect textBox;
  final Size destSize;
  final String fontFamily;
  final List<GlyphPlacement> glyphs;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is! _PictureCacheKey) {
      return false;
    }
    if (ser != other.ser ||
        bubbleId != other.bubbleId ||
        resultKey != other.resultKey ||
        version != other.version ||
        text != other.text ||
        inkArgb != other.inkArgb ||
        outlineArgb != other.outlineArgb ||
        outlineWidthNorm != other.outlineWidthNorm ||
        backdropArgb != other.backdropArgb ||
        overflowFallback != other.overflowFallback ||
        textBox != other.textBox ||
        destSize != other.destSize ||
        fontFamily != other.fontFamily ||
        glyphs.length != other.glyphs.length) {
      return false;
    }
    for (var i = 0; i < glyphs.length; i++) {
      final a = glyphs[i];
      final b = other.glyphs[i];
      if (a.char != b.char ||
          a.center != b.center ||
          a.fontSize != b.fontSize ||
          a.rotate90 != b.rotate90 ||
          a.isTcy != b.isTcy ||
          a.fontWeight != b.fontWeight) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    ser,
    bubbleId,
    resultKey,
    version,
    text,
    inkArgb,
    outlineArgb,
    outlineWidthNorm,
    backdropArgb,
    overflowFallback,
    textBox,
    destSize,
    fontFamily,
    Object.hashAll(
      glyphs.map(
        (g) => Object.hash(
          g.char,
          g.center,
          g.fontSize,
          g.rotate90,
          g.isTcy,
          g.fontWeight,
        ),
      ),
    ),
  );
}
