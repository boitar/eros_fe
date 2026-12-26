import 'dart:convert';

import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:eros_fe/store/db/isar_helper.dart';
import 'package:eros_fe/store/hive/hive.dart';

import '../domain/annual_report_tag_rules.dart';
import '../models/annual_report_models.dart';
import 'annual_report_store.dart';
import 'entities/annual_report_entities.dart';

/// 本地数据源读取契约，便于单测注入替换 Isar / Hive / Profile。
abstract class LocalReportSource {
  Future<(int?, int?)> getHistoryTimeBounds();

  Future<List<GalleryProvider>> getHistoryInRange(int? startMs, int? endMs);

  Future<GalleryProvider?> getHistoryByGid(String gid);

  Map<String, GalleryCache> getAllCaches();

  List<GalleryProvider> getLocalFavorites();

  Future<List<GalleryTask>> getDownloadTasksInRange(int? startMs, int? endMs);

  Future<Map<String, String>> findTagTranslationsBatch(
    Iterable<(String namespace, String key)> pairs,
  );

  /// 批量查回本地词条的中文名与简介（供报告后置简介清洗与锐评回填）。
  Future<Map<String, ({String? name, String? intro})>> findTagInfoBatch(
    Iterable<(String namespace, String key)> pairs,
  );
}

/// 生产环境本地数据源实现：桥接 [IsarHelper]、[HiveHelper] 与 [Global.profile]。
class DefaultLocalReportSource implements LocalReportSource {
  DefaultLocalReportSource({
    IsarHelper? isarHelperOverride,
    HiveHelper? hiveHelperOverride,
    List<GalleryProvider> Function()? readLocalFavorites,
  })  : _isarHelper = isarHelperOverride ?? isarHelper,
        _hiveHelper = hiveHelperOverride ?? hiveHelper,
        _readLocalFavorites = readLocalFavorites ??
            (() => Global.profile.localFav.gallerys ?? const <GalleryProvider>[]);

  final IsarHelper _isarHelper;
  final HiveHelper _hiveHelper;
  final List<GalleryProvider> Function() _readLocalFavorites;

  @override
  Future<(int?, int?)> getHistoryTimeBounds() {
    return _isarHelper.getHistoryTimeBounds();
  }

  @override
  Future<List<GalleryProvider>> getHistoryInRange(int? startMs, int? endMs) {
    if (startMs != null && endMs != null) {
      return _isarHelper.getHistoryInRange(startMs, endMs);
    }
    return _isarHelper.getAllHistory();
  }

  @override
  Future<GalleryProvider?> getHistoryByGid(String gid) {
    return _isarHelper.getHistory(gid);
  }

  @override
  Map<String, GalleryCache> getAllCaches() {
    return _hiveHelper.getAllCaches();
  }

  @override
  List<GalleryProvider> getLocalFavorites() {
    return _readLocalFavorites();
  }

  @override
  Future<List<GalleryTask>> getDownloadTasksInRange(int? startMs, int? endMs) {
    if (startMs != null && endMs != null) {
      return _isarHelper.getGalleryTasksInRange(startMs, endMs);
    }
    return _isarHelper.findAllGalleryTasks();
  }

  @override
  Future<Map<String, String>> findTagTranslationsBatch(
    Iterable<(String namespace, String key)> pairs,
  ) {
    return _isarHelper.findTagTranslationsBatch(pairs);
  }

  @override
  Future<Map<String, ({String? name, String? intro})>> findTagInfoBatch(
    Iterable<(String namespace, String key)> pairs,
  ) {
    return _isarHelper.findTagInfoBatch(pairs);
  }
}

