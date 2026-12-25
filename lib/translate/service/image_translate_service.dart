import 'dart:async';
import 'dart:ui' show Rect;

import 'package:dio/dio.dart' as dio;
import 'package:flutter/foundation.dart';

import '../contract/engine_ports.dart';
import '../contract/host.dart';
import '../contract/language_utils.dart';
import '../contract/models.dart';
import '../contract/reader_translate_controller.dart';
import '../contract/settings.dart';
import '../contract/source.dart';
import '../engine/model_assets.dart';
import '../layout/layout_isolate.dart';
import '../layout/layout_models.dart';
import '../providers/bili_index_provider.dart';
import '../providers/cancel_token_impl.dart';
import '../providers/deepl_provider.dart';
import '../providers/openai_compatible_provider.dart';
import '../providers/provider_registry.dart';
import '../scheduler/translate_scheduler.dart';
import '../store/layer_repository.dart';
import '../store/patch_store.dart';
import '../store/secret_store.dart';
import '../store/settings_store.dart';
import 'reader_translate_controller_impl.dart';

/// Top-level implementation of [ImageTranslateHost].
class ImageTranslateService implements ImageTranslateHost {
  ImageTranslateService({
    required this.settingsStore,
    required this.secretStore,
    required this.repository,
    required this.patchStore,
    required this.modelAssets,
    required this.nativeBridge,
    required this.deviceCondition,
    required this.registry,
    required this.scheduler,
    ImageTranslateSettings initialSettings = const ImageTranslateSettings(),
    this.requireModelsReadyOnDevice = true,
    this.httpClient,
  }) : _settings = ValueNotifier(initialSettings);

  final SettingsStore settingsStore;
  final SecretStore secretStore;
  final LayerRepository repository;
  final PatchStore patchStore;
  final ModelAssetsManager modelAssets;
  final NativeTranslateBridge nativeBridge;
  final DeviceConditionProbe deviceCondition;
  final ProviderRegistry registry;
  final TranslateScheduler scheduler;
  final bool requireModelsReadyOnDevice;
  final dio.Dio? httpClient;

  final ValueNotifier<ImageTranslateSettings> _settings;
  final Map<String, SimpleCancelToken> _activePrewarms = {};
  Future<void> _settingsMutationQueue = Future<void>.value();
  SimpleCancelToken? _activeModelDownloadCancel;
  int _prewarmGeneration = 0;
  bool _disposed = false;
  int _customIdSeq = 1;

  /// Loads persisted settings and prunes expired cache entries on startup.
  ///
  /// When [pruneInBackground] is `true`, cache expiration runs asynchronously
  /// so app cold start is never blocked by database pruning.
  Future<void> initialize({bool pruneInBackground = false}) async {
    final loaded = await settingsStore.load();
    _settings.value = loaded;
    if (pruneInBackground) {
      unawaited(
        repository
            .pruneExpired(loaded.retention)
            .catchError((Object _) => const <String>[]),
      );
    } else {
      await repository.pruneExpired(loaded.retention);
    }
  }

  @override
  ValueListenable<ImageTranslateSettings> get settings => _settings;

  @override
  Future<void> updateSettings(
    ImageTranslateSettings Function(ImageTranslateSettings) update,
  ) {
    final run = _settingsMutationQueue.then((_) async {
      final next = update(_settings.value);
      await settingsStore.save(next);
      _settings.value = next;
      if (!next.showButton) {
        _prewarmGeneration++;
        _activePrewarms.keys.toList().forEach(cancelPrewarm);
      }
    });
    _settingsMutationQueue = run.catchError((Object _, StackTrace _) {});
    return run;
  }

  @override
  bool shouldShowButton({String? galleryLanguage}) => _settings.value.showButton;

  @override
  ReaderTranslateController createReaderController(
    ReaderTranslateSession session,
  ) => ReaderTranslateControllerImpl(
    session: session,
    settingsListenable: _settings,
    updateSettings: updateSettings,
    modelStateListenable: modelAssets.state,
    registry: registry,
    repository: repository,
    patchStore: patchStore,
    scheduler: scheduler,
    deviceCondition: deviceCondition,
    shouldShowButton: shouldShowButton(
      galleryLanguage: session.galleryLanguage,
    ),
    resolveAvailable: () => shouldShowButton(
      galleryLanguage: session.galleryLanguage,
    ),
    modelExpectedBytes: modelAssets.totalExpectedBytes,
    requireModelsReadyOnDevice: requireModelsReadyOnDevice,
  );

