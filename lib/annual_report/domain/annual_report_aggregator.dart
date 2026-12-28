import 'dart:math' as math;

import 'package:eros_fe/utils/gallery_title.dart';

import '../models/annual_report_models.dart';
import 'annual_report_commentary.dart';
import 'annual_report_tag_rules.dart';
import 'annual_report_title_generator.dart';

/// 纯 Dart 年度报告聚合引擎。
///
/// 完全不依赖 Flutter Widgets / GetX / Isar，可直接放入 `Isolate.run` 执行。
abstract final class AnnualReportAggregator {
  static const int defaultTopLimit = 20;
  static const int xpContrastPoolLimit = 30;

  /// 同一画廊相邻阅读会话在此间隔（30 分钟）内自动合并为单次完整阅读，避免锁屏/切后台虚计重刷。
  static const int sessionMergeGapMs = 30 * 60 * 1000;

  /// 顶层同步入口（便于作为 `Isolate.run(() => AnnualReportAggregator.aggregate(input))` 目标）。
  static AnnualReportData aggregate(AnnualReportAggregateInput input) {
    final config = input.config;
    final useCloud = config.mode == AnnualReportDataMode.cloudFused;

    // 1) 构建本地历史索引（用于阅读统计及云端收藏左连接补齐元数据）。
    final historyByGid = <String, AnnualReportGalleryItem>{};
    for (final item in input.historyItems) {
      if (item.gid.isNotEmpty) {
        historyByGid[item.gid] = item;
      }
    }
    final enrichmentByGid = <String, AnnualReportGalleryItem>{
      ...input.enrichmentGalleries,
      ...historyByGid,
    };

    // 2) Phase 3 阅读会话按 gid 执行 30 分钟窗口合并后再汇总（有数据时启用）。
    final rawSessions = config.includeSessionTelemetry
        ? input.readingSessions
        : const <AnnualReportSessionItem>[];
    final sessions = _mergeReadingSessions(rawSessions);
    final sessionsByGid = <String, List<AnnualReportSessionItem>>{};
    for (final session in sessions) {
      if (session.gid.isEmpty) {
        continue;
      }
      sessionsByGid
          .putIfAbsent(session.gid, () => <AnnualReportSessionItem>[])
          .add(session);
    }

    // 3) 融合云端收藏记录（左连接本地 ViewHistory 补齐 tagGroup / 画师 / 语言 / 体积）。
    final fusedCloudFavs = useCloud
        ? input.cloudFavorites
            .map((fav) => _fuseCloudFavorite(fav, enrichmentByGid[fav.gid]))
            .toList(growable: false)
        : const <_FusedCloudFav>[];
    final cloudFavGidSet = fusedCloudFavs.map((e) => e.gid).toSet();
    final cloudOnlyFavs = useCloud
        ? fusedCloudFavs
            .where((fav) =>
                fav.gid.isNotEmpty && !historyByGid.containsKey(fav.gid))
            .toList(growable: false)
        : const <_FusedCloudFav>[];
    final downloadedGidSet = input.config.includeDownloads
        ? input.downloadTasks
            .map((t) => t.gid.trim())
            .where((g) => g.isNotEmpty)
            .toSet()
        : const <String>{};

    // 为每部参与统计的画廊预构建投入度画像，供创作者 / 原作 / 角色 / 标签智能选代表作。
    final engagementProfiles = _buildEngagementProfiles(
      historyItems: input.historyItems,
      fusedCloudFavs: fusedCloudFavs,
      galleryCaches: input.galleryCaches,
      sessionsByGid: sessionsByGid,
      cloudFavGidSet: cloudFavGidSet,
      downloadedGidSet: downloadedGidSet,
    );

    // 4) 年度阅读总览 & 12 个月 / 24 小时分布（跨设备云端足迹双层融合）。
    final monthlyBrowsed = List<int>.filled(12, 0);
    final monthlyCloudFav = List<int>.filled(12, 0);
    final monthlyEstimatedPages = List<int>.filled(12, 0);
    final browsedGidsByMonth = List<Set<String>>.generate(
      12,
      (_) => <String>{},
      growable: false,
    );
    final cloudFavGidsByMonth = List<Set<String>>.generate(
      12,
      (_) => <String>{},
      growable: false,
    );
    final hourCounts = List<int>.filled(24, 0);
    final dailyReadCounts = <String, _DailyCounter>{};

    int actuallyOpened = 0;
    int estimatedPagesRead = 0;
    int completedCount = 0;
    int openedWithKnownPages = 0;
    int knownPageGalleryCount = 0;
    int sumKnownPages = 0;
    int totalFileSizeBytes = 0;

    GalleryHighlight? thickestGallery;
    GalleryHighlight? highestRatedGallery;
    GalleryHighlight? firstGalleryOfYear;
    GalleryHighlight? lastGalleryOfYear;

    int historyFavoritedCount = 0;

    for (final item in input.historyItems) {
      final cache = input.galleryCaches[item.gid];
      final itemSessions =
          sessionsByGid[item.gid] ?? const <AnnualReportSessionItem>[];
      final hasCacheProgress =
          cache != null && cache.lastIndex != null && cache.lastIndex! >= 0;
      final hasSession = itemSessions.isNotEmpty;

      if (item.filecount > 0) {
        knownPageGalleryCount += 1;
        sumKnownPages += item.filecount;
      }
      if (item.filesize > 0) {
        totalFileSizeBytes += item.filesize;
      }

      int itemEstimatedPages = 0;
      if (hasCacheProgress || hasSession) {
        actuallyOpened += 1;
        int cachePages = 0;
        if (hasCacheProgress) {
          final rawPages = cache.lastIndex! + 1;
          cachePages = item.filecount > 0
              ? math.min(rawPages, item.filecount)
              : rawPages;
        }
        int sessionPages = 0;
        bool sessionCompleted = false;
        for (final s in itemSessions) {
          sessionPages += s.pagesRead;
          if (s.completed) {
            sessionCompleted = true;
          }
        }
        itemEstimatedPages = math.max(cachePages, sessionPages);
        estimatedPagesRead += itemEstimatedPages;

        final resolvedTotal = item.filecount > 0
            ? item.filecount
            : itemSessions.fold<int>(
                0,
                (prev, s) => math.max(prev, s.totalPages),
              );
        if (resolvedTotal > 0) {
          openedWithKnownPages += 1;
          final cacheCompleted =
              hasCacheProgress && (cache.lastIndex! + 1 >= resolvedTotal);
          if (sessionCompleted || cacheCompleted) {
            completedCount += 1;
          }
        }
      }

      if (_isHistoryFavorited(item, cloudFavGidSet)) {
        historyFavoritedCount += 1;
      }

      // 最厚画廊
      if (item.filecount > 0) {
        if (thickestGallery == null ||
            item.filecount > thickestGallery.filecount ||
            (item.filecount == thickestGallery.filecount &&
                (item.lastViewTime ?? 0) > (thickestGallery.timestampMs ?? 0))) {
          thickestGallery = _highlightFromGallery(item);
        }
      }

      // 最高评分画廊
      final rating = item.rating;
      if (rating != null && rating > 0) {
        if (highestRatedGallery == null ||
            rating > (highestRatedGallery.rating ?? 0) ||
            (rating == highestRatedGallery.rating &&
                item.filecount > highestRatedGallery.filecount)) {
          highestRatedGallery = _highlightFromGallery(item);
        }
      }

      // 时间维度分布与年初首本/年末收官本
      final ts = item.lastViewTime;
      if (ts != null && ts > 0) {
        final dt = DateTime.fromMillisecondsSinceEpoch(ts);
        final monthIdx = dt.month - 1;
        monthlyBrowsed[monthIdx] += 1;
        if (item.gid.isNotEmpty) {
          browsedGidsByMonth[monthIdx].add(item.gid);
        }
        monthlyEstimatedPages[monthIdx] += itemEstimatedPages;
        hourCounts[dt.hour] += 1;
        final dateKey = _formatDateKey(dt);
        dailyReadCounts
            .putIfAbsent(
              dateKey,
              () => _DailyCounter(dt.year, dt.month, dt.day),
            )
            .count += 1;

        if (firstGalleryOfYear == null ||
            ts < (firstGalleryOfYear.timestampMs ?? 1 << 62)) {
          firstGalleryOfYear = _highlightFromGallery(item);
        }
        if (lastGalleryOfYear == null ||
            ts > (lastGalleryOfYear.timestampMs ?? 0)) {
          lastGalleryOfYear = _highlightFromGallery(item);
        }
      }
    }

    // 跨设备云端收藏足迹融入总览（仅补齐页数/最厚/最高分/午夜雷达/最狠单日，不虚标翻开/完读/体积）。
    for (final fav in cloudOnlyFavs) {
      if (fav.filecount > 0) {
        knownPageGalleryCount += 1;
        sumKnownPages += fav.filecount;
        if (thickestGallery == null ||
            fav.filecount > thickestGallery.filecount ||
            (fav.filecount == thickestGallery.filecount &&
                fav.favTime > (thickestGallery.timestampMs ?? 0))) {
          thickestGallery = fav.highlight;
        }
      }
      final rating = fav.rating;
      if (rating != null && rating > 0) {
        if (highestRatedGallery == null ||
            rating > (highestRatedGallery.rating ?? 0) ||
            (rating == highestRatedGallery.rating &&
                fav.filecount > highestRatedGallery.filecount)) {
          highestRatedGallery = fav.highlight;
        }
      }
      if (fav.favTime > 0) {
        final dt = DateTime.fromMillisecondsSinceEpoch(fav.favTime);
        hourCounts[dt.hour] += 1;
        final dateKey = _formatDateKey(dt);
        dailyReadCounts
            .putIfAbsent(
              dateKey,
              () => _DailyCounter(dt.year, dt.month, dt.day),
            )
            .count += 1;
      }
    }

    // 云端收藏 12 个月分布 & 年初首本 / 年末收官本（全量 fusedCloudFavs 参与边界校准）。
    for (final fav in fusedCloudFavs) {
      if (fav.favTime > 0) {
        final dt = DateTime.fromMillisecondsSinceEpoch(fav.favTime);
        final monthIdx = dt.month - 1;
        monthlyCloudFav[monthIdx] += 1;
        if (fav.gid.isNotEmpty) {
          cloudFavGidsByMonth[monthIdx].add(fav.gid);
        }
        if (firstGalleryOfYear == null ||
            fav.favTime < (firstGalleryOfYear.timestampMs ?? 1 << 62)) {
          firstGalleryOfYear = fav.highlight;
        }
        if (lastGalleryOfYear == null ||
            fav.favTime > (lastGalleryOfYear.timestampMs ?? 0)) {
          lastGalleryOfYear = fav.highlight;
        }
      }
    }

    final monthlyCloudOnly = List<int>.generate(
      12,
      (m) => cloudFavGidsByMonth[m].difference(browsedGidsByMonth[m]).length,
      growable: false,
    );

    // 如果离线历史和云端收藏都没有小时记录但有阅读会话，补充作息统计
    if (hourCounts.every((c) => c == 0) && sessions.isNotEmpty) {
      for (final s in sessions) {
        if (s.startTime > 0) {
          final dt = DateTime.fromMillisecondsSinceEpoch(s.startTime);
          hourCounts[dt.hour] += 1;
        }
      }
    }

    final overview = AnnualReportOverview(
      totalBrowsed: input.historyItems.length + cloudOnlyFavs.length,
      cloudOnlyFootprintCount: cloudOnlyFavs.length,
      actuallyOpened: actuallyOpened,
      estimatedPagesRead: estimatedPagesRead,
      completedCount: completedCount,
      completionRate: openedWithKnownPages > 0
          ? completedCount / openedWithKnownPages
          : 0.0,
      averagePages: knownPageGalleryCount > 0
          ? sumKnownPages / knownPageGalleryCount
          : 0.0,
      totalFileSizeBytes: totalFileSizeBytes,
      thickestGallery: thickestGallery,
      highestRatedGallery: highestRatedGallery,
      firstGalleryOfYear: firstGalleryOfYear,
      lastGalleryOfYear: lastGalleryOfYear,
    );

    final monthlyStats = _buildMonthlyStats(
      monthlyBrowsed: monthlyBrowsed,
      monthlyCloudFav: monthlyCloudFav,
      monthlyCloudOnly: monthlyCloudOnly,
      monthlyEstimatedPages: monthlyEstimatedPages,
      dailyReadCounts: dailyReadCounts,
    );

    final hourlyStats = _buildHourlyStats(hourCounts);

    // 5) 分类占比 & 语言占比（融合跨设备云端足迹与本机浏览，消除“看过 < 收藏”倒挂）。
    final favRecordsByGid = <String, _ComparableGalleryMeta>{};
    if (useCloud) {
      for (final e in fusedCloudFavs) {
        if (e.gid.isEmpty) {
          continue;
        }
        favRecordsByGid[e.gid] = _ComparableGalleryMeta(
          gid: e.gid,
          category: e.category,
          language: e.language,
          tags: e.tags,
          englishTitle: e.englishTitle,
          japaneseTitle: e.japaneseTitle,
          highlight: e.highlight,
          isLocalHistory: false,
        );
      }
    }
    for (final e in input.historyItems) {
      if (e.gid.isEmpty || !_isHistoryFavorited(e, cloudFavGidSet)) {
        continue;
      }
      favRecordsByGid.putIfAbsent(
        e.gid,
        () => _ComparableGalleryMeta(
          gid: e.gid,
          category: e.category,
          language: _resolveLanguageForGallery(e),
          tags: e.tags,
          englishTitle: e.englishTitle,
          japaneseTitle: e.japaneseTitle,
          highlight: _highlightFromGallery(e),
          isLocalHistory: true,
        ),
      );
    }
    final favRecordsForComparison =
        favRecordsByGid.values.toList(growable: false);

    final unifiedReadRecordsByGid = <String, _ComparableGalleryMeta>{};
    final unifiedReadRecordsList = <_ComparableGalleryMeta>[];
    for (final e in input.historyItems) {
      final meta = _ComparableGalleryMeta(
        gid: e.gid,
        category: e.category,
        language: _resolveLanguageForGallery(e),
        tags: e.tags,
        englishTitle: e.englishTitle,
        japaneseTitle: e.japaneseTitle,
        highlight: _highlightFromGallery(e),
        isLocalHistory: true,
      );
      if (e.gid.isEmpty) {
        unifiedReadRecordsList.add(meta);
      } else if (!unifiedReadRecordsByGid.containsKey(e.gid)) {
        unifiedReadRecordsByGid[e.gid] = meta;
        unifiedReadRecordsList.add(meta);
      }
    }
    for (final e in cloudOnlyFavs) {
      if (e.gid.isEmpty || unifiedReadRecordsByGid.containsKey(e.gid)) {
        continue;
      }
      final meta = _ComparableGalleryMeta(
        gid: e.gid,
        category: e.category,
        language: e.language,
        tags: e.tags,
        englishTitle: e.englishTitle,
        japaneseTitle: e.japaneseTitle,
        highlight: e.highlight,
        isLocalHistory: false,
      );
      unifiedReadRecordsByGid[e.gid] = meta;
      unifiedReadRecordsList.add(meta);
    }
    final readRecordsForComparison =
        List<_ComparableGalleryMeta>.unmodifiable(unifiedReadRecordsList);

    final categories = _buildCategoryStats(
      readItems: readRecordsForComparison,
      favItems: favRecordsForComparison,
    );

    final languages = _buildLanguageStats(
      readItems: readRecordsForComparison,
      favItems: favRecordsForComparison,
    );

    // 6) Top 画师/社团（复用 GalleryByline 策略）+ Top 原作 + Top 角色 + 核心 XP 标签。
    final topCreators = _buildCreatorRanking(
      readItems: readRecordsForComparison,
      favItems: favRecordsForComparison,
      engagementProfiles: engagementProfiles,
      tagTranslations: input.tagTranslations,
      translateTags: config.translateTags,
      limit: defaultTopLimit,
    );

    final tagRanks = _buildTagRankings(
      readItems: readRecordsForComparison,
      favItems: favRecordsForComparison,
      engagementProfiles: engagementProfiles,
      tagTranslations: input.tagTranslations,
      translateTags: config.translateTags,
      limit: defaultTopLimit,
      xpPoolLimit: xpContrastPoolLimit,
    );

    // 7) 收藏与囤积回顾（离线口径 + 云端融合口径）。
    final collectionRecap = _buildCollectionRecap(
      input: input,
      historyFavoritedCount: historyFavoritedCount,
      fusedCloudFavs: fusedCloudFavs,
      useCloud: useCloud,
    );

    // 7.5) 「身体很诚实」XP 对比洞察（贝叶斯平滑致命开关 Top 5 vs 偷偷在刷 Top 3 + 综合锐评）。
    final xpContrastInsights = _buildXpContrastInsights(
      topXpTags: tagRanks.xpTags,
      xpPool: tagRanks.xpContrastPool,
      localReadCountByTagKey: tagRanks.localReadCountByTagKey,
      localFavCountByTagKey: tagRanks.localFavCountByTagKey,
      baselineFavRate: collectionRecap.historyFavConversionRate,
    );

    // 8) Phase 3 增强统计（有阅读会话数据才启用）。
    final sessionTelemetry = _buildSessionTelemetry(
      sessions: sessions,
      enrichmentByGid: enrichmentByGid,
      fusedCloudFavs: fusedCloudFavs,
    );

    // 9) 年度称号（正常版 + 社死防护脱敏版）。
    final titles = AnnualReportTitleGenerator.generate(
      overview: overview,
      hourlyStats: hourlyStats,
      categories: categories,
      topCreators: topCreators,
      topXpTags: tagRanks.xpTags,
      xpContrastInsights: xpContrastInsights,
      collectionRecap: collectionRecap,
      sessionTelemetry: sessionTelemetry,
    );

    // 10) 透明数据口径说明。
    final coverage = _buildDataCoverageInfo(
      input: input,
      useCloud: useCloud,
      fusedCloudFavCount: fusedCloudFavs.length,
      cloudOnlyFootprintCount: cloudOnlyFavs.length,
      localFavTotalCount: collectionRecap.localFavTotalCount,
      localFavTimestampedCount: collectionRecap.localFavTimestampedCount,
      hasSessionTelemetry: sessionTelemetry.hasSessionTelemetry,
    );

    return AnnualReportData(
      config: config,
      generatedAtMs: input.generatedAtMs,
      overview: overview,
      monthlyStats: monthlyStats,
      hourlyStats: hourlyStats,
      categories: categories,
      languages: languages,
      topCreators: topCreators,
      topParodies: tagRanks.parodies,
      topCharacters: tagRanks.characters,
      topXpTags: tagRanks.xpTags,
      xpContrastInsights: xpContrastInsights,
      titles: titles,
      collectionRecap: collectionRecap,
      sessionTelemetry: sessionTelemetry,
      coverage: coverage,
    );
  }

