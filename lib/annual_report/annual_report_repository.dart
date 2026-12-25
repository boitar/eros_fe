import 'dart:isolate';

import 'package:dio/dio.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';

import 'data/annual_report_store.dart';
import 'data/cloud_favorite_sync_service.dart';
import 'data/entities/annual_report_entities.dart';
import 'data/local_report_source.dart';
import 'domain/annual_report_aggregator.dart';
import 'models/annual_report_models.dart';

/// 可选年份探测结果，供 UI 层渲染年份选择器。
class AvailableReportYears {
  const AvailableReportYears({
    required this.years,
    this.earliestHistoryMs,
    this.latestHistoryMs,
  });

  /// 按降序排列的年份列表（如 `[2026, 2025, 2024]`）。
  final List<int> years;
  final int? earliestHistoryMs;
  final int? latestHistoryMs;
}

/// 年度报告高层 Facade：串联本地数据源、云端收藏同步服务与 Isolate 聚合引擎。
class AnnualReportRepository {
  AnnualReportRepository({
    required this.localSource,
    required this.store,
    CloudFavoriteSyncService? syncService,
    DateTime Function()? clock,
    this.runInIsolate = true,
  })  : _syncService = syncService ?? CloudFavoriteSyncService(store: store),
        _clock = clock ?? DateTime.now;

  /// 使用应用默认全局 Isar / Hive / Dio 依赖构造的便捷工厂。
  factory AnnualReportRepository.createDefault() {
    final store = AnnualReportInputMapper.createDefaultStore();
    return AnnualReportRepository(
      localSource: DefaultLocalReportSource(),
      store: store,
      syncService: CloudFavoriteSyncService(store: store),
    );
  }

  final LocalReportSource localSource;
  final AnnualReportStore store;
  final CloudFavoriteSyncService _syncService;
  final DateTime Function() _clock;

  /// 生产默认在独立 `Isolate.run` 中运行重计算；测试中可按需切换或直接测 Isolate 路径。
  final bool runInIsolate;

  /// 计算指定年份（`year == null` 时返回 `(null, null)`）对应的本地时间闭开区间 `[startMs, endMs)`。
  static (int? startMs, int? endMs) resolveTimeRange(int? year) {
    if (year == null) {
      return (null, null);
    }
    final startMs = DateTime(year, 1, 1).millisecondsSinceEpoch;
    final endMs = DateTime(year + 1, 1, 1).millisecondsSinceEpoch;
    return (startMs, endMs);
  }

  /// 探测可供用户选择的年份列表（综合本地历史边界与已有云端收藏快照年份）。
  Future<AvailableReportYears> getAvailableYears({String? memberId}) async {
    final bounds = await localSource.getHistoryTimeBounds();
    final yearSet = <int>{};
    final nowYear = _clock().year;

    final earliest = bounds.$1;
    final latest = bounds.$2;
    if (earliest != null && latest != null) {
      final startYear = DateTime.fromMillisecondsSinceEpoch(earliest).year;
      final endYear = DateTime.fromMillisecondsSinceEpoch(latest).year;
      for (var y = startYear; y <= endYear; y++) {
        yearSet.add(y);
      }
    }

    if (memberId != null && memberId.trim().isNotEmpty) {
      final cloudRecords = await store.getAllCloudFavorites(memberId.trim());
      for (final rec in cloudRecords) {
        if (rec.favTime > 0) {
          yearSet.add(DateTime.fromMillisecondsSinceEpoch(rec.favTime).year);
        }
      }
    }

    if (yearSet.isEmpty) {
      yearSet.add(nowYear);
    }

    final sortedYears = yearSet.toList()..sort((a, b) => b.compareTo(a));
    return AvailableReportYears(
      years: List<int>.unmodifiable(sortedYears),
      earliestHistoryMs: earliest,
      latestHistoryMs: latest,
    );
  }

  /// 查询指定账号与年份的云端同步元数据（供 UI 展示上次同步时间、是否封存、是否有断点）。
  Future<AnnualReportSyncMetaSnapshot?> getSyncMeta({
    required String memberId,
    int? year,
  }) async {
    final trimmed = memberId.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final meta = await store.getSyncMeta(trimmed, year ?? 0);
    return meta == null ? null : AnnualReportInputMapper.fromSyncMeta(meta);
  }

  /// 触发云端收藏增量同步（透传至 [CloudFavoriteSyncService]）。
  Future<CloudFavoriteSyncResult> syncCloudFavorites({
    required String memberId,
    int? year,
    bool forceFullSync = false,
    int? maxPages,
    CancelToken? cancelToken,
    void Function(CloudFavoriteSyncProgress progress)? onProgress,
  }) {
    return _syncService.syncFavorites(
      memberId: memberId,
      year: year,
      forceFullSync: forceFullSync,
      maxPages: maxPages,
      cancelToken: cancelToken,
      onProgress: onProgress,
    );
  }

