import 'dart:convert';

import 'package:eros_fe/annual_report/annual_report.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeLocalReportSource implements LocalReportSource {
  _FakeLocalReportSource({
    this.bounds = (null, null),
    this.histories = const <GalleryProvider>[],
    this.enrichmentByGid = const <String, GalleryProvider>{},
    this.caches = const <String, GalleryCache>{},
    this.localFavorites = const <GalleryProvider>[],
    this.downloads = const <GalleryTask>[],
    this.translations = const <String, String>{},
  });

  final (int?, int?) bounds;
  final List<GalleryProvider> histories;
  final Map<String, GalleryProvider> enrichmentByGid;
  final Map<String, GalleryCache> caches;
  final List<GalleryProvider> localFavorites;
  final List<GalleryTask> downloads;
  final Map<String, String> translations;

  @override
  Future<(int?, int?)> getHistoryTimeBounds() async => bounds;

  @override
  Future<List<GalleryProvider>> getHistoryInRange(int? startMs, int? endMs) async {
    if (startMs == null || endMs == null) {
      return histories;
    }
    return histories
        .where(
          (e) =>
              e.lastViewTime != null &&
              e.lastViewTime! >= startMs &&
              e.lastViewTime! < endMs,
        )
        .toList();
  }

  @override
  Future<GalleryProvider?> getHistoryByGid(String gid) async =>
      enrichmentByGid[gid];

  @override
  Map<String, GalleryCache> getAllCaches() => caches;

  @override
  List<GalleryProvider> getLocalFavorites() => localFavorites;

  @override
  Future<List<GalleryTask>> getDownloadTasksInRange(int? startMs, int? endMs) async {
    if (startMs == null || endMs == null) {
      return downloads;
    }
    return downloads
        .where((e) => e.addTime != null && e.addTime! >= startMs && e.addTime! < endMs)
        .toList();
  }

  @override
  Future<Map<String, String>> findTagTranslationsBatch(
    Iterable<(String, String)> pairs,
  ) async {
    final result = <String, String>{};
    for (final pair in pairs) {
      final key = '${pair.$1.toLowerCase()}:${pair.$2.toLowerCase()}';
      final hit = translations[key];
      if (hit != null) {
        result[key] = hit;
      }
    }
    return result;
  }

  @override
  Future<Map<String, ({String? name, String? intro})>> findTagInfoBatch(
    Iterable<(String, String)> pairs,
  ) async {
    final result = <String, ({String? name, String? intro})>{};
    for (final pair in pairs) {
      final key = '${pair.$1.toLowerCase()}:${pair.$2.toLowerCase()}';
      final hit = translations[key];
      if (hit != null) {
        result[key] = (name: hit, intro: null);
      }
    }
    return result;
  }
}