  static bool _isHistoryFavorited(
    AnnualReportGalleryItem item,
    Set<String> cloudFavGidSet,
  ) {
    return item.favcat.trim().isNotEmpty ||
        item.favTitle.trim().isNotEmpty ||
        cloudFavGidSet.contains(item.gid);
  }

  static _FusedCloudFav _fuseCloudFavorite(
    AnnualReportCloudFavItem fav,
    AnnualReportGalleryItem? localDetail,
  ) {
    final bool useLocalTags = localDetail != null &&
        (localDetail.hasFullDetailTags ||
            (localDetail.tags.isNotEmpty && fav.tags.isEmpty));

    final mergedTags = useLocalTags ? localDetail.tags : fav.tags;
    final category = (localDetail?.category.trim().isNotEmpty ?? false)
        ? localDetail!.category.trim()
        : fav.category.trim();
    final language = _resolveLanguage(
      explicitLanguage: localDetail?.language,
      translatedIso: localDetail?.translated,
      tags: mergedTags,
      title: fav.title,
    );
    final englishTitle = (localDetail?.englishTitle.trim().isNotEmpty ?? false)
        ? localDetail!.englishTitle.trim()
        : fav.title.trim();
    final japaneseTitle =
        (localDetail?.japaneseTitle.trim().isNotEmpty ?? false)
            ? localDetail!.japaneseTitle.trim()
            : '';
    final displayTitle =
        japaneseTitle.isNotEmpty ? japaneseTitle : englishTitle;
    final filecount =
        fav.filecount > 0 ? fav.filecount : (localDetail?.filecount ?? 0);
    final rating = localDetail?.rating ?? fav.rating;
    final imgUrl =
        fav.imgUrl.isNotEmpty ? fav.imgUrl : (localDetail?.imgUrl ?? '');

    return _FusedCloudFav(
      gid: fav.gid,
      token: fav.token.isNotEmpty ? fav.token : (localDetail?.token ?? ''),
      title: displayTitle,
      englishTitle: englishTitle,
      japaneseTitle: japaneseTitle,
      imgUrl: imgUrl,
      category: category,
      language: language,
      filecount: filecount,
      rating: rating,
      favcat: fav.favcat,
      favTitle: fav.favTitle,
      favTime: fav.favTime,
      favNote: fav.favNote,
      tags: mergedTags,
      highlight: GalleryHighlight(
        gid: fav.gid,
        token: fav.token.isNotEmpty ? fav.token : (localDetail?.token ?? ''),
        title: displayTitle,
        imgUrl: imgUrl,
        category: category,
        filecount: filecount,
        rating: rating,
        timestampMs: fav.favTime,
        url: localDetail?.url,
        favcat: fav.favcat,
        favNote: fav.favNote,
      ),
    );
  }