  /// 生成年度报告（支持纯离线与云端融合模式，聚合重计算默认在 `Isolate.run` 中执行）。
  Future<AnnualReportData> generateReport(AnnualReportConfig config) async {
    final (startMs, endMs) = resolveTimeRange(config.year);
    final boundsFuture = localSource.getHistoryTimeBounds();
    final historyFuture = localSource.getHistoryInRange(startMs, endMs);
    final downloadsFuture = config.includeDownloads
        ? localSource.getDownloadTasksInRange(startMs, endMs)
        : Future.value(const <GalleryTask>[]);
    final sessionsFuture = config.includeSessionTelemetry
        ? (startMs != null && endMs != null
            ? store.getReadingSessionsInRange(startMs, endMs)
            : store.getAllReadingSessions())
        : Future.value(const <ReadingSessionEvent>[]);

    final useCloud = config.mode == AnnualReportDataMode.cloudFused &&
        (config.memberId?.trim().isNotEmpty ?? false);
    final memberId = config.memberId?.trim() ?? '';

    final cloudFavsFuture = useCloud
        ? (startMs != null && endMs != null
            ? store.getCloudFavoritesInRange(memberId, startMs, endMs)
            : store.getAllCloudFavorites(memberId))
        : Future.value(const <CloudFavoriteRecord>[]);

    final syncMetaFuture = useCloud
        ? store.getSyncMeta(memberId, config.year ?? 0)
        : Future<AnnualReportSyncMeta?>.value(null);

    final bounds = await boundsFuture;
    final rawHistories = await historyFuture;
    final rawDownloads = await downloadsFuture;
    final rawSessions = await sessionsFuture;
    final rawCloudFavs = await cloudFavsFuture;
    final rawSyncMeta = await syncMetaFuture;

    // 读取本地阅读缓存与本地收藏
    final rawCaches = localSource.getAllCaches();
    final rawLocalFavs = config.includeLocalFavorites
        ? localSource.getLocalFavorites()
        : const <GalleryProvider>[];

    final historyItems = rawHistories
        .map(AnnualReportInputMapper.fromGalleryProvider)
        .toList(growable: false);
    final historyGids = historyItems.map((e) => e.gid).toSet();

    final cloudFavItems = rawCloudFavs
        .map(AnnualReportInputMapper.fromCloudFavoriteRecord)
        .toList(growable: false);

    // 为当年云端收藏 / 阅读会话中未落在当年历史里的 gid 做按需左连接补齐（严禁发网络请求）。
    final missingEnrichmentGids = <String>{
      for (final fav in cloudFavItems)
        if (fav.gid.isNotEmpty && !historyGids.contains(fav.gid)) fav.gid,
      for (final s in rawSessions)
        if (s.gid.isNotEmpty && !historyGids.contains(s.gid)) s.gid,
    };

    final enrichmentGalleries = <String, AnnualReportGalleryItem>{};
    for (final gid in missingEnrichmentGids) {
      final localHistory = await localSource.getHistoryByGid(gid);
      if (localHistory != null) {
        enrichmentGalleries[gid] =
            AnnualReportInputMapper.fromGalleryProvider(localHistory);
      }
    }

    // 批量查询中文标签翻译（避免逐条循环 await）。
    Map<String, String> tagTranslations = const <String, String>{};
    if (config.translateTags) {
      final pairs = AnnualReportInputMapper.collectTranslatableTagPairs(
        galleries: <AnnualReportGalleryItem>[
          ...historyItems,
          ...enrichmentGalleries.values,
        ],
        cloudFavorites: cloudFavItems,
      );
      if (pairs.isNotEmpty) {
        tagTranslations = await localSource.findTagTranslationsBatch(pairs);
      }
    }

    final cacheItems = <String, AnnualReportCacheItem>{
      for (final entry in rawCaches.entries)
        entry.key: AnnualReportInputMapper.fromGalleryCache(
          entry.key,
          entry.value,
        ),
    };

    final localFavItems = rawLocalFavs
        .map(AnnualReportInputMapper.fromGalleryProvider)
        .toList(growable: false);

    final downloadItems = rawDownloads
        .map(AnnualReportInputMapper.fromGalleryTask)
        .toList(growable: false);

    final sessionItems = rawSessions
        .map(AnnualReportInputMapper.fromReadingSessionEvent)
        .toList(growable: false);

    final syncMetaSnapshot = rawSyncMeta == null
        ? null
        : AnnualReportInputMapper.fromSyncMeta(rawSyncMeta);

    final input = AnnualReportAggregateInput(
      config: config,
      rangeStartMs: startMs,
      rangeEndMs: endMs,
      earliestHistoryMs: bounds.$1,
      latestHistoryMs: bounds.$2,
      historyItems: historyItems,
      enrichmentGalleries: enrichmentGalleries,
      galleryCaches: cacheItems,
      localFavorites: localFavItems,
      downloadTasks: downloadItems,
      cloudFavorites: cloudFavItems,
      cloudFavcatSummaries: syncMetaSnapshot?.favcatSummaries ??
          const <AnnualReportFavcatSummary>[],
      syncMeta: syncMetaSnapshot,
      readingSessions: sessionItems,
      tagTranslations: tagTranslations,
      generatedAtMs: _clock().millisecondsSinceEpoch,
    );

    if (runInIsolate) {
      return Isolate.run(() => AnnualReportAggregator.aggregate(input));
    }
    return AnnualReportAggregator.aggregate(input);
  }

  /// 清理指定账号的云端收藏同步快照与断点。
  Future<void> clearCloudSyncCache(String memberId, {int? year}) async {
    final trimmed = memberId.trim();
    if (trimmed.isEmpty) {
      return;
    }
    if (year == null) {
      await store.clearCloudFavorites(trimmed);
      await store.clearSyncMeta(trimmed);
    } else {
      await store.clearSyncMeta(trimmed, year: year);
    }
  }
}