  @override
  Future<void> prewarmGallery(GalleryPrewarmRequest request) async {
    final startGeneration = _prewarmGeneration;
    if (_disposed || !_settings.value.showButton) {
      return;
    }
    final pref = await repository.getGalleryPref(request.gid);
    final currentSettings = _settings.value;
    if (_disposed ||
        !currentSettings.showButton ||
        _prewarmGeneration != startGeneration) {
      return;
    }

    final providers = registry.orderedProviders(currentSettings);
    if (providers.isEmpty) {
      return;
    }
    final sourceId = pref?.sourceId ?? providers.first.config.id;
    final provider =
        registry.findById(sourceId, currentSettings) ?? providers.first;

    // Hard cost rule: paid sources NEVER prewarm on gallery detail page.
    if (!provider.config.autoAllowed) {
      return;
    }

    // Only prewarm when gallery is remembered enabled OR autoWhenNotChinese.
    final rememberedOn = pref?.enabled == true;
    final autoOn =
        currentSettings.onOpen == OpenGalleryBehavior.autoWhenNotChinese &&
        !matchesTranslateTargetLanguage(
          request.galleryLanguage,
          currentSettings.targetLang,
        );
    if (!rememberedOn && !autoOn) {
      return;
    }

    // Respect Wi-Fi-only, thermal throttling (serious/critical), & low-power
    // policies for background prewarm.
    final cond = deviceCondition.current;
    if (cond.thermal == DeviceThermal.serious ||
        cond.thermal == DeviceThermal.critical ||
        (cond.lowPower && currentSettings.pauseOnLowPower)) {
      return;
    }
    if (currentSettings.wifiOnly &&
        !cond.wifi &&
        provider.config.cost != TranslateCostTier.offline) {
      return;
    }

    // On-device recognition requires models ready before prewarming.
    if (currentSettings.recognition == RecognitionMode.onDevice &&
        requireModelsReadyOnDevice &&
        modelAssets.state.value.phase != ModelPhase.ready) {
      return;
    }

    cancelPrewarm(request.gid);
    final cancel = SimpleCancelToken();
    _activePrewarms[request.gid] = cancel;

    try {
      await scheduler.prewarmPage1(
        request: request,
        provider: provider,
        targetLang: currentSettings.targetLang,
        freeTextPolicy: currentSettings.freeText,
        requestTimeoutSeconds: currentSettings.requestTimeoutSeconds,
        cancel: cancel,
      );
    } on TranslateCancelled {
      // Cancelled cleanly by navigation away.
    } catch (_) {
      // Prewarm failures are best-effort and non-fatal.
    } finally {
      if (identical(_activePrewarms[request.gid], cancel)) {
        _activePrewarms.remove(request.gid);
      }
    }
  }

  @override
  void cancelPrewarm(String gid) {
    final token = _activePrewarms.remove(gid);
    token?.cancel();
    scheduler.lanes.cancelQueuedWhere((tag) => tag == 'prewarm:$gid');
  }

  @override
  Future<List<SourceMenuEntry>> listSources() async {
    final current = _settings.value;
    final providers = registry.orderedProviders(current);
    final entries = <SourceMenuEntry>[];
    for (final provider in providers) {
      TranslateAvailability? avail;
      try {
        avail = await provider.availability(from: 'ja', to: current.targetLang);
      } catch (_) {
        avail = const TranslateAvailability(
          TranslateAvailabilityStatus.unavailable,
        );
      }
      entries.add(
        SourceMenuEntry(
          provider.config,
          SourcePageStatus.notYet,
          availability: avail,
        ),
      );
    }
    return entries;
  }

  @override
  Future<void> reorderSources(List<String> ids) => updateSettings(
    (old) => old.copyWith(sourceOrder: List<String>.unmodifiable(ids)),
  );