  static GalleryHighlight _highlightFromGallery(AnnualReportGalleryItem item) {
    return GalleryHighlight(
      gid: item.gid,
      token: item.token,
      title: item.displayTitle,
      imgUrl: item.imgUrl,
      category: item.category,
      filecount: item.filecount,
      rating: item.rating,
      timestampMs: item.lastViewTime ?? item.favTime ?? item.localFavTime,
      url: item.url,
      favcat: item.favcat.isEmpty ? null : item.favcat,
      favNote: item.favNote,
    );
  }

  static String _resolveLanguageForGallery(AnnualReportGalleryItem item) {
    return _resolveLanguage(
      explicitLanguage: item.language,
      translatedIso: item.translated,
      tags: item.tags,
      title: item.displayTitle,
    );
  }

  static String _resolveLanguage({
    String? explicitLanguage,
    String? translatedIso,
    required List<AnnualReportTagInput> tags,
    String? title,
  }) {
    final fromExplicit =
        AnnualReportTagRules.normalizeLanguage(explicitLanguage);
    if (fromExplicit != 'unknown') {
      return fromExplicit;
    }
    final fromIso = AnnualReportTagRules.normalizeLanguage(translatedIso);
    if (fromIso != 'unknown') {
      return fromIso;
    }
    for (final tag in tags) {
      final ns = AnnualReportTagRules.normalizeNamespace(tag.namespace);
      if (ns == 'language' || ns.isEmpty) {
        final lang = AnnualReportTagRules.normalizeLanguage(tag.key);
        if (lang != 'unknown') {
          return lang;
        }
      }
    }
    if (title != null && title.isNotEmpty) {
      final parts = GalleryTitleParts.parse(title);
      final fromTitle = AnnualReportTagRules.normalizeLanguage(parts.language);
      if (fromTitle != 'unknown') {
        return fromTitle;
      }
    }
    return 'unknown';
  }

  static MonthlyStats _buildMonthlyStats({
    required List<int> monthlyBrowsed,
    required List<int> monthlyCloudFav,
    required List<int> monthlyCloudOnly,
    required List<int> monthlyEstimatedPages,
    required Map<String, _DailyCounter> dailyReadCounts,
  }) {
    final buckets = List<MonthlyBucket>.generate(
      12,
      (i) => MonthlyBucket(
        month: i + 1,
        browsedCount: monthlyBrowsed[i],
        cloudFavCount: monthlyCloudFav[i],
        cloudOnlyCount: monthlyCloudOnly[i],
        estimatedPages: monthlyEstimatedPages[i],
      ),
      growable: false,
    );

    int? mostActiveMonth;
    int mostActiveCount = 0;
    final hasUnified = buckets.any((b) => b.unifiedCount > 0);
    for (var i = 0; i < 12; i++) {
      final value =
          hasUnified ? buckets[i].unifiedCount : buckets[i].cloudFavCount;
      if (value > mostActiveCount) {
        mostActiveCount = value;
        mostActiveMonth = i + 1;
      }
    }

    DailyPeak? busiestDay;
    for (final entry in dailyReadCounts.entries) {
      final counter = entry.value;
      if (busiestDay == null ||
          counter.count > busiestDay.count ||
          (counter.count == busiestDay.count &&
              entry.key.compareTo(busiestDay.dateKey) < 0)) {
        busiestDay = DailyPeak(
          dateKey: entry.key,
          year: counter.year,
          month: counter.month,
          day: counter.day,
          count: counter.count,
        );
      }
    }

    return MonthlyStats(
      months: buckets,
      mostActiveMonth: mostActiveMonth,
      mostActiveMonthCount: mostActiveCount,
      busiestDay: busiestDay,
    );
  }

  static HourlyStats _buildHourlyStats(List<int> hourCounts) {
    final total = hourCounts.fold<int>(0, (sum, c) => sum + c);
    int? peakHour;
    int peakHourCount = 0;
    for (var h = 0; h < 24; h++) {
      if (hourCounts[h] > peakHourCount) {
        peakHourCount = hourCounts[h];
        peakHour = h;
      }
    }

    const periods = <(String label, int start, int end)>[
      ('深夜 (00:00-05:59)', 0, 5),
      ('上午 (06:00-11:59)', 6, 11),
      ('午后 (12:00-17:59)', 12, 17),
      ('晚间 (18:00-23:59)', 18, 23),
    ];

    var bestPeriod = periods[3];
    int bestPeriodSum = -1;
    for (final period in periods) {
      int sum = 0;
      for (var h = period.$2; h <= period.$3; h++) {
        sum += hourCounts[h];
      }
      if (sum > bestPeriodSum) {
        bestPeriodSum = sum;
        bestPeriod = period;
      }
    }

    int lateNightCount = 0;
    for (var h = 0; h <= 5; h++) {
      lateNightCount += hourCounts[h];
    }

    return HourlyStats(
      hourCounts: List<int>.unmodifiable(hourCounts),
      peakHour: peakHour,
      peakPeriodLabel: total > 0 ? bestPeriod.$1 : '暂无记录',
      peakPeriodStartHour: bestPeriod.$2,
      peakPeriodEndHour: bestPeriod.$3,
      lateNightCount: lateNightCount,
      lateNightRatio: total > 0 ? lateNightCount / total : 0.0,
    );
  }

  static List<CategoryStat> _buildCategoryStats({
    required List<_ComparableGalleryMeta> readItems,
    required List<_ComparableGalleryMeta> favItems,
  }) {
    final readCounts = <String, int>{};
    final favCounts = <String, int>{};

    for (final item in readItems) {
      final cat = item.category.trim().isEmpty ? 'Unknown' : item.category.trim();
      readCounts[cat] = (readCounts[cat] ?? 0) + 1;
    }
    for (final item in favItems) {
      final cat = item.category.trim().isEmpty ? 'Unknown' : item.category.trim();
      favCounts[cat] = (favCounts[cat] ?? 0) + 1;
    }

    final totalRead = readItems.length;
    final totalFav = favItems.length;
    final allCats = <String>{...readCounts.keys, ...favCounts.keys};

    final stats = allCats
        .map((cat) {
          final rc = readCounts[cat] ?? 0;
          final fc = favCounts[cat] ?? 0;
          return CategoryStat(
            category: cat,
            readCount: rc,
            readRatio: totalRead > 0 ? rc / totalRead : 0.0,
            favCount: fc,
            favRatio: totalFav > 0 ? fc / totalFav : 0.0,
          );
        })
        .toList()
      ..sort((a, b) {
        final cmp = b.readCount.compareTo(a.readCount);
        if (cmp != 0) {
          return cmp;
        }
        final favCmp = b.favCount.compareTo(a.favCount);
        if (favCmp != 0) {
          return favCmp;
        }
        return a.category.compareTo(b.category);
      });
    return List<CategoryStat>.unmodifiable(stats);
  }

  static List<LanguageStat> _buildLanguageStats({
    required List<_ComparableGalleryMeta> readItems,
    required List<_ComparableGalleryMeta> favItems,
  }) {
    final readCounts = <String, int>{};
    final favCounts = <String, int>{};

    for (final item in readItems) {
      readCounts[item.language] = (readCounts[item.language] ?? 0) + 1;
    }
    for (final item in favItems) {
      favCounts[item.language] = (favCounts[item.language] ?? 0) + 1;
    }

    final totalRead = readItems.length;
    final totalFav = favItems.length;
    final allLangs = <String>{...readCounts.keys, ...favCounts.keys};

    final stats = allLangs
        .map((lang) {
          final rc = readCounts[lang] ?? 0;
          final fc = favCounts[lang] ?? 0;
          final rr = totalRead > 0 ? rc / totalRead : 0.0;
          final fr = totalFav > 0 ? fc / totalFav : 0.0;
          return LanguageStat(
            language: lang,
            displayName: AnnualReportTagRules.languageDisplayName(lang),
            readCount: rc,
            readRatio: rr,
            favCount: fc,
            favRatio: fr,
            favReadDeltaRatio: fr - rr,
          );
        })
        .toList()
      ..sort((a, b) {
        final cmp = b.readCount.compareTo(a.readCount);
        if (cmp != 0) {
          return cmp;
        }
        final favCmp = b.favCount.compareTo(a.favCount);
        if (favCmp != 0) {
          return favCmp;
        }
        return a.language.compareTo(b.language);
      });
    return List<LanguageStat>.unmodifiable(stats);
  }

