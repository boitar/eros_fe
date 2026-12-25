import 'dart:math' as math;

import 'package:eros_fe/utils/gallery_title.dart';

import '../models/annual_report_models.dart';
import 'annual_report_tag_rules.dart';
import 'annual_report_title_generator.dart';

/// 纯 Dart 年度报告聚合引擎。
///
/// 完全不依赖 Flutter Widgets / GetX / Isar，可直接放入 `Isolate.run` 执行。
abstract final class AnnualReportAggregator {
  static const int defaultTopLimit = 20;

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

    // 2) Phase 3 阅读会话按 gid 汇总（有数据时启用）。
    final sessions = config.includeSessionTelemetry
        ? input.readingSessions
        : const <AnnualReportSessionItem>[];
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

    // 4) 年度阅读总览 & 12 个月 / 24 小时分布。
    final monthlyBrowsed = List<int>.filled(12, 0);
    final monthlyCloudFav = List<int>.filled(12, 0);
    final monthlyEstimatedPages = List<int>.filled(12, 0);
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
        monthlyBrowsed[dt.month - 1] += 1;
        monthlyEstimatedPages[dt.month - 1] += itemEstimatedPages;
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

    // 云端收藏 12 个月分布
    for (final fav in fusedCloudFavs) {
      if (fav.favTime > 0) {
        final dt = DateTime.fromMillisecondsSinceEpoch(fav.favTime);
        monthlyCloudFav[dt.month - 1] += 1;
      }
    }

    // 如果离线历史没有小时记录但有阅读会话，补充作息统计
    if (hourCounts.every((c) => c == 0) && sessions.isNotEmpty) {
      for (final s in sessions) {
        if (s.startTime > 0) {
          final dt = DateTime.fromMillisecondsSinceEpoch(s.startTime);
          hourCounts[dt.hour] += 1;
        }
      }
    }

    final overview = AnnualReportOverview(
      totalBrowsed: input.historyItems.length,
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
      monthlyEstimatedPages: monthlyEstimatedPages,
      dailyReadCounts: dailyReadCounts,
    );

    final hourlyStats = _buildHourlyStats(hourCounts);

    // 5) 分类占比 & 语言占比（离线阅读 vs 收藏对比）。
    final favRecordsForComparison = useCloud
        ? fusedCloudFavs
            .map((e) => _ComparableGalleryMeta(
                  gid: e.gid,
                  category: e.category,
                  language: e.language,
                  tags: e.tags,
                  englishTitle: e.englishTitle,
                  japaneseTitle: e.japaneseTitle,
                  highlight: e.highlight,
                ))
            .toList(growable: false)
        : input.historyItems
            .where((e) => _isHistoryFavorited(e, cloudFavGidSet))
            .map((e) => _ComparableGalleryMeta(
                  gid: e.gid,
                  category: e.category,
                  language: _resolveLanguageForGallery(e),
                  tags: e.tags,
                  englishTitle: e.englishTitle,
                  japaneseTitle: e.japaneseTitle,
                  highlight: _highlightFromGallery(e),
                ))
            .toList(growable: false);