  @override
  Future<TranslateSourceConfig> addCustomSource(
    TranslateSourceDraft draft, {
    required String apiKey,
  }) async {
    final existingIds = {
      ...ProviderRegistry.builtinIds,
      ProviderRegistry.reservedBiliSourceId,
      for (final s in _settings.value.customSources) s.id,
    };
    String id;
    do {
      final ts = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
      id = 'custom:$ts-${_customIdSeq++}';
    } while (existingIds.contains(id));

    String? secretRef;
    if (apiKey.isNotEmpty) {
      secretRef = 'key:$id';
      await secretStore.write(secretRef, apiKey);
    }

    final config = TranslateSourceConfig(
      id: id,
      kind: draft.kind,
      displayName: draft.displayName,
      builtin: false,
      cost: TranslateCostTier.paid,
      endpoint: draft.endpoint,
      model: draft.model,
      secretRef: secretRef,
      priceCnyPer1kTokens: draft.priceCnyPer1kTokens,
      confirmBeforeTranslate: draft.confirmBeforeTranslate,
    );

    await updateSettings(
      (old) => old.copyWith(
        customSources: [...old.customSources, config],
        sourceOrder: [...old.sourceOrder, id],
      ),
    );
    return config;
  }

  @override
  Future<TranslateSourceConfig> updateCustomSource(
    String id,
    TranslateSourceDraft draft, {
    String? apiKey,
  }) async {
    if (registry.isBuiltinId(id)) {
      throw StateError('Cannot edit built-in source $id');
    }
    final currentSources = _settings.value.customSources;
    final idx = currentSources.indexWhere((s) => s.id == id);
    if (idx < 0) {
      throw StateError('Custom source $id not found');
    }
    final existing = currentSources[idx];
    var secretRef = existing.secretRef;
    final trimmedKey = apiKey?.trim();
    if (trimmedKey != null && trimmedKey.isNotEmpty) {
      if (secretRef == null || secretRef.isEmpty) {
        secretRef = 'custom:$id';
      }
      await secretStore.write(secretRef, trimmedKey);
    }

    final updated = existing.copyWith(
      kind: draft.kind,
      displayName: draft.displayName,
      builtin: false,
      endpoint: draft.endpoint,
      model: draft.model,
      secretRef: secretRef,
      priceCnyPer1kTokens: draft.priceCnyPer1kTokens,
      confirmBeforeTranslate: draft.confirmBeforeTranslate,
    );

    await updateSettings((old) {
      final list = List<TranslateSourceConfig>.of(old.customSources);
      final targetIdx = list.indexWhere((s) => s.id == id);
      if (targetIdx < 0) {
        throw StateError('Custom source $id not found');
      }
      list[targetIdx] = updated;
      return old.copyWith(customSources: list);
    });
    return updated;
  }

  @override
  Future<void> removeCustomSource(String id) async {
    if (registry.isBuiltinId(id)) {
      throw StateError('Cannot remove built-in source $id');
    }
    final existing = _settings.value.customSources
        .where((s) => s.id == id)
        .firstOrNull;
    if (existing?.secretRef != null) {
      await secretStore.delete(existing!.secretRef!);
    }
    await updateSettings(
      (old) => old.copyWith(
        customSources: old.customSources.where((s) => s.id != id).toList(),
        sourceOrder: old.sourceOrder.where((sid) => sid != id).toList(),
      ),
    );
  }