  /// 提取画廊创作者，严格对齐 `GalleryBylineResolver` 的优先级：
  /// 1. 显式创作者标签（`group` / `artist` / `cosplayer`）；
  /// 2. 无创作者标签时回退到 `GalleryTitleParts` 解析 `[Circle (Artist)]`。
  static List<_ExtractedCreator> _extractCreators(
    _ComparableGalleryMeta item, {
    required Map<String, String> tagTranslations,
    required bool translateTags,
  }) {
    final extracted = <_ExtractedCreator>[];
    final seen = <String>{};

    const creatorOrder = <String>['artist', 'group', 'cosplayer'];
    for (final targetNs in creatorOrder) {
      for (final tag in item.tags) {
        final ns = AnnualReportTagRules.normalizeNamespace(tag.namespace);
        if (ns != targetNs) {
          continue;
        }
        final key = AnnualReportTagRules.normalizeTagKey(tag.key);
        if (key.isEmpty) {
          continue;
        }
        final dedupKey = '$ns:$key';
        if (!seen.add(dedupKey)) {
          continue;
        }
        final displayName = _resolveTranslatedTagName(
          namespace: ns,
          key: key,
          rawFallback: tag.key.trim(),
          inlineTranslated: tag.translatedName,
          tagTranslations: tagTranslations,
          translateTags: translateTags,
        );
        extracted.add(
          _ExtractedCreator(
            dedupKey: dedupKey,
            canonicalKey: key,
            name: displayName,
            role: ns,
            namespace: ns,
          ),
        );
      }
    }

    if (extracted.isNotEmpty) {
      return extracted;
    }

    // 标题回退解析（复用 GalleryTitleParts.parse 与 splitCreatorTokens）。
    final displayTitle = item.japaneseTitle.isNotEmpty
        ? item.japaneseTitle
        : item.englishTitle;
    final displayParts = GalleryTitleParts.parse(displayTitle);
    var circles = GalleryTitleParts.splitCreatorTokens(displayParts.circle);
    var artists = GalleryTitleParts.splitCreatorTokens(displayParts.artist);
    if (circles.isEmpty &&
        artists.isEmpty &&
        item.englishTitle.isNotEmpty &&
        item.englishTitle != displayTitle) {
      final enParts = GalleryTitleParts.parse(item.englishTitle);
      circles = GalleryTitleParts.splitCreatorTokens(enParts.circle);
      artists = GalleryTitleParts.splitCreatorTokens(enParts.artist);
    }

    for (final token in artists) {
      final key = AnnualReportTagRules.normalizeTagKey(token);
      final dedupKey = 'artist:$key';
      if (key.isNotEmpty && seen.add(dedupKey)) {
        extracted.add(
          _ExtractedCreator(
            dedupKey: dedupKey,
            canonicalKey: key,
            name: token,
            role: 'artist',
            namespace: null,
          ),
        );
      }
    }
    for (final token in circles) {
      final key = AnnualReportTagRules.normalizeTagKey(token);
      final dedupKey = 'group:$key';
      if (key.isNotEmpty && seen.add(dedupKey)) {
        extracted.add(
          _ExtractedCreator(
            dedupKey: dedupKey,
            canonicalKey: key,
            name: token,
            role: 'group',
            namespace: null,
          ),
        );
      }
    }

    return extracted;
  }

  static Map<String, _GalleryEngagementProfile> _buildEngagementProfiles({
    required List<AnnualReportGalleryItem> historyItems,
    required List<_FusedCloudFav> fusedCloudFavs,
    required Map<String, AnnualReportCacheItem> galleryCaches,
    required Map<String, List<AnnualReportSessionItem>> sessionsByGid,
    required Set<String> cloudFavGidSet,
    required Set<String> downloadedGidSet,
  }) {
    final baseByGid = <String, GalleryHighlight>{};
    final favNoteByGid = <String, bool>{};

    for (final item in historyItems) {
      if (item.gid.isEmpty) {
        continue;
      }
      baseByGid[item.gid] = _highlightFromGallery(item);
      if (item.favNote != null && item.favNote!.trim().isNotEmpty) {
        favNoteByGid[item.gid] = true;
      }
    }

    for (final fav in fusedCloudFavs) {
      if (fav.gid.isEmpty) {
        continue;
      }
      final existing = baseByGid[fav.gid];
      if (existing == null) {
        baseByGid[fav.gid] = fav.highlight;
      } else {
        baseByGid[fav.gid] = existing.copyWith(
          token: existing.token.isNotEmpty ? existing.token : fav.token,
          title: existing.title.isNotEmpty ? existing.title : fav.title,
          imgUrl: existing.imgUrl.trim().isNotEmpty
              ? existing.imgUrl
              : fav.imgUrl,
          category:
              existing.category.isNotEmpty ? existing.category : fav.category,
          filecount:
              existing.filecount > 0 ? existing.filecount : fav.filecount,
          rating: existing.rating ?? fav.rating,
          timestampMs: math.max(existing.timestampMs ?? 0, fav.favTime),
          favcat: (existing.favcat?.isNotEmpty ?? false)
              ? existing.favcat
              : (fav.favcat.isEmpty ? null : fav.favcat),
          favNote: (existing.favNote?.trim().isNotEmpty ?? false)
              ? existing.favNote
              : fav.favNote,
        );
      }
      if (fav.favNote != null && fav.favNote!.trim().isNotEmpty) {
        favNoteByGid[fav.gid] = true;
      }
    }

    final historyMap = <String, AnnualReportGalleryItem>{
      for (final h in historyItems)
        if (h.gid.isNotEmpty) h.gid: h,
    };

    final profiles = <String, _GalleryEngagementProfile>{};
    for (final entry in baseByGid.entries) {
      final gid = entry.key;
      final base = entry.value;
      final hist = historyMap[gid];
      final cache = galleryCaches[gid];
      final sessions = sessionsByGid[gid] ?? const <AnnualReportSessionItem>[];

      int sessionDurationSec = 0;
      int sessionPagesRead = 0;
      bool sessionCompleted = false;
      int maxSessionTotal = 0;
      int latestSessionTs = 0;
      for (final s in sessions) {
        sessionDurationSec += math.max(0, s.durationSec);
        sessionPagesRead += math.max(0, s.pagesRead);
        if (s.completed) {
          sessionCompleted = true;
        }
        if (s.totalPages > maxSessionTotal) {
          maxSessionTotal = s.totalPages;
        }
        final ts = math.max(s.endTime, s.startTime);
        if (ts > latestSessionTs) {
          latestSessionTs = ts;
        }
      }

      final hasCacheProgress =
          cache != null && cache.lastIndex != null && cache.lastIndex! >= 0;
      final totalPages =
          base.filecount > 0 ? base.filecount : maxSessionTotal;
      int cachePages = 0;
      if (hasCacheProgress) {
        final rawPages = cache.lastIndex! + 1;
        cachePages =
            totalPages > 0 ? math.min(rawPages, totalPages) : rawPages;
      }

      final pagesRead = math.max(cachePages, sessionPagesRead);
      final cacheCompleted = hasCacheProgress &&
          totalPages > 0 &&
          cache.lastIndex! + 1 >= totalPages;
      final completed = sessionCompleted || cacheCompleted;

      final isFavorited = cloudFavGidSet.contains(gid) ||
          (base.favcat != null && base.favcat!.trim().isNotEmpty) ||
          (hist != null && _isHistoryFavorited(hist, cloudFavGidSet));
      final hasFavNote = favNoteByGid[gid] ?? false;
      final isDownloaded = downloadedGidSet.contains(gid);
      final timestampMs = math.max(base.timestampMs ?? 0, latestSessionTs);

      profiles[gid] = _GalleryEngagementProfile(
        gid: gid,
        highlight: base.copyWith(
          timestampMs: timestampMs > 0 ? timestampMs : base.timestampMs,
          sessionCount: sessions.length,
          totalDurationSec: sessionDurationSec,
          pagesRead: pagesRead,
          completed: completed,
          isFavorited: isFavorited,
          isDownloaded: isDownloaded,
        ),
        hasCover: base.imgUrl.trim().isNotEmpty,
        sessionCount: sessions.length,
        totalDurationSec: sessionDurationSec,
        totalSessionPagesRead: sessionPagesRead,
        pagesRead: pagesRead,
        completed: completed,
        isFavorited: isFavorited,
        hasFavNote: hasFavNote,
        isDownloaded: isDownloaded,
        rating: base.rating ?? 0.0,
        timestampMs: timestampMs,
      );
    }

    return profiles;
  }