/// 将应用层模型转换为纯 Dart 聚合引擎输入 DTO 的辅助工具。
abstract final class AnnualReportInputMapper {
  static AnnualReportGalleryItem fromGalleryProvider(GalleryProvider provider) {
    final tags = <AnnualReportTagInput>[];
    final hasFullDetail =
        provider.tagGroup != null && provider.tagGroup!.isNotEmpty;

    if (hasFullDetail) {
      for (final group in provider.tagGroup!) {
        final groupNs =
            AnnualReportTagRules.normalizeNamespace(group.tagType ?? '');
        for (final tag in group.galleryTags) {
          final ns = tag.type.trim().isNotEmpty
              ? AnnualReportTagRules.normalizeNamespace(tag.type)
              : groupNs;
          final key = tag.title.trim();
          if (key.isEmpty) {
            continue;
          }
          tags.add(
            AnnualReportTagInput(
              namespace: ns,
              key: key,
              translatedName: tag.tagTranslat.trim().isNotEmpty
                  ? tag.tagTranslat.trim()
                  : null,
            ),
          );
        }
      }
    } else if (provider.tagsFromApi != null && provider.tagsFromApi!.isNotEmpty) {
      for (final raw in provider.tagsFromApi!) {
        final str = raw?.toString().trim() ?? '';
        final idx = str.indexOf(':');
        if (idx > 0) {
          final ns =
              AnnualReportTagRules.normalizeNamespace(str.substring(0, idx));
          final key = str.substring(idx + 1).trim();
          if (key.isNotEmpty) {
            tags.add(AnnualReportTagInput(namespace: ns, key: key));
          }
        }
      }
    } else if (provider.simpleTags != null && provider.simpleTags!.isNotEmpty) {
      tags.addAll(fromSimpleTags(provider.simpleTags!));
    }

    return AnnualReportGalleryItem(
      gid: provider.gid?.trim() ?? '',
      token: provider.token?.trim() ?? '',
      englishTitle: provider.englishTitle?.trim() ?? '',
      japaneseTitle: provider.japaneseTitle?.trim() ?? '',
      imgUrl: provider.imgUrl?.trim() ?? '',
      url: provider.url,
      category: provider.category?.trim() ?? '',
      language: provider.language?.trim() ?? '',
      translated: provider.translated?.trim() ?? '',
      filecount: int.tryParse(provider.filecount ?? '') ?? 0,
      filesize: provider.filesize ?? 0,
      rating: provider.rating ?? provider.ratingFallBack,
      lastViewTime: provider.lastViewTime,
      favcat: provider.favcat?.trim() ?? '',
      favTitle: provider.favTitle?.trim() ?? '',
      favNote: provider.favNote,
      favTime: provider.favTime,
      localFav: provider.localFav ?? false,
      localFavTime: provider.localFavTime,
      hasFullDetailTags: hasFullDetail,
      tags: List<AnnualReportTagInput>.unmodifiable(tags),
    );
  }

  static List<AnnualReportTagInput> fromSimpleTags(List<SimpleTag> simpleTags) {
    final result = <AnnualReportTagInput>[];
    for (final tag in simpleTags) {
      final rawText = tag.text?.trim() ?? '';
      if (rawText.isEmpty) {
        continue;
      }
      var ns = AnnualReportTagRules.normalizeNamespace(tag.namespace ?? '');
      var key = rawText;
      final colonIdx = rawText.indexOf(':');
      if (colonIdx > 0) {
        final rawPrefix = rawText.substring(0, colonIdx).trim();
        if (ns.isEmpty) {
          ns = AnnualReportTagRules.normalizeNamespace(rawPrefix);
        }
        key = rawText.substring(colonIdx + 1).trim();
      }
      if (key.isEmpty) {
        continue;
      }
      var trans = tag.translat?.trim();
      if (trans != null && trans.isNotEmpty) {
        final tColon = trans.indexOf(':');
        if (tColon > 0 && tColon <= 3) {
          trans = trans.substring(tColon + 1).trim();
        }
        if (trans.toLowerCase() == key.toLowerCase()) {
          trans = null;
        }
      }
      result.add(
        AnnualReportTagInput(
          namespace: ns,
          key: key,
          translatedName: trans,
        ),
      );
    }
    return result;
  }