  @override
  Future<SourceTestResult> testSource(
    TranslateSourceDraft draft, {
    String? apiKey,
    String? existingSourceId,
  }) async {
    var effectiveApiKey = apiKey?.trim();
    if ((effectiveApiKey == null || effectiveApiKey.isEmpty) &&
        existingSourceId != null) {
      final existing = _settings.value.customSources
          .where((s) => s.id == existingSourceId)
          .firstOrNull;
      final ref = existing?.secretRef;
      if (ref != null && ref.isNotEmpty) {
        effectiveApiKey = await secretStore.read(ref);
      }
    }
    final tempConfig = TranslateSourceConfig(
      id: 'test-probe',
      kind: draft.kind,
      displayName: draft.displayName,
      builtin: false,
      cost: TranslateCostTier.paid,
      endpoint: draft.endpoint,
      model: draft.model,
      priceCnyPer1kTokens: draft.priceCnyPer1kTokens,
      confirmBeforeTranslate: draft.confirmBeforeTranslate,
    );
    final targetLang = _settings.value.targetLang;
    final requestTimeoutSeconds = _settings.value.requestTimeoutSeconds;

    switch (draft.kind) {
      case TranslateSourceKind.openAiCompatible:
      case TranslateSourceKind.custom:
        final provider = OpenAiCompatibleProvider(
          config: tempConfig,
          secretStore: secretStore,
          httpClient: httpClient,
          ephemeralApiKey: effectiveApiKey,
        );
        return provider.testConnection(
          to: targetLang,
          requestTimeoutSeconds: requestTimeoutSeconds,
        );
      case TranslateSourceKind.deepl:
        final provider = DeepLProvider(
          config: tempConfig,
          secretStore: secretStore,
          httpClient: httpClient,
          ephemeralApiKey: effectiveApiKey,
        );
        return provider.testConnection(
          to: targetLang,
          requestTimeoutSeconds: requestTimeoutSeconds,
        );
      case TranslateSourceKind.biliIndex:
        final model = ImageTranslateSettings.normalizeBiliModel(
          draft.model ?? _settings.value.biliModel,
        );
        final provider = BiliIndexProvider(
          model: model,
          endpoint: draft.endpoint,
          httpClient: httpClient,
        );
        return provider.testConnection(
          sample: BiliIndexProvider.defaultTestSample,
          to: targetLang,
          requestTimeoutSeconds: requestTimeoutSeconds,
        );
      case TranslateSourceKind.system:
      case TranslateSourceKind.google:
        final provider = registry.findById(draft.kind.name, _settings.value);
        if (provider == null) {
          return const SourceTestResult(
            ok: false,
            failure: SourceUnavailable('Provider not registered'),
          );
        }
        final sw = Stopwatch()..start();
        try {
          const sample = '今日はいい天気ですね';
          final chunks = await provider
              .translatePage(
                TranslatePageRequest(
                  gid: 'test',
                  ser: 1,
                  from: 'ja',
                  to: targetLang,
                  segments: const [
                    SourceSegment('s0', sample, BubbleKind.dialogue),
                  ],
                  requestTimeoutSeconds: requestTimeoutSeconds,
                ),
              )
              .toList();
          sw.stop();
          return SourceTestResult(
            ok: chunks.isNotEmpty && chunks.first.text.isNotEmpty,
            sample: sample,
            translated: chunks.isEmpty ? null : chunks.first.text,
            latency: sw.elapsed,
          );
        } on TranslateFailure catch (failure) {
          sw.stop();
          return SourceTestResult(
            ok: false,
            sample: '今日はいい天気ですね',
            latency: sw.elapsed,
            failure: failure,
          );
        } catch (error) {
          sw.stop();
          return SourceTestResult(
            ok: false,
            sample: '今日はいい天気ですね',
            latency: sw.elapsed,
            failure: SourceUnavailable(error.toString()),
          );
        }
    }
  }

  @override
  ValueListenable<ModelDownloadState> get modelState => modelAssets.state;

  /// Whether an active model download owned by this service can be cancelled
  /// (even after navigating away from and back to the settings page).
  bool get canCancelModelDownload =>
      _activeModelDownloadCancel != null &&
      !_activeModelDownloadCancel!.isCancelled;

  /// Cancels the active model download owned by this service, if any.
  void cancelModelDownload() {
    final active = _activeModelDownloadCancel;
    if (active != null && !active.isCancelled) {
      active.cancel();
    }
  }