void main() {
  group('AnnualReportAggregator - offline mode', () {
    test('computes overview, monthly/hourly distributions, creators, noise filtering, and titles', () {
      final t1 = DateTime(2026, 2, 14, 2, 15).millisecondsSinceEpoch;
      final t2 = DateTime(2026, 2, 14, 3, 20).millisecondsSinceEpoch;
      final t3 = DateTime(2026, 8, 20, 22, 10).millisecondsSinceEpoch;
      final t4 = DateTime(2026, 11, 5, 1, 30).millisecondsSinceEpoch;
      final t5 = DateTime(2026, 12, 20, 4, 5).millisecondsSinceEpoch;

      final historyItems = <AnnualReportGalleryItem>[
        AnnualReportGalleryItem(
          gid: '1',
          englishTitle: '[CircleA (ArtistAlpha)] Story One [Chinese]',
          category: 'Doujinshi',
          language: 'Chinese',
          filecount: 30,
          filesize: 15000000,
          rating: 4.8,
          lastViewTime: t1,
          favcat: '1',
          favTitle: '精选',
          hasFullDetailTags: true,
          tags: const [
            AnnualReportTagInput(namespace: 'artist', key: 'artistalpha'),
            AnnualReportTagInput(namespace: 'parody', key: 'blue archive'),
            AnnualReportTagInput(namespace: 'character', key: 'shiroko'),
            AnnualReportTagInput(namespace: 'female', key: 'stockings'),
            AnnualReportTagInput(namespace: 'female', key: 'sole female'),
            AnnualReportTagInput(namespace: 'other', key: 'full color'),
            AnnualReportTagInput(namespace: 'other', key: 'uncensored'),
            AnnualReportTagInput(namespace: 'language', key: 'chinese'),
            AnnualReportTagInput(namespace: 'language', key: 'translated'),
          ],
        ),
        AnnualReportGalleryItem(
          gid: '2',
          englishTitle: '[Pixiv] [CircleB (ArtistBeta)] Story Two [Japanese]',
          category: 'Doujinshi',
          language: 'Japanese',
          filecount: 120,
          filesize: 60000000,
          rating: 4.95,
          lastViewTime: t2,
          hasFullDetailTags: false,
          tags: const [
            AnnualReportTagInput(namespace: 'female', key: 'stockings'),
            AnnualReportTagInput(namespace: 'female', key: 'glasses'),
            AnnualReportTagInput(namespace: 'other', key: 'mosaic censorship'),
          ],
        ),
        AnnualReportGalleryItem(
          gid: '3',
          englishTitle: '[CircleA (ArtistAlpha)] Story Three [Chinese]',
          category: 'Manga',
          language: 'Chinese',
          filecount: 50,
          filesize: 25000000,
          rating: 4.2,
          lastViewTime: t3,
          favcat: '2',
          favTitle: '收藏2',
          hasFullDetailTags: true,
          tags: const [
            AnnualReportTagInput(namespace: 'artist', key: 'artistalpha'),
            AnnualReportTagInput(namespace: 'female', key: 'stockings'),
          ],
        ),
        AnnualReportGalleryItem(
          gid: '4',
          englishTitle: 'Unopened Gallery',
          category: 'Artist CG',
          language: 'English',
          filecount: 20,
          filesize: 10000000,
          rating: 4.0,
          lastViewTime: t4,
        ),
        AnnualReportGalleryItem(
          gid: '5',
          englishTitle: '[CircleA (ArtistAlpha)] Year End Finale',
          category: 'Doujinshi',
          language: 'Chinese',
          filecount: 40,
          filesize: 20000000,
          rating: 4.6,
          lastViewTime: t5,
          hasFullDetailTags: true,
          tags: const [
            AnnualReportTagInput(namespace: 'artist', key: 'artistalpha'),
          ],
        ),
      ];

      final caches = <String, AnnualReportCacheItem>{
        '1': const AnnualReportCacheItem(gid: '1', lastIndex: 29), // 30/30 完读
        '2': const AnnualReportCacheItem(gid: '2', lastIndex: 59), // 60/120
        '3': const AnnualReportCacheItem(gid: '3', lastIndex: 49), // 50/50 完读
        // gid 4 未翻开
        '5': const AnnualReportCacheItem(gid: '5', lastIndex: 39), // 40/40 完读
      };

      final localFavs = <AnnualReportGalleryItem>[
        AnnualReportGalleryItem(
          gid: 'lf-new',
          englishTitle: 'New Local Fav',
          localFav: true,
          localFavTime: DateTime(2026, 5, 1).millisecondsSinceEpoch,
        ),
        const AnnualReportGalleryItem(
          gid: 'lf-legacy',
          englishTitle: 'Legacy Local Fav without timestamp',
          localFav: true,
          localFavTime: null,
        ),
      ];

      final downloads = <AnnualReportDownloadItem>[
        AnnualReportDownloadItem(
          gid: '1',
          title: 'Story One',
          fileCount: 30,
          addTime: t1,
        ),
        AnnualReportDownloadItem(
          gid: '2',
          title: 'Story Two',
          fileCount: 120,
          addTime: t2,
        ),
      ];

      final input = AnnualReportAggregateInput(
        config: const AnnualReportConfig(
          year: 2026,
          mode: AnnualReportDataMode.offline,
          translateTags: true,
        ),
        rangeStartMs: DateTime(2026, 1, 1).millisecondsSinceEpoch,
        rangeEndMs: DateTime(2027, 1, 1).millisecondsSinceEpoch,
        earliestHistoryMs: t1,
        latestHistoryMs: t5,
        historyItems: historyItems,
        galleryCaches: caches,
        localFavorites: localFavs,
        downloadTasks: downloads,
        tagTranslations: const <String, String>{
          'female:stockings': '长筒袜',
          'female:glasses': '眼镜',
          'parody:blue archive': '蔚蓝档案',
          'character:shiroko': '白子',
        },
        generatedAtMs: DateTime(2026, 12, 25).millisecondsSinceEpoch,
      );

      final report = AnnualReportAggregator.aggregate(input);

      // 总览指标
      expect(report.overview.totalBrowsed, 5);
      expect(report.overview.actuallyOpened, 4);
      expect(report.overview.estimatedPagesRead, 30 + 60 + 50 + 40);
      expect(report.overview.completedCount, 3);
      expect(report.overview.completionRate, closeTo(0.75, 1e-6));
      expect(report.overview.averagePages, closeTo((30 + 120 + 50 + 20 + 40) / 5, 1e-6));
      expect(report.overview.totalFileSizeBytes, 130000000);
      expect(report.overview.thickestGallery?.gid, '2');
      expect(report.overview.highestRatedGallery?.gid, '2');
      expect(report.overview.firstGalleryOfYear?.gid, '1');
      expect(report.overview.lastGalleryOfYear?.gid, '5');

      // 月度与单日峰值
      expect(report.monthlyStats.months, hasLength(12));
      expect(report.monthlyStats.mostActiveMonth, 2);
      expect(report.monthlyStats.mostActiveMonthCount, 2);
      expect(report.monthlyStats.busiestDay?.dateKey, '2026-02-14');
      expect(report.monthlyStats.busiestDay?.count, 2);

      // 24 小时作息与深夜比例（5 本中有 4 本在 00:00~05:59）
      expect(report.hourlyStats.hourCounts, hasLength(24));
      expect(report.hourlyStats.lateNightCount, 4);
      expect(report.hourlyStats.lateNightRatio, closeTo(0.8, 1e-6));
      expect(report.hourlyStats.peakPeriodStartHour, 0);

      // 创作者排行（tagGroup + 标题回退，过滤了 [Pixiv]）
      expect(report.topCreators.first.canonicalKey, 'artistalpha');
      expect(report.topCreators.first.totalCount, 3);
      expect(
        report.topCreators.any((c) => c.canonicalKey == 'artistbeta'),
        isTrue,
      );
      expect(
        report.topCreators.any((c) => c.canonicalKey == 'pixiv'),
        isFalse,
      );

      // 噪声标签过滤 & 中文翻译注入
      final xpKeys = report.topXpTags.map((t) => t.key).toList();
      expect(xpKeys, containsAll(['stockings', 'glasses']));
      expect(xpKeys, isNot(contains('sole female')));
      expect(xpKeys, isNot(contains('full color')));
      expect(xpKeys, isNot(contains('uncensored')));
      expect(xpKeys, isNot(contains('mosaic censorship')));
      expect(report.topXpTags.first.translatedName, '长筒袜');
      expect(report.topXpTags.first.readCount, 3);
      expect(report.topXpTags.first.favConversionRate, closeTo(2 / 3, 1e-6));

      expect(report.topParodies.single.translatedName, '蔚蓝档案');
      expect(report.topCharacters.single.translatedName, '白子');

      // 离线收藏与下载回顾
      expect(report.collectionRecap.historyFavoritedCount, 2);
      expect(report.collectionRecap.historyFavConversionRate, closeTo(0.4, 1e-6));
      expect(report.collectionRecap.localFavTotalCount, 2);
      expect(report.collectionRecap.localFavYearAddedCount, 1);
      expect(report.collectionRecap.localFavTimestampedCount, 1);
      expect(report.collectionRecap.downloadGalleryCount, 2);
      expect(report.collectionRecap.downloadTotalPages, 150);
      expect(report.collectionRecap.hasCloudFavorites, isFalse);

      // 年度称号（正常版 vs 脱敏版独立输出）
      expect(report.titles.normal.title, isNotEmpty);
      expect(report.titles.safe.title, isNotEmpty);
      expect(report.titles.normal.title, isNot(report.titles.safe.title));
      expect(report.titles.safe.title, isNot(contains('绅士')));
      expect(report.titles.safe.title, isNot(contains('老司机')));
      expect(report.titles.safe.subtitle, isNot(contains('施法')));
      expect(report.titles.safe.title, isNot(contains('长筒袜')));

      // 无 Phase 3 会话时保持禁用状态
      expect(report.sessionTelemetry.hasSessionTelemetry, isFalse);
      expect(report.coverage.hasSessionTelemetry, isFalse);
      expect(report.coverage.notes, isNotEmpty);
    });
  });

  group('Smart representative picking (Phase 3 & historical scoring)', () {
    test('prefers Phase 3 mostReread and longestDuration, while prioritizing covered galleries', () {
      final t1 = DateTime(2026, 3, 1, 20, 0).millisecondsSinceEpoch;
      final t2 = DateTime(2026, 4, 1, 20, 0).millisecondsSinceEpoch;
      final t3 = DateTime(2026, 5, 1, 20, 0).millisecondsSinceEpoch;

      final history = <AnnualReportGalleryItem>[
        // gid 1: 无封面，但重刷 5 次 -> 应让位给有封面的候选
        AnnualReportGalleryItem(
          gid: '1',
          englishTitle: 'No Cover Heavy Reread',
          imgUrl: '',
          category: 'Doujinshi',
          filecount: 40,
          rating: 5.0,
          lastViewTime: t1,
          hasFullDetailTags: true,
          tags: const [
            AnnualReportTagInput(namespace: 'artist', key: 'alpha'),
            AnnualReportTagInput(namespace: 'parody', key: 'fate'),
          ],
        ),
        // gid 2: 有封面，重刷 3 次 -> 赢得 alpha 与 fate 的代表作 (mostReread)
        AnnualReportGalleryItem(
          gid: '2',
          englishTitle: 'Covered Reread Winner',
          imgUrl: 'https://ehgt.org/2.jpg',
          category: 'Doujinshi',
          filecount: 30,
          rating: 4.1,
          lastViewTime: t2,
          hasFullDetailTags: true,
          tags: const [
            AnnualReportTagInput(namespace: 'artist', key: 'alpha'),
            AnnualReportTagInput(namespace: 'parody', key: 'fate'),
            AnnualReportTagInput(namespace: 'character', key: 'saber'),
          ],
        ),
        // gid 3: 有封面，单次会话但停留 900s -> 仅在 beta 下赢得 longestDuration
        AnnualReportGalleryItem(
          gid: '3',
          englishTitle: 'Covered Long Session',
          imgUrl: 'https://ehgt.org/3.jpg',
          category: 'Doujinshi',
          filecount: 50,
          rating: 4.9,
          lastViewTime: t3,
          hasFullDetailTags: true,
          tags: const [
            AnnualReportTagInput(namespace: 'artist', key: 'alpha'),
            AnnualReportTagInput(namespace: 'artist', key: 'beta'),
            AnnualReportTagInput(namespace: 'parody', key: 'fate'),
          ],
        ),
        // gid 4: beta 下也有单次会话但停留较短 (120s)
        AnnualReportGalleryItem(
          gid: '4',
          englishTitle: 'Covered Short Session',
          imgUrl: 'https://ehgt.org/4.jpg',
          category: 'Doujinshi',
          filecount: 80,
          rating: 4.95,
          lastViewTime: t3,
          hasFullDetailTags: true,
          tags: const [
            AnnualReportTagInput(namespace: 'artist', key: 'beta'),
          ],
        ),
      ];

      final sessions = <AnnualReportSessionItem>[
        for (var i = 0; i < 5; i++)
          AnnualReportSessionItem(
            gid: '1',
            startTime: t1 + i * 3600000,
            endTime: t1 + i * 3600000 + 300000,
            durationSec: 300,
            pagesRead: 30,
            maxPageIndex: 29,
            totalPages: 40,
            completed: false,
          ),
        for (var i = 0; i < 3; i++)
          AnnualReportSessionItem(
            gid: '2',
            startTime: t2 + i * 3600000,
            endTime: t2 + i * 3600000 + 180000,
            durationSec: 180,
            pagesRead: 25,
            maxPageIndex: 29,
            totalPages: 30,
            completed: true,
          ),
        AnnualReportSessionItem(
          gid: '3',
          startTime: t3,
          endTime: t3 + 900000,
          durationSec: 900,
          pagesRead: 45,
          maxPageIndex: 44,
          totalPages: 50,
          completed: false,
        ),
        AnnualReportSessionItem(
          gid: '4',
          startTime: t3,
          endTime: t3 + 120000,
          durationSec: 120,
          pagesRead: 10,
          maxPageIndex: 9,
          totalPages: 80,
          completed: false,
        ),
      ];

      final report = AnnualReportAggregator.aggregate(
        AnnualReportAggregateInput(
          config: const AnnualReportConfig(year: 2026),
          historyItems: history,
          readingSessions: sessions,
          generatedAtMs: t3,
        ),
      );

      final alpha = report.topCreators.firstWhere((c) => c.canonicalKey == 'alpha');
      expect(alpha.representative?.gid, '2');
      expect(alpha.representative?.pickReason, RepresentativePickReason.mostReread);
      expect(alpha.representative?.sessionCount, 3);
      expect(alpha.representative?.totalDurationSec, 540);
      expect(alpha.representative?.completed, isTrue);

      final beta = report.topCreators.firstWhere((c) => c.canonicalKey == 'beta');
      expect(beta.representative?.gid, '3');
      expect(beta.representative?.pickReason, RepresentativePickReason.longestDuration);
      expect(beta.representative?.sessionCount, 1);
      expect(beta.representative?.totalDurationSec, 900);

      final fate = report.topParodies.firstWhere((t) => t.key == 'fate');
      expect(fate.representative?.gid, '2');
      expect(fate.representative?.pickReason, RepresentativePickReason.mostReread);

      final saber = report.topCharacters.firstWhere((t) => t.key == 'saber');
      expect(saber.representative?.gid, '2');
      expect(saber.representative?.pickReason, RepresentativePickReason.mostReread);
    });

    test('uses historical multi-signal scoring without fabricating session metrics', () {
      final t1 = DateTime(2026, 2, 1).millisecondsSinceEpoch;
      final t2 = DateTime(2026, 6, 1).millisecondsSinceEpoch;

      final history = <AnnualReportGalleryItem>[
        // artist c1: gid 10 超长 500 页未完读未收藏 vs gid 11 仅 28 页但完读+收藏
        AnnualReportGalleryItem(
          gid: '10',
          englishTitle: 'Huge Unfinished CG Pack',
          imgUrl: 'https://ehgt.org/10.jpg',
          category: 'Image Set',
          filecount: 500,
          rating: 4.5,
          lastViewTime: t2,
          hasFullDetailTags: true,
          tags: const [AnnualReportTagInput(namespace: 'artist', key: 'c1')],
        ),
        AnnualReportGalleryItem(
          gid: '11',
          englishTitle: 'Completed Fav Gem',
          imgUrl: 'https://ehgt.org/11.jpg',
          category: 'Doujinshi',
          filecount: 28,
          rating: 4.6,
          lastViewTime: t1,
          favcat: '1',
          favTitle: '精选',
          hasFullDetailTags: true,
          tags: const [AnnualReportTagInput(namespace: 'artist', key: 'c1')],
        ),
        // artist c2: 仅有收藏差异，带 favNote 的应胜过无备注收藏
        AnnualReportGalleryItem(
          gid: '20',
          englishTitle: 'Plain Fav',
          imgUrl: 'https://ehgt.org/20.jpg',
          category: 'Manga',
          filecount: 30,
          rating: 4.2,
          lastViewTime: t2,
          favcat: '1',
          favTitle: '精选',
          hasFullDetailTags: true,
          tags: const [AnnualReportTagInput(namespace: 'artist', key: 'c2')],
        ),
        AnnualReportGalleryItem(
          gid: '21',
          englishTitle: 'Noted Fav',
          imgUrl: 'https://ehgt.org/21.jpg',
          category: 'Manga',
          filecount: 30,
          rating: 4.2,
          lastViewTime: t1,
          favcat: '1',
          favTitle: '精选',
          favNote: '神级分镜',
          hasFullDetailTags: true,
          tags: const [AnnualReportTagInput(namespace: 'artist', key: 'c2')],
        ),
        // artist c3: 已下载胜过普通高分未读
        AnnualReportGalleryItem(
          gid: '30',
          englishTitle: 'Only High Rated',
          imgUrl: 'https://ehgt.org/30.jpg',
          category: 'Manga',
          filecount: 24,
          rating: 4.9,
          lastViewTime: t2,
          hasFullDetailTags: true,
          tags: const [AnnualReportTagInput(namespace: 'artist', key: 'c3')],
        ),
        AnnualReportGalleryItem(
          gid: '31',
          englishTitle: 'Downloaded Keeper',
          imgUrl: 'https://ehgt.org/31.jpg',
          category: 'Manga',
          filecount: 24,
          rating: 4.3,
          lastViewTime: t1,
          hasFullDetailTags: true,
          tags: const [AnnualReportTagInput(namespace: 'artist', key: 'c3')],
        ),
        // artist c4: 均未读未收藏未下载未评分 -> 按 recent 选最新
        AnnualReportGalleryItem(
          gid: '40',
          englishTitle: 'Older Plain',
          imgUrl: 'https://ehgt.org/40.jpg',
          category: 'Manga',
          filecount: 20,
          lastViewTime: t1,
          hasFullDetailTags: true,
          tags: const [AnnualReportTagInput(namespace: 'artist', key: 'c4')],
        ),
        AnnualReportGalleryItem(
          gid: '41',
          englishTitle: 'Newer Plain',
          imgUrl: 'https://ehgt.org/41.jpg',
          category: 'Manga',
          filecount: 20,
          lastViewTime: t2,
          hasFullDetailTags: true,
          tags: const [AnnualReportTagInput(namespace: 'artist', key: 'c4')],
        ),
      ];

      final report = AnnualReportAggregator.aggregate(
        AnnualReportAggregateInput(
          config: const AnnualReportConfig(year: 2026),
          historyItems: history,
          galleryCaches: const {
            '10': AnnualReportCacheItem(gid: '10', lastIndex: 250),
            '11': AnnualReportCacheItem(gid: '11', lastIndex: 27),
          },
          downloadTasks: [
            AnnualReportDownloadItem(
              gid: '31',
              title: 'Downloaded Keeper',
              fileCount: 24,
              addTime: t1,
            ),
          ],
          generatedAtMs: t2,
        ),
      );

      final c1 = report.topCreators.firstWhere((c) => c.canonicalKey == 'c1');
      expect(c1.representative?.gid, '11');
      expect(
        c1.representative?.pickReason,
        RepresentativePickReason.completedFavorited,
      );
      expect(c1.representative?.sessionCount, 0);
      expect(c1.representative?.totalDurationSec, 0);
      expect(c1.representative?.completed, isTrue);
      expect(c1.representative?.isFavorited, isTrue);

      final c2 = report.topCreators.firstWhere((c) => c.canonicalKey == 'c2');
      expect(c2.representative?.gid, '21');
      expect(c2.representative?.pickReason, RepresentativePickReason.favorited);
      expect(c2.representative?.isFavorited, isTrue);

      final c3 = report.topCreators.firstWhere((c) => c.canonicalKey == 'c3');
      expect(c3.representative?.gid, '31');
      expect(c3.representative?.pickReason, RepresentativePickReason.downloaded);
      expect(c3.representative?.isDownloaded, isTrue);

      final c4 = report.topCreators.firstWhere((c) => c.canonicalKey == 'c4');
      expect(c4.representative?.gid, '41');
      expect(c4.representative?.pickReason, RepresentativePickReason.recent);
    });
  });

  group('XpContrastInsights & expressive normal vs safe titles', () {
    test('detects fatalSwitchTag and secretCravingTag without overlap and drives dynamic normal titles', () {
      final baseTs = DateTime(2026, 7, 1, 15, 0).millisecondsSinceEpoch;
      final items = <AnnualReportGalleryItem>[
        // stockings: 看 4 本收 4 本 (100%) -> fatalSwitchTag
        for (var i = 0; i < 4; i++)
          AnnualReportGalleryItem(
            gid: 'f-$i',
            englishTitle: 'Stockings $i',
            imgUrl: 'https://ehgt.org/f$i.jpg',
            category: 'Doujinshi',
            filecount: 30,
            lastViewTime: baseTs + i * 60000,
            favcat: '1',
            favTitle: '精选',
            hasFullDetailTags: true,
            tags: const [
              AnnualReportTagInput(namespace: 'female', key: 'stockings'),
            ],
          ),
        // tentacle: 看 5 本收 0 本 (0%) -> secretCravingTag
        for (var i = 0; i < 5; i++)
          AnnualReportGalleryItem(
            gid: 's-$i',
            englishTitle: 'Secret $i',
            imgUrl: 'https://ehgt.org/s$i.jpg',
            category: 'Doujinshi',
            filecount: 25,
            lastViewTime: baseTs + (10 + i) * 60000,
            hasFullDetailTags: true,
            tags: const [
              AnnualReportTagInput(namespace: 'female', key: 'tentacles'),
            ],
          ),
      ];

      final report = AnnualReportAggregator.aggregate(
        AnnualReportAggregateInput(
          config: const AnnualReportConfig(year: 2026, translateTags: true),
          historyItems: items,
          tagTranslations: const {
            'female:stockings': '黑丝',
            'female:tentacles': '触手',
          },
          generatedAtMs: baseTs,
        ),
      );

      expect(report.xpContrastInsights.hasAny, isTrue);
      expect(report.xpContrastInsights.fatalSwitchTag?.key, 'stockings');
      expect(report.xpContrastInsights.fatalSwitchTag?.translatedName, '黑丝');
      expect(report.xpContrastInsights.fatalSwitchTag?.favConversionRate, 1.0);
      expect(report.xpContrastInsights.secretCravingTag?.key, 'tentacles');
      expect(report.xpContrastInsights.secretCravingTag?.translatedName, '触手');
      expect(report.xpContrastInsights.secretCravingTag?.favConversionRate, 0.0);

      // normal 版动态嵌入致命开关与嘴硬反差梗，safe 版完全脱敏
      expect(report.titles.normal.personaKey, 'fatal_xp_hunter');
      expect(report.titles.normal.title, contains('黑丝'));
      expect(report.titles.normal.subtitle, contains('触手'));
      expect(report.titles.safe.title, isNot(contains('黑丝')));
      expect(report.titles.safe.title, isNot(contains('触手')));
      expect(report.titles.safe.subtitle, isNot(contains('黑丝')));
      expect(report.titles.safe.subtitle, isNot(contains('触手')));
      expect(report.titles.safe.title, isNot(contains('绅士')));
    });

    test('falls back to readCount >= 2 for fatalSwitch and >= 3 for secretCraving', () {
      final baseTs = DateTime(2026, 8, 1, 14, 0).millisecondsSinceEpoch;
      final items = <AnnualReportGalleryItem>[
        // maid: 看 2 本收 2 本 (兜底 >= 2)
        for (var i = 0; i < 2; i++)
          AnnualReportGalleryItem(
            gid: 'm-$i',
            englishTitle: 'Maid $i',
            category: 'Manga',
            filecount: 20,
            lastViewTime: baseTs + i * 1000,
            favcat: '1',
            hasFullDetailTags: true,
            tags: const [AnnualReportTagInput(namespace: 'female', key: 'maid')],
          ),
        // glasses: 看 3 本收 0 本 (兜底 >= 3)
        for (var i = 0; i < 3; i++)
          AnnualReportGalleryItem(
            gid: 'g-$i',
            englishTitle: 'Glasses $i',
            category: 'Manga',
            filecount: 20,
            lastViewTime: baseTs + (10 + i) * 1000,
            hasFullDetailTags: true,
            tags: const [
              AnnualReportTagInput(namespace: 'female', key: 'glasses'),
            ],
          ),
      ];

      final report = AnnualReportAggregator.aggregate(
        AnnualReportAggregateInput(
          config: const AnnualReportConfig(year: 2026, translateTags: true),
          historyItems: items,
          tagTranslations: const {
            'female:maid': '女仆',
            'female:glasses': '眼镜',
          },
          generatedAtMs: baseTs,
        ),
      );

      expect(report.xpContrastInsights.fatalSwitchTag?.key, 'maid');
      expect(report.xpContrastInsights.secretCravingTag?.key, 'glasses');
    });

    test('midnight normal title weaves specific late hour and top XP while safe title stays clean', () {
      final items = <AnnualReportGalleryItem>[
        for (var i = 0; i < 6; i++)
          AnnualReportGalleryItem(
            gid: 'n-$i',
            englishTitle: 'Late Night $i',
            category: 'Doujinshi',
            filecount: 32,
            lastViewTime: DateTime(2026, 9, 1 + i, 2, 15).millisecondsSinceEpoch,
            hasFullDetailTags: true,
            tags: const [
              AnnualReportTagInput(namespace: 'female', key: 'ponytail'),
            ],
          ),
      ];

      final report = AnnualReportAggregator.aggregate(
        AnnualReportAggregateInput(
          config: const AnnualReportConfig(year: 2026, translateTags: true),
          historyItems: items,
          tagTranslations: const {'female:ponytail': '马尾'},
          generatedAtMs: DateTime(2026, 12, 25).millisecondsSinceEpoch,
        ),
      );

      expect(report.titles.normal.personaKey, 'midnight_connoisseur');
      expect(report.titles.normal.title, contains('凌晨两点'));
      expect(report.titles.normal.title, contains('马尾'));
      expect(report.titles.safe.title, isNot(contains('马尾')));
      expect(report.titles.safe.title, isNot(contains('老司机')));
      expect(report.titles.safe.subtitle, isNot(contains('施法')));
    });
  });

  group('AnnualReportAggregator - cloud fusion & Phase 3 telemetry', () {
    test('left-joins cloud favorites with local ViewHistory details without duplicating read count', () {
      final favMs1 = DateTime(2026, 3, 10, 15, 0).millisecondsSinceEpoch;
      final favMs2 = DateTime(2026, 7, 22, 20, 0).millisecondsSinceEpoch;

      final input = AnnualReportAggregateInput(
        config: const AnnualReportConfig(
          year: 2026,
          mode: AnnualReportDataMode.cloudFused,
          memberId: 'u1',
          translateTags: true,
        ),
        rangeStartMs: DateTime(2026, 1, 1).millisecondsSinceEpoch,
        rangeEndMs: DateTime(2027, 1, 1).millisecondsSinceEpoch,
        historyItems: const <AnnualReportGalleryItem>[],
        // 本地去年看过的完整详情，通过左连接补齐给今年的云端收藏，但不污染今年浏览本数
        enrichmentGalleries: const <String, AnnualReportGalleryItem>{
          '9001': AnnualReportGalleryItem(
            gid: '9001',
            token: 'tok9001',
            englishTitle: '[EnrichedCircle (EnrichedArtist)] Enriched Book',
            category: 'Doujinshi',
            language: 'Chinese',
            filecount: 64,
            hasFullDetailTags: true,
            tags: [
              AnnualReportTagInput(namespace: 'artist', key: 'enrichedartist'),
              AnnualReportTagInput(namespace: 'parody', key: 'touhou project'),
              AnnualReportTagInput(namespace: 'female', key: 'maid'),
            ],
          ),
        },
        cloudFavorites: <AnnualReportCloudFavItem>[
          AnnualReportCloudFavItem(
            gid: '9001',
            token: 'tok9001',
            title: 'Short Cloud Title',
            imgUrl: 'https://ehgt.org/9001.jpg',
            category: 'Doujinshi',
            filecount: 64,
            favcat: '1',
            favTitle: '必看收藏',
            favTime: favMs1,
            favNote: '画风神级',
            // 列表 simpleTags 残缺，应由 enrichmentGalleries 的完整 tagGroup 补齐
            tags: const [
              AnnualReportTagInput(namespace: 'language', key: 'chinese'),
            ],
          ),
          AnnualReportCloudFavItem(
            gid: '9002',
            token: 'tok9002',
            title: '[CloudOnly (SoloArtist)] Cloud Only Book [Japanese]',
            imgUrl: 'https://ehgt.org/9002.jpg',
            category: 'Manga',
            filecount: 28,
            favcat: '6',
            favTitle: '日语原版',
            favTime: favMs2,
            favNote: '生肉精翻预定',
            tags: const [
              AnnualReportTagInput(namespace: 'language', key: 'japanese'),
              AnnualReportTagInput(namespace: 'female', key: 'ponytail'),
            ],
          ),
        ],
        cloudFavcatSummaries: const [
          AnnualReportFavcatSummary(favId: '1', favTitle: '必看收藏', totNum: 88),
          AnnualReportFavcatSummary(favId: '6', favTitle: '日语原版', totNum: 42),
        ],
        syncMeta: AnnualReportSyncMetaSnapshot(
          year: 2026,
          lastSyncTime: DateTime(2026, 12, 25).millisecondsSinceEpoch,
          yearSealed: false,
        ),
        readingSessions: <AnnualReportSessionItem>[
          // gid 9001 重刷 3 次，跨 3 天连续阅读
          AnnualReportSessionItem(
            gid: '9001',
            startTime: DateTime(2026, 6, 1, 21, 0).millisecondsSinceEpoch,
            endTime: DateTime(2026, 6, 1, 21, 10).millisecondsSinceEpoch,
            durationSec: 600,
            pagesRead: 30,
            maxPageIndex: 29,
            totalPages: 64,
            completed: false,
          ),
          AnnualReportSessionItem(
            gid: '9001',
            startTime: DateTime(2026, 6, 2, 22, 0).millisecondsSinceEpoch,
            endTime: DateTime(2026, 6, 2, 22, 15).millisecondsSinceEpoch,
            durationSec: 900,
            pagesRead: 34,
            maxPageIndex: 63,
            totalPages: 64,
            completed: true,
          ),
          AnnualReportSessionItem(
            gid: '9001',
            startTime: DateTime(2026, 6, 3, 23, 0).millisecondsSinceEpoch,
            endTime: DateTime(2026, 6, 3, 23, 5).millisecondsSinceEpoch,
            durationSec: 300,
            pagesRead: 12,
            maxPageIndex: 11,
            totalPages: 64,
            completed: false,
          ),
          // 断开几天后，连续 2 天
          AnnualReportSessionItem(
            gid: '9002',
            startTime: DateTime(2026, 6, 10, 10, 0).millisecondsSinceEpoch,
            endTime: DateTime(2026, 6, 10, 10, 3).millisecondsSinceEpoch,
            durationSec: 180,
            pagesRead: 10,
            maxPageIndex: 9,
            totalPages: 28,
            completed: false,
          ),
          AnnualReportSessionItem(
            gid: '9002',
            startTime: DateTime(2026, 6, 11, 10, 0).millisecondsSinceEpoch,
            endTime: DateTime(2026, 6, 11, 10, 2).millisecondsSinceEpoch,
            durationSec: 120,
            pagesRead: 18,
            maxPageIndex: 27,
            totalPages: 28,
            completed: true,
          ),
        ],
        tagTranslations: const {
          'female:maid': '女仆',
          'female:ponytail': '马尾',
          'parody:touhou project': '东方Project',
        },
        generatedAtMs: DateTime(2026, 12, 25).millisecondsSinceEpoch,
      );

      final report = AnnualReportAggregator.aggregate(input);

      // 跨设备云端收藏足迹融入总览：localBrowsedCount 仍为 0，cloudOnlyFootprintCount 为 2，totalBrowsed 为 2
      expect(report.overview.localBrowsedCount, 0);
      expect(report.overview.cloudOnlyFootprintCount, 2);
      expect(report.overview.totalBrowsed, 2);
      expect(report.collectionRecap.hasCloudFavorites, isTrue);
      expect(report.collectionRecap.cloudFavYearAddedCount, 2);

      // 10 个收藏夹分布完整且含色值与快照总数
      expect(report.collectionRecap.favcatDistribution, hasLength(10));
      final fav1 = report.collectionRecap.favcatDistribution[1];
      expect(fav1.title, '必看收藏');
      expect(fav1.yearAddedCount, 1);
      expect(fav1.totalSnapshotCount, 88);
      expect(fav1.colorValue, 0xffDE1C31);
      expect(fav1.ratio, closeTo(0.5, 1e-6));

      // 精选收藏备注按时间降序
      expect(report.collectionRecap.noteHighlights, hasLength(2));
      expect(report.collectionRecap.noteHighlights.first.gid, '9002');
      expect(report.collectionRecap.noteHighlights.first.note, '生肉精翻预定');

      // 元数据左连接补齐：9001 拿到了本地 tagGroup 的 maid / touhou project / enrichedartist，
      // 9002 消费了云端 simpleTags 的 ponytail 与标题解析的 SoloArtist。
      expect(report.topParodies.single.translatedName, '东方Project');
      expect(
        report.topXpTags.map((t) => t.translatedName).toSet(),
        {'女仆', '马尾'},
      );
      expect(
        report.topCreators.map((c) => c.canonicalKey),
        containsAll(['enrichedartist', 'soloartist']),
      );

      // Phase 3 阅读会话增强统计
      expect(report.sessionTelemetry.hasSessionTelemetry, isTrue);
      expect(report.sessionTelemetry.sessionCount, 5);
      expect(report.sessionTelemetry.totalDurationSec, 2100);
      expect(report.sessionTelemetry.totalSessionPagesRead, 104);
      expect(report.sessionTelemetry.longestStreakDays, 3);
      expect(report.sessionTelemetry.longestStreakStartDate, '2026-06-01');
      expect(report.sessionTelemetry.longestStreakEndDate, '2026-06-03');
      expect(report.sessionTelemetry.topRereads, hasLength(2));
      expect(report.sessionTelemetry.topRereads.first.gid, '9001');
      expect(report.sessionTelemetry.topRereads.first.sessionCount, 3);
      expect(report.sessionTelemetry.topRereads.first.totalDurationSec, 1800);
    });
  });

  group('AnnualReportRepository (end-to-end with Isolate.run)', () {
    test('runs aggregation in real Isolate.run and discovers available years', () async {
      final store = InMemoryAnnualReportStore();
      await store.upsertCloudFavorites([
        CloudFavoriteRecord(
          memberId: 'm42',
          gid: '5001',
          token: 'tok5001',
          title: '[IsoGroup (IsoArtist)] Isolate Test',
          imgUrl: 'https://ehgt.org/5001.jpg',
          category: 'Doujinshi',
          filecount: 36,
          favcat: '3',
          favTitle: '收藏3',
          favTime: DateTime(2025, 4, 15, 12, 0).millisecondsSinceEpoch,
          favNote: 'isolate ok',
          simpleTagsJson: jsonEncode([
            const SimpleTag(
              text: 'stockings',
              translat: 'stockings',
              namespace: 'female',
            ).toJson(),
          ]),
          syncedAt: DateTime(2026, 12, 25).millisecondsSinceEpoch,
        ),
      ]);

      final localSource = _FakeLocalReportSource(
        bounds: (
          DateTime(2024, 3, 1).millisecondsSinceEpoch,
          DateTime(2026, 11, 1).millisecondsSinceEpoch,
        ),
        histories: [
          GalleryProvider(
            gid: '5002',
            token: 'tok5002',
            englishTitle: 'History 2025 Book',
            category: 'Manga',
            language: 'Chinese',
            filecount: '40',
            rating: 4.5,
            lastViewTime: DateTime(2025, 5, 20, 21, 0).millisecondsSinceEpoch,
          ),
        ],
        enrichmentByGid: const {
          '5001': GalleryProvider(
            gid: '5001',
            token: 'tok5001',
            englishTitle: '[IsoGroup (IsoArtist)] Isolate Test',
            language: 'Chinese',
            tagGroup: [
              TagGroup(
                tagType: 'female',
                galleryTags: [
                  GalleryTag(
                    title: 'stockings',
                    type: 'female',
                    tagTranslat: '',
                  ),
                ],
              ),
            ],
          ),
        },
        caches: const {
          '5002': GalleryCache(gid: '5002', lastIndex: 39),
        },
        localFavorites: [
          GalleryProvider(
            gid: 'lf-2025',
            englishTitle: 'Local 2025',
            localFav: true,
            localFavTime: DateTime(2025, 6, 1).millisecondsSinceEpoch,
          ),
        ],
        downloads: [
          GalleryTask(
            gid: 5002,
            token: 'tok5002',
            title: 'History 2025 Book',
            dirPath: '/tmp/5002',
            fileCount: 40,
            addTime: DateTime(2025, 5, 21).millisecondsSinceEpoch,
          ),
        ],
        translations: const {
          'female:stockings': '过膝袜',
        },
      );

      final repo = AnnualReportRepository(
        localSource: localSource,
        store: store,
        clock: () => DateTime(2026, 12, 25),
        runInIsolate: true,
      );

      final years = await repo.getAvailableYears(memberId: 'm42');
      expect(years.years, [2026, 2025, 2024]);

      final report = await repo.generateReport(
        const AnnualReportConfig(
          year: 2025,
          mode: AnnualReportDataMode.cloudFused,
          memberId: 'm42',
        ),
      );
      expect(report.overview.localBrowsedCount, 1);
      expect(report.overview.cloudOnlyFootprintCount, 1);
      expect(report.overview.totalBrowsed, 2);
      expect(report.overview.completedCount, 1);
      expect(report.collectionRecap.cloudFavYearAddedCount, 1);
      expect(report.collectionRecap.localFavYearAddedCount, 1);
      expect(report.collectionRecap.downloadGalleryCount, 1);
      expect(report.collectionRecap.downloadTotalPages, 40);
      expect(report.topXpTags.single.translatedName, '过膝袜');
      expect(report.collectionRecap.noteHighlights.single.note, 'isolate ok');
    });

    test('preserves history-favorited XP conversion rate when cloud favorites are empty and hides fake cloud recap', () {
      final t1 = DateTime(2026, 4, 10, 23, 0).millisecondsSinceEpoch;
      final t2 = DateTime(2026, 4, 11, 23, 0).millisecondsSinceEpoch;

      final report = AnnualReportAggregator.aggregate(
        AnnualReportAggregateInput(
          config: const AnnualReportConfig(
            year: 2026,
            mode: AnnualReportDataMode.cloudFused,
            memberId: 'u_empty_cloud',
          ),
          rangeStartMs: DateTime(2026, 1, 1).millisecondsSinceEpoch,
          rangeEndMs: DateTime(2027, 1, 1).millisecondsSinceEpoch,
          historyItems: [
            AnnualReportGalleryItem(
              gid: '701',
              englishTitle: '[ArtistZ] Book 1',
              category: 'Doujinshi',
              language: 'Chinese',
              filecount: 32,
              lastViewTime: t1,
              favcat: '0',
              favTitle: 'Favorites 0',
              hasFullDetailTags: true,
              tags: const [
                AnnualReportTagInput(namespace: 'artist', key: 'artistz'),
                AnnualReportTagInput(namespace: 'female', key: 'big breasts'),
              ],
            ),
            AnnualReportGalleryItem(
              gid: '702',
              englishTitle: '[ArtistZ] Book 2',
              category: 'Doujinshi',
              language: 'Chinese',
              filecount: 28,
              lastViewTime: t2,
              hasFullDetailTags: true,
              tags: const [
                AnnualReportTagInput(namespace: 'artist', key: 'artistz'),
                AnnualReportTagInput(namespace: 'female', key: 'big breasts'),
              ],
            ),
          ],
          cloudFavorites: const <AnnualReportCloudFavItem>[],
          syncMeta: const AnnualReportSyncMetaSnapshot(
            year: 2026,
            headFavTime: null,
            favcatSummaries: <AnnualReportFavcatSummary>[
              AnnualReportFavcatSummary(
                favId: '0',
                favTitle: 'Favorites 0',
                totNum: 205,
              ),
            ],
          ),
          generatedAtMs: DateTime(2026, 12, 26).millisecondsSinceEpoch,
        ),
      );

      expect(report.collectionRecap.historyFavoritedCount, 1);
      expect(report.collectionRecap.hasCloudFavorites, isFalse);
      final xpTag = report.topXpTags.firstWhere((t) => t.key == 'big breasts');
      expect(xpTag.readCount, 2);
      expect(xpTag.favCount, 1);
      expect(xpTag.favConversionRate, closeTo(0.5, 1e-6));
      expect(report.topCreators.first.favCount, 1);
    });

    test('fuses Jan-Sep cross-device cloud favorites without inflating completion or XP conversion rate', () {
      // 模拟用户 10 月换新手机：
      // - 1~9 月仅有云端收藏（其中 3 月收藏的 gid=m3_revisit 在 11 月新手机上又重温过）
      // - 10~12 月有本机浏览历史 + 云端收藏（含同月既浏览又收藏的 gid=m10_both）
      final jan15 = DateTime(2026, 1, 15, 2, 10).millisecondsSinceEpoch;
      final mar20 = DateTime(2026, 3, 20, 1, 30).millisecondsSinceEpoch;
      final jun10 = DateTime(2026, 6, 10, 3, 0).millisecondsSinceEpoch;
      final oct28 = DateTime(2026, 10, 28, 22, 0).millisecondsSinceEpoch;
      final nov05 = DateTime(2026, 11, 5, 23, 15).millisecondsSinceEpoch;
      final nov06 = DateTime(2026, 11, 6, 23, 20).millisecondsSinceEpoch;
      final nov07 = DateTime(2026, 11, 7, 23, 25).millisecondsSinceEpoch;
      final dec18 = DateTime(2026, 12, 18, 21, 0).millisecondsSinceEpoch;

      final historyItems = <AnnualReportGalleryItem>[
        // 10 月：本机浏览 + 同月云端收藏
        AnnualReportGalleryItem(
          gid: 'm10_both',
          englishTitle: '[ArtistCloud] Oct Both',
          category: 'Doujinshi',
          language: 'Chinese',
          filecount: 30,
          filesize: 12000000,
          rating: 4.5,
          lastViewTime: oct28,
          favcat: '0',
          favTitle: '精选',
          hasFullDetailTags: true,
          tags: const [
            AnnualReportTagInput(namespace: 'artist', key: 'artistcloud'),
            AnnualReportTagInput(namespace: 'female', key: 'stockings'),
          ],
        ),
        // 11 月：3 月老手机收藏过、11 月在新手机重温
        AnnualReportGalleryItem(
          gid: 'm3_revisit',
          englishTitle: '[ArtistCloud] Mar Fav Revisited In Nov',
          category: 'Doujinshi',
          language: 'Chinese',
          filecount: 40,
          filesize: 18000000,
          rating: 4.7,
          lastViewTime: nov05,
          favcat: '0',
          favTitle: '精选',
          hasFullDetailTags: true,
          tags: const [
            AnnualReportTagInput(namespace: 'artist', key: 'artistcloud'),
            AnnualReportTagInput(namespace: 'female', key: 'stockings'),
          ],
        ),
        // 11 月：本机刷过但未收藏（测试 stockings 本地转化率不被 1~9 月云端拉虚）
        AnnualReportGalleryItem(
          gid: 'm11_unfav1',
          englishTitle: '[ArtistLocal] Nov Unfav 1',
          category: 'Doujinshi',
          language: 'Chinese',
          filecount: 25,
          filesize: 10000000,
          rating: 4.1,
          lastViewTime: nov06,
          hasFullDetailTags: true,
          tags: const [
            AnnualReportTagInput(namespace: 'artist', key: 'artistlocal'),
            AnnualReportTagInput(namespace: 'female', key: 'stockings'),
            AnnualReportTagInput(namespace: 'female', key: 'glasses'),
          ],
        ),
        AnnualReportGalleryItem(
          gid: 'm11_unfav2',
          englishTitle: '[ArtistLocal] Nov Unfav 2',
          category: 'Doujinshi',
          language: 'Chinese',
          filecount: 25,
          filesize: 10000000,
          rating: 4.0,
          lastViewTime: nov07,
          hasFullDetailTags: true,
          tags: const [
            AnnualReportTagInput(namespace: 'artist', key: 'artistlocal'),
            AnnualReportTagInput(namespace: 'female', key: 'stockings'),
            AnnualReportTagInput(namespace: 'female', key: 'glasses'),
          ],
        ),
        AnnualReportGalleryItem(
          gid: 'm12_unfav3',
          englishTitle: '[ArtistLocal] Dec Unfav 3',
          category: 'Doujinshi',
          language: 'Chinese',
          filecount: 20,
          filesize: 8000000,
          rating: 3.9,
          lastViewTime: dec18,
          hasFullDetailTags: true,
          tags: const [
            AnnualReportTagInput(namespace: 'artist', key: 'artistlocal'),
            AnnualReportTagInput(namespace: 'female', key: 'glasses'),
          ],
        ),
      ];

      final cloudFavorites = <AnnualReportCloudFavItem>[
        // 1 月老手机云端收藏（仅云端，最厚 + 最高分 + 年初首本 + 日语 Manga）
        AnnualReportCloudFavItem(
          gid: 'm1_cloud1',
          token: 't1',
          title: '[ArtistCloud] Jan Thickest',
          imgUrl: 'https://ehgt.org/m1.jpg',
          category: 'Manga',
          filecount: 240,
          rating: 4.98,
          favcat: '0',
          favTitle: '精选',
          favTime: jan15,
          tags: const [
            AnnualReportTagInput(namespace: 'artist', key: 'artistcloud'),
            AnnualReportTagInput(namespace: 'language', key: 'japanese'),
            AnnualReportTagInput(namespace: 'female', key: 'stockings'),
            AnnualReportTagInput(namespace: 'female', key: 'cloudonlytag'),
          ],
        ),
        // 1 月同一天第二本，测试最狠单日合并与 1 月火力
        AnnualReportCloudFavItem(
          gid: 'm1_cloud2',
          token: 't2',
          title: '[ArtistCloud] Jan Second',
          imgUrl: 'https://ehgt.org/m1b.jpg',
          category: 'Manga',
          filecount: 60,
          rating: 4.6,
          favcat: '0',
          favTitle: '精选',
          favTime: jan15 + 60000,
          tags: const [
            AnnualReportTagInput(namespace: 'artist', key: 'artistcloud'),
            AnnualReportTagInput(namespace: 'language', key: 'japanese'),
            AnnualReportTagInput(namespace: 'female', key: 'stockings'),
            AnnualReportTagInput(namespace: 'female', key: 'cloudonlytag'),
          ],
        ),
        // 3 月收藏、11 月重温的同一部作品 -> 3 月 cloudOnlyCount 必须保留为 1！
        AnnualReportCloudFavItem(
          gid: 'm3_revisit',
          token: 't3',
          title: '[ArtistCloud] Mar Fav Revisited In Nov',
          imgUrl: 'https://ehgt.org/m3.jpg',
          category: 'Doujinshi',
          filecount: 40,
          rating: 4.7,
          favcat: '0',
          favTitle: '精选',
          favTime: mar20,
          tags: const [
            AnnualReportTagInput(namespace: 'artist', key: 'artistcloud'),
            AnnualReportTagInput(namespace: 'female', key: 'stockings'),
          ],
        ),
        // 6 月老手机云端收藏（仅云端）
        AnnualReportCloudFavItem(
          gid: 'm6_cloud1',
          token: 't6',
          title: '[ArtistCloud] Jun Cloud',
          imgUrl: 'https://ehgt.org/m6.jpg',
          category: 'Artist CG',
          filecount: 80,
          rating: 4.4,
          favcat: '1',
          favTitle: '画集',
          favTime: jun10,
          tags: const [
            AnnualReportTagInput(namespace: 'artist', key: 'artistcloud'),
            AnnualReportTagInput(namespace: 'language', key: 'japanese'),
            AnnualReportTagInput(namespace: 'female', key: 'stockings'),
            AnnualReportTagInput(namespace: 'female', key: 'cloudonlytag'),
          ],
        ),
        // 10 月与本机同月浏览重叠 -> 10 月不重复叠加
        AnnualReportCloudFavItem(
          gid: 'm10_both',
          token: 't10',
          title: '[ArtistCloud] Oct Both',
          imgUrl: 'https://ehgt.org/m10.jpg',
          category: 'Doujinshi',
          filecount: 30,
          rating: 4.5,
          favcat: '0',
          favTitle: '精选',
          favTime: oct28 + 120000,
          tags: const [
            AnnualReportTagInput(namespace: 'artist', key: 'artistcloud'),
            AnnualReportTagInput(namespace: 'female', key: 'stockings'),
          ],
        ),
      ];

      final report = AnnualReportAggregator.aggregate(
        AnnualReportAggregateInput(
          config: const AnnualReportConfig(
            year: 2026,
            mode: AnnualReportDataMode.cloudFused,
            memberId: 'u_migrated',
          ),
          rangeStartMs: DateTime(2026, 1, 1).millisecondsSinceEpoch,
          rangeEndMs: DateTime(2027, 1, 1).millisecondsSinceEpoch,
          historyItems: historyItems,
          galleryCaches: const <String, AnnualReportCacheItem>{
            'm10_both': AnnualReportCacheItem(gid: 'm10_both', lastIndex: 29),
            'm3_revisit': AnnualReportCacheItem(gid: 'm3_revisit', lastIndex: 19),
          },
          cloudFavorites: cloudFavorites,
          syncMeta: AnnualReportSyncMetaSnapshot(
            year: 2026,
            headFavTime: oct28 + 120000,
          ),
          generatedAtMs: DateTime(2026, 12, 27).millisecondsSinceEpoch,
        ),
      );

      // 1) 总览去重并集 & 诚实不注水
      // 本机 5 本 + 仅云端 3 本 (m1_cloud1, m1_cloud2, m6_cloud1) = 8 本
      expect(report.overview.localBrowsedCount, 5);
      expect(report.overview.cloudOnlyFootprintCount, 3);
      expect(report.overview.totalBrowsed, 8);
      // 翻开/完读/翻页/体积严格仅来自本机
      expect(report.overview.actuallyOpened, 2);
      expect(report.overview.completedCount, 1);
      expect(report.overview.estimatedPagesRead, 30 + 20);
      expect(report.overview.totalFileSizeBytes, 58000000);
      // 最厚、最高分、年初首本正确纳入 1 月云端收藏
      expect(report.overview.thickestGallery?.gid, 'm1_cloud1');
      expect(report.overview.highestRatedGallery?.gid, 'm1_cloud1');
      expect(report.overview.firstGalleryOfYear?.gid, 'm1_cloud1');
      expect(report.overview.firstGalleryOfYear?.timestampMs, jan15);
      expect(report.overview.lastGalleryOfYear?.gid, 'm12_unfav3');

      // 2) 月度火力双层融合：
      // 1 月: browsed=0, cloudFav=2, cloudOnly=2, unified=2
      final jan = report.monthlyStats.months[0];
      expect(jan.browsedCount, 0);
      expect(jan.cloudFavCount, 2);
      expect(jan.cloudOnlyCount, 2);
      expect(jan.unifiedCount, 2);
      // 3 月: 虽然 m3_revisit 在 11 月重温过，但 3 月无本机历史，3 月 cloudOnly 仍保留为 1！
      final mar = report.monthlyStats.months[2];
      expect(mar.browsedCount, 0);
      expect(mar.cloudFavCount, 1);
      expect(mar.cloudOnlyCount, 1);
      expect(mar.unifiedCount, 1);
      // 6 月: cloudOnly=1
      expect(report.monthlyStats.months[5].cloudOnlyCount, 1);
      // 10 月: m10_both 同月既浏览又收藏，不重复叠加 -> browsed=1, cloudFav=1, cloudOnly=0, unified=1
      final oct = report.monthlyStats.months[9];
      expect(oct.browsedCount, 1);
      expect(oct.cloudFavCount, 1);
      expect(oct.cloudOnlyCount, 0);
      expect(oct.unifiedCount, 1);
      // 11 月: browsed=3, cloudOnly=0, unified=3 -> 最活跃月为 11 月
      expect(report.monthlyStats.mostActiveMonth, 11);
      expect(report.monthlyStats.mostActiveMonthCount, 3);

      // 3) 24 小时午夜雷达 & 单日峰值纳入 1~9 月仅云端 favTime，且总量自洽
      expect(report.hourlyStats.hourCounts[2], 2); // jan15 两本凌晨 2 点
      expect(report.hourlyStats.hourCounts[3], 1); // jun10 凌晨 3 点
      expect(
        report.hourlyStats.hourCounts.fold<int>(0, (s, c) => s + c),
        lessThanOrEqualTo(report.overview.totalBrowsed),
      );
      expect(report.monthlyStats.busiestDay?.dateKey, '2026-01-15');
      expect(report.monthlyStats.busiestDay?.count, 2);

      // 4) 分类 & 语言主分布纳入 1~9 月云端足迹
      expect(report.categories.any((c) => c.category == 'Manga' && c.readCount == 2), isTrue);
      expect(report.categories.any((c) => c.category == 'Artist CG' && c.readCount == 1), isTrue);
      expect(report.languages.any((l) => l.language == 'japanese' && l.readCount == 3), isTrue);

      // 5) 画师不倒挂：artistcloud 关联 5 本（本机 2 + 仅云端 3），readCount == 5 >= favCount == 5
      final artistCloud = report.topCreators.firstWhere((c) => c.canonicalKey == 'artistcloud');
      expect(artistCloud.readCount, 5);
      expect(artistCloud.favCount, 5);
      expect(artistCloud.readCount, greaterThanOrEqualTo(artistCloud.favCount));

      // 6) 防幸存者偏差：
      // stockings 在本机看过 4 本（2 本已收藏：m10_both、m3_revisit；2 本未收藏：m11_unfav1/2），
      // 加上 3 本仅云端收藏 -> readCount=7, favCount=5，但转化率严格按本机分母 2/4 = 0.5（绝不虚高到 5/7）！
      final stockings = report.topXpTags.firstWhere((t) => t.key == 'stockings');
      expect(stockings.readCount, 7);
      expect(stockings.favCount, 5);
      expect(stockings.favConversionRate, closeTo(0.5, 1e-6));

      // cloudonlytag 虽在 3 本仅云端收藏里 100% 收藏，但无本机分母，不能抢走具备本机分母的 fatalSwitchTag！
      expect(report.xpContrastInsights.fatalSwitchTag?.key, 'stockings');
      expect(report.xpContrastInsights.secretCravingTag?.key, 'glasses');

      // 7) 透明覆盖说明包含跨设备云端足迹数
      expect(
        report.coverage.notes.any((n) => n.contains('3 本跨设备云端收藏足迹')),
        isTrue,
      );
    });
  });
}
