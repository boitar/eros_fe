import 'dart:isolate';

import 'package:dio/dio.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';

import 'data/annual_report_store.dart';
import 'data/cloud_favorite_sync_service.dart';
import 'data/entities/annual_report_entities.dart';
import 'data/local_report_source.dart';
import 'domain/annual_report_aggregator.dart';
import 'domain/annual_report_commentary.dart';
import 'domain/annual_report_tag_rules.dart';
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

  /// 极轻量本地种子预览抽样：从本机历史与本地收藏中快速抽样最多 [limit] 条带封面与非噪声标签的预览，
  /// 确保「弹射世界」等待台在 0% 阶段即可立刻落首批真实球。
  Future<List<CloudFavoritePreviewItem>> loadPinballSeedPreviews(
    int year, {
    int limit = 10,
  }) async {
    if (limit <= 0) {
      return const <CloudFavoritePreviewItem>[];
    }
    final (startMs, endMs) = resolveTimeRange(year);
    final candidates = <GalleryProvider>[];
    final seenGids = <String>{};

    void appendUnique(Iterable<GalleryProvider> source) {
      for (final item in source) {
        final gid = item.gid?.trim() ?? '';
        if (gid.isEmpty || !seenGids.add(gid)) {
          continue;
        }
        candidates.add(item);
      }
    }

    // 优先使用目标年份本地历史，再补充本地收藏；若仍不足则回退最近全量历史。
    appendUnique(await localSource.getHistoryInRange(startMs, endMs));
    appendUnique(localSource.getLocalFavorites());
    if (candidates.length < limit) {
      appendUnique(await localSource.getHistoryInRange(null, null));
    }

    final withCoverAndTags = <_SeedCandidate>[];
    final withCoverOnly = <_SeedCandidate>[];

    for (final provider in candidates) {
      final imgUrl = provider.imgUrl?.trim() ?? '';
      if (imgUrl.isEmpty) {
        continue;
      }
      final mapped = AnnualReportInputMapper.fromGalleryProvider(provider);
      final title = mapped.displayTitle;
      if (title.isEmpty) {
        continue;
      }
      final eligibleTags = mapped.tags
          .where((t) => AnnualReportTagRules.isPreviewEligibleTag(t.namespace, t.key))
          .toList(growable: false);
      final entry = _SeedCandidate(
        gid: mapped.gid,
        title: title,
        imgUrl: imgUrl,
        category: mapped.category.isEmpty ? null : mapped.category,
        favcat: int.tryParse(mapped.favcat),
        tags: eligibleTags,
      );
      if (eligibleTags.isNotEmpty) {
        withCoverAndTags.add(entry);
      } else {
        withCoverOnly.add(entry);
      }
      if (withCoverAndTags.length >= limit) {
        break;
      }
    }

    final selected = <_SeedCandidate>[
      ...withCoverAndTags.take(limit),
      if (withCoverAndTags.length < limit)
        ...withCoverOnly.take(limit - withCoverAndTags.length),
    ];
    if (selected.isEmpty) {
      return const <CloudFavoritePreviewItem>[];
    }

    final pairs = <(String, String)>{};
    for (final item in selected) {
      for (final t in item.tags.take(6)) {
        final ns = AnnualReportTagRules.normalizeNamespace(t.namespace);
        final key = AnnualReportTagRules.normalizeTagKey(t.key);
        if (ns.isNotEmpty && key.isNotEmpty) {
          pairs.add((ns, key));
        }
      }
    }
    final translations = pairs.isNotEmpty
        ? await localSource.findTagTranslationsBatch(pairs)
        : const <String, String>{};

    return List<CloudFavoritePreviewItem>.unmodifiable(
      selected.map(
        (item) => CloudFavoritePreviewItem(
          gid: item.gid,
          title: item.title,
          imgUrl: item.imgUrl,
          category: item.category,
          favcat: item.favcat,
          previewTags: AnnualReportTagRules.extractPreviewTags(
            item.tags.map(
              (t) => (
                namespace: t.namespace,
                key: t.key,
                translated: t.translatedName,
              ),
            ),
            translations: translations,
          ),
        ),
      ),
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

    final baseReport = runInIsolate
        ? await Isolate.run(() => AnnualReportAggregator.aggregate(input))
        : AnnualReportAggregator.aggregate(input);

    return _enrichReportWithTagIntrosAndCommentary(baseReport);
  }

  /// 仅针对最终排出的头部画师/社团/原作/角色/XP 标签与对比洞察命中项（约 25–40 个词条）
  /// 做一次批量 `findTagInfoBatch` 查询，清洗 `intro` 并回填离线锐评。
  Future<AnnualReportData> _enrichReportWithTagIntrosAndCommentary(
    AnnualReportData report,
  ) async {
    final pairs = <(String, String)>{};

    String creatorLookupNs(CreatorRankItem item) {
      final explicit =
          AnnualReportTagRules.normalizeNamespace(item.namespace ?? '');
      if (explicit.isNotEmpty) {
        return explicit;
      }
      return switch (item.role) {
        'group' => 'group',
        'cosplayer' => 'cosplayer',
        _ => 'artist',
      };
    }

    void addPair(String ns, String key) {
      final normNs = AnnualReportTagRules.normalizeNamespace(ns);
      final normKey = AnnualReportTagRules.normalizeTagKey(key);
      if (normNs.isNotEmpty && normKey.isNotEmpty) {
        pairs.add((normNs, normKey));
      }
    }

    for (final c in report.topCreators) {
      addPair(creatorLookupNs(c), c.canonicalKey);
    }
    for (final t in report.topParodies) {
      addPair(t.namespace, t.key);
    }
    for (final t in report.topCharacters) {
      addPair(t.namespace, t.key);
    }
    for (final t in report.topXpTags) {
      addPair(t.namespace, t.key);
    }
    final fatal = report.xpContrastInsights.fatalSwitchTag;
    if (fatal != null) {
      addPair(fatal.namespace, fatal.key);
    }
    final secret = report.xpContrastInsights.secretCravingTag;
    if (secret != null) {
      addPair(secret.namespace, secret.key);
    }
    for (final t in report.xpContrastInsights.topFatalSwitches) {
      addPair(t.namespace, t.key);
    }
    for (final t in report.xpContrastInsights.topSecretCravings) {
      addPair(t.namespace, t.key);
    }

    final infoMap = pairs.isNotEmpty
        ? await localSource.findTagInfoBatch(pairs)
        : const <String, ({String? name, String? intro})>{};

    String? resolveIntro(String ns, String key) {
      final normNs = AnnualReportTagRules.normalizeNamespace(ns);
      final normKey = AnnualReportTagRules.normalizeTagKey(key);
      final hit = infoMap['$normNs:$normKey'];
      return cleanTagIntro(hit?.intro);
    }

    final enrichedCreators = report.topCreators
        .map((item) {
          final ns = creatorLookupNs(item);
          final intro = resolveIntro(ns, item.canonicalKey);
          final rep = item.representative;
          final singleCompletionRate =
              (item.readCount == 1 && rep != null && rep.completed) ? 1.0 : null;
          final notes = buildCreatorCommentary(
            name: item.name,
            role: item.role,
            readCount: item.readCount,
            favCount: item.favCount,
            totalCount: item.totalCount,
            completionRate: singleCompletionRate,
            representativeSessionCount: rep?.sessionCount,
            representativeDurationSec: rep?.totalDurationSec,
            intro: intro,
          );
          return item.copyWith(
            intro: intro,
            commentary: notes.commentary,
            safeCommentary: notes.safeCommentary,
          );
        })
        .toList(growable: false);

    TagRankItem enrichEntityTag(TagRankItem item) {
      final intro = resolveIntro(item.namespace, item.key);
      final rep = item.representative;
      final singleCompletionRate =
          (item.readCount == 1 && rep != null && rep.completed) ? 1.0 : null;
      final notes = buildCreatorCommentary(
        name: item.translatedName.isNotEmpty ? item.translatedName : item.key,
        role: item.namespace,
        readCount: item.readCount,
        favCount: item.favCount,
        totalCount: item.totalCount,
        completionRate: singleCompletionRate,
        representativeSessionCount: rep?.sessionCount,
        representativeDurationSec: rep?.totalDurationSec,
        intro: intro,
      );
      return item.copyWith(
        intro: intro,
        commentary: notes.commentary,
        safeCommentary: notes.safeCommentary,
      );
    }

    TagRankItem enrichXpTag(
      TagRankItem item, {
      required bool isFatal,
      required bool isSecret,
    }) {
      final intro = resolveIntro(item.namespace, item.key);
      final notes = buildTagCommentary(
        label: item.translatedName.isNotEmpty ? item.translatedName : item.key,
        namespace: item.namespace,
        readCount: item.readCount,
        favCount: item.favCount,
        favConversionRate: item.favConversionRate,
        isFatalSwitch: isFatal,
        isSecretCraving: isSecret,
        intro: intro,
      );
      return item.copyWith(
        intro: intro,
        commentary: notes.commentary,
        safeCommentary: notes.safeCommentary,
      );
    }

    final fatalKeys = {
      if (fatal != null) '${fatal.namespace}:${fatal.key}',
      for (final t in report.xpContrastInsights.topFatalSwitches)
        '${t.namespace}:${t.key}',
    };
    final secretKeys = {
      if (secret != null) '${secret.namespace}:${secret.key}',
      for (final t in report.xpContrastInsights.topSecretCravings)
        '${t.namespace}:${t.key}',
    };

    final enrichedParodies =
        report.topParodies.map(enrichEntityTag).toList(growable: false);
    final enrichedCharacters =
        report.topCharacters.map(enrichEntityTag).toList(growable: false);
    final enrichedXpTags = report.topXpTags
        .map(
          (item) => enrichXpTag(
            item,
            isFatal: fatalKeys.contains('${item.namespace}:${item.key}'),
            isSecret: secretKeys.contains('${item.namespace}:${item.key}'),
          ),
        )
        .toList(growable: false);

    final enrichedTopFatal = report.xpContrastInsights.topFatalSwitches
        .map((item) => enrichXpTag(item, isFatal: true, isSecret: false))
        .toList(growable: false);
    final enrichedTopSecret = report.xpContrastInsights.topSecretCravings
        .map((item) => enrichXpTag(item, isFatal: false, isSecret: true))
        .toList(growable: false);

    final enrichedInsights = report.xpContrastInsights.copyWith(
      fatalSwitchTag: enrichedTopFatal.firstOrNull ??
          (fatal == null
              ? null
              : enrichXpTag(fatal, isFatal: true, isSecret: false)),
      secretCravingTag: enrichedTopSecret.firstOrNull ??
          (secret == null
              ? null
              : enrichXpTag(secret, isFatal: false, isSecret: true)),
      topFatalSwitches: List<TagRankItem>.unmodifiable(enrichedTopFatal),
      topSecretCravings: List<TagRankItem>.unmodifiable(enrichedTopSecret),
    );

    return report.copyWith(
      topCreators: List<CreatorRankItem>.unmodifiable(enrichedCreators),
      topParodies: List<TagRankItem>.unmodifiable(enrichedParodies),
      topCharacters: List<TagRankItem>.unmodifiable(enrichedCharacters),
      topXpTags: List<TagRankItem>.unmodifiable(enrichedXpTags),
      xpContrastInsights: enrichedInsights,
    );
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

class _SeedCandidate {
  const _SeedCandidate({
    required this.gid,
    required this.title,
    required this.imgUrl,
    required this.category,
    required this.favcat,
    required this.tags,
  });

  final String gid;
  final String title;
  final String imgUrl;
  final String? category;
  final int? favcat;
  final List<AnnualReportTagInput> tags;
}
