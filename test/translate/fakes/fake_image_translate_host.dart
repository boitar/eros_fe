import 'package:eros_fe/translate/translate.dart';
import 'package:flutter/foundation.dart';

import 'fake_reader_translate_controller.dart';

/// In-memory fixtures for settings and reader tests. API keys are never kept,
/// even in the fake's call history.
class FakeImageTranslateHost implements ImageTranslateHost {
  FakeImageTranslateHost({
    ImageTranslateSettings initialSettings = const ImageTranslateSettings(),
    this.preview = const PreviewRender([], ''),
    this.sourceTestResult = const SourceTestResult(ok: true),
    this.readerFactory,
  }) : settings = ValueNotifier(initialSettings);

  @override
  final ValueNotifier<ImageTranslateSettings> settings;
  @override
  final ValueNotifier<ModelDownloadState> modelState = ValueNotifier(
    const ModelDownloadState(ModelPhase.notDownloaded),
  );
  final ReaderTranslateController Function(ReaderTranslateSession)?
  readerFactory;
  SourceTestResult sourceTestResult;
  PreviewRender preview;
  final calls = <(String, List<Object?>)>[];
  final packs = <(String, String), TranslateAvailability>{};
  final cacheBytesByGallery = <String, int>{};
  int _nextId = 1;

  @override
  Future<void> updateSettings(
    ImageTranslateSettings Function(ImageTranslateSettings) update,
  ) async {
    settings.value = update(settings.value);
  }

  @override
  bool shouldShowButton({String? galleryLanguage}) =>
      settings.value.showButton ||
      (galleryLanguage != null && galleryLanguage != settings.value.targetLang);

  List<SourceMenuEntry> get _sources {
    final byId = {
      for (final entry in fakeBuiltinSources) entry.config.id: entry,
      for (final source in settings.value.customSources)
        source.id: SourceMenuEntry(source, SourcePageStatus.notYet),
    };
    return [
      for (final id in {...settings.value.sourceOrder, ...byId.keys})
        if (byId[id] case final entry?) entry,
    ];
  }

  @override
  ReaderTranslateController createReaderController(
    ReaderTranslateSession session,
  ) {
    calls.add(('createReaderController', [session]));
    final sources = _sources;
    return readerFactory?.call(session) ??
        FakeReaderTranslateController(
          initial: ReaderTranslateSnapshot(
            available: shouldShowButton(
              galleryLanguage: session.galleryLanguage,
            ),
            enabled: false,
            activeSourceId: sources.first.config.id,
            currentSers: session.images.fileCount == 0
                ? const []
                : session.images.groupOf(1),
            currentProgress: 0,
            sources: sources,
            modelState: modelState.value,
          ),
        );
  }

  @override
  Future<void> prewarmGallery(GalleryPrewarmRequest request) async =>
      calls.add(('prewarmGallery', [request]));
  @override
  void cancelPrewarm(String gid) => calls.add(('cancelPrewarm', [gid]));
  @override
  Future<List<SourceMenuEntry>> listSources() async => _sources;
  @override
  Future<void> reorderSources(List<String> ids) => updateSettings(
    (old) => old.copyWith(sourceOrder: List.unmodifiable(ids)),
  );

  @override
  Future<TranslateSourceConfig> addCustomSource(
    TranslateSourceDraft draft, {
    required String apiKey,
  }) async {
    final used = _sources.map((entry) => entry.config.id).toSet();
    String id;
    do {
      id = 'custom:fake-${_nextId++}';
    } while (used.contains(id));
    final source = TranslateSourceConfig(
      id: id,
      kind: draft.kind,
      displayName: draft.displayName,
      builtin: false,
      cost: TranslateCostTier.paid,
      endpoint: draft.endpoint,
      model: draft.model,
      priceCnyPer1kTokens: draft.priceCnyPer1kTokens,
      confirmBeforeTranslate: draft.confirmBeforeTranslate,
      secretRef: apiKey.isEmpty ? null : id,
    );
    await updateSettings(
      (old) => old.copyWith(
        customSources: [...old.customSources, source],
        sourceOrder: [...old.sourceOrder, id],
      ),
    );
    return source;
  }