    final readRecordsForComparison = input.historyItems
        .map((e) => _ComparableGalleryMeta(
              gid: e.gid,
              category: e.category,
              language: _resolveLanguageForGallery(e),
              tags: e.tags,
              englishTitle: e.englishTitle,
              japaneseTitle: e.japaneseTitle,
              highlight: _highlightFromGallery(e),
            ))
        .toList(growable: false);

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
      tagTranslations: input.tagTranslations,
      translateTags: config.translateTags,
      limit: defaultTopLimit,
    );

    final tagRanks = _buildTagRankings(
      readItems: readRecordsForComparison,
      favItems: favRecordsForComparison,
      tagTranslations: input.tagTranslations,
      translateTags: config.translateTags,
      limit: defaultTopLimit,
    );

    // 7) 收藏与囤积回顾（离线口径 + 云端融合口径）。
    final collectionRecap = _buildCollectionRecap(
      input: input,
      historyFavoritedCount: historyFavoritedCount,
      fusedCloudFavs: fusedCloudFavs,
      useCloud: useCloud,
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
      collectionRecap: collectionRecap,
      sessionTelemetry: sessionTelemetry,
    );

    // 10) 透明数据口径说明。
    final coverage = _buildDataCoverageInfo(
      input: input,
      useCloud: useCloud,
      fusedCloudFavCount: fusedCloudFavs.length,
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
    required List<int> monthlyEstimatedPages,
    required Map<String, _DailyCounter> dailyReadCounts,
  }) {
    final buckets = List<MonthlyBucket>.generate(
      12,
      (i) => MonthlyBucket(
        month: i + 1,
        browsedCount: monthlyBrowsed[i],
        cloudFavCount: monthlyCloudFav[i],
        estimatedPages: monthlyEstimatedPages[i],
      ),
      growable: false,
    );

    int? mostActiveMonth;
    int mostActiveCount = 0;
    final hasRead = monthlyBrowsed.any((c) => c > 0);
    for (var i = 0; i < 12; i++) {
      final value = hasRead ? monthlyBrowsed[i] : monthlyCloudFav[i];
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

  static List<CreatorRankItem> _buildCreatorRanking({
    required List<_ComparableGalleryMeta> readItems,
    required List<_ComparableGalleryMeta> favItems,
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
        bucket.representative ??= item.highlight;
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
            representative: b.representative,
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
  }) _buildTagRankings({
    required List<_ComparableGalleryMeta> readItems,
    required List<_ComparableGalleryMeta> favItems,
    required Map<String, String> tagTranslations,
    required bool translateTags,
    required int limit,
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
          if (key == 'original') {
            // 原创同人允许保留在 parody 中，或视作正常条目统计。
          }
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

    List<TagRankItem> finalize(Map<String, _TagBucket> map) {
      final list = map.values
          .map((b) {
            final readCount = b.readGids.length;
            final favCount = b.favGids.length;
            final totalCount = b.allGids.length;
            final intersectionFav = b.readGids.intersection(b.favGids).length;
            final double favRate;
            if (readCount > 0) {
              // 优先反映「看过之后收藏」的转化率；若收藏记录远超离线阅读（例如纯云端补充），
              // 取 intersection 与 fav/total 之间更贴合实际的 [0, 1] 比例。
              favRate = intersectionFav > 0
                  ? intersectionFav / readCount
                  : (totalCount > 0 ? favCount / totalCount : 0.0);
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
      return List<TagRankItem>.unmodifiable(list.take(limit));
    }

    return (
      parodies: finalize(parodyBuckets),
      characters: finalize(characterBuckets),
      xpTags: finalize(xpBuckets),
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
          (fusedCloudFavs.isNotEmpty || summaryById.isNotEmpty),
      cloudFavYearAddedCount: totalCloudYearAdded,
      favcatDistribution: distribution,
      noteHighlights: List<FavNoteHighlight>.unmodifiable(notes.take(20)),
    );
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
    final byGid = <String, _RereadBucket>{};
    final activeDayKeys = <DateTime>{};

    for (final s in sessions) {
      final duration = math.max(0, s.durationSec);
      final pages = math.max(0, s.pagesRead);
      totalDurationSec += duration;
      totalPagesRead += pages;

      if (s.startTime > 0) {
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

    // 重刷 Top 画廊：同一 gid 至少 2 次阅读会话，按次数降序、同次数按总时长降序。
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
    );
  }

  static DataCoverageInfo _buildDataCoverageInfo({
    required AnnualReportAggregateInput input,
    required bool useCloud,
    required int fusedCloudFavCount,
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
  });

  final String gid;
  final String category;
  final String language;
  final List<AnnualReportTagInput> tags;
  final String englishTitle;
  final String japaneseTitle;
  final GalleryHighlight highlight;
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
  GalleryHighlight? representative;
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