  /// 两层透明代表作智能选作算法：
  /// 1. 封面优先：存在 `imgUrl` 非空的候选时仅在有封面池内竞争；
  /// 2. 第一优先级（Phase 3 会话数据）：按 `sessionCount` -> `totalDurationSec` -> `totalSessionPagesRead` 选出，
  ///    `sessionCount >= 2` 标 `mostReread`，否则标 `longestDuration`；
  /// 3. 第二优先级（存量历史）：综合完读、对数平滑页数、收藏(+备注)、下载、评分与时间评分决胜，
  ///    并诚实标注主导信号对应的 [RepresentativePickReason]。
  static GalleryHighlight? _pickRepresentative(
    Iterable<String> candidateGids,
    Map<String, _GalleryEngagementProfile> profiles,
  ) {
    final allCandidates = <_GalleryEngagementProfile>[];
    for (final gid in candidateGids) {
      final profile = profiles[gid];
      if (profile != null) {
        allCandidates.add(profile);
      }
    }
    if (allCandidates.isEmpty) {
      return null;
    }

    final withCover =
        allCandidates.where((c) => c.hasCover).toList(growable: false);
    final pool = withCover.isNotEmpty ? withCover : allCandidates;

    // 第一优先级：Phase 3 真实阅读会话数据。
    final withSessions =
        pool.where((c) => c.sessionCount > 0).toList(growable: false);
    if (withSessions.isNotEmpty) {
      final sorted = List<_GalleryEngagementProfile>.of(withSessions)
        ..sort((a, b) {
          final sessCmp = b.sessionCount.compareTo(a.sessionCount);
          if (sessCmp != 0) {
            return sessCmp;
          }
          final durCmp = b.totalDurationSec.compareTo(a.totalDurationSec);
          if (durCmp != 0) {
            return durCmp;
          }
          final pagesCmp =
              b.totalSessionPagesRead.compareTo(a.totalSessionPagesRead);
          if (pagesCmp != 0) {
            return pagesCmp;
          }
          if (a.isFavorited != b.isFavorited) {
            return b.isFavorited ? 1 : -1;
          }
          final tsCmp = b.timestampMs.compareTo(a.timestampMs);
          if (tsCmp != 0) {
            return tsCmp;
          }
          return a.gid.compareTo(b.gid);
        });
      final winner = sorted.first;
      final reason = winner.sessionCount >= 2
          ? RepresentativePickReason.mostReread
          : (winner.totalDurationSec > 0
              ? RepresentativePickReason.longestDuration
              : _inferHistoricalPickReason(winner));
      return winner.highlight.copyWith(pickReason: reason);
    }

    // 第二优先级：存量历史智能综合评分推选（绝不虚标重刷/停留）。
    final scored = pool
        .map((c) => (profile: c, score: _computeHistoricalScore(c)))
        .toList(growable: false)
      ..sort((a, b) {
        final scoreDiff = b.score - a.score;
        if (scoreDiff.abs() > 1e-6) {
          return scoreDiff > 0 ? 1 : -1;
        }
        if (a.profile.isFavorited != b.profile.isFavorited) {
          return b.profile.isFavorited ? 1 : -1;
        }
        if (a.profile.completed != b.profile.completed) {
          return b.profile.completed ? 1 : -1;
        }
        final pagesCmp = b.profile.pagesRead.compareTo(a.profile.pagesRead);
        if (pagesCmp != 0) {
          return pagesCmp;
        }
        final ratingCmp = b.profile.rating.compareTo(a.profile.rating);
        if (ratingCmp != 0) {
          return ratingCmp;
        }
        final tsCmp = b.profile.timestampMs.compareTo(a.profile.timestampMs);
        if (tsCmp != 0) {
          return tsCmp;
        }
        return a.profile.gid.compareTo(b.profile.gid);
      });

    final winner = scored.first.profile;
    return winner.highlight.copyWith(
      pickReason: _inferHistoricalPickReason(winner),
    );
  }

  static double _computeHistoricalScore(_GalleryEngagementProfile p) {
    final completedScore = p.completed ? 36.0 : 0.0;
    final depthScore = p.pagesRead > 0
        ? math.min(28.0, math.log(p.pagesRead + 1) * 6.5)
        : 0.0;
    final favScore =
        p.isFavorited ? (26.0 + (p.hasFavNote ? 10.0 : 0.0)) : 0.0;
    final synergyScore = (p.completed && p.isFavorited) ? 8.0 : 0.0;
    final downloadScore = p.isDownloaded ? 18.0 : 0.0;
    final ratingScore = p.rating > 0 ? p.rating.clamp(0.0, 5.0) * 3.0 : 0.0;
    return completedScore +
        depthScore +
        favScore +
        synergyScore +
        downloadScore +
        ratingScore;
  }

  static RepresentativePickReason _inferHistoricalPickReason(
    _GalleryEngagementProfile p,
  ) {
    if (p.completed && p.isFavorited) {
      return RepresentativePickReason.completedFavorited;
    }
    final readScore = (p.completed ? 36.0 : 0.0) +
        (p.pagesRead > 0
            ? math.min(28.0, math.log(p.pagesRead + 1) * 6.5)
            : 0.0);
    final favScore =
        p.isFavorited ? (26.0 + (p.hasFavNote ? 10.0 : 0.0)) : 0.0;
    final dlScore = p.isDownloaded ? 18.0 : 0.0;
    final ratingScore = p.rating > 0 ? p.rating.clamp(0.0, 5.0) * 3.0 : 0.0;

    if (readScore > 0 && readScore >= favScore && readScore >= dlScore) {
      return RepresentativePickReason.deepestRead;
    }
    if (p.isFavorited && favScore >= dlScore) {
      return RepresentativePickReason.favorited;
    }
    if (p.isDownloaded) {
      return RepresentativePickReason.downloaded;
    }
    if (ratingScore > 0) {
      return RepresentativePickReason.highestRated;
    }
    return RepresentativePickReason.recent;
  }

  static List<CreatorRankItem> _buildCreatorRanking({
    required List<_ComparableGalleryMeta> readItems,
    required List<_ComparableGalleryMeta> favItems,
    required Map<String, _GalleryEngagementProfile> engagementProfiles,
    required Map<String, String> tagTranslations,
    required bool translateTags,
    required int limit,
  }) {
    final buckets = <String, _CreatorBucket>{};

    void absorb(_ComparableGalleryMeta item, {required bool isFav}) {
      final creators = _extractCreators(
        item,
        tagTranslations: tagTranslations,
        translateTags: translateTags,
      );
      for (final creator in creators) {
        final bucket = buckets.putIfAbsent(
          creator.dedupKey,
          () => _CreatorBucket(
            name: creator.name,
            canonicalKey: creator.canonicalKey,
            role: creator.role,
            namespace: creator.namespace,
          ),
        );
        if (bucket.namespace == null && creator.namespace != null) {
          bucket.namespace = creator.namespace;
          bucket.name = creator.name;
        }
        if (isFav) {
          bucket.favGids.add(item.gid);
        } else {
          bucket.readGids.add(item.gid);
        }
        bucket.allGids.add(item.gid);
      }
    }

    for (final item in readItems) {
      absorb(item, isFav: false);
    }
    for (final item in favItems) {
      absorb(item, isFav: true);
    }

    final ranked = buckets.values
        .map(
          (b) => CreatorRankItem(
            name: b.name,
            canonicalKey: b.canonicalKey,
            role: b.role,
            namespace: b.namespace,
            readCount: b.readGids.length,
            favCount: b.favGids.length,
            totalCount: b.allGids.length,
            representative: _pickRepresentative(b.allGids, engagementProfiles),
          ),
        )
        .toList()
      ..sort((a, b) {
        final totalCmp = b.totalCount.compareTo(a.totalCount);
        if (totalCmp != 0) {
          return totalCmp;
        }
        final favCmp = b.favCount.compareTo(a.favCount);
        if (favCmp != 0) {
          return favCmp;
        }
        return a.name.compareTo(b.name);
      });

    return List<CreatorRankItem>.unmodifiable(ranked.take(limit));
  }