  @override
  Future<void> downloadModels({CancelToken? cancel}) async {
    final existing = _activeModelDownloadCancel;
    final shared = (existing != null && !existing.isCancelled)
        ? existing
        : SimpleCancelToken();
    final ownsShared = !identical(existing, shared);
    if (ownsShared) {
      _activeModelDownloadCancel = shared;
    }

    Timer? pollTimer;
    void forwardCancel() {
      if (!shared.isCancelled) {
        shared.cancel();
      }
    }

    if (cancel != null) {
      if (cancel.isCancelled) {
        forwardCancel();
      } else if (cancel is SimpleCancelToken) {
        cancel.addListener(forwardCancel);
      } else {
        pollTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
          if (cancel.isCancelled) {
            forwardCancel();
            pollTimer?.cancel();
          }
        });
      }
    }

    try {
      await modelAssets.downloadAll(cancel: shared);
    } finally {
      pollTimer?.cancel();
      if (cancel is SimpleCancelToken) {
        cancel.removeListener(forwardCancel);
      }
      if (ownsShared && identical(_activeModelDownloadCancel, shared)) {
        _activeModelDownloadCancel = null;
      }
    }
  }

  @override
  Future<void> deleteModels() => modelAssets.deleteAll();

  @override
  Future<TranslateAvailability> languagePack(String from, String to) =>
      nativeBridge.availability(from, to);

  @override
  Future<bool> requestLanguagePack(String from, String to) =>
      nativeBridge.requestLanguagePack(from, to);

  @override
  Future<CacheUsage> cacheUsage() async {
    final patchBytes = await patchStore.totalBytes();
    return repository.cacheUsage(patchBytes: patchBytes);
  }

  @override
  Future<void> clearCache({String? gid}) async {
    if (gid == null) {
      await repository.deleteAll();
      await patchStore.deleteAll();
    } else {
      await repository.deleteGallery(gid);
      await patchStore.deleteGallery(gid);
    }
  }

  /// Shared geometry for the 560x280 settings typesetting preview card so the
  /// vector bubbles in [ImageTranslatePreviewCard] and [renderPreview] always
  /// use identical normalized coordinates and aspect ratio.
  static const int previewCanvasWidth = 560;
  static const int previewCanvasHeight = 280;
  static const Rect previewOvalBubbleRect = Rect.fromLTRB(
    0.50,
    0.08,
    0.90,
    0.84,
  );
  static const Rect previewOvalTextRect = Rect.fromLTRB(0.55, 0.16, 0.85, 0.76);
  static const Rect previewNarrationRect = Rect.fromLTRB(
    0.06,
    0.10,
    0.44,
    0.44,
  );
  // Generous horizontal padding (~6.5% extra margin per side) so the narration
  // caption sits comfortably inside the rounded frame.
  static const Rect previewNarrationInnerRect = Rect.fromLTRB(
    0.095,
    0.135,
    0.405,
    0.405,
  );
  static const Rect previewNarrationTextRect = Rect.fromLTRB(
    0.115,
    0.15,
    0.385,
    0.39,
  );

  static ({String dialogue, String narration}) _previewTextsForTargetLang(
    String targetLang,
  ) {
    final normalized = normalizeTranslateLanguageTag(targetLang);
    return switch (normalized) {
      'zh-Hant' => (dialogue: '今天天氣真不錯呢！', narration: '放學後的教室裡'),
      'en' => (dialogue: 'Nice weather today!', narration: 'After school'),
      'ko' => (dialogue: '오늘 날씨 정말 좋네!', narration: '방과 후 교실에서'),
      _ => (dialogue: '今天天气真不错呢！', narration: '放学后的教室里'),
    };
  }

  @override
  Future<PreviewRender> renderPreview({
    required String fontFamily,
    required String sourceId,
  }) async {
    final sampleText = _previewTextsForTargetLang(_settings.value.targetLang);
    final sampleBubbles = [
      BubbleLayoutInput(
        bubbleId: 'preview-0',
        order: 0,
        kind: BubbleKind.dialogue,
        textBox: previewOvalTextRect,
        bubbleBox: previewOvalBubbleRect,
        orientation: TextOrientation.vertical,
        sourceText: '今日もいい天気だね！',
        translatedText: sampleText.dialogue,
      ),
      BubbleLayoutInput(
        bubbleId: 'preview-1',
        order: 1,
        kind: BubbleKind.narration,
        textBox: previewNarrationTextRect,
        bubbleBox: previewNarrationInnerRect,
        orientation: TextOrientation.horizontal,
        sourceText: '放課後の教室にて',
        translatedText: sampleText.narration,
      ),
    ];

    final outputs = LayoutIsolateRunner.computePageLayoutSync(
      PageLayoutInput(
        imageWidth: previewCanvasWidth,
        imageHeight: previewCanvasHeight,
        bubbles: sampleBubbles,
        fontSizePolicy: _settings.value.fontSize,
        horizontalPolicy: _settings.value.horizontal,
        generatePatches: false,
      ),
    );

    final renders = <BubbleRender>[];
    for (var i = 0; i < outputs.length; i++) {
      final out = outputs[i];
      final sample = sampleBubbles[i];
      renders.add(
        BubbleRender(
          bubbleId: sample.bubbleId,
          order: sample.order,
          textBox: sample.textBox,
          text: sample.translatedText,
          sourceText: sample.sourceText,
          glyphs: out.glyphs,
          inkArgb: out.inkArgb,
          resultKey: '$sourceId:preview:-:${_settings.value.targetLang}',
          version: 0,
          versionCount: 1,
          overflowFallback: out.overflowFallback,
        ),
      );
    }
    return PreviewRender(renders, patchStore.rootDir);
  }

  /// Forwards OS memory pressure signals to unload in-memory models (R4).
  Future<void> onMemoryWarning() => modelAssets.onMemoryWarning();

  Future<void> dispose() async {
    _disposed = true;
    _prewarmGeneration++;
    _activePrewarms.keys.toList().forEach(cancelPrewarm);
    scheduler.lanes.dispose();
    await modelAssets.dispose();
    _settings.dispose();
  }
}