  @override
  Future<TranslateSourceConfig> updateCustomSource(
    String id,
    TranslateSourceDraft draft, {
    String? apiKey,
  }) async {
    calls.add((
      'updateCustomSource',
      [id, draft, apiKey != null && apiKey.isNotEmpty],
    ));
    final idx = settings.value.customSources.indexWhere((s) => s.id == id);
    if (idx < 0) {
      throw StateError('Custom source $id not found');
    }
    final existing = settings.value.customSources[idx];
    final updated = existing.copyWith(
      kind: draft.kind,
      displayName: draft.displayName,
      endpoint: draft.endpoint,
      model: draft.model,
      priceCnyPer1kTokens: draft.priceCnyPer1kTokens,
      confirmBeforeTranslate: draft.confirmBeforeTranslate,
      secretRef: (apiKey != null && apiKey.trim().isNotEmpty)
          ? (existing.secretRef ?? 'custom:$id')
          : existing.secretRef,
    );
    await updateSettings((old) {
      final next = List<TranslateSourceConfig>.of(old.customSources);
      next[idx] = updated;
      return old.copyWith(customSources: next);
    });
    return updated;
  }

  @override
  Future<void> removeCustomSource(String id) async {
    if (fakeBuiltinSources.any((entry) => entry.config.id == id)) {
      throw StateError('Cannot remove built-in source $id');
    }
    await updateSettings(
      (old) => old.copyWith(
        customSources: old.customSources
            .where((source) => source.id != id)
            .toList(),
        sourceOrder: old.sourceOrder
            .where((sourceId) => sourceId != id)
            .toList(),
      ),
    );
  }

  @override
  Future<SourceTestResult> testSource(
    TranslateSourceDraft draft, {
    String? apiKey,
    String? existingSourceId,
  }) async {
    calls.add(('testSource', [draft, existingSourceId]));
    return sourceTestResult;
  }

  @override
  Future<void> downloadModels({CancelToken? cancel}) async {
    if (cancel?.isCancelled == true) {
      throw const TranslateCancelled();
    }
    modelState.value = const ModelDownloadState(ModelPhase.downloading);
    if (cancel?.isCancelled == true) {
      modelState.value = const ModelDownloadState(ModelPhase.notDownloaded);
      throw const TranslateCancelled();
    }
    modelState.value = const ModelDownloadState(ModelPhase.ready);
  }

  @override
  Future<void> deleteModels() async {
    modelState.value = const ModelDownloadState(ModelPhase.notDownloaded);
  }

  @override
  Future<TranslateAvailability> languagePack(String from, String to) async =>
      packs[(from, to)] ??
      const TranslateAvailability(
        TranslateAvailabilityStatus.needsLanguagePack,
      );
  @override
  Future<bool> requestLanguagePack(String from, String to) async {
    packs[(from, to)] = const TranslateAvailability(
      TranslateAvailabilityStatus.ready,
    );
    return true;
  }

  @override
  Future<CacheUsage> cacheUsage() async => CacheUsage(
    cacheBytesByGallery.length,
    cacheBytesByGallery.values.fold<int>(0, (sum, bytes) => sum + bytes),
  );
  @override
  Future<void> clearCache({String? gid}) async {
    if (gid == null) {
      cacheBytesByGallery.clear();
    } else {
      cacheBytesByGallery.remove(gid);
    }
  }

  @override
  Future<PreviewRender> renderPreview({
    required String fontFamily,
    required String sourceId,
  }) async {
    calls.add(('renderPreview', [fontFamily, sourceId]));
    return preview;
  }

  void dispose() {
    settings.dispose();
    modelState.dispose();
  }
}