  static ({
    List<TagRankItem> parodies,
    List<TagRankItem> characters,
    List<TagRankItem> xpTags,
    List<TagRankItem> xpContrastPool,
    Map<String, int> localReadCountByTagKey,
    Map<String, int> localFavCountByTagKey,
  }) _buildTagRankings({
    required List<_ComparableGalleryMeta> readItems,
    required List<_ComparableGalleryMeta> favItems,
    required Map<String, _GalleryEngagementProfile> engagementProfiles,
    required Map<String, String> tagTranslations,
    required bool translateTags,
    required int limit,
    required int xpPoolLimit,
  }) {
    final parodyBuckets = <String, _TagBucket>{};
    final characterBuckets = <String, _TagBucket>{};
    final xpBuckets = <String, _TagBucket>{};

    void absorb(_ComparableGalleryMeta item, {required bool isFav}) {
      final seenPerItem = <String>{};
      for (final tag in item.tags) {
        final ns = AnnualReportTagRules.normalizeNamespace(tag.namespace);
        final key = AnnualReportTagRules.normalizeTagKey(tag.key);
        if (ns.isEmpty || key.isEmpty) {
          continue;
        }
        final compositeKey = '$ns:$key';
        if (!seenPerItem.add(compositeKey)) {
          continue;
        }

        Map<String, _TagBucket>? targetMap;
        if (ns == 'parody') {
          targetMap = parodyBuckets;
        } else if (ns == 'character') {
          targetMap = characterBuckets;
        } else if (AnnualReportTagRules.xpNamespaces.contains(ns)) {
          if (AnnualReportTagRules.isNoiseXpTag(ns, key)) {
            continue;
          }
          targetMap = xpBuckets;
        } else {
          continue;
        }

        final translated = _resolveTranslatedTagName(
          namespace: ns,
          key: key,
          rawFallback: key,
          inlineTranslated: tag.translatedName,
          tagTranslations: tagTranslations,
          translateTags: translateTags,
        );

        final bucket = targetMap.putIfAbsent(
          compositeKey,
          () => _TagBucket(
            namespace: ns,
            key: key,
            translatedName: translated,
          ),
        );
        if (bucket.translatedName == bucket.key && translated != key) {
          bucket.translatedName = translated;
        }
        if (isFav) {
          bucket.favGids.add(item.gid);
        } else {
          bucket.readGids.add(item.gid);
          if (item.isLocalHistory) {
            bucket.localReadGids.add(item.gid);
          }
        }
        bucket.allGids.add(item.gid);
      }
    }

    for (final item in readItems) {
      absorb(item, isFav: false);
    }
    for (final item in favItems) {
      absorb(item, isFav: true);
    }

    List<TagRankItem> finalize(
      Map<String, _TagBucket> map, {
      required int takeLimit,
    }) {
      final list = map.values
          .map((b) {
            final readCount = b.readGids.length;
            final favCount = b.favGids.length;
            final totalCount = b.allGids.length;
            final localReadCount = b.localReadGids.length;
            final double favRate;
            if (localReadCount > 0) {
              // 优先按本机浏览分母计算转化率，避免 100% 已收藏的跨设备云端补齐项产生幸存者偏差。
              favRate =
                  b.localReadGids.intersection(b.favGids).length / localReadCount;
            } else {
              favRate = totalCount > 0 ? favCount / totalCount : 0.0;
            }
            return TagRankItem(
              namespace: b.namespace,
              key: b.key,
              translatedName: b.translatedName,
              readCount: readCount,
              favCount: favCount,
              totalCount: totalCount,
              favConversionRate: favRate.clamp(0.0, 1.0),
              representative:
                  _pickRepresentative(b.allGids, engagementProfiles),
            );
          })
          .toList()
        ..sort((a, b) {
          final totalCmp = b.totalCount.compareTo(a.totalCount);
          if (totalCmp != 0) {
            return totalCmp;
          }
          final favCmp = b.favCount.compareTo(a.favCount);
          if (favCmp != 0) {
            return favCmp;
          }
          return a.key.compareTo(b.key);
        });
      return List<TagRankItem>.unmodifiable(list.take(takeLimit));
    }

    final xpPool = finalize(
      xpBuckets,
      takeLimit: math.max(limit, xpPoolLimit),
    );
    final localReadCountByTagKey = <String, int>{
      for (final entry in xpBuckets.entries)
        entry.key: entry.value.localReadGids.length,
    };
    final localFavCountByTagKey = <String, int>{
      for (final entry in xpBuckets.entries)
        entry.key:
            entry.value.localReadGids.intersection(entry.value.favGids).length,
    };
    return (
      parodies: finalize(parodyBuckets, takeLimit: limit),
      characters: finalize(characterBuckets, takeLimit: limit),
      xpTags: List<TagRankItem>.unmodifiable(xpPool.take(limit)),
      xpContrastPool: xpPool,
      localReadCountByTagKey: Map<String, int>.unmodifiable(
        localReadCountByTagKey,
      ),
      localFavCountByTagKey: Map<String, int>.unmodifiable(
        localFavCountByTagKey,
      ),
    );
  }

  /// 构建「身体很诚实」XP 对比洞察：
  /// - 致命开关 Top 5：按贝叶斯平滑置信收藏率 `(fav + 4 * baseline) / (denom + 4)` 排序取前 5，
  ///   样本门槛优先 `localRead >= 5`，不足依次回退 `>= 3` / `>= 2`（整年纯云端退化到 `totalCount`）；
  /// - 偷偷在刷 Top 3：与致命开关 Top 5 互斥、高浏览低收藏，取前 3；
  /// - 综合多维锐评：结合前五高频 XP、致命开关 Top 5 与偷刷 Top 3 生成直白与安全双版本文案。
  static XpContrastInsights _buildXpContrastInsights({
    required List<TagRankItem> topXpTags,
    required List<TagRankItem> xpPool,
    required Map<String, int> localReadCountByTagKey,
    required Map<String, int> localFavCountByTagKey,
    required double baselineFavRate,
  }) {
    if (xpPool.isEmpty) {
      return XpContrastInsights.empty;
    }

    String tagKeyOf(TagRankItem t) => '${t.namespace}:${t.key}';

    int denomOf(TagRankItem t, {required bool useLocal}) {
      if (!useLocal) {
        return t.totalCount;
      }
      return localReadCountByTagKey[tagKeyOf(t)] ?? 0;
    }

    int favForBayesOf(TagRankItem t, {required bool useLocal}) {
      if (!useLocal) {
        return t.favCount;
      }
      return localFavCountByTagKey[tagKeyOf(t)] ?? 0;
    }

    final hasAnyLocalReads = localReadCountByTagKey.values.any((c) => c > 0);
    final effectiveBaseline = baselineFavRate.clamp(0.05, 0.95);
    const double bayesPriorWeight = 4.0;

    double bayesianScore(TagRankItem t) {
      final denom = denomOf(t, useLocal: hasAnyLocalReads);
      final fav = favForBayesOf(t, useLocal: hasAnyLocalReads);
      return (fav + bayesPriorWeight * effectiveBaseline) /
          (denom + bayesPriorWeight);
    }

    // 1) 致命开关 Top 5（样本门槛优先 >= 5，不足依次回退 >= 3 / >= 2）
    List<TagRankItem> fatalCandidates = xpPool
        .where(
          (t) =>
              denomOf(t, useLocal: hasAnyLocalReads) >= 5 &&
              t.favConversionRate > 0,
        )
        .toList(growable: false);
    if (fatalCandidates.length < 5) {
      final fallback3 = xpPool
          .where(
            (t) =>
                denomOf(t, useLocal: hasAnyLocalReads) >= 3 &&
                t.favConversionRate > 0,
          )
          .toList(growable: false);
      if (fallback3.length > fatalCandidates.length) {
        fatalCandidates = fallback3;
      }
    }
    if (fatalCandidates.isEmpty) {
      fatalCandidates = xpPool
          .where(
            (t) =>
                denomOf(t, useLocal: hasAnyLocalReads) >= 2 &&
                t.favConversionRate > 0,
          )
          .toList(growable: false);
    }

    final sortedFatal = List<TagRankItem>.of(fatalCandidates)
      ..sort((a, b) {
        final bayesDiff = bayesianScore(b) - bayesianScore(a);
        if (bayesDiff.abs() > 1e-6) {
          return bayesDiff > 0 ? 1 : -1;
        }
        final rateDiff = b.favConversionRate - a.favConversionRate;
        if (rateDiff.abs() > 1e-6) {
          return rateDiff > 0 ? 1 : -1;
        }
        final favCmp = b.favCount.compareTo(a.favCount);
        if (favCmp != 0) {
          return favCmp;
        }
        final readCmp = b.readCount.compareTo(a.readCount);
        if (readCmp != 0) {
          return readCmp;
        }
        return a.key.compareTo(b.key);
      });
    final topFatalSwitches =
        List<TagRankItem>.unmodifiable(sortedFatal.take(5));
    final fatalSwitchTag = topFatalSwitches.firstOrNull;
    final fatalKeySet = topFatalSwitches.map(tagKeyOf).toSet();

    // 2) 嘴上不收、偷偷在刷 Top 3（与致命开关 Top 5 互斥）
    bool isLowFavRate(TagRankItem t) {
      if (t.favConversionRate <= 0.15) {
        return true;
      }
      return baselineFavRate > 0.25 &&
          t.favConversionRate < 0.5 &&
          t.favConversionRate <= baselineFavRate * 0.45;
    }

    bool notInFatal(TagRankItem t) => !fatalKeySet.contains(tagKeyOf(t));

    List<TagRankItem> secretCandidates = xpPool
        .where(
          (t) =>
              denomOf(t, useLocal: hasAnyLocalReads) >= 5 &&
              notInFatal(t) &&
              isLowFavRate(t),
        )
        .toList(growable: false);
    if (secretCandidates.length < 3) {
      final fallback4 = xpPool
          .where(
            (t) =>
                denomOf(t, useLocal: hasAnyLocalReads) >= 4 &&
                notInFatal(t) &&
                isLowFavRate(t),
          )
          .toList(growable: false);
      if (fallback4.length > secretCandidates.length) {
        secretCandidates = fallback4;
      }
    }
    if (secretCandidates.length < 3) {
      final fallback3 = xpPool
          .where(
            (t) =>
                denomOf(t, useLocal: hasAnyLocalReads) >= 3 &&
                notInFatal(t) &&
                isLowFavRate(t),
          )
          .toList(growable: false);
      if (fallback3.length > secretCandidates.length) {
        secretCandidates = fallback3;
      }
    }
    if (secretCandidates.isEmpty && hasAnyLocalReads) {
      secretCandidates = xpPool
          .where(
            (t) =>
                denomOf(t, useLocal: true) >= 2 &&
                notInFatal(t) &&
                isLowFavRate(t),
          )
          .toList(growable: false);
    }

    final sortedSecret = List<TagRankItem>.of(secretCandidates)
      ..sort((a, b) {
        final rateDiff = a.favConversionRate - b.favConversionRate;
        if (rateDiff.abs() > 1e-6) {
          return rateDiff > 0 ? 1 : -1;
        }
        final readCmp = b.readCount.compareTo(a.readCount);
        if (readCmp != 0) {
          return readCmp;
        }
        return a.key.compareTo(b.key);
      });
    final topSecretCravings =
        List<TagRankItem>.unmodifiable(sortedSecret.take(3));
    final secretCravingTag = topSecretCravings.firstOrNull;

    ({String label, int readCount, int favCount, double favRate}) toSummary(
      TagRankItem t,
    ) =>
        (
          label: t.translatedName.trim().isNotEmpty ? t.translatedName : t.key,
          readCount: t.readCount,
          favCount: t.favCount,
          favRate: t.favConversionRate,
        );

    final composite = buildXpCompositeCommentary(
      topXpTags: topXpTags.take(5).map(toSummary).toList(growable: false),
      topFatalSwitches: topFatalSwitches.map(toSummary).toList(growable: false),
      topSecretCravings:
          topSecretCravings.map(toSummary).toList(growable: false),
    );

    return XpContrastInsights(
      fatalSwitchTag: fatalSwitchTag,
      secretCravingTag: secretCravingTag,
      topFatalSwitches: topFatalSwitches,
      topSecretCravings: topSecretCravings,
      compositeCommentary: composite.commentary,
      safeCompositeCommentary: composite.safeCommentary,
    );
  }

