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
      expect(report.titles.safe.subtitle, isNot(contains('施法')));

      // 无 Phase 3 会话时保持禁用状态
      expect(report.sessionTelemetry.hasSessionTelemetry, isFalse);
      expect(report.coverage.hasSessionTelemetry, isFalse);
      expect(report.coverage.notes, isNotEmpty);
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

      // 左连接不会污染当年阅读本数
      expect(report.overview.totalBrowsed, 0);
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
      expect(report.overview.totalBrowsed, 1);
      expect(report.overview.completedCount, 1);
      expect(report.collectionRecap.cloudFavYearAddedCount, 1);
      expect(report.collectionRecap.localFavYearAddedCount, 1);
      expect(report.collectionRecap.downloadGalleryCount, 1);
      expect(report.collectionRecap.downloadTotalPages, 40);
      expect(report.topXpTags.single.translatedName, '过膝袜');
      expect(report.collectionRecap.noteHighlights.single.note, 'isolate ok');
    });
  });
}
