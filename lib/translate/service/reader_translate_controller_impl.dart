import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:eros_fe/utils/logger.dart';
import 'package:flutter/foundation.dart';

import '../contract/engine_ports.dart';
import '../contract/language_utils.dart';
import '../contract/models.dart';
import '../contract/reader_translate_controller.dart';
import '../contract/settings.dart';
import '../contract/source.dart';
import '../providers/cancel_token_impl.dart';
import '../providers/provider_registry.dart';
import '../scheduler/reading_pace.dart';
import '../scheduler/translate_scheduler.dart';
import '../store/layer_repository.dart';
import '../store/patch_store.dart';

/// Production implementation of [ReaderTranslateController].
class ReaderTranslateControllerImpl extends ReaderTranslateController {
  ReaderTranslateControllerImpl({
    required this.session,
    required this.settingsListenable,
    required this.updateSettings,
    required this.modelStateListenable,
    required this.registry,
    required this.repository,
    required this.patchStore,
    required this.scheduler,
    required this.deviceCondition,
    required this.shouldShowButton,
    this.resolveAvailable,
    required this.modelExpectedBytes,
    this.requireModelsReadyOnDevice = true,
    ReadingPace? pace,
  }) : _pace = pace ?? ReadingPace(),
       _patchCache = PatchImageLruCache(store: patchStore) {
    final initialSers = session.images.fileCount == 0
        ? const <int>[]
        : List<int>.unmodifiable(session.images.groupOf(1));
    final providers = registry.orderedProviders(_settings);
    final defaultSourceId = providers.isEmpty
        ? 'google'
        : providers.first.config.id;

    _snapshot = ValueNotifier(
      ReaderTranslateSnapshot(
        available: _resolvedAvailable,
        enabled: false,
        activeSourceId: defaultSourceId,
        currentSers: initialSers,
        currentProgress: 0,
        sources: _buildSourceEntries(
          providers,
          null,
          activeIdOverride: defaultSourceId,
          currentSersOverride: initialSers,
          enabledOverride: false,
        ),
        modelState: modelStateListenable.value,
      ),
    );

    _lastTargetLang = _settings.targetLang;
    _lastBiliModel = _settings.biliModel;
    _lastFreeText = _settings.freeText;
    _lastFontSize = _settings.fontSize;
    _lastHorizontal = _settings.horizontal;
    settingsListenable.addListener(_onSettingsChanged);
    modelStateListenable.addListener(_onModelStateChanged);
    _conditionSub = deviceCondition.changes.listen(_onDeviceConditionChanged);
    unawaited(_initializeOpenState());
  }

  final ReaderTranslateSession session;
  final ValueListenable<ImageTranslateSettings> settingsListenable;
  final Future<void> Function(
    ImageTranslateSettings Function(ImageTranslateSettings),
  )
  updateSettings;
  final ValueListenable<ModelDownloadState> modelStateListenable;
  final ProviderRegistry registry;
  final LayerRepository repository;
  final PatchStore patchStore;
  final TranslateScheduler scheduler;
  final DeviceConditionProbe deviceCondition;
  final bool shouldShowButton;
  final bool Function()? resolveAvailable;
  final int modelExpectedBytes;
  final bool requireModelsReadyOnDevice;

  final ReadingPace _pace;
  final PatchImageLruCache _patchCache;
  final Map<int, ValueNotifier<PageTranslateState>> _pages = {};
  final Map<int, ImageKey> _serToImageKey = {};
  final Map<(int, String, String, int), _PageFlight> _inFlightPages = {};
  final Map<int, int> _activePageJobId = {};
  final Set<int> _readSers = {};
  final Set<String> _confirmedPaidSourceIds = {};
  final StreamController<ReaderTranslateEvent> _events =
      StreamController<ReaderTranslateEvent>.broadcast();
  Completer<void> _revealWake = Completer<void>();

  /// Test-only hook fired synchronously right before a visible page awaits
  /// `flight.revealDependency.revealed.future`.
  @visibleForTesting
  void Function(int ser, int jobId)? onRevealWaitEnteredForTest;

  late final ValueNotifier<ReaderTranslateSnapshot> _snapshot;
  StreamSubscription<DeviceCondition>? _conditionSub;
  bool _foreground = true;
  bool _disposed = false;
  bool _hasExplicitGallerySource = false;
  int _generation = 0;
  int _sourceGeneration = 0;
  int _enableGeneration = 0;
  int _availabilityGeneration = 0;
  int _prefetchGeneration = 0;
  int _nextJobId = 0;
  late String _lastTargetLang;
  late String _lastBiliModel;
  late FreeTextPolicy _lastFreeText;
  late FontSizePolicy _lastFontSize;
  late HorizontalTextPolicy _lastHorizontal;

  ImageTranslateSettings get _settings => settingsListenable.value;

  bool get _resolvedAvailable =>
      resolveAvailable?.call() ?? (shouldShowButton && _settings.showButton);

  /// Normalized gallery language tag, or `''` when gallery metadata is absent
  /// or unrecognized (so [TranslateScheduler.ensureDetectedLayer] infers the
  /// source language from OCR scripts).
  String get _rawNormalizedSourceLang =>
      normalizeTranslateLanguageTag(session.galleryLanguage) ?? '';

  String get _sourceLang =>
      _rawNormalizedSourceLang.isEmpty ? 'ja' : _rawNormalizedSourceLang;

  bool get _needsOnDeviceModels =>
      _settings.recognition == RecognitionMode.onDevice &&
      requireModelsReadyOnDevice &&
      modelStateListenable.value.phase != ModelPhase.ready;

  @override
  ValueListenable<ReaderTranslateSnapshot> get snapshot => _snapshot;

  @override
  ValueNotifier<PageTranslateState> page(int ser) => _pages.putIfAbsent(
    ser,
    () => ValueNotifier(
      PageTranslateState(ser: ser, phase: PageTranslatePhase.idle),
    ),
  );

  @override
  Stream<ReaderTranslateEvent> get events => _events.stream;

  @override
  int get requiredPreloadCount {
    final snap = _snapshot.value;
    if (!snap.enabled) {
      return 0;
    }
    final provider = registry.findById(snap.activeSourceId, _settings);
    final isOffline = provider?.config.cost == TranslateCostTier.offline;
    final k = _pace.effectiveWindow(
      policy: _settings.prefetch,
      condition: deviceCondition.current,
      pauseOnLowPower: _settings.pauseOnLowPower,
      wifiOnly: _settings.wifiOnly,
      isOfflineSource: isOffline,
      foreground: _foreground,
    );
    final groupSize = math.max(1, snap.currentSers.length);
    return (k + 1) * groupSize;
  }

  Future<void> _initializeOpenState() async {
    final pref = await repository.getGalleryPref(session.gid);
    if (_disposed) {
      return;
    }
    final providers = registry.orderedProviders(_settings);
    var activeId = _snapshot.value.activeSourceId;
    if (pref?.sourceId != null &&
        providers.any((p) => p.config.id == pref!.sourceId)) {
      activeId = pref!.sourceId!;
      _hasExplicitGallerySource = true;
    }

    if (!_resolvedAvailable) {
      _updateSnapshot(
        available: false,
        activeSourceId: activeId,
        sources: _buildSourceEntries(providers, null),
        clearNotice: true,
      );
      return;
    }

    var shouldEnable = false;
    final activeProvider = registry.findById(activeId, _settings);
    switch (_settings.onOpen) {
      case OpenGalleryBehavior.rememberPerGallery:
        shouldEnable =
            (pref?.enabled ?? false) &&
            (activeProvider?.config.autoAllowed ?? false);
      case OpenGalleryBehavior.alwaysOriginal:
        shouldEnable = false;
      case OpenGalleryBehavior.autoWhenNotChinese:
        final notTargetLanguage = !matchesTranslateTargetLanguage(
          session.galleryLanguage,
          _settings.targetLang,
        );
        shouldEnable =
            notTargetLanguage && (activeProvider?.config.autoAllowed ?? false);
    }

    _updateSnapshot(
      activeSourceId: activeId,
      sources: _buildSourceEntries(providers, null),
    );

    if (shouldEnable) {
      await setEnabled(true, sourceId: activeId);
    } else if (_snapshot.value.currentSers.isNotEmpty) {
      unawaited(_refreshSourceStatusesForCurrentPage());
    }
  }

  bool _needsPaidConfirm(
    TranslateProvider? provider, {
    required bool confirmed,
  }) {
    if (provider == null || confirmed) {
      return false;
    }
    final cfg = provider.config;
    return cfg.cost == TranslateCostTier.paid &&
        cfg.confirmBeforeTranslate &&
        !_confirmedPaidSourceIds.contains(cfg.id);
  }

  double? _estimateSinglePageCostCny(TranslateSourceConfig cfg) {
    final price = cfg.priceCnyPer1kTokens;
    if (price == null || price <= 0) {
      return null;
    }
    return price * 0.4;
  }

  ConfirmPaidTranslate _buildConfirmPaidNotice(
    TranslateSourceConfig cfg, {
    required PaidConfirmAction action,
    int? ser,
    String? bubbleId,
  }) {
    final fallback = registry.suggestFreeFallback(
      failedId: cfg.id,
      settings: _settings,
    );
    return ConfirmPaidTranslate(
      sourceId: cfg.id,
      estimateCnyPerPage: _estimateSinglePageCostCny(cfg),
      suggestedFreeSourceId: fallback?.config.id,
      action: action,
      ser: ser,
      bubbleId: bubbleId,
    );
  }

  void _cancelPreDispatchVisibleFlights({bool includeManual = false}) {
    for (final flight in _inFlightPages.values.toList()) {
      if (!flight.isPrefetch &&
          (includeManual || flight.requireEnabled) &&
          !flight.dispatched) {
        flight.preDispatchCancel.cancel();
      }
    }
  }

  @override
  Future<void> toggle() => setEnabled(!_snapshot.value.enabled);