  static String _resolveTranslatedTagName({
    required String namespace,
    required String key,
    required String rawFallback,
    required String? inlineTranslated,
    required Map<String, String> tagTranslations,
    required bool translateTags,
  }) {
    if (!translateTags) {
      return rawFallback;
    }
    final batchHit = tagTranslations['$namespace:$key'];
    if (batchHit != null && batchHit.trim().isNotEmpty) {
      return AnnualReportTagRules.cleanTranslation(batchHit);
    }
    if (inlineTranslated != null && inlineTranslated.trim().isNotEmpty) {
      final cleaned = AnnualReportTagRules.cleanTranslation(inlineTranslated);
      if (cleaned.isNotEmpty) {
        return cleaned;
      }
    }
    return rawFallback;
  }

  static CollectionRecap _buildCollectionRecap({
    required AnnualReportAggregateInput input,
    required int historyFavoritedCount,
    required List<_FusedCloudFav> fusedCloudFavs,
    required bool useCloud,
  }) {
    final totalBrowsed = input.historyItems.length;
    final historyFavRate =
        totalBrowsed > 0 ? historyFavoritedCount / totalBrowsed : 0.0;

    final localFavs = input.config.includeLocalFavorites
        ? input.localFavorites
        : const <AnnualReportGalleryItem>[];
    int localFavTimestampedCount = 0;
    int localFavYearAddedCount = 0;
    for (final lf in localFavs) {
      final ts = lf.localFavTime;
      if (ts != null && ts > 0) {
        localFavTimestampedCount += 1;
        if (_inRange(ts, input.rangeStartMs, input.rangeEndMs)) {
          localFavYearAddedCount += 1;
        }
      }
    }

    final downloads = input.config.includeDownloads
        ? input.downloadTasks
        : const <AnnualReportDownloadItem>[];
    final downloadGalleryCount = downloads.length;
    final downloadTotalPages =
        downloads.fold<int>(0, (sum, task) => sum + math.max(0, task.fileCount));

    // 云端 10 个收藏夹分布
    final favcatYearCounts = <String, int>{};
    final favcatFallbackTitles = <String, String>{};
    final notes = <FavNoteHighlight>[];

    for (final fav in fusedCloudFavs) {
      final cat = fav.favcat.trim();
      if (cat.isNotEmpty) {
        favcatYearCounts[cat] = (favcatYearCounts[cat] ?? 0) + 1;
        if (fav.favTitle.trim().isNotEmpty) {
          favcatFallbackTitles.putIfAbsent(cat, () => fav.favTitle.trim());
        }
      }
      final noteText = fav.favNote?.trim() ?? '';
      if (noteText.isNotEmpty) {
        notes.add(
          FavNoteHighlight(
            gid: fav.gid,
            token: fav.token,
            title: fav.title,
            imgUrl: fav.imgUrl,
            favcat: cat,
            favTitle: fav.favTitle.trim().isNotEmpty
                ? fav.favTitle.trim()
                : (cat.isNotEmpty ? 'Favorites $cat' : ''),
            note: noteText,
            favTime: fav.favTime > 0 ? fav.favTime : null,
          ),
        );
      }
    }

    notes.sort((a, b) => (b.favTime ?? 0).compareTo(a.favTime ?? 0));

    final summaryById = <String, AnnualReportFavcatSummary>{};
    for (final s in input.cloudFavcatSummaries) {
      summaryById[s.favId] = s;
    }
    for (final s in input.syncMeta?.favcatSummaries ??
        const <AnnualReportFavcatSummary>[]) {
      summaryById.putIfAbsent(s.favId, () => s);
    }

    final totalCloudYearAdded = fusedCloudFavs.length;
    final distribution = useCloud
        ? List<FavcatDistributionItem>.generate(10, (index) {
            final favId = '$index';
            final summary = summaryById[favId];
            final title = (summary?.favTitle.trim().isNotEmpty ?? false)
                ? summary!.favTitle.trim()
                : (favcatFallbackTitles[favId] ?? 'Favorites $favId');
            final count = favcatYearCounts[favId] ?? 0;
            return FavcatDistributionItem(
              favcat: favId,
              title: title,
              colorValue:
                  AnnualReportTagRules.favcatColorValues[favId] ?? 0xff5F5F5F,
              yearAddedCount: count,
              totalSnapshotCount: summary?.totNum,
              ratio: totalCloudYearAdded > 0
                  ? count / totalCloudYearAdded
                  : 0.0,
            );
          }, growable: false)
        : const <FavcatDistributionItem>[];

    return CollectionRecap(
      historyFavoritedCount: historyFavoritedCount,
      historyFavConversionRate: historyFavRate,
      localFavTotalCount: localFavs.length,
      localFavYearAddedCount: localFavYearAddedCount,
      localFavTimestampedCount: localFavTimestampedCount,
      downloadGalleryCount: downloadGalleryCount,
      downloadTotalPages: downloadTotalPages,
      hasCloudFavorites: useCloud &&
          (fusedCloudFavs.isNotEmpty ||
              (input.syncMeta?.headFavTime != null &&
                  input.syncMeta!.headFavTime! > 0)),
      cloudFavYearAddedCount: totalCloudYearAdded,
      favcatDistribution: distribution,
      noteHighlights: List<FavNoteHighlight>.unmodifiable(notes.take(20)),
    );
  }

  /// 按 `gid` 合并相邻且间隔 `<= 30 分钟` 的阅读会话，避免锁屏/切后台将单次阅读虚计成“重刷”。
  static List<AnnualReportSessionItem> _mergeReadingSessions(
    List<AnnualReportSessionItem> rawSessions,
  ) {
    if (rawSessions.isEmpty) {
      return const <AnnualReportSessionItem>[];
    }
    final byGid = <String, List<AnnualReportSessionItem>>{};
    final withoutGid = <AnnualReportSessionItem>[];
    for (final s in rawSessions) {
      if (s.gid.trim().isEmpty) {
        withoutGid.add(s);
      } else {
        byGid
            .putIfAbsent(s.gid.trim(), () => <AnnualReportSessionItem>[])
            .add(s);
      }
    }

    final merged = <AnnualReportSessionItem>[...withoutGid];
    for (final entry in byGid.entries) {
      final list = List<AnnualReportSessionItem>.of(entry.value)
        ..sort((a, b) {
          final cmp = a.startTime.compareTo(b.startTime);
          return cmp != 0 ? cmp : a.endTime.compareTo(b.endTime);
        });
      var current = list.first;
      for (var i = 1; i < list.length; i++) {
        final next = list[i];
        final curEnd = math.max(current.startTime, current.endTime);
        final gap = next.startTime - curEnd;
        if (gap <= sessionMergeGapMs) {
          current = AnnualReportSessionItem(
            gid: current.gid,
            startTime: math.min(current.startTime, next.startTime),
            endTime: math.max(curEnd, math.max(next.startTime, next.endTime)),
            durationSec:
                math.max(0, current.durationSec) + math.max(0, next.durationSec),
            pagesRead:
                math.max(0, current.pagesRead) + math.max(0, next.pagesRead),
            maxPageIndex: math.max(current.maxPageIndex, next.maxPageIndex),
            totalPages: math.max(current.totalPages, next.totalPages),
            completed: current.completed || next.completed,
          );
        } else {
          merged.add(current);
          current = next;
        }
      }
      merged.add(current);
    }

    merged.sort((a, b) => a.startTime.compareTo(b.startTime));
    return List<AnnualReportSessionItem>.unmodifiable(merged);
  }

