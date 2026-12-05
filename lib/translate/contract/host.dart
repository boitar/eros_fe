import 'package:flutter/foundation.dart';

import 'engine_ports.dart';
import 'models.dart';
import 'reader_translate_controller.dart';
import 'settings.dart';
import 'source.dart';

@immutable
class GalleryPrewarmRequest {
  const GalleryPrewarmRequest({
    required this.gid,
    required this.galleryLanguage,
    required this.firstImage,
  });
  final String gid;
  final String? galleryLanguage;
  final TranslateImageRef firstImage;
}

@immutable
class TranslateSourceDraft {
  const TranslateSourceDraft({
    required this.kind,
    required this.displayName,
    required this.endpoint,
    this.model,
    this.priceCnyPer1kTokens,
    this.confirmBeforeTranslate = true,
  });
  final TranslateSourceKind kind;
  final String displayName;
  final Uri endpoint;
  final String? model;
  final double? priceCnyPer1kTokens;
  final bool confirmBeforeTranslate;
}

@immutable
class SourceTestResult {
  const SourceTestResult({
    required this.ok,
    this.sample,
    this.translated,
    this.latency,
    this.failure,
  });
  final bool ok;
  final String? sample, translated;
  final Duration? latency;
  final TranslateFailure? failure;
}

@immutable
class CacheUsage {
  const CacheUsage(this.galleries, this.bytes);
  final int galleries, bytes;
}

@immutable
class PreviewRender {
  const PreviewRender(this.bubbles, this.patchesDir);
  final List<BubbleRender> bubbles;
  final String patchesDir;
}

abstract interface class ImageTranslateHost {
  ValueListenable<ImageTranslateSettings> get settings;
  Future<void> updateSettings(
    ImageTranslateSettings Function(ImageTranslateSettings) update,
  );
  bool shouldShowButton({String? galleryLanguage});
  ReaderTranslateController createReaderController(
    ReaderTranslateSession session,
  );

  /// 详情页预热：只有满足「本书记住开启」或「自动翻译 + 默认来源 autoAllowed」时才执行；
  /// 只做检测、识别、翻译，不排版；自费来源直接返回。
  Future<void> prewarmGallery(GalleryPrewarmRequest request);
  void cancelPrewarm(String gid);

  Future<List<SourceMenuEntry>> listSources();
  Future<void> reorderSources(List<String> ids);
  Future<TranslateSourceConfig> addCustomSource(
    TranslateSourceDraft draft, {
    required String apiKey,
  });
  Future<TranslateSourceConfig> updateCustomSource(
    String id,
    TranslateSourceDraft draft, {
    String? apiKey,
  });
  Future<void> removeCustomSource(String id);
  Future<SourceTestResult> testSource(
    TranslateSourceDraft draft, {
    String? apiKey,
    String? existingSourceId,
  });

  /// Local models are downloaded on demand.
  ValueListenable<ModelDownloadState> get modelState;
  Future<void> downloadModels({CancelToken? cancel});
  Future<void> deleteModels();
  Future<TranslateAvailability> languagePack(String from, String to);
  Future<bool> requestLanguagePack(String from, String to);
  Future<CacheUsage> cacheUsage();
  Future<void> clearCache({String? gid});
  Future<PreviewRender> renderPreview({
    required String fontFamily,
    required String sourceId,
  });
}