  static List<AnnualReportTagInput> decodeSimpleTagsJson(String rawJson) {
    if (rawJson.isEmpty) {
      return const <AnnualReportTagInput>[];
    }
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! List) {
        return const <AnnualReportTagInput>[];
      }
      final simpleTags = decoded
          .whereType<Map>()
          .map((e) => SimpleTag.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false);
      return fromSimpleTags(simpleTags);
    } catch (_) {
      return const <AnnualReportTagInput>[];
    }
  }

  static AnnualReportCloudFavItem fromCloudFavoriteRecord(
    CloudFavoriteRecord record,
  ) {
    return AnnualReportCloudFavItem(
      gid: record.gid,
      token: record.token,
      title: record.title,
      imgUrl: record.imgUrl,
      category: record.category,
      filecount: record.filecount,
      rating: record.rating,
      favcat: record.favcat,
      favTitle: record.favTitle,
      favTime: record.favTime,
      favNote: record.favNote,
      postTime: record.postTime,
      tags: decodeSimpleTagsJson(record.simpleTagsJson),
    );
  }

  static AnnualReportCacheItem fromGalleryCache(
    String gid,
    GalleryCache cache,
  ) {
    return AnnualReportCacheItem(
      gid: gid,
      lastIndex: cache.lastIndex,
      time: cache.time,
    );
  }

  static AnnualReportDownloadItem fromGalleryTask(GalleryTask task) {
    return AnnualReportDownloadItem(
      gid: '${task.gid}',
      title: task.title,
      fileCount: task.fileCount,
      addTime: task.addTime,
      category: task.category,
    );
  }

  static AnnualReportSessionItem fromReadingSessionEvent(
    ReadingSessionEvent event,
  ) {
    return AnnualReportSessionItem(
      gid: event.gid,
      startTime: event.startTime,
      endTime: event.endTime,
      durationSec: event.durationSec,
      pagesRead: event.pagesRead,
      maxPageIndex: event.maxPageIndex,
      totalPages: event.totalPages,
      completed: event.completed,
    );
  }

  static AnnualReportSyncMetaSnapshot fromSyncMeta(AnnualReportSyncMeta meta) {
    return AnnualReportSyncMetaSnapshot(
      year: meta.year,
      headFavTime: meta.headFavTime,
      headGid: meta.headGid,
      resumeCursor: meta.resumeCursor,
      yearSealed: meta.yearSealed,
      lastSyncTime: meta.lastSyncTime,
      lastSyncedPages: meta.lastSyncedPages,
      favcatSummaries:
          AnnualReportFavcatSummary.decodeList(meta.favcatSummaryJson),
    );
  }

  /// 收集全部待批量查翻译的 `(namespace, key)` 对。
  static Set<(String, String)> collectTranslatableTagPairs({
    required Iterable<AnnualReportGalleryItem> galleries,
    required Iterable<AnnualReportCloudFavItem> cloudFavorites,
  }) {
    final pairs = <(String, String)>{};
    const namespaces = <String>{
      'artist',
      'group',
      'cosplayer',
      'parody',
      'character',
      'female',
      'male',
      'mixed',
      'other',
    };

    void addTags(List<AnnualReportTagInput> tags) {
      for (final tag in tags) {
        final ns = AnnualReportTagRules.normalizeNamespace(tag.namespace);
        final key = AnnualReportTagRules.normalizeTagKey(tag.key);
        if (key.isEmpty || !namespaces.contains(ns)) {
          continue;
        }
        pairs.add((ns, key));
      }
    }

    for (final g in galleries) {
      addTags(g.tags);
    }
    for (final f in cloudFavorites) {
      addTags(f.tags);
    }
    return pairs;
  }

  /// 默认用 [AnnualReportStore] 构造辅助（需要已初始化的 `isarHelper`）。
  static AnnualReportStore createDefaultStore() {
    return IsarAnnualReportStore(isarHelper.isar);
  }
}