  static SessionTelemetryStats _buildSessionTelemetry({
    required List<AnnualReportSessionItem> sessions,
    required Map<String, AnnualReportGalleryItem> enrichmentByGid,
    required List<_FusedCloudFav> fusedCloudFavs,
  }) {
    if (sessions.isEmpty) {
      return SessionTelemetryStats.empty;
    }

    final cloudByGid = <String, _FusedCloudFav>{
      for (final f in fusedCloudFavs) f.gid: f,
    };

    int totalDurationSec = 0;
    int totalPagesRead = 0;
    int? earliestSessionTimeMs;
    final byGid = <String, _RereadBucket>{};
    final activeDayKeys = <DateTime>{};

    for (final s in sessions) {
      final duration = math.max(0, s.durationSec);
      final pages = math.max(0, s.pagesRead);
      totalDurationSec += duration;
      totalPagesRead += pages;

      if (s.startTime > 0) {
        if (earliestSessionTimeMs == null ||
            s.startTime < earliestSessionTimeMs) {
          earliestSessionTimeMs = s.startTime;
        }
        final dt = DateTime.fromMillisecondsSinceEpoch(s.startTime);
        activeDayKeys.add(DateTime(dt.year, dt.month, dt.day));
      }

      if (s.gid.isNotEmpty) {
        final bucket = byGid.putIfAbsent(s.gid, () => _RereadBucket(s.gid));
        bucket.sessionCount += 1;
        bucket.totalDurationSec += duration;
        bucket.totalPagesRead += pages;
      }
    }

    // 重刷 Top 画廊：同一 gid 经 30 分钟合并后仍 >= 2 次跨时段阅读会话，按次数降序、同次数按总时长降序。
    final rereads = byGid.values
        .where((b) => b.sessionCount >= 2)
        .map((b) {
          final hist = enrichmentByGid[b.gid];
          final cloud = cloudByGid[b.gid];
          final title = (hist?.displayTitle.isNotEmpty ?? false)
              ? hist!.displayTitle
              : (cloud?.title.isNotEmpty ?? false)
                  ? cloud!.title
                  : '#${b.gid}';
          final imgUrl = (hist?.imgUrl.isNotEmpty ?? false)
              ? hist!.imgUrl
              : (cloud?.imgUrl ?? '');
          final token = (hist?.token.isNotEmpty ?? false)
              ? hist!.token
              : (cloud?.token ?? '');
          return RereadRankItem(
            gid: b.gid,
            title: title,
            imgUrl: imgUrl,
            token: token,
            sessionCount: b.sessionCount,
            totalDurationSec: b.totalDurationSec,
            totalPagesRead: b.totalPagesRead,
          );
        })
        .toList()
      ..sort((a, b) {
        final cntCmp = b.sessionCount.compareTo(a.sessionCount);
        if (cntCmp != 0) {
          return cntCmp;
        }
        final durCmp = b.totalDurationSec.compareTo(a.totalDurationSec);
        if (durCmp != 0) {
          return durCmp;
        }
        return a.gid.compareTo(b.gid);
      });

    GalleryHighlight? mostRereadGallery;
    if (rereads.isNotEmpty) {
      final top = rereads.first;
      final hist = enrichmentByGid[top.gid];
      final cloud = cloudByGid[top.gid];
      mostRereadGallery = GalleryHighlight(
        gid: top.gid,
        token: top.token,
        title: top.title,
        imgUrl: top.imgUrl,
        category: hist?.category ?? cloud?.category ?? '',
        filecount: hist?.filecount ?? cloud?.filecount ?? 0,
        rating: hist?.rating ?? cloud?.rating,
        url: hist?.url,
        favcat: hist?.favcat.isNotEmpty == true ? hist!.favcat : cloud?.favcat,
        favNote: hist?.favNote ?? cloud?.favNote,
        sessionCount: top.sessionCount,
        totalDurationSec: top.totalDurationSec,
        pagesRead: top.totalPagesRead,
        pickReason: RepresentativePickReason.mostReread,
      );
    }

    // 最长连续阅读天数
    final sortedDays = activeDayKeys.toList()..sort();
    int longestStreak = 0;
    DateTime? longestStart;
    DateTime? longestEnd;

    int currentStreak = 0;
    DateTime? currentStart;
    DateTime? prevDay;

    for (final day in sortedDays) {
      if (prevDay != null && day.difference(prevDay).inDays == 1) {
        currentStreak += 1;
      } else {
        currentStreak = 1;
        currentStart = day;
      }
      if (currentStreak > longestStreak) {
        longestStreak = currentStreak;
        longestStart = currentStart;
        longestEnd = day;
      }
      prevDay = day;
    }

    return SessionTelemetryStats(
      hasSessionTelemetry: true,
      sessionCount: sessions.length,
      totalDurationSec: totalDurationSec,
      averageDurationSec: totalDurationSec / sessions.length,
      totalSessionPagesRead: totalPagesRead,
      topRereads: List<RereadRankItem>.unmodifiable(rereads.take(10)),
      longestStreakDays: longestStreak,
      longestStreakStartDate:
          longestStart != null ? _formatDateKey(longestStart) : null,
      longestStreakEndDate:
          longestEnd != null ? _formatDateKey(longestEnd) : null,
      earliestSessionTimeMs: earliestSessionTimeMs,
      mostRereadGallery: mostRereadGallery,
    );
  }

  static DataCoverageInfo _buildDataCoverageInfo({
    required AnnualReportAggregateInput input,
    required bool useCloud,
    required int fusedCloudFavCount,
    required int cloudOnlyFootprintCount,
    required int localFavTotalCount,
    required int localFavTimestampedCount,
    required bool hasSessionTelemetry,
  }) {
    final meta = input.syncMeta;
    final cloudYearSealed = meta?.yearSealed ?? false;
    final cloudPartialSync =
        meta?.resumeCursor != null && meta!.resumeCursor!.isNotEmpty;
    final notes = <String>[];

    if (!useCloud) {
      notes.add('当前基于本机离线浏览历史、阅读进度缓存与下载记录统计。');
    } else if (fusedCloudFavCount > 0) {
      notes.add('已融合云端收藏快照（当前范围共 $fusedCloudFavCount 本），并优先使用本地历史详情补齐标签与作者信息。');
      if (cloudOnlyFootprintCount > 0) {
        notes.add(
          '已将 $cloudOnlyFootprintCount 本跨设备云端收藏足迹融入年度时间线、月度火力、午夜雷达与偏好分布（完读率与估算翻页仍严格按本机阅读进度统计）。',
        );
      }
    } else {
      notes.add('当前范围暂无云端收藏快照，仅展示本机离线数据。');
    }

    if (useCloud && cloudPartialSync) {
      notes.add('云端收藏同步尚未到达边界，可在年度报告中继续断点续拉。');
    } else if (useCloud && cloudYearSealed && input.config.year != null) {
      notes.add('${input.config.year} 年云端收藏已完整归档封存。');
    }

    if (localFavTotalCount > 0 && localFavTimestampedCount < localFavTotalCount) {
      notes.add(
        '本地收藏共 $localFavTotalCount 本，其中 $localFavTimestampedCount 本带有新增时间戳（旧版条目仅计入总数）。',
      );
    }

    if (hasSessionTelemetry) {
      notes.add('已纳入阅读器会话埋点，支持阅读时长、重刷榜单与连续阅读天数统计。');
    } else {
      notes.add('暂无阅读器会话时长埋点，翻页数为基于阅读进度缓存的估算值。');
    }

    return DataCoverageInfo(
      mode: input.config.mode,
      year: input.config.year,
      rangeStartMs: input.rangeStartMs,
      rangeEndMs: input.rangeEndMs,
      earliestHistoryMs: input.earliestHistoryMs,
      latestHistoryMs: input.latestHistoryMs,
      hasCloudFavorites: useCloud && fusedCloudFavCount > 0,
      cloudRecordCount: fusedCloudFavCount,
      cloudYearSealed: cloudYearSealed,
      cloudPartialSync: cloudPartialSync,
      cloudLastSyncTimeMs: meta?.lastSyncTime,
      localFavTotalCount: localFavTotalCount,
      localFavTimestampedCount: localFavTimestampedCount,
      hasSessionTelemetry: hasSessionTelemetry,
      notes: List<String>.unmodifiable(notes),
    );
  }

  static bool _inRange(int ts, int? startMs, int? endMs) {
    if (startMs != null && ts < startMs) {
      return false;
    }
    if (endMs != null && ts >= endMs) {
      return false;
    }
    return true;
  }

  static String _formatDateKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}

class _DailyCounter {
  _DailyCounter(this.year, this.month, this.day);

  final int year;
  final int month;
  final int day;
  int count = 0;
}

class _FusedCloudFav {
  const _FusedCloudFav({
    required this.gid,
    required this.token,
    required this.title,
    required this.englishTitle,
    required this.japaneseTitle,
    required this.imgUrl,
    required this.category,
    required this.language,
    required this.filecount,
    this.rating,
    required this.favcat,
    required this.favTitle,
    required this.favTime,
    this.favNote,
    required this.tags,
    required this.highlight,
  });

  final String gid;
  final String token;
  final String title;
  final String englishTitle;
  final String japaneseTitle;
  final String imgUrl;
  final String category;
  final String language;
  final int filecount;
  final double? rating;
  final String favcat;
  final String favTitle;
  final int favTime;
  final String? favNote;
  final List<AnnualReportTagInput> tags;
  final GalleryHighlight highlight;
}

class _ComparableGalleryMeta {
  const _ComparableGalleryMeta({
    required this.gid,
    required this.category,
    required this.language,
    required this.tags,
    required this.englishTitle,
    required this.japaneseTitle,
    required this.highlight,
    required this.isLocalHistory,
  });

  final String gid;
  final String category;
  final String language;
  final List<AnnualReportTagInput> tags;
  final String englishTitle;
  final String japaneseTitle;
  final GalleryHighlight highlight;
  final bool isLocalHistory;
}

class _ExtractedCreator {
  const _ExtractedCreator({
    required this.dedupKey,
    required this.canonicalKey,
    required this.name,
    required this.role,
    required this.namespace,
  });

  final String dedupKey;
  final String canonicalKey;
  final String name;
  final String role;
  final String? namespace;
}

class _GalleryEngagementProfile {
  const _GalleryEngagementProfile({
    required this.gid,
    required this.highlight,
    required this.hasCover,
    required this.sessionCount,
    required this.totalDurationSec,
    required this.totalSessionPagesRead,
    required this.pagesRead,
    required this.completed,
    required this.isFavorited,
    required this.hasFavNote,
    required this.isDownloaded,
    required this.rating,
    required this.timestampMs,
  });

  final String gid;
  final GalleryHighlight highlight;
  final bool hasCover;
  final int sessionCount;
  final int totalDurationSec;
  final int totalSessionPagesRead;
  final int pagesRead;
  final bool completed;
  final bool isFavorited;
  final bool hasFavNote;
  final bool isDownloaded;
  final double rating;
  final int timestampMs;
}

class _CreatorBucket {
  _CreatorBucket({
    required this.name,
    required this.canonicalKey,
    required this.role,
    required this.namespace,
  });

  String name;
  final String canonicalKey;
  final String role;
  String? namespace;
  final Set<String> readGids = <String>{};
  final Set<String> favGids = <String>{};
  final Set<String> allGids = <String>{};
}

class _TagBucket {
  _TagBucket({
    required this.namespace,
    required this.key,
    required this.translatedName,
  });

  final String namespace;
  final String key;
  String translatedName;
  final Set<String> readGids = <String>{};
  final Set<String> localReadGids = <String>{};
  final Set<String> favGids = <String>{};
  final Set<String> allGids = <String>{};
}

class _RereadBucket {
  _RereadBucket(this.gid);

  final String gid;
  int sessionCount = 0;
  int totalDurationSec = 0;
  int totalPagesRead = 0;
}