  @override
  Future<void> setEnabled(
    bool on, {
    String? sourceId,
    bool confirmed = false,
  }) async {
    if (_disposed) {
      return;
    }
    if (on && !_resolvedAvailable) {
      return;
    }
    final old = _snapshot.value;
    final nextSourceId = sourceId ?? old.activeSourceId;
    if (on) {
      final targetProvider = registry.findById(nextSourceId, _settings);
      if (_needsPaidConfirm(targetProvider, confirmed: confirmed)) {
        _updateSnapshot(
          notice: _buildConfirmPaidNotice(
            targetProvider!.config,
            action: PaidConfirmAction.enable,
          ),
        );
        return;
      }
      if (confirmed && targetProvider?.config.cost == TranslateCostTier.paid) {
        _confirmedPaidSourceIds.add(nextSourceId);
      }
    }

    if (on || sourceId != null) {
      _hasExplicitGallerySource = true;
    }
    final sourceChanged = nextSourceId != old.activeSourceId;
    final enabledChanged = on != old.enabled;
    if (sourceChanged) {
      _sourceGeneration++;
      _cancelQueuedAndWaitingPrefetches();
      _cancelStaleGenerationFlights(
        sourceId: nextSourceId,
        targetLang: _settings.targetLang,
        resultKey: registry
            .findById(nextSourceId, _settings)
            ?.resultKeyFor(_settings.targetLang),
        currentSourceGeneration: _sourceGeneration,
      );
    }

    final clearOldConfirm = old.notice is ConfirmPaidTranslate;
    ReaderTranslateNotice? notice = clearOldConfirm ? null : old.notice;
    if (on) {
      if (_needsOnDeviceModels) {
        final phase = modelStateListenable.value.phase;
        if (phase != ModelPhase.downloading && phase != ModelPhase.verifying) {
          notice = ModelDownloadRequired(modelExpectedBytes);
        } else {
          notice = null;
        }
      } else if (!_settings.longPressDiscovered && notice == null) {
        notice = const FirstUseLongPressHint();
      }
    } else {
      // Turning off invalidates any pending auto-visible and pre-dispatch
      // prefetch flights and clears queued lane work, while allowing already-
      // dispatched network requests to finish caching without triggering
      // OpenAiCompatibleProvider's dioCancel.
      _enableGeneration++;
      _cancelPreDispatchVisibleFlights();
      _cancelQueuedAndWaitingPrefetches();
      scheduler.lanes.cancelQueuedWhere(_isReaderTag);
    }

    _updateSnapshot(
      enabled: on,
      activeSourceId: nextSourceId,
      notice: notice,
      clearNotice: !on || (clearOldConfirm && notice == null),
    );
    if (!on || sourceChanged) {
      _notifyRevealWaiters();
    }

    final expectedSourceGen = _sourceGeneration;
    final expectedEnableGen = _enableGeneration;
    final expectedAvailabilityGen = _availabilityGeneration;
    await repository.saveGalleryPref(
      GalleryTranslatePref(
        gid: session.gid,
        enabled: on,
        sourceId: nextSourceId,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    if (_disposed ||
        (on &&
            (!_resolvedAvailable ||
                _availabilityGeneration != expectedAvailabilityGen)) ||
        _sourceGeneration != expectedSourceGen ||
        _enableGeneration != expectedEnableGen ||
        _snapshot.value.activeSourceId != nextSourceId ||
        _snapshot.value.enabled != on ||
        (on && registry.findById(nextSourceId, _settings) == null)) {
      return;
    }

    if (sourceChanged) {
      _emit(SourceSwitched(old.activeSourceId, nextSourceId));
    }
    if (enabledChanged) {
      _emit(TranslateToggled(on));
    }

    if (on) {
      _scheduleCurrentAndPrefetch(
        jump: false,
        prioritizeVisibleRefresh: sourceChanged,
      );
    } else {
      unawaited(_refreshSourceStatusesForCurrentPage());
    }
  }

  @override
  Future<void> switchSource(String sourceId, {bool confirmed = false}) async {
    if (_disposed || !_resolvedAvailable) {
      return;
    }
    final old = _snapshot.value;
    if (old.activeSourceId == sourceId) {
      if (old.notice is ConfirmPaidTranslate) {
        _updateSnapshot(clearNotice: true);
      }
      return;
    }
    final provider = registry.findById(sourceId, _settings);
    if (provider == null) {
      return;
    }

    if (old.enabled && _needsPaidConfirm(provider, confirmed: confirmed)) {
      _updateSnapshot(
        notice: _buildConfirmPaidNotice(
          provider.config,
          action: PaidConfirmAction.switchSource,
        ),
      );
      return;
    }
    if (confirmed && provider.config.cost == TranslateCostTier.paid) {
      _confirmedPaidSourceIds.add(sourceId);
    }
    _hasExplicitGallerySource = true;

    // Cancel queued and pre-dispatch prefetch flights from previous
    // generations, and hard-cancel any stale same-(sourceId, targetLang,
    // resultKey) flights so a late A1 from an earlier generation can never
    // overwrite A2 on A -> B -> A. Already-dispatched prefetches for other
    // resultKeys continue writing into their own cache slots.
    _sourceGeneration++;
    _cancelQueuedAndWaitingPrefetches();
    _cancelStaleGenerationFlights(
      sourceId: sourceId,
      targetLang: _settings.targetLang,
      resultKey: provider.resultKeyFor(_settings.targetLang),
      currentSourceGeneration: _sourceGeneration,
    );

    _updateSnapshot(
      activeSourceId: sourceId,
      clearNotice:
          old.notice is SuggestSwitchSource ||
          old.notice is ConfirmPaidBulkRetranslate ||
          old.notice is ConfirmPaidTranslate ||
          old.notice is TranslateErrorNotice ||
          old.notice is LanguagePackRequired,
    );
    _notifyRevealWaiters();

    final expectedSourceGen = _sourceGeneration;
    final expectedAvailabilityGen = _availabilityGeneration;
    await repository.saveGalleryPref(
      GalleryTranslatePref(
        gid: session.gid,
        enabled: old.enabled,
        sourceId: sourceId,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    if (_disposed ||
        !_resolvedAvailable ||
        _availabilityGeneration != expectedAvailabilityGen ||
        _sourceGeneration != expectedSourceGen ||
        _snapshot.value.activeSourceId != sourceId ||
        registry.findById(sourceId, _settings) == null) {
      return;
    }

    _emit(SourceSwitched(old.activeSourceId, sourceId));

    // NOTE: Already-read pages are NOT eagerly re-translated when switching
    // source. Only currently visible pages (and future pages as visited) load
    // the new source; revisited pages immediately show their previous cached
    // result while refreshing in the background.
    if (_snapshot.value.enabled) {
      _scheduleVisibleGroup(
        _snapshot.value.currentSers,
        jump: false,
        defaultAllowCachedFallback: true,
        prioritizeVisibleRefresh: true,
      );
      _schedulePrefetch();
    } else {
      await _refreshSourceStatusesForCurrentPage();
    }
  }

  @override
  Future<void> retranslatePage(
    int ser, {
    String? sourceId,
    bool confirmed = false,
  }) async {
    if (_disposed || !_resolvedAvailable) {
      return;
    }
    final old = _snapshot.value;
    final targetSourceId = sourceId ?? old.activeSourceId;
    final provider = registry.findById(targetSourceId, _settings);
    if (provider == null) {
      return;
    }
    if (_needsPaidConfirm(provider, confirmed: confirmed)) {
      _updateSnapshot(
        notice: _buildConfirmPaidNotice(
          provider.config,
          action: PaidConfirmAction.retranslatePage,
          ser: ser,
        ),
      );
      return;
    }
    if (confirmed && provider.config.cost == TranslateCostTier.paid) {
      _confirmedPaidSourceIds.add(targetSourceId);
    }

    final sourceChanged = targetSourceId != old.activeSourceId;
    if (sourceChanged) {
      _hasExplicitGallerySource = true;
      _sourceGeneration++;
      _cancelQueuedAndWaitingPrefetches();
      _cancelStaleGenerationFlights(
        sourceId: targetSourceId,
        targetLang: _settings.targetLang,
        resultKey: provider.resultKeyFor(_settings.targetLang),
        currentSourceGeneration: _sourceGeneration,
      );
      _updateSnapshot(
        activeSourceId: targetSourceId,
        clearNotice:
            old.notice is SuggestSwitchSource ||
            old.notice is ConfirmPaidBulkRetranslate ||
            old.notice is ConfirmPaidTranslate ||
            old.notice is TranslateErrorNotice ||
            old.notice is LanguagePackRequired,
      );
      _notifyRevealWaiters();
      final expectedSourceGen = _sourceGeneration;
      final expectedAvailabilityGen = _availabilityGeneration;
      await repository.saveGalleryPref(
        GalleryTranslatePref(
          gid: session.gid,
          enabled: old.enabled,
          sourceId: targetSourceId,
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      if (_disposed ||
          !_resolvedAvailable ||
          _availabilityGeneration != expectedAvailabilityGen ||
          _sourceGeneration != expectedSourceGen ||
          _snapshot.value.activeSourceId != targetSourceId ||
          registry.findById(targetSourceId, _settings) == null) {
        return;
      }
      _emit(SourceSwitched(old.activeSourceId, targetSourceId));

      final current = _snapshot.value;
      if (current.enabled && current.currentSers.contains(ser)) {
        final futures = _scheduleVisibleGroup(
          current.currentSers,
          jump: false,
          forceRetranslateSers: <int>{ser},
          defaultAllowCachedFallback: true,
        );
        _schedulePrefetch();
        final targetFuture = futures[ser];
        if (targetFuture != null) {
          await targetFuture;
        }
        return;
      }
      if (current.enabled) {
        _scheduleVisibleGroup(
          current.currentSers,
          jump: false,
          defaultAllowCachedFallback: true,
        );
        _schedulePrefetch();
      }
      await _translatePageInternal(
        ser,
        priority: TranslateScheduler.priorityVisible,
        isPrefetch: false,
        forceRetranslate: true,
        allowCachedFallback: false,
        requireEnabled: false,
      );
      if (!_snapshot.value.enabled) {
        await _refreshSourceStatusesForCurrentPage();
      }
      return;
    }

    if (old.notice is ConfirmPaidTranslate) {
      _updateSnapshot(clearNotice: true);
    }
    await _translatePageInternal(
      ser,
      priority: TranslateScheduler.priorityVisible,
      isPrefetch: false,
      forceRetranslate: true,
      allowCachedFallback: false,
      requireEnabled: false,
    );
  }

  @override
  Future<void> retranslateGallery({bool confirmed = false}) async {
    if (_disposed || !_resolvedAvailable) {
      return;
    }
    final snap = _snapshot.value;
    final provider = registry.findById(snap.activeSourceId, _settings);
    if (provider == null) {
      return;
    }

    if (provider.config.cost == TranslateCostTier.paid && !confirmed) {
      final expectedSourceGen = _sourceGeneration;
      final expectedAvailabilityGen = _availabilityGeneration;
      final estimate = await _estimateGalleryCostCny(provider);
      if (_disposed ||
          !_resolvedAvailable ||
          _availabilityGeneration != expectedAvailabilityGen ||
          _sourceGeneration != expectedSourceGen ||
          _snapshot.value.activeSourceId != snap.activeSourceId) {
        return;
      }
      _updateSnapshot(notice: ConfirmPaidBulkRetranslate(estimate));
      return;
    }

    if (snap.notice is ConfirmPaidBulkRetranslate) {
      _updateSnapshot(clearNotice: true);
    }

    final total = session.images.fileCount;
    final currentSet = snap.currentSers.toSet();
    _scheduleVisibleGroup(
      snap.currentSers,
      jump: false,
      forceRetranslate: true,
      defaultAllowCachedFallback: false,
      requireEnabled: false,
    );
    for (var ser = 1; ser <= total; ser++) {
      if (currentSet.contains(ser)) {
        continue;
      }
      unawaited(
        _translatePageInternal(
          ser,
          priority: TranslateScheduler.priorityPrefetchBase + ser,
          isPrefetch: true,
          forceRetranslate: true,
          requireEnabled: false,
        ),
      );
    }
  }

  @override
  Future<void> retranslateBubble(
    int ser,
    String bubbleId, {
    String? sourceId,
    bool confirmed = false,
  }) async {
    if (_disposed || !_resolvedAvailable) {
      return;
    }
    final old = _snapshot.value;
    final hasExplicitSource = sourceId != null;
    final expectedSourceGen = _sourceGeneration;
    final expectedAvailabilityGen = _availabilityGeneration;
    final targetSourceId = sourceId ?? old.activeSourceId;
    final provider = registry.findById(targetSourceId, _settings);
    if (provider == null) {
      return;
    }
    if (_needsPaidConfirm(provider, confirmed: confirmed)) {
      _updateSnapshot(
        notice: _buildConfirmPaidNotice(
          provider.config,
          action: PaidConfirmAction.retranslateBubble,
          ser: ser,
          bubbleId: bubbleId,
        ),
      );
      return;
    }
    if (confirmed && provider.config.cost == TranslateCostTier.paid) {
      _confirmedPaidSourceIds.add(targetSourceId);
    }
    if (old.notice is ConfirmPaidTranslate) {
      _updateSnapshot(clearNotice: true);
    }
    final layer = await _loadLayerForSer(ser);
    if (layer == null ||
        _disposed ||
        !_resolvedAvailable ||
        _availabilityGeneration != expectedAvailabilityGen) {
      return;
    }
    if (!hasExplicitSource &&
        (_sourceGeneration != expectedSourceGen ||
            _snapshot.value.activeSourceId != targetSourceId)) {
      return;
    }
    final freshProvider = registry.findById(targetSourceId, _settings);
    if (freshProvider == null) {
      return;
    }
    final targetLang = _settings.targetLang;
    final resultKey = freshProvider.resultKeyFor(targetLang);

    try {
      var updated = await scheduler.translateLayer(
        layer: layer,
        provider: freshProvider,
        targetLang: targetLang,
        priority: TranslateScheduler.priorityVisible,
        tag: _visibleTag(ser),
        requestTimeoutSeconds: _settings.requestTimeoutSeconds,
        forceRetranslate: true,
        onlyBubbleIds: [bubbleId],
        shouldDispatch: () =>
            !_disposed &&
            _resolvedAvailable &&
            _availabilityGeneration == expectedAvailabilityGen &&
            (hasExplicitSource ||
                (_sourceGeneration == expectedSourceGen &&
                    _snapshot.value.activeSourceId == targetSourceId)),
      );
      if (_disposed ||
          !_resolvedAvailable ||
          _availabilityGeneration != expectedAvailabilityGen) {
        return;
      }
      final newResult = updated.results[resultKey];
      if (sourceId != null &&
          sourceId != _snapshot.value.activeSourceId &&
          newResult != null) {
        final pinned = await repository.pinBubble(
          updated.imageKey,
          BubblePin(
            bubbleId: bubbleId,
            resultKey: resultKey,
            version: newResult.current,
          ),
          expectedDetectionGeneration: updated.detectionGeneration,
        );
        if (pinned == null) {
          // Layer was re-detected or cleared while pinning; abort without
          // publishing stale bubble IDs.
          return;
        }
        updated = pinned;
      }
      await _rerenderAndPublish(ser, updated);
    } on TranslateCancelled {
      // Layer generation was superseded or cleared in flight; abort cleanly.
      return;
    } on TranslateFailure catch (failure) {
      _handleProviderFailure(ser, freshProvider.config.id, failure);
    }
  }

  @override
  Future<void> rerecognizeBubble(
    int ser,
    String bubbleId, {
    String? sourceId,
    bool confirmed = false,
  }) async {
    if (_disposed || !_resolvedAvailable) {
      return;
    }
    final old = _snapshot.value;
    final hasExplicitSource = sourceId != null;
    final expectedSourceGen = _sourceGeneration;
    final expectedAvailabilityGen = _availabilityGeneration;
    final targetSourceId = sourceId ?? old.activeSourceId;
    final provider = registry.findById(targetSourceId, _settings);
    if (provider == null) {
      return;
    }
    if (_needsPaidConfirm(provider, confirmed: confirmed)) {
      _updateSnapshot(
        notice: _buildConfirmPaidNotice(
          provider.config,
          action: PaidConfirmAction.rerecognizeBubble,
          ser: ser,
          bubbleId: bubbleId,
        ),
      );
      return;
    }
    if (confirmed && provider.config.cost == TranslateCostTier.paid) {
      _confirmedPaidSourceIds.add(targetSourceId);
    }
    final targetAuthorized =
        confirmed || _confirmedPaidSourceIds.contains(targetSourceId);
    if (old.notice is ConfirmPaidTranslate) {
      _updateSnapshot(clearNotice: true);
    }
    final layer = await _loadLayerForSer(ser);
    final imageRef = await session.images.resolve(ser);
    if (_disposed ||
        !_resolvedAvailable ||
        _availabilityGeneration != expectedAvailabilityGen ||
        layer == null ||
        imageRef == null) {
      return;
    }
    if (registry.findById(targetSourceId, _settings) == null) {
      return;
    }
    if (!hasExplicitSource &&
        (_sourceGeneration != expectedSourceGen ||
            _snapshot.value.activeSourceId != targetSourceId)) {
      return;
    }
    final updated = await scheduler.rerecognizeSingleBubble(
      layer: layer,
      bubbleId: bubbleId,
      imageRef: imageRef,
      tag: _visibleTag(ser),
    );
    if (_disposed ||
        !_resolvedAvailable ||
        _availabilityGeneration != expectedAvailabilityGen ||
        updated == null ||
        identical(updated, layer)) {
      return;
    }
    if (registry.findById(targetSourceId, _settings) == null) {
      return;
    }
    if (!hasExplicitSource &&
        (_sourceGeneration != expectedSourceGen ||
            _snapshot.value.activeSourceId != targetSourceId)) {
      return;
    }
    await retranslateBubble(
      ser,
      bubbleId,
      sourceId: targetSourceId,
      confirmed: targetAuthorized,
    );
  }

  @override
  Future<void> editBubble(int ser, String bubbleId, String text) async {
    if (_disposed) {
      return;
    }
    final layer = await _loadLayerForSer(ser);
    if (layer == null) {
      return;
    }
    final updated = await repository.pinBubble(
      layer.imageKey,
      BubblePin(bubbleId: bubbleId, editedText: text),
      expectedDetectionGeneration: layer.detectionGeneration,
    );
    if (updated != null) {
      await _rerenderAndPublish(ser, updated);
    }
  }

  @override
  Future<void> restoreBubble(int ser, String bubbleId) async {
    if (_disposed) {
      return;
    }
    final layer = await _loadLayerForSer(ser);
    if (layer == null) {
      return;
    }
    final updated = await repository.unpinBubble(
      layer.imageKey,
      bubbleId,
      expectedDetectionGeneration: layer.detectionGeneration,
    );
    if (updated != null) {
      await _rerenderAndPublish(ser, updated);
    }
  }

  @override
  Future<void> selectVersion(int ser, String bubbleId, int version) async {
    if (_disposed) {
      return;
    }
    final layer = await _loadLayerForSer(ser);
    if (layer == null) {
      return;
    }
    final provider = registry.findById(
      _snapshot.value.activeSourceId,
      _settings,
    );
    if (provider == null) {
      return;
    }
    final resultKey = provider.resultKeyFor(_settings.targetLang);
    final existingPin = layer.pins[bubbleId];
    final targetKey = existingPin?.resultKey ?? resultKey;
    final sourceResult = layer.results[targetKey];
    if (sourceResult == null ||
        version < 0 ||
        version >= sourceResult.versions.length) {
      return;
    }
    final bubble = layer.bubbles.where((b) => b.id == bubbleId).firstOrNull;
    if (bubble == null) {
      return;
    }
    // Reject stale translation versions generated against an older ocrRevision.
    if (!isVersionFreshForBubble(sourceResult.versions[version], bubble)) {
      return;
    }
    final updated = await repository.pinBubble(
      layer.imageKey,
      BubblePin(bubbleId: bubbleId, resultKey: targetKey, version: version),
      expectedDetectionGeneration: layer.detectionGeneration,
    );
    if (updated != null) {
      await _rerenderAndPublish(ser, updated);
    }
  }

  @override
  BubbleHit? hitTest(int ser, ui.Offset normalizedPoint) {
    if (!_snapshot.value.enabled) {
      return null;
    }
    final state = page(ser).value;
    for (final bubble in state.bubbles.reversed) {
      if (bubble.textBox.contains(normalizedPoint)) {
        return BubbleHit(ser, bubble, bubble.textBox);
      }
    }
    return null;
  }

  @override
  Future<ui.Image?> patchImage(int ser, String bubbleId) async {
    if (_disposed) {
      return null;
    }
    final bubble = page(ser).value.bubbles
        .where((b) => b.bubbleId == bubbleId)
        .firstOrNull;
    final patchFile = bubble?.patchFile;
    if (patchFile == null || patchFile.isEmpty) {
      return null;
    }
    return _patchCache.getOrLoad(ser, patchFile);
  }

  @override
  void onVisibleGroupChanged(List<int> sers, {required bool jump}) {
    if (_disposed) {
      return;
    }
    final nextGroup = List<int>.unmodifiable(sers);
    final prevSers = _snapshot.value.currentSers;
    if (!jump && listEquals(prevSers, nextGroup)) {
      return;
    }
    if (prevSers.isNotEmpty && nextGroup.isNotEmpty) {
      _pace.recordTurn(fromSer: prevSers.first, toSer: nextGroup.first);
    }
    _readSers.addAll(nextGroup);
    _updateSnapshot(currentSers: nextGroup);
    _retainNearbyPatchImages(nextGroup);

    if (jump) {
      _generation++;
      // Cancel queued and waiting (pre-dispatch) prefetch tasks; already-
      // dispatched running tasks complete and write their results into cache.
      _cancelQueuedAndWaitingPrefetches();
    }
    _notifyRevealWaiters();

    if (_snapshot.value.enabled) {
      _scheduleCurrentAndPrefetch(jump: jump);
    } else {
      unawaited(_refreshSourceStatusesForCurrentPage());
    }
  }

  @override
  void onForeground(bool foreground) {
    if (_disposed || _foreground == foreground) {
      return;
    }
    _foreground = foreground;
    if (!foreground) {
      _cancelQueuedAndWaitingPrefetches();
    } else if (_snapshot.value.enabled) {
      _schedulePrefetch();
    }
  }

  @override
  void dismissNotice(String id) {
    if (_disposed) {
      return;
    }
    if (_snapshot.value.notice?.id == id) {
      _updateSnapshot(clearNotice: true);
    }
  }

  @override
  void markLongPressDiscovered() {
    if (_disposed) {
      return;
    }
    if (_snapshot.value.notice is FirstUseLongPressHint) {
      _updateSnapshot(clearNotice: true);
    }
    if (!_settings.longPressDiscovered) {
      unawaited(
        updateSettings((old) => old.copyWith(longPressDiscovered: true)),
      );
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    for (final flight in _inFlightPages.values.toList()) {
      flight.cancel.cancel();
      flight.preDispatchCancel.cancel();
      if (!flight.handoff.isCompleted) {
        flight.handoff.complete();
      }
      if (!flight.revealed.isCompleted) {
        flight.revealed.complete();
      }
    }
    _notifyRevealWaiters();
    scheduler.lanes.cancelQueuedWhere(_isReaderTag);
    settingsListenable.removeListener(_onSettingsChanged);
    modelStateListenable.removeListener(_onModelStateChanged);
    await _conditionSub?.cancel();
    _patchCache.dispose();
    for (final notifier in _pages.values) {
      notifier.dispose();
    }
    _pages.clear();
    _snapshot.dispose();
    await _events.close();
  }

  void _scheduleCurrentAndPrefetch({
    required bool jump,
    bool prioritizeVisibleRefresh = false,
  }) {
    _scheduleVisibleGroup(
      _snapshot.value.currentSers,
      jump: jump,
      useRevisitCheck: true,
      prioritizeVisibleRefresh: prioritizeVisibleRefresh,
    );
    _schedulePrefetch();
  }

  /// Schedules all pages in a visible spread in strict reading order:
  /// page 0 (primary read page) detects/OCRs and dispatches its translation
  /// request first; page 1+ resolves its image concurrently, then starts
  /// detection/OCR and parallel translation as soon as the primary page has
  /// dispatched (or exited early).
  Map<int, Future<void>> _scheduleVisibleGroup(
    List<int> group, {
    required bool jump,
    bool forceRetranslate = false,
    Set<int> forceRetranslateSers = const <int>{},
    bool useRevisitCheck = false,
    bool defaultAllowCachedFallback = true,
    bool prioritizeVisibleRefresh = false,
    bool requireEnabled = true,
  }) {
    final futures = <int, Future<void>>{};
    Future<void>? prevHandoff;
    _PageFlight? prevFlight;
    // Shared primary flight reference (new or reused) so a secondary page in a
    // mixed-cache spread never gets a numerically higher priority (lower int)
    // than its primary page.
    _PageFlight? primaryFlight;
    for (var i = 0; i < group.length; i++) {
      final ser = group[i];
      final offset = math.min(i, 3);
      final forceThis = forceRetranslate || forceRetranslateSers.contains(ser);
      final allowFallback =
          !forceThis &&
          (useRevisitCheck
              ? (_readSers.contains(ser) || !jump)
              : defaultAllowCachedFallback);
      final visiblePriority = TranslateScheduler.priorityVisible + offset;
      final refreshPriority = prioritizeVisibleRefresh
          ? visiblePriority
          : TranslateScheduler.priorityRevisitRefresh + offset;
      final launched = _launchPageFlight(
        ser,
        priority: visiblePriority,
        revisitRefreshPriority: refreshPriority,
        isPrefetch: false,
        forceRetranslate: forceThis,
        allowCachedFallback: allowFallback,
        requireEnabled: requireEnabled,
        waitForPreviousDispatch: i == 0 ? null : prevHandoff,
        waitForPreviousReveal: i == 0 ? null : prevFlight,
        minTranslatePriority: i == 0
            ? null
            : () {
                final floor = primaryFlight?.resolvedTranslatePriority;
                return floor == null ? visiblePriority : floor + offset;
              },
      );
      if (launched != null) {
        unawaited(launched.future);
        futures[ser] = launched.future;
        prevHandoff = launched.handoff.future;
        prevFlight = launched;
        if (i == 0) {
          primaryFlight = launched;
        }
      }
    }
    return futures;
  }

  void _schedulePrefetch() {
    if (_disposed || !_snapshot.value.enabled || !_foreground) {
      return;
    }
    final group = _snapshot.value.currentSers;
    if (group.isEmpty) {
      return;
    }
    final provider = registry.findById(
      _snapshot.value.activeSourceId,
      _settings,
    );
    if (provider == null) {
      return;
    }
    // Never auto-prefetch using a paid source!
    if (!provider.config.autoAllowed) {
      return;
    }

    final k = _pace.effectiveWindow(
      policy: _settings.prefetch,
      condition: deviceCondition.current,
      pauseOnLowPower: _settings.pauseOnLowPower,
      wifiOnly: _settings.wifiOnly,
      isOfflineSource: provider.config.cost == TranslateCostTier.offline,
      foreground: _foreground,
    );
    if (k <= 0) {
      return;
    }

    final fileCount = session.images.fileCount;
    final dir = _pace.direction;
    var anchor = dir >= 0 ? group.reduce(math.max) : group.reduce(math.min);
    final scheduled = group.toSet();

    for (var step = 1; step <= k; step++) {
      final nextSeed = anchor + dir;
      if (nextSeed < 1 || nextSeed > fileCount) {
        break;
      }
      final nextGroup = session.images.groupOf(nextSeed);
      Future<void>? prevHandoff;
      for (var i = 0; i < nextGroup.length; i++) {
        final ser = nextGroup[i];
        if (ser < 1 || ser > fileCount || !scheduled.add(ser)) {
          continue;
        }
        final int priority =
            TranslateScheduler.priorityPrefetchBase +
            (step - 1) * 4 +
            math.min(i, 3);
        final launched = _launchPageFlight(
          ser,
          priority: priority,
          revisitRefreshPriority: priority,
          isPrefetch: true,
          allowCachedFallback: false,
          waitForPreviousDispatch: prevHandoff,
        );
        if (launched != null) {
          unawaited(launched.future);
          prevHandoff = launched.handoff.future;
        }
      }
      anchor = dir >= 0
          ? nextGroup.reduce(math.max)
          : nextGroup.reduce(math.min);
    }
  }

  int _allocatePageJobId(int ser) {
    final id = ++_nextJobId;
    _activePageJobId[ser] = id;
    return id;
  }

  bool _isCurrentJob(
    int ser, {
    required int jobId,
    required int sourceGeneration,
    required String sourceId,
    required String targetLang,
  }) =>
      !_disposed &&
      _activePageJobId[ser] == jobId &&
      _sourceGeneration == sourceGeneration &&
      _snapshot.value.activeSourceId == sourceId &&
      _settings.targetLang == targetLang;

  /// Invalidates queued and pre-dispatch waiting prefetch flights while
  /// allowing already-dispatched in-flight prefetches to finish caching.
  void _cancelQueuedAndWaitingPrefetches() {
    _prefetchGeneration++;
    for (final flight in _inFlightPages.values.toList()) {
      if (flight.isPrefetch && !flight.dispatched) {
        flight.preDispatchCancel.cancel();
      }
    }
    scheduler.lanes.cancelQueuedWhere(_isPrefetchTag);
  }

  /// Cancels stale in-flight page pipelines from earlier `_sourceGeneration`
  /// values matching the optional filters, also removing queued prefetch tasks.
  void _cancelStaleGenerationFlights({
    int? ser,
    String? sourceId,
    String? targetLang,
    ResultKey? resultKey,
    bool prefetchOnly = false,
    required int currentSourceGeneration,
  }) {
    for (final entry in _inFlightPages.entries.toList()) {
      final key = entry.key;
      final flight = entry.value;
      if (key.$4 == currentSourceGeneration) {
        continue;
      }
      if (prefetchOnly && !flight.isPrefetch) {
        continue;
      }
      if (ser != null && key.$1 != ser) {
        continue;
      }
      if (sourceId != null && key.$2 != sourceId) {
        continue;
      }
      if (targetLang != null && key.$3 != targetLang) {
        continue;
      }
      if (resultKey != null &&
          flight.resultKey != null &&
          flight.resultKey != resultKey) {
        continue;
      }
      flight.cancel.cancel();
      if (flight.isPrefetch) {
        final prefetchTag = _prefetchTag(key.$1);
        scheduler.lanes.cancelQueuedWhere((tag) => tag == prefetchTag);
      }
    }
  }

  Future<void> _translatePageInternal(
    int ser, {
    required int priority,
    required bool isPrefetch,
    bool forceRetranslate = false,
    bool allowCachedFallback = true,
    bool requireEnabled = true,
  }) async {
    final launched = _launchPageFlight(
      ser,
      priority: priority,
      revisitRefreshPriority: TranslateScheduler.priorityRevisitRefresh,
      isPrefetch: isPrefetch,
      forceRetranslate: forceRetranslate,
      allowCachedFallback: allowCachedFallback,
      requireEnabled: requireEnabled,
    );
    if (launched != null) {
      await launched.future;
    }
  }

  void _notifyRevealWaiters() {
    final prev = _revealWake;
    if (!prev.isCompleted) {
      _revealWake = Completer<void>();
      prev.complete();
    }
  }

  bool _dependsOnReveal(_PageFlight start, _PageFlight target) {
    var cur = start.revealDependency;
    final visited = <_PageFlight>{start};
    while (cur != null && visited.add(cur)) {
      if (identical(cur, target)) {
        return true;
      }
      cur = cur.revealDependency;
    }
    return false;
  }

  _PageFlight? _launchPageFlight(
    int ser, {
    required int priority,
    required int revisitRefreshPriority,
    required bool isPrefetch,
    bool forceRetranslate = false,
    bool allowCachedFallback = true,
    bool requireEnabled = true,
    Future<void>? waitForPreviousDispatch,
    _PageFlight? waitForPreviousReveal,
    int Function()? minTranslatePriority,
  }) {
    if (_disposed ||
        !_resolvedAvailable ||
        ser < 1 ||
        ser > session.images.fileCount) {
      return null;
    }
    final jobSourceId = _snapshot.value.activeSourceId;
    final jobTargetLang = _settings.targetLang;
    final jobSourceGeneration = _sourceGeneration;
    final jobEnableGeneration = _enableGeneration;
    final jobAvailabilityGeneration = _availabilityGeneration;
    final jobPrefetchGeneration = _prefetchGeneration;
    final jobResultKey = registry
        .findById(jobSourceId, _settings)
        ?.resultKeyFor(jobTargetLang);
    final flightKey = (ser, jobSourceId, jobTargetLang, jobSourceGeneration);
    final existingFlight = _inFlightPages[flightKey];
    if (existingFlight != null) {
      final sameResultKey =
          existingFlight.resultKey == null ||
          jobResultKey == null ||
          existingFlight.resultKey == jobResultKey;
      final mustSupersedeForPrimaryOrder =
          !isPrefetch &&
          waitForPreviousReveal != null &&
          !waitForPreviousReveal.handoff.isCompleted &&
          !existingFlight.isPrefetch &&
          existingFlight.requireEnabled &&
          !existingFlight.dispatched &&
          !existingFlight.revealed.isCompleted;
      final canReuseVisible =
          !forceRetranslate &&
          !mustSupersedeForPrimaryOrder &&
          !existingFlight.cancel.isCancelled &&
          !existingFlight.preDispatchCancel.isCancelled &&
          !existingFlight.isPrefetch &&
          sameResultKey &&
          existingFlight.availabilityGeneration == _availabilityGeneration &&
          (!existingFlight.requireEnabled ||
              existingFlight.dispatched ||
              existingFlight.enableGeneration == _enableGeneration);
      final canReusePrefetch =
          !forceRetranslate &&
          !existingFlight.cancel.isCancelled &&
          isPrefetch &&
          existingFlight.isPrefetch &&
          sameResultKey &&
          existingFlight.availabilityGeneration == _availabilityGeneration &&
          (existingFlight.dispatched ||
              (!existingFlight.preDispatchCancel.isCancelled &&
                  existingFlight.prefetchGeneration == _prefetchGeneration));
      if (canReuseVisible || canReusePrefetch) {
        if (canReuseVisible &&
            existingFlight.requireEnabled &&
            existingFlight.dispatched &&
            _snapshot.value.enabled) {
          existingFlight.enableGeneration = _enableGeneration;
        }
        if (canReuseVisible &&
            !isPrefetch &&
            !existingFlight.revealed.isCompleted) {
          if (waitForPreviousReveal == null) {
            if (existingFlight.revealDependency != null) {
              existingFlight.revealDependency = null;
              _notifyRevealWaiters();
            }
          } else if (!identical(waitForPreviousReveal, existingFlight) &&
              !_dependsOnReveal(waitForPreviousReveal, existingFlight) &&
              !identical(
                existingFlight.revealDependency,
                waitForPreviousReveal,
              )) {
            existingFlight.revealDependency = waitForPreviousReveal;
            _notifyRevealWaiters();
          }
        }
        if (canReusePrefetch &&
            existingFlight.dispatched &&
            _snapshot.value.enabled) {
          existingFlight.prefetchGeneration = _prefetchGeneration;
          existingFlight.enableGeneration = _enableGeneration;
        }
        return existingFlight;
      }
      // Superseding an existing flight (visible request preempting an in-flight
      // prefetch, secondary spread flight yielding to an undispatched primary
      // page, or explicit forceRetranslate replacing an older same-page
      // same-source flight): cancel its token so it exits at the next boundary
      // without enqueueing further work or overwriting cache `current` late.
      existingFlight.cancel.cancel();
      existingFlight.preDispatchCancel.cancel();
      if (existingFlight.isPrefetch) {
        final prefetchTag = _prefetchTag(ser);
        scheduler.lanes.cancelQueuedWhere((tag) => tag == prefetchTag);
      }
    }
    // Also cancel any lingering earlier-generation flight for the exact same
    // (ser, sourceId, targetLang, resultKey) so a late completion from A1 never
    // reverts A2.
    _cancelStaleGenerationFlights(
      ser: ser,
      sourceId: jobSourceId,
      targetLang: jobTargetLang,
      resultKey: jobResultKey,
      currentSourceGeneration: jobSourceGeneration,
    );
    final jobId = _allocatePageJobId(ser);
    final cancel = SimpleCancelToken();
    final preDispatchCancel = SimpleCancelToken();
    final handoff = Completer<void>();
    final flight = _PageFlight(
      isPrefetch: isPrefetch,
      requireEnabled: requireEnabled,
      enableGeneration: jobEnableGeneration,
      availabilityGeneration: jobAvailabilityGeneration,
      prefetchGeneration: jobPrefetchGeneration,
      resultKey: jobResultKey,
      cancel: cancel,
      preDispatchCancel: preDispatchCancel,
      handoff: handoff,
      revealDependency: isPrefetch ? null : waitForPreviousReveal,
    );
    late final Future<void> trackedFuture;
    trackedFuture =
        _runPagePipeline(
          ser,
          flight: flight,
          jobId: jobId,
          jobSourceGeneration: jobSourceGeneration,
          jobSourceId: jobSourceId,
          jobTargetLang: jobTargetLang,
          priority: priority,
          revisitRefreshPriority: revisitRefreshPriority,
          isPrefetch: isPrefetch,
          forceRetranslate: forceRetranslate,
          allowCachedFallback: allowCachedFallback,
          requireEnabled: requireEnabled,
          cancel: cancel,
          preDispatchCancel: preDispatchCancel,
          handoff: handoff,
          waitForPreviousDispatch: waitForPreviousDispatch,
          minTranslatePriority: minTranslatePriority,
        ).whenComplete(() {
          if (identical(_inFlightPages[flightKey], flight)) {
            _inFlightPages.remove(flightKey);
          }
        });
    flight.future = trackedFuture;
    _inFlightPages[flightKey] = flight;
    return flight;
  }

  Future<void> _runPagePipeline(
    int ser, {
    required _PageFlight flight,
    required int jobId,
    required int jobSourceGeneration,
    required String jobSourceId,
    required String jobTargetLang,
    required int priority,
    required int revisitRefreshPriority,
    required bool isPrefetch,
    required bool forceRetranslate,
    required bool allowCachedFallback,
    required bool requireEnabled,
    required SimpleCancelToken cancel,
    required SimpleCancelToken preDispatchCancel,
    required Completer<void> handoff,
    Future<void>? waitForPreviousDispatch,
    int Function()? minTranslatePriority,
  }) async {
    void completeHandoff() {
      if (!handoff.isCompleted) {
        handoff.complete();
      }
    }

    void completeReveal() {
      if (!flight.revealed.isCompleted) {
        flight.revealed.complete();
      }
    }

    bool isStillCurrent() => _isCurrentJob(
      ser,
      jobId: jobId,
      sourceGeneration: jobSourceGeneration,
      sourceId: jobSourceId,
      targetLang: jobTargetLang,
    );

    bool canDispatchNewWork() =>
        isStillCurrent() &&
        _resolvedAvailable &&
        _availabilityGeneration == flight.availabilityGeneration &&
        !cancel.isCancelled &&
        !preDispatchCancel.isCancelled &&
        (!isPrefetch ||
            (_foreground &&
                _prefetchGeneration == flight.prefetchGeneration)) &&
        (!requireEnabled ||
            (_snapshot.value.enabled &&
                _enableGeneration == flight.enableGeneration));

    bool canPublishUi() => isPrefetch
        ? canDispatchNewWork()
        : isStillCurrent() &&
              _resolvedAvailable &&
              _availabilityGeneration == flight.availabilityGeneration &&
              !cancel.isCancelled &&
              (!requireEnabled ||
                  (_snapshot.value.enabled &&
                      _enableGeneration == flight.enableGeneration));

    final gen = _generation;
    bool isRevealStillVisible() =>
        _snapshot.value.currentSers.contains(ser) ||
        (flight.revealDependency == null && gen == _generation);
    var stage = _PipelineStage.recognition;

    try {
      final provider = registry.findById(jobSourceId, _settings);
      if (provider == null) {
        return;
      }

      // Respect Wi-Fi-only policy for online providers.
      if (_settings.wifiOnly &&
          !deviceCondition.current.wifi &&
          provider.config.cost != TranslateCostTier.offline) {
        return;
      }

      final targetResultKey = provider.resultKeyFor(jobTargetLang);
      final tag = isPrefetch ? _prefetchTag(ser) : _visibleTag(ser);

      final imageRef = await session.images.resolve(ser, cancel: cancel);
      if (!canDispatchNewWork() || imageRef == null) {
        return;
      }
      _serToImageKey[ser] = imageRef.imageKey;

      // Fast path: check cached layer first (requiring fresh ocrRevision and
      // up-to-date v3 detection/freeText coverage).
      final cachedLayer = await repository.getLayer(imageRef.imageKey);
      if (!canDispatchNewWork()) {
        return;
      }
      final needsDetectionUpgrade = TranslateScheduler.needsDetectionUpgrade(
        cachedLayer,
        _settings.freeText,
      );
      // Visible-page-first upgrade: when prefetching a neighbor page that
      // already has a usable legacy (v1/v2) cached layer, skip background
      // re-detection/OCR/patch rebuild to avoid thermal spikes. The page will
      // seamlessly upgrade to v3 on demand once it becomes visible.
      if (isPrefetch &&
          !forceRetranslate &&
          cachedLayer != null &&
          needsDetectionUpgrade &&
          (cachedLayer.results.isNotEmpty || cachedLayer.bubbles.isNotEmpty)) {
        return;
      }
      final canUseCachedLayer =
          cachedLayer != null &&
          (!needsDetectionUpgrade || _needsOnDeviceModels);
      if (canUseCachedLayer && !forceRetranslate) {
        final visibleIds = {
          for (final b in TranslateScheduler.visibleBubblesFor(
            cachedLayer,
            _settings.freeText,
          ))
            b.id,
        };
        final staleForTarget = staleBubbleIdsFor(
          cachedLayer,
          targetResultKey,
          onlyBubbleIds: visibleIds,
        );
        if ((cachedLayer.results.containsKey(targetResultKey) ||
                visibleIds.isEmpty) &&
            staleForTarget.isEmpty) {
          if (!canDispatchNewWork()) {
            return;
          }
          completeHandoff();
          stage = _PipelineStage.render;
          final rendered = await scheduler.renderLayer(
            layer: cachedLayer,
            resultKey: targetResultKey,
            settings: _settings,
            priority: priority,
            tag: tag,
            isPrefetch: isPrefetch,
            loadBytesIfNeeded: imageRef.loadBytes,
          );
          if (!canDispatchNewWork() || !rendered.committed) {
            return;
          }
          if (!isPrefetch) {
            await _predecodePatches(ser, rendered.renders);
            while (true) {
              if (cancel.isCancelled ||
                  !canDispatchNewWork() ||
                  !isRevealStillVisible()) {
                if (!_disposed) {
                  unawaited(_refreshSourceStatusesForCurrentPage());
                }
                return;
              }
              final dep = flight.revealDependency;
              if (dep == null || dep.revealed.isCompleted) {
                break;
              }
              onRevealWaitEnteredForTest?.call(ser, jobId);
              await Future.any<void>([
                dep.revealed.future,
                cancel.whenCancelled,
                _revealWake.future,
              ]);
            }
          }
          _setPageState(
            ser,
            PageTranslateState(
              ser: ser,
              phase: PageTranslatePhase.ready,
              progress: 1.0,
              resultKey: targetResultKey,
              fromCache: true,
              bubbles: rendered.renders,
              detectedBoxes: [for (final b in rendered.renders) b.textBox],
              revision: page(ser).value.revision + 1,
            ),
          );
          _emit(PageRevealed(ser, animate: false));
          completeReveal();
          await _refreshSourceStatusesForCurrentPage();
          return;
        }
      }

      // Wait for the primary page in a spread to finish OCR and dispatch its
      // translation request before occupying lanes.render (cached fallback),
      // occupying the model lane, or marking this secondary page as
      // translating/detecting. Image resolution above still ran in parallel.
      if (waitForPreviousDispatch != null) {
        await Future.any<void>([
          waitForPreviousDispatch,
          cancel.whenCancelled,
          preDispatchCancel.whenCancelled,
        ]);
        if (!canDispatchNewWork()) {
          return;
        }
      }

      if (!canDispatchNewWork()) {
        return;
      }

      // Source-switch / revisit fallback path: immediately keep or display a
      // prior cached source result (only if it has fresh translations matching
      // current ocrRevision), then translate the new source in the background.
      if (canUseCachedLayer &&
          !forceRetranslate &&
          allowCachedFallback &&
          cachedLayer.results.isNotEmpty) {
        final fallbackKey = _pickFreshFallbackResultKey(
          cachedLayer,
          excludeKey: targetResultKey,
        );
        if (fallbackKey != null) {
          final prevState = page(ser).value;
          if (prevState.resultKey == fallbackKey &&
              prevState.bubbles.isNotEmpty) {
            // Prior source bubbles are already rendered on screen (e.g. direct
            // switchSource on the active spread): reuse them without occupying
            // lanes.render or flashing back to original.
            _setPageState(
              ser,
              PageTranslateState(
                ser: ser,
                phase: PageTranslatePhase.translating,
                progress: 0.6,
                resultKey: fallbackKey,
                showingFallbackSource: true,
                fromCache: true,
                bubbles: prevState.bubbles,
                detectedBoxes: prevState.detectedBoxes.isNotEmpty
                    ? prevState.detectedBoxes
                    : [for (final b in prevState.bubbles) b.textBox],
                revision: prevState.revision + 1,
              ),
            );
          } else {
            stage = _PipelineStage.render;
            final fallbackRendered = await scheduler.renderLayer(
              layer: cachedLayer,
              resultKey: fallbackKey,
              settings: _settings,
              priority: priority,
              tag: tag,
              isPrefetch: isPrefetch,
              loadBytesIfNeeded: imageRef.loadBytes,
            );
            if (!canDispatchNewWork()) {
              return;
            }
            if (fallbackRendered.committed &&
                fallbackRendered.renders.isNotEmpty) {
              _setPageState(
                ser,
                PageTranslateState(
                  ser: ser,
                  phase: PageTranslatePhase.translating,
                  progress: 0.6,
                  resultKey: fallbackKey,
                  showingFallbackSource: true,
                  fromCache: true,
                  bubbles: fallbackRendered.renders,
                  detectedBoxes: [
                    for (final b in fallbackRendered.renders) b.textBox,
                  ],
                  revision: page(ser).value.revision + 1,
                ),
              );
            }
          }
        }
      }

      // Guard: when on-device recognition is active and models are not yet
      // ready (and no cached detection layer exists for this page), do NOT
      // invoke detector.load() — keep the ModelDownloadRequired notice instead
      // of letting a missing-model exception overwrite it with a misleading
      // SuggestSwitchSource notice.
      if (cachedLayer == null && _needsOnDeviceModels) {
        if (!isPrefetch && isStillCurrent()) {
          final phase = modelStateListenable.value.phase;
          if (phase != ModelPhase.downloading &&
              phase != ModelPhase.verifying) {
            _updateSnapshot(notice: ModelDownloadRequired(modelExpectedBytes));
          }
        }
        return;
      }

      stage = _PipelineStage.recognition;
      if (canDispatchNewWork() && page(ser).value.bubbles.isEmpty) {
        _setPageState(
          ser,
          PageTranslateState(
            ser: ser,
            phase: PageTranslatePhase.detecting,
            progress: 0.1,
            revision: page(ser).value.revision + 1,
          ),
        );
      }

      final detected =
          (cachedLayer != null && needsDetectionUpgrade && _needsOnDeviceModels)
          ? (layer: cachedLayer, imageBytes: null, decodedRgba: null)
          : await scheduler.ensureDetectedLayer(
              gid: session.gid,
              imageRef: imageRef,
              sourceLang: _rawNormalizedSourceLang,
              priority: priority,
              tag: tag,
              freeTextPolicy: _settings.freeText,
              isPrefetch: isPrefetch,
              cancel: cancel,
              onStage:
                  (
                    phase, {
                    progress = 0,
                    detectedBoxes,
                    partialBubbles,
                    revealedBubbleId,
                  }) {
                    if (!canDispatchNewWork()) {
                      return;
                    }
                    final prev = page(ser).value;
                    _setPageState(
                      ser,
                      PageTranslateState(
                        ser: ser,
                        phase: phase,
                        progress: progress,
                        resultKey: prev.resultKey,
                        showingFallbackSource: prev.showingFallbackSource,
                        fromCache: prev.fromCache,
                        bubbles: prev.bubbles,
                        detectedBoxes: detectedBoxes ?? prev.detectedBoxes,
                        revision: prev.revision + 1,
                      ),
                    );
                  },
            );

      if (!canDispatchNewWork()) {
        return;
      }

      stage = _PipelineStage.translation;
      final prevContext = await _previousPageContext(ser);
      if (!canDispatchNewWork()) {
        return;
      }

      // Immediately transition status bar from detecting/recognizing into
      // `translating` before awaiting slow or non-streaming providers (skipping
      // 0-bubble pages or pages whose target translation is already fresh).
      final visibleBeforeTranslate = TranslateScheduler.visibleBubblesFor(
        detected.layer,
        _settings.freeText,
      );
      final visibleBeforeIds = {for (final b in visibleBeforeTranslate) b.id};
      final needsTranslation =
          visibleBeforeTranslate.isNotEmpty &&
          (forceRetranslate ||
              !detected.layer.results.containsKey(targetResultKey) ||
              staleBubbleIdsFor(
                detected.layer,
                targetResultKey,
                onlyBubbleIds: visibleBeforeIds,
              ).isNotEmpty);
      if (needsTranslation && canPublishUi()) {
        final prev = page(ser).value;
        _setPageState(
          ser,
          PageTranslateState(
            ser: ser,
            phase: PageTranslatePhase.translating,
            progress: math.max(prev.progress, 0.60),
            resultKey: prev.resultKey,
            showingFallbackSource: prev.showingFallbackSource,
            fromCache: prev.fromCache,
            bubbles: prev.bubbles,
            detectedBoxes: prev.detectedBoxes.isNotEmpty
                ? prev.detectedBoxes
                : [for (final b in visibleBeforeTranslate) b.textBox],
            revision: prev.revision + 1,
          ),
        );
      }

      var translatePriority = allowCachedFallback && cachedLayer != null
          ? revisitRefreshPriority
          : priority;
      final floorPriority = minTranslatePriority?.call();
      if (floorPriority != null && translatePriority < floorPriority) {
        translatePriority = floorPriority;
      }
      flight.resolvedTranslatePriority = translatePriority;

      final translatedLayer = await scheduler.translateLayer(
        layer: detected.layer,
        provider: provider,
        targetLang: jobTargetLang,
        priority: translatePriority,
        tag: tag,
        freeTextPolicy: _settings.freeText,
        requestTimeoutSeconds: _settings.requestTimeoutSeconds,
        forceRetranslate: forceRetranslate,
        context: prevContext,
        cancel: cancel,
        shouldDispatch: canDispatchNewWork,
        onRequestDispatched: completeHandoff,
        onOutboundDispatched: () {
          flight.dispatched = true;
        },
        onChunk: (bubbleId, _, progress) {
          if (!canPublishUi()) {
            return;
          }
          final prev = page(ser).value;
          _setPageState(
            ser,
            PageTranslateState(
              ser: ser,
              phase: PageTranslatePhase.translating,
              progress: progress,
              resultKey: prev.resultKey,
              showingFallbackSource: prev.showingFallbackSource,
              fromCache: prev.fromCache,
              bubbles: prev.bubbles,
              detectedBoxes: prev.detectedBoxes,
              revision: prev.revision + 1,
            ),
          );
          if (flight.revealDependency == null ||
              flight.revealDependency!.revealed.isCompleted) {
            _emit(BubbleRevealed(ser, bubbleId));
          }
        },
      );
      completeHandoff();

      // If this job was superseded, disabled, backgrounded, or invalidated,
      // keep the completed translation cached in LayerRepository (unless
      // explicitly cancelled) and discard UI updates/rendering/events.
      if (cancel.isCancelled) {
        return;
      }
      if (!canPublishUi()) {
        if (!_disposed) {
          unawaited(_refreshSourceStatusesForCurrentPage());
        }
        return;
      }

      stage = _PipelineStage.render;
      final visibleForRender = TranslateScheduler.visibleBubblesFor(
        translatedLayer,
        _settings.freeText,
      );
      if (visibleForRender.isNotEmpty && canPublishUi()) {
        final prev = page(ser).value;
        _setPageState(
          ser,
          PageTranslateState(
            ser: ser,
            phase: PageTranslatePhase.rendering,
            progress: math.max(prev.progress, 0.90),
            resultKey: prev.resultKey,
            showingFallbackSource: prev.showingFallbackSource,
            fromCache: prev.fromCache,
            bubbles: prev.bubbles,
            detectedBoxes: prev.detectedBoxes.isNotEmpty
                ? prev.detectedBoxes
                : [for (final b in visibleForRender) b.textBox],
            revision: prev.revision + 1,
          ),
        );
      }
      final rendered = await scheduler.renderLayer(
        layer: translatedLayer,
        resultKey: targetResultKey,
        settings: _settings,
        priority: priority,
        tag: tag,
        isPrefetch: isPrefetch,
        imageBytes: detected.imageBytes,
        decodedRgba: detected.decodedRgba,
        loadBytesIfNeeded: imageRef.loadBytes,
      );

      if (!canPublishUi() || !rendered.committed) {
        if (!_disposed && rendered.committed) {
          unawaited(_refreshSourceStatusesForCurrentPage());
        }
        return;
      }

      // Pre-decode current page's patches before emitting PageRevealed so frame
      // 1 of the wipe animation already has real transparent ink patches ready.
      if (!isPrefetch || _snapshot.value.currentSers.contains(ser)) {
        await _predecodePatches(ser, rendered.renders);
        if (!canPublishUi()) {
          if (!_disposed) {
            unawaited(_refreshSourceStatusesForCurrentPage());
          }
          return;
        }
      }

      if (!isPrefetch) {
        while (true) {
          if (cancel.isCancelled ||
              !canPublishUi() ||
              !isRevealStillVisible()) {
            if (!_disposed) {
              unawaited(_refreshSourceStatusesForCurrentPage());
            }
            return;
          }
          final dep = flight.revealDependency;
          if (dep == null || dep.revealed.isCompleted) {
            break;
          }
          onRevealWaitEnteredForTest?.call(ser, jobId);
          await Future.any<void>([
            dep.revealed.future,
            cancel.whenCancelled,
            _revealWake.future,
          ]);
        }
      }

      // Always publish if this job is still eligible to publish UI.
      if (canPublishUi() &&
          (gen == _generation || _snapshot.value.currentSers.contains(ser))) {
        _setPageState(
          ser,
          PageTranslateState(
            ser: ser,
            phase: PageTranslatePhase.ready,
            progress: 1.0,
            resultKey: targetResultKey,
            showingFallbackSource: false,
            fromCache: false,
            bubbles: rendered.renders,
            detectedBoxes: [for (final b in rendered.renders) b.textBox],
            revision: page(ser).value.revision + 1,
          ),
        );
        _emit(PageRevealed(ser, animate: !isPrefetch));
        completeReveal();
        await _refreshSourceStatusesForCurrentPage();
      } else if (!_disposed) {
        unawaited(_refreshSourceStatusesForCurrentPage());
      }
    } on TranslateCancelled {
      // Expected on jump, toggle-off, or preemption; leave cached/idle state intact.
    } on TranslateFailure catch (failure, stack) {
      if (cancel.isCancelled) {
        return;
      }
      logger.e(
        'ImageTranslate failed [stage=${stage.name}, ser=$ser, source=$jobSourceId]: $failure',
        error: failure,
        stackTrace: stack,
      );
      if (canPublishUi()) {
        if (stage != _PipelineStage.translation ||
            failure is LocalRecognitionFailed) {
          _handleLocalRecognitionFailure(ser, failure);
        } else {
          _handleProviderFailure(ser, jobSourceId, failure);
        }
      }
    } catch (error, stack) {
      if (cancel.isCancelled) {
        return;
      }
      logger.e(
        'ImageTranslate unexpected error [stage=${stage.name}, ser=$ser, source=$jobSourceId]: $error',
        error: error,
        stackTrace: stack,
      );
      if (canPublishUi()) {
        if (stage != _PipelineStage.translation) {
          _handleLocalRecognitionFailure(
            ser,
            LocalRecognitionFailed(error.toString()),
          );
        } else {
          _handleProviderFailure(
            ser,
            jobSourceId,
            SourceUnavailable(error.toString()),
          );
        }
      }
    } finally {
      completeHandoff();
      completeReveal();
    }
  }

  ResultKey? _pickFreshFallbackResultKey(
    TranslationLayer layer, {
    required ResultKey excludeKey,
  }) {
    for (final key in layer.results.keys.toList().reversed) {
      if (key == excludeKey) {
        continue;
      }
      final hasFresh = layer.bubbles.any(
        (b) => resolveFreshBubbleText(layer, b, key) != null,
      );
      if (hasFresh) {
        return key;
      }
    }
    return null;
  }

  void _handleLocalRecognitionFailure(int ser, TranslateFailure failure) {
    final prev = page(ser).value;
    _setPageState(
      ser,
      PageTranslateState(
        ser: ser,
        phase: prev.bubbles.isNotEmpty
            ? PageTranslatePhase.ready
            : PageTranslatePhase.failed,
        progress: prev.bubbles.isNotEmpty ? 1.0 : 0.0,
        resultKey: prev.resultKey,
        showingFallbackSource: prev.showingFallbackSource,
        fromCache: prev.fromCache,
        bubbles: prev.bubbles,
        detectedBoxes: prev.detectedBoxes,
        failure: failure,
        revision: prev.revision + 1,
      ),
    );

    final reason = describeTranslateFailure(failure);
    if (reason.contains('is not downloaded')) {
      _updateSnapshot(notice: ModelDownloadRequired(modelExpectedBytes));
      return;
    }
    if (failure is SourceUnavailable &&
        (reason.contains('ONNX Runtime plugin is not registered') ||
            reason.contains('ONNX Runtime unavailable') ||
            reason.contains('ONNX Runtime is unsupported') ||
            reason.contains('CoreML plugin is not registered') ||
            reason.contains('CoreML unavailable'))) {
      // Never silently upload images to cloud OCR; surface suggestion notice.
      _updateSnapshot(notice: const CloudRecognitionSuggested());
      return;
    }
    // Local recognition / image decode / ORT failure must NEVER tell the user
    // to switch translation source (e.g. System <-> Google ping-pong).
    _updateSnapshot(
      notice: TranslateErrorNotice(
        isLocalRecognition: true,
        reason: _compactReason(reason),
        canOpenSettings: reason.contains('SHA-256'),
      ),
    );
  }

  void _handleProviderFailure(
    int ser,
    String failedSourceId,
    TranslateFailure failure,
  ) {
    final prev = page(ser).value;
    _setPageState(
      ser,
      PageTranslateState(
        ser: ser,
        phase: prev.bubbles.isNotEmpty
            ? PageTranslatePhase.ready
            : PageTranslatePhase.failed,
        progress: prev.bubbles.isNotEmpty ? 1.0 : 0.0,
        resultKey: prev.resultKey,
        showingFallbackSource: prev.showingFallbackSource,
        fromCache: prev.fromCache,
        bubbles: prev.bubbles,
        detectedBoxes: prev.detectedBoxes,
        failure: failure,
        revision: prev.revision + 1,
      ),
    );

    if (_disposed || !_resolvedAvailable) {
      return;
    }
    if (failure is LanguagePackMissing) {
      _updateSnapshot(notice: LanguagePackRequired(failure.from, failure.to));
      return;
    }

    if (failure is SourceUnavailable &&
        (failure.reason.contains('ONNX Runtime') ||
            failure.reason.contains('CoreML unavailable') ||
            failure.reason.contains('CoreML plugin is not registered'))) {
      // Never silently upload images to cloud OCR; surface suggestion notice.
      _updateSnapshot(notice: const CloudRecognitionSuggested());
      return;
    }

    final reason = _compactReason(describeTranslateFailure(failure));

    if (failure is RequestTimedOut) {
      if (_settings.requestTimeoutSeconds > 0 && _settings.fallbackOnTimeout) {
        final fallback = registry.suggestFreeFallback(
          failedId: failedSourceId,
          settings: _settings,
        );
        if (fallback != null && fallback.config.autoAllowed) {
          unawaited(switchSource(fallback.config.id));
          return;
        }
      }
      // Keep the user's selected source intact by default on timeout so slow
      // high-quality APIs are never forced onto Google/system fallback.
      _updateSnapshot(
        notice: TranslateErrorNotice(
          isLocalRecognition: false,
          sourceId: failedSourceId,
          reason: reason,
          canOpenSettings: true,
        ),
      );
      return;
    }

    if (failure is RateLimited ||
        failure is NetworkFailed ||
        failure is SourceUnavailable) {
      final fallback = registry.suggestFreeFallback(
        failedId: failedSourceId,
        settings: _settings,
      );
      if (fallback != null) {
        if (_settings.onSourceError == SourceErrorPolicy.autoNextFree &&
            fallback.config.autoAllowed) {
          unawaited(switchSource(fallback.config.id));
        } else {
          _updateSnapshot(
            notice: SuggestSwitchSource(
              failedSourceId,
              fallback.config.id,
              reason: reason,
            ),
          );
        }
        return;
      }
    }

    _updateSnapshot(
      notice: TranslateErrorNotice(
        isLocalRecognition: false,
        sourceId: failedSourceId,
        reason: reason,
        canOpenSettings: failure is AuthFailed || failure is UnsupportedPair,
      ),
    );
  }

  static String _compactReason(String raw) {
    final singleLine = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (singleLine.length <= 96) {
      return singleLine;
    }
    return '${singleLine.substring(0, 95)}…';
  }

  Future<void> _rerenderAndPublish(int ser, TranslationLayer layer) async {
    if (_disposed || !_resolvedAvailable) {
      return;
    }
    final activeSourceId = _snapshot.value.activeSourceId;
    final targetLang = _settings.targetLang;
    final sourceGeneration = _sourceGeneration;
    final availabilityGeneration = _availabilityGeneration;
    final jobId = _allocatePageJobId(ser);
    final provider = registry.findById(activeSourceId, _settings);
    if (provider == null) {
      return;
    }
    final resultKey = provider.resultKeyFor(targetLang);
    final imageRef = await session.images.resolve(ser);
    if (_disposed ||
        !_resolvedAvailable ||
        _availabilityGeneration != availabilityGeneration) {
      return;
    }
    final rendered = await scheduler.renderLayer(
      layer: layer,
      resultKey: resultKey,
      settings: _settings,
      priority: TranslateScheduler.priorityVisible,
      tag: _visibleTag(ser),
      loadBytesIfNeeded: imageRef?.loadBytes,
    );
    if (!rendered.committed ||
        !_resolvedAvailable ||
        _availabilityGeneration != availabilityGeneration ||
        !_isCurrentJob(
          ser,
          jobId: jobId,
          sourceGeneration: sourceGeneration,
          sourceId: activeSourceId,
          targetLang: targetLang,
        )) {
      return;
    }
    await _predecodePatches(ser, rendered.renders);
    if (!_resolvedAvailable ||
        _availabilityGeneration != availabilityGeneration ||
        !_isCurrentJob(
          ser,
          jobId: jobId,
          sourceGeneration: sourceGeneration,
          sourceId: activeSourceId,
          targetLang: targetLang,
        )) {
      return;
    }
    _setPageState(
      ser,
      PageTranslateState(
        ser: ser,
        phase: PageTranslatePhase.ready,
        progress: 1.0,
        resultKey: resultKey,
        bubbles: rendered.renders,
        detectedBoxes: [for (final b in rendered.renders) b.textBox],
        revision: page(ser).value.revision + 1,
      ),
    );
    await _refreshSourceStatusesForCurrentPage();
  }

  Future<void> _predecodePatches(int ser, List<BubbleRender> renders) async {
    if (_disposed || renders.isEmpty) {
      return;
    }
    final futures = <Future<void>>[];
    for (final render in renders) {
      final patchFile = render.patchFile;
      if (patchFile == null || patchFile.isEmpty) {
        continue;
      }
      futures.add(
        _patchCache.getOrLoad(ser, patchFile).then((_) {}).catchError((
          Object e,
          StackTrace st,
        ) {
          logger.w(
            'ImageTranslate patch predecode failed [ser=$ser, patch=$patchFile]: $e',
            error: e,
            stackTrace: st,
          );
        }),
      );
    }
    if (futures.isNotEmpty) {
      await Future.wait(futures);
    }
  }

  Future<TranslationLayer?> _loadLayerForSer(int ser) async {
    final cachedKey = _serToImageKey[ser];
    if (cachedKey != null) {
      return repository.getLayer(cachedKey);
    }
    final imageRef = await session.images.resolve(ser);
    if (imageRef == null) {
      return null;
    }
    _serToImageKey[ser] = imageRef.imageKey;
    return repository.getLayer(imageRef.imageKey);
  }

  Future<List<String>> _previousPageContext(int ser) async {
    if (ser <= 1) {
      return const [];
    }
    final prevLayer = await _loadLayerForSer(ser - 1);
    if (prevLayer == null) {
      return const [];
    }
    return prevLayer.bubbles.take(4).map((b) => b.sourceText).toList();
  }

  Future<double?> _estimateGalleryCostCny(TranslateProvider provider) async {
    final sampleReq = TranslatePageRequest(
      gid: session.gid,
      ser: 1,
      from: _sourceLang,
      to: _settings.targetLang,
      segments: const [
        SourceSegment('b0', 'サンプルテキストです。漫画のセリフ。', BubbleKind.dialogue),
        SourceSegment('b1', '次のコマのセリフです。', BubbleKind.dialogue),
        SourceSegment('b2', 'ナレーションの説明文です。', BubbleKind.narration),
      ],
    );
    final perPage = await provider.estimateCostCny(sampleReq);
    if (perPage == null) {
      return null;
    }
    return perPage * math.max(1, session.images.fileCount);
  }

  void _retainNearbyPatchImages(List<int> currentGroup) {
    if (currentGroup.isEmpty) {
      return;
    }
    final retained = <int>{...currentGroup};
    final minSer = currentGroup.reduce(math.min);
    final maxSer = currentGroup.reduce(math.max);
    if (minSer > 1) {
      retained.addAll(session.images.groupOf(minSer - 1));
    }
    if (maxSer < session.images.fileCount) {
      retained.addAll(session.images.groupOf(maxSer + 1));
    }
    _patchCache.retainPages(retained);
  }

  Future<void> _refreshSourceStatusesForCurrentPage() async {
    if (_disposed) {
      return;
    }
    final providers = registry.orderedProviders(_settings);
    final currentSer = _snapshot.value.currentSers.firstOrNull;
    final layer = currentSer == null
        ? null
        : await _loadLayerForSer(currentSer);
    if (_disposed) {
      return;
    }
    _updateSnapshot(sources: _buildSourceEntries(providers, layer));
  }

  List<SourceMenuEntry> _buildSourceEntries(
    List<TranslateProvider> providers,
    TranslationLayer? currentLayer, {
    String? activeIdOverride,
    List<int>? currentSersOverride,
    bool? enabledOverride,
  }) {
    final activeId = activeIdOverride ?? _snapshot.value.activeSourceId;
    final enabled = enabledOverride ?? _snapshot.value.enabled;
    final targetLang = _settings.targetLang;
    final currentSers = currentSersOverride ?? _snapshot.value.currentSers;
    final currentSer = currentSers.firstOrNull;
    final currentPageState = currentSer == null
        ? null
        : _pages[currentSer]?.value;

    return [
      for (final p in providers)
        SourceMenuEntry(
          p.config,
          _statusForProvider(
            p,
            activeId,
            targetLang,
            currentLayer,
            currentPageState,
            enabled: enabled,
          ),
        ),
    ];
  }

  SourcePageStatus _statusForProvider(
    TranslateProvider provider,
    String activeId,
    String targetLang,
    TranslationLayer? layer,
    PageTranslateState? pageState, {
    required bool enabled,
  }) {
    final key = provider.resultKeyFor(targetLang);
    if (enabled && provider.config.id == activeId) {
      if (pageState?.failure != null && pageState!.bubbles.isEmpty) {
        return SourcePageStatus.failed;
      }
      if (pageState?.resultKey == key && !pageState!.showingFallbackSource) {
        return SourcePageStatus.showing;
      }
    }
    if (layer != null &&
        layer.results.containsKey(key) &&
        staleBubbleIdsFor(layer, key).isEmpty) {
      return SourcePageStatus.cached;
    }
    return SourcePageStatus.notYet;
  }

  void _setPageState(int ser, PageTranslateState state) {
    page(ser).value = state;
    _recomputeCurrentProgress();
  }

  void _recomputeCurrentProgress() {
    final sers = _snapshot.value.currentSers;
    if (sers.isEmpty) {
      return;
    }
    var sum = 0.0;
    var busy = false;
    for (final ser in sers) {
      final st = page(ser).value;
      sum += st.progress;
      if (st.phase == PageTranslatePhase.detecting ||
          st.phase == PageTranslatePhase.recognizing ||
          st.phase == PageTranslatePhase.translating ||
          st.phase == PageTranslatePhase.rendering) {
        busy = true;
      }
    }
    _updateSnapshot(currentProgress: sum / sers.length, busy: busy);
  }

  void _updateSnapshot({
    bool? available,
    bool? enabled,
    String? activeSourceId,
    List<int>? currentSers,
    double? currentProgress,
    List<SourceMenuEntry>? sources,
    ModelDownloadState? modelState,
    ReaderTranslateNotice? notice,
    bool clearNotice = false,
    bool? busy,
  }) {
    final old = _snapshot.value;
    _snapshot.value = ReaderTranslateSnapshot(
      available: available ?? old.available,
      enabled: enabled ?? old.enabled,
      activeSourceId: activeSourceId ?? old.activeSourceId,
      currentSers: currentSers ?? old.currentSers,
      currentProgress: currentProgress ?? old.currentProgress,
      sources: sources ?? old.sources,
      modelState: modelState ?? old.modelState,
      notice: clearNotice ? null : notice ?? old.notice,
      busy: busy ?? old.busy,
    );
  }

  void _onSettingsChanged() {
    if (_disposed) {
      return;
    }
    final old = _snapshot.value;
    final nextAvailable = _resolvedAvailable;
    final providers = registry.orderedProviders(_settings);

    if (!nextAvailable) {
      _lastTargetLang = _settings.targetLang;
      _lastBiliModel = _settings.biliModel;
      _lastFreeText = _settings.freeText;
      _lastFontSize = _settings.fontSize;
      _lastHorizontal = _settings.horizontal;
      _availabilityGeneration++;
      _enableGeneration++;
      _cancelPreDispatchVisibleFlights(includeManual: true);
      _cancelQueuedAndWaitingPrefetches();
      scheduler.lanes.cancelQueuedWhere(_isReaderTag);
      _notifyRevealWaiters();
      if (old.enabled) {
        _updateSnapshot(
          available: false,
          enabled: false,
          sources: _buildSourceEntries(providers, null, enabledOverride: false),
          clearNotice: true,
        );
        _emit(const TranslateToggled(false));
      } else if (old.available || old.notice != null) {
        _updateSnapshot(
          available: false,
          sources: _buildSourceEntries(providers, null, enabledOverride: false),
          clearNotice: true,
        );
      }
      return;
    }

    final availableChanged = nextAvailable != old.available;

    if (providers.isEmpty) {
      _lastBiliModel = _settings.biliModel;
      if (old.enabled) {
        _sourceGeneration++;
        _enableGeneration++;
        _cancelPreDispatchVisibleFlights();
        _cancelQueuedAndWaitingPrefetches();
        scheduler.lanes.cancelQueuedWhere(_isReaderTag);
        _updateSnapshot(
          available: nextAvailable,
          enabled: false,
          sources: const [],
          clearNotice: old.notice is ConfirmPaidTranslate,
        );
        _notifyRevealWaiters();
        unawaited(
          repository.saveGalleryPref(
            GalleryTranslatePref(
              gid: session.gid,
              enabled: false,
              sourceId: old.activeSourceId,
              updatedAt: DateTime.now().toUtc(),
            ),
          ),
        );
        _emit(const TranslateToggled(false));
      } else {
        _updateSnapshot(
          available: nextAvailable,
          sources: const [],
          clearNotice: old.notice is ConfirmPaidTranslate,
        );
      }
      return;
    }

    String? nextActiveSourceId;
    var clearConfirmNotice = false;
    final activeStillValid = providers.any(
      (p) => p.config.id == old.activeSourceId,
    );
    if (!activeStillValid) {
      final fallback = providers.first;
      if (old.enabled && _needsPaidConfirm(fallback, confirmed: false)) {
        // Never auto-charge when falling back to an unconfirmed paid source:
        // disable translation, cancel queued/pre-dispatch work, switch default
        // target to fallback, and ask for explicit confirmation.
        _lastTargetLang = _settings.targetLang;
        _lastBiliModel = _settings.biliModel;
        _lastFreeText = _settings.freeText;
        _lastFontSize = _settings.fontSize;
        _lastHorizontal = _settings.horizontal;
        _sourceGeneration++;
        _enableGeneration++;
        _cancelPreDispatchVisibleFlights();
        _cancelQueuedAndWaitingPrefetches();
        scheduler.lanes.cancelQueuedWhere(_isReaderTag);
        _updateSnapshot(
          enabled: false,
          activeSourceId: fallback.config.id,
          sources: _buildSourceEntries(
            providers,
            null,
            activeIdOverride: fallback.config.id,
            enabledOverride: false,
          ),
          notice: _buildConfirmPaidNotice(
            fallback.config,
            action: PaidConfirmAction.enable,
          ),
        );
        _notifyRevealWaiters();
        unawaited(
          repository.saveGalleryPref(
            GalleryTranslatePref(
              gid: session.gid,
              enabled: false,
              sourceId: fallback.config.id,
              updatedAt: DateTime.now().toUtc(),
            ),
          ),
        );
        if (old.activeSourceId != fallback.config.id) {
          _emit(SourceSwitched(old.activeSourceId, fallback.config.id));
        }
        _emit(const TranslateToggled(false));
        unawaited(_refreshSourceStatusesForCurrentPage());
        return;
      }
      nextActiveSourceId = fallback.config.id;
      if (old.notice is ConfirmPaidTranslate) {
        clearConfirmNotice = true;
      }
    } else if (!_hasExplicitGallerySource &&
        !old.enabled &&
        providers.first.config.id != old.activeSourceId) {
      nextActiveSourceId = providers.first.config.id;
      if (old.notice is ConfirmPaidTranslate) {
        clearConfirmNotice = true;
      }
    }

    if (old.notice case final ConfirmPaidTranslate paidNotice) {
      final cfg = registry.findById(paidNotice.sourceId, _settings)?.config;
      if (cfg == null ||
          !cfg.confirmBeforeTranslate ||
          cfg.cost != TranslateCostTier.paid) {
        clearConfirmNotice = true;
      }
    }

    final activeSourceChanged =
        nextActiveSourceId != null && nextActiveSourceId != old.activeSourceId;
    if (availableChanged || activeSourceChanged || clearConfirmNotice) {
      final effectiveActiveId = nextActiveSourceId ?? old.activeSourceId;
      _updateSnapshot(
        available: nextAvailable,
        activeSourceId: effectiveActiveId,
        sources: _buildSourceEntries(
          providers,
          null,
          activeIdOverride: effectiveActiveId,
        ),
        clearNotice: clearConfirmNotice,
      );
    }

    final targetLangChanged = _settings.targetLang != _lastTargetLang;
    final biliModelChanged = _settings.biliModel != _lastBiliModel;
    final freeTextChanged = _settings.freeText != _lastFreeText;
    final layoutPolicyChanged =
        _settings.fontSize != _lastFontSize ||
        _settings.horizontal != _lastHorizontal;
    final effectiveActiveId =
        nextActiveSourceId ?? _snapshot.value.activeSourceId;
    final activeBiliModelChanged =
        biliModelChanged && effectiveActiveId == ProviderRegistry.biliSourceId;
    if (biliModelChanged && !(activeSourceChanged || clearConfirmNotice)) {
      _updateSnapshot(
        sources: _buildSourceEntries(
          providers,
          null,
          activeIdOverride: effectiveActiveId,
        ),
      );
    }
    _lastBiliModel = _settings.biliModel;
    if (targetLangChanged ||
        activeBiliModelChanged ||
        freeTextChanged ||
        layoutPolicyChanged ||
        activeSourceChanged) {
      _lastTargetLang = _settings.targetLang;
      _lastFreeText = _settings.freeText;
      _lastFontSize = _settings.fontSize;
      _lastHorizontal = _settings.horizontal;
      _sourceGeneration++;
      _cancelQueuedAndWaitingPrefetches();
      _cancelStaleGenerationFlights(
        sourceId: _snapshot.value.activeSourceId,
        targetLang: _settings.targetLang,
        resultKey: registry
            .findById(_snapshot.value.activeSourceId, _settings)
            ?.resultKeyFor(_settings.targetLang),
        currentSourceGeneration: _sourceGeneration,
      );
      _notifyRevealWaiters();
      if (_snapshot.value.enabled) {
        _scheduleCurrentAndPrefetch(
          jump: false,
          prioritizeVisibleRefresh:
              activeSourceChanged || activeBiliModelChanged,
        );
      }
    }
    unawaited(_refreshSourceStatusesForCurrentPage());
  }

  void _onModelStateChanged() {
    if (_disposed) {
      return;
    }
    final prevPhase = _snapshot.value.modelState.phase;
    final state = modelStateListenable.value;
    final becameReady =
        state.phase == ModelPhase.ready && prevPhase != ModelPhase.ready;
    final isDownloading =
        state.phase == ModelPhase.downloading ||
        state.phase == ModelPhase.verifying;
    _updateSnapshot(
      modelState: state,
      clearNotice:
          (state.phase == ModelPhase.ready || isDownloading) &&
          _snapshot.value.notice is ModelDownloadRequired,
    );
    if (becameReady && _snapshot.value.enabled) {
      _scheduleCurrentAndPrefetch(jump: false);
    }
  }

  void _onDeviceConditionChanged(DeviceCondition _) {
    if (_disposed) {
      return;
    }
    if (_snapshot.value.enabled) {
      _schedulePrefetch();
    }
  }

  void _emit(ReaderTranslateEvent event) {
    if (!_disposed && !_events.isClosed) {
      _events.add(event);
    }
  }

  @visibleForTesting
  int? activePageJobIdForTest(int ser) => _activePageJobId[ser];

  @visibleForTesting
  Future<void> waitForPageFlightsForTest(int ser) async {
    while (true) {
      final pending = [
        for (final entry in _inFlightPages.entries)
          if (entry.key.$1 == ser) entry.value.future,
      ];
      if (pending.isEmpty) {
        return;
      }
      await Future.wait(pending);
    }
  }

  String _visibleTag(int ser) => 'reader:${session.gid}:visible:$ser';

  String _prefetchTag(int ser) => 'reader:${session.gid}:prefetch:$ser';

  bool _isReaderTag(String tag) => tag.startsWith('reader:${session.gid}:');

  bool _isPrefetchTag(String tag) =>
      tag.startsWith('reader:${session.gid}:prefetch:');
}

enum _PipelineStage { recognition, translation, render }

class _PageFlight {
  _PageFlight({
    required this.isPrefetch,
    required this.requireEnabled,
    required this.enableGeneration,
    required this.availabilityGeneration,
    required this.prefetchGeneration,
    required this.resultKey,
    required this.cancel,
    required this.preDispatchCancel,
    required this.handoff,
    this.revealDependency,
  });

  late Future<void> future;
  final bool isPrefetch;
  final bool requireEnabled;
  int enableGeneration;
  final int availabilityGeneration;
  int prefetchGeneration;
  final ResultKey? resultKey;
  final SimpleCancelToken cancel;
  final SimpleCancelToken preDispatchCancel;
  final Completer<void> handoff;
  final Completer<void> revealed = Completer<void>();
  _PageFlight? revealDependency;
  bool dispatched = false;
  int? resolvedTranslatePriority;
}
