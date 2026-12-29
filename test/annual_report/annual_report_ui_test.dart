import 'package:dio/dio.dart';
import 'package:eros_fe/adaptive/adaptive_environment.dart';
import 'package:eros_fe/annual_report/annual_report.dart';
import 'package:eros_fe/annual_report/ui/widgets/pinball_sync_arena.dart';
import 'package:eros_fe/annual_report/ui/widgets/story_slide_viewport.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

class _EmptyLocalReportSource implements LocalReportSource {
  @override
  Future<(int?, int?)> getHistoryTimeBounds() async => (null, null);

  @override
  Future<List<GalleryProvider>> getHistoryInRange(
    int? startMs,
    int? endMs,
  ) async =>
      const <GalleryProvider>[];

  @override
  Future<GalleryProvider?> getHistoryByGid(String gid) async => null;

  @override
  Map<String, GalleryCache> getAllCaches() => const <String, GalleryCache>{};

  @override
  List<GalleryProvider> getLocalFavorites() => const <GalleryProvider>[];

  @override
  Future<List<GalleryTask>> getDownloadTasksInRange(
    int? startMs,
    int? endMs,
  ) async =>
      const <GalleryTask>[];

  @override
  Future<Map<String, String>> findTagTranslationsBatch(
    Iterable<(String namespace, String key)> pairs,
  ) async =>
      const <String, String>{};

  @override
  Future<Map<String, ({String? name, String? intro})>> findTagInfoBatch(
    Iterable<(String namespace, String key)> pairs,
  ) async =>
      const <String, ({String? name, String? intro})>{};
}

class _FakeRepository extends AnnualReportRepository {
  _FakeRepository({
    required this.reportBuilder,
    required this.seedPreviews,
    this.syncWaves = const <List<CloudFavoritePreviewItem>>[],
    this.syncMeta,
  }) : super(
          localSource: _EmptyLocalReportSource(),
          store: InMemoryAnnualReportStore(),
          runInIsolate: false,
        );

  final AnnualReportData Function(AnnualReportConfig config) reportBuilder;
  final List<CloudFavoritePreviewItem> seedPreviews;
  final List<List<CloudFavoritePreviewItem>> syncWaves;
  final AnnualReportSyncMetaSnapshot? syncMeta;
  final List<int> years = const <int>[2026, 2025];

  int syncCalls = 0;

  @override
  Future<AvailableReportYears> getAvailableYears({String? memberId}) async {
    return AvailableReportYears(years: years);
  }

  @override
  Future<AnnualReportSyncMetaSnapshot?> getSyncMeta({
    required String memberId,
    int? year,
  }) async {
    return syncMeta;
  }

  @override
  Future<List<CloudFavoritePreviewItem>> loadPinballSeedPreviews(
    int year, {
    int limit = 10,
  }) async {
    return seedPreviews.take(limit).toList(growable: false);
  }

  @override
  Future<AnnualReportData> generateReport(
    AnnualReportConfig config, {
    bool useIsolate = true,
  }) async {
    return reportBuilder(config);
  }

  @override
  Future<CloudFavoriteSyncResult> syncCloudFavorites({
    required String memberId,
    int? year,
    bool forceFullSync = false,
    int? maxPages,
    CancelToken? cancelToken,
    void Function(CloudFavoriteSyncProgress progress)? onProgress,
  }) async {
    syncCalls++;
    for (var i = 0; i < syncWaves.length; i++) {
      if (cancelToken?.isCancelled ?? false) {
        return CloudFavoriteSyncResult(
          status: CloudFavoriteSyncStatus.cancelled,
          pagesFetched: i,
          savedRecordsCount: i * 2,
          targetYearMatchedCount: i * 2,
          restoredPostedOrder: false,
          yearSealed: false,
        );
      }
      onProgress?.call(
        CloudFavoriteSyncProgress(
          phase: CloudFavoriteSyncPhase.fetching,
          pagesFetched: i + 1,
          maxPages: maxPages ?? 80,
          totalScannedItems: (i + 1) * syncWaves[i].length,
          targetYearMatchedItems: (i + 1) * syncWaves[i].length,
          newlyDiscoveredPreviews: syncWaves[i],
        ),
      );
    }
    onProgress?.call(
      CloudFavoriteSyncProgress(
        phase: CloudFavoriteSyncPhase.finished,
        pagesFetched: syncWaves.length,
        maxPages: maxPages ?? 80,
        totalScannedItems: 4,
        targetYearMatchedItems: 4,
      ),
    );
    return CloudFavoriteSyncResult(
      status: CloudFavoriteSyncStatus.completed,
      pagesFetched: syncWaves.length,
      savedRecordsCount: 4,
      targetYearMatchedCount: 4,
      restoredPostedOrder: false,
      yearSealed: false,
    );
  }
}

AnnualReportData _buildSampleReport({
  required AnnualReportConfig config,
  bool empty = false,
}) {
  final year = config.year ?? 2026;
  if (empty) {
    return AnnualReportData(
      config: config,
      generatedAtMs: 1700000000000,
      overview: const AnnualReportOverview(
        totalBrowsed: 0,
        actuallyOpened: 0,
        estimatedPagesRead: 0,
        completedCount: 0,
        completionRate: 0,
        averagePages: 0,
        totalFileSizeBytes: 0,
      ),
      monthlyStats: MonthlyStats(
        months: List<MonthlyBucket>.generate(
          12,
          (i) => MonthlyBucket(
            month: i + 1,
            browsedCount: 0,
            cloudFavCount: 0,
            estimatedPages: 0,
          ),
        ),
      ),
      hourlyStats: HourlyStats(
        hourCounts: List<int>.filled(24, 0),
        peakPeriodLabel: '暂无记录',
        peakPeriodStartHour: 0,
        peakPeriodEndHour: 5,
        lateNightCount: 0,
        lateNightRatio: 0,
      ),
      categories: const <CategoryStat>[],
      languages: const <LanguageStat>[],
      topCreators: const <CreatorRankItem>[],
      topParodies: const <TagRankItem>[],
      topCharacters: const <TagRankItem>[],
      topXpTags: const <TagRankItem>[],
      titles: const AnnualTitlePair(
        normal: AnnualTitle(
          personaKey: 'empty',
          title: '空白档案',
          subtitle: '尚无阅读记录',
          badges: <String>[],
        ),
        safe: AnnualTitle(
          personaKey: 'empty_safe',
          title: '空白档案',
          subtitle: '尚无阅读记录',
          badges: <String>[],
        ),
      ),
      collectionRecap: const CollectionRecap(
        historyFavoritedCount: 0,
        historyFavConversionRate: 0,
        localFavTotalCount: 0,
        localFavYearAddedCount: 0,
        localFavTimestampedCount: 0,
        downloadGalleryCount: 0,
        downloadTotalPages: 0,
        hasCloudFavorites: false,
        cloudFavYearAddedCount: 0,
        favcatDistribution: <FavcatDistributionItem>[],
        noteHighlights: <FavNoteHighlight>[],
      ),
      sessionTelemetry: SessionTelemetryStats.empty,
      coverage: DataCoverageInfo(
        mode: config.mode,
        year: year,
        hasCloudFavorites: false,
        cloudRecordCount: 0,
        cloudYearSealed: false,
        cloudPartialSync: false,
        localFavTotalCount: 0,
        localFavTimestampedCount: 0,
        hasSessionTelemetry: false,
        notes: const <String>[],
      ),
    );
  }

  const highlight = GalleryHighlight(
    gid: '10001',
    token: 'abcdef1234',
    title: 'Sample Highlight Volume',
    imgUrl: '',
    category: 'Doujinshi',
    filecount: 120,
    rating: 4.8,
    timestampMs: 1767225600000,
    sessionCount: 4,
    totalDurationSec: 1800,
    pagesRead: 120,
    completed: true,
    isFavorited: true,
    pickReason: RepresentativePickReason.mostReread,
  );
  const fatalTag = TagRankItem(
    namespace: 'female',
    key: 'stockings',
    translatedName: '长筒袜',
    readCount: 18,
    favCount: 14,
    totalCount: 20,
    favConversionRate: 0.78,
    representative: highlight,
    intro: '指及膝或大腿长度的袜饰。',
    commentary: '见一本收一本的绝对开关。',
    safeCommentary: '在你的年度偏好分布中收藏转化率最高。',
  );
  const secretTag = TagRankItem(
    namespace: 'female',
    key: 'yandere',
    translatedName: '病娇',
    readCount: 12,
    favCount: 1,
    totalCount: 12,
    favConversionRate: 0.08,
    commentary: '嘴上不收，深夜偷偷刷了 12 本。',
    safeCommentary: '高频浏览但很少收藏的对照题材。',
  );

  return AnnualReportData(
    config: config,
    generatedAtMs: 1767225600000,
    overview: const AnnualReportOverview(
      totalBrowsed: 128,
      actuallyOpened: 96,
      estimatedPagesRead: 4820,
      completedCount: 62,
      completionRate: 0.65,
      averagePages: 50.2,
      totalFileSizeBytes: 3 * 1024 * 1024 * 1024,
      thickestGallery: highlight,
      highestRatedGallery: highlight,
      firstGalleryOfYear: highlight,
      lastGalleryOfYear: highlight,
    ),
    monthlyStats: MonthlyStats(
      months: List<MonthlyBucket>.generate(
        12,
        (i) => MonthlyBucket(
          month: i + 1,
          browsedCount: i == 7 ? 26 : 8 + (i % 5),
          cloudFavCount: config.mode == AnnualReportDataMode.cloudFused ? 4 : 0,
          estimatedPages: 300 + i * 25,
        ),
      ),
      mostActiveMonth: 8,
      mostActiveMonthCount: 26,
      busiestDay: DailyPeak(
        dateKey: '$year-08-14',
        year: year,
        month: 8,
        day: 14,
        count: 9,
      ),
    ),
    hourlyStats: HourlyStats(
      hourCounts: List<int>.generate(24, (h) => h == 1 ? 24 : (h < 4 ? 10 : 3)),
      peakHour: 1,
      peakPeriodLabel: '深夜 (00:00-05:59)',
      peakPeriodStartHour: 0,
      peakPeriodEndHour: 5,
      lateNightCount: 54,
      lateNightRatio: 0.42,
    ),
    categories: const <CategoryStat>[
      CategoryStat(
        category: 'Doujinshi',
        readCount: 74,
        readRatio: 0.58,
        favCount: 24,
        favRatio: 0.60,
      ),
      CategoryStat(
        category: 'Manga',
        readCount: 34,
        readRatio: 0.27,
        favCount: 10,
        favRatio: 0.25,
      ),
      CategoryStat(
        category: 'Artist CG',
        readCount: 20,
        readRatio: 0.15,
        favCount: 6,
        favRatio: 0.15,
      ),
    ],
    languages: const <LanguageStat>[
      LanguageStat(
        language: 'chinese',
        displayName: '中文',
        readCount: 90,
        readRatio: 0.70,
        favCount: 22,
        favRatio: 0.55,
        favReadDeltaRatio: -0.15,
      ),
      LanguageStat(
        language: 'japanese',
        displayName: '日语原文',
        readCount: 38,
        readRatio: 0.30,
        favCount: 18,
        favRatio: 0.45,
        favReadDeltaRatio: 0.15,
      ),
    ],
    topCreators: const <CreatorRankItem>[
      CreatorRankItem(
        name: 'SampleArtist',
        canonicalKey: 'sampleartist',
        role: 'artist',
        namespace: 'artist',
        readCount: 14,
        favCount: 10,
        totalCount: 16,
        representative: highlight,
        intro: '擅长细腻光影的知名同人画师。',
        commentary: '单人贡献了你 14 次深夜翻牌。',
        safeCommentary: '本年度出现频次最高的创作者。',
      ),
    ],
    topParodies: const <TagRankItem>[
      TagRankItem(
        namespace: 'parody',
        key: 'original',
        translatedName: '原创',
        readCount: 40,
        favCount: 18,
        totalCount: 45,
        favConversionRate: 0.45,
        representative: highlight,
        commentary: '脱离原作滤镜依然稳定命中审美。',
        safeCommentary: '全年阅读占比最高的题材分类。',
      ),
    ],
    topCharacters: const <TagRankItem>[],
    topXpTags: const <TagRankItem>[fatalTag, secretTag],
    xpContrastInsights: const XpContrastInsights(
      fatalSwitchTag: fatalTag,
      secretCravingTag: secretTag,
    ),
    titles: const AnnualTitlePair(
      normal: AnnualTitle(
        personaKey: 'midnight_gentleman',
        title: '凌晨一点的长筒袜鉴赏狂魔',
        subtitle: '越夜越清醒，见长筒袜就走不动道。',
        badges: <String>['深夜常客', '长筒袜忠粉'],
      ),
      safe: AnnualTitle(
        personaKey: 'midnight_reader_safe',
        title: '深夜静谧阅览者',
        subtitle: '偏好在夜深人静时沉浸式阅读长篇作品。',
        badges: <String>['夜间阅读', '高完读率'],
      ),
    ),
    collectionRecap: CollectionRecap(
      historyFavoritedCount: 32,
      historyFavConversionRate: 0.25,
      localFavTotalCount: 15,
      localFavYearAddedCount: 5,
      localFavTimestampedCount: 5,
      downloadGalleryCount: 12,
      downloadTotalPages: 840,
      hasCloudFavorites: config.mode == AnnualReportDataMode.cloudFused,
      cloudFavYearAddedCount:
          config.mode == AnnualReportDataMode.cloudFused ? 40 : 0,
      favcatDistribution: config.mode == AnnualReportDataMode.cloudFused
          ? const <FavcatDistributionItem>[
              FavcatDistributionItem(
                favcat: '0',
                title: '精选殿堂',
                colorValue: 0xFFFF4D79,
                yearAddedCount: 24,
                totalSnapshotCount: 120,
                ratio: 0.6,
              ),
              FavcatDistributionItem(
                favcat: '1',
                title: '深夜常备',
                colorValue: 0xFFFF9F43,
                yearAddedCount: 16,
                totalSnapshotCount: 80,
                ratio: 0.4,
              ),
            ]
          : const <FavcatDistributionItem>[],
      noteHighlights: config.mode == AnnualReportDataMode.cloudFused
          ? const <FavNoteHighlight>[
              FavNoteHighlight(
                gid: '10001',
                token: 'abcdef1234',
                title: 'Sample Highlight Volume',
                imgUrl: '',
                favcat: '0',
                favTitle: '精选殿堂',
                note: '画风神仙，年度必重温！',
              ),
            ]
          : const <FavNoteHighlight>[],
    ),
    sessionTelemetry: const SessionTelemetryStats(
      hasSessionTelemetry: true,
      sessionCount: 18,
      totalDurationSec: 5400,
      averageDurationSec: 300,
      totalSessionPagesRead: 620,
      longestStreakDays: 6,
      topRereads: <RereadRankItem>[
        RereadRankItem(
          gid: '10001',
          title: 'Sample Highlight Volume',
          imgUrl: '',
          sessionCount: 4,
          totalDurationSec: 1800,
          totalPagesRead: 420,
        ),
      ],
    ),
    coverage: DataCoverageInfo(
      mode: config.mode,
      year: year,
      hasCloudFavorites: config.mode == AnnualReportDataMode.cloudFused,
      cloudRecordCount:
          config.mode == AnnualReportDataMode.cloudFused ? 40 : 0,
      cloudYearSealed: false,
      cloudPartialSync: false,
      localFavTotalCount: 15,
      localFavTimestampedCount: 5,
      hasSessionTelemetry: true,
      notes: const <String>[],
    ),
  );
}

void main() {
  group('AnnualReportTheme', () {
    test('provides 4 distinct presets and cycles 3 privacy levels', () {
      expect(AnnualReportThemePreset.values.length, 4);
      expect(AnnualReportThemePreset.washi.palette.isLight, isTrue);
      expect(AnnualReportThemePreset.gallery.palette.isLight, isTrue);
      expect(AnnualReportThemePreset.crimson.palette.isLight, isFalse);
      expect(AnnualReportThemePreset.midnight.palette.isLight, isFalse);
      expect(
        AnnualReportThemePreset.crimson.palette.bg,
        const Color(0xFF0C0A0C),
      );
      expect(
        AnnualReportThemePreset.gallery.palette.bg,
        const Color(0xFFFFFFFF),
      );

      expect(
        AnnualReportPrivacyLevel.normal.next,
        AnnualReportPrivacyLevel.soft,
      );
      expect(
        AnnualReportPrivacyLevel.soft.next,
        AnnualReportPrivacyLevel.strict,
      );
      expect(
        AnnualReportPrivacyLevel.strict.next,
        AnnualReportPrivacyLevel.normal,
      );
    });
  });

  group('AnnualReportLayoutSpec.resolve', () {
    test('resolves compact portrait phone', () {
      const env = AdaptiveEnvironmentSnapshot(
        size: Size(393, 852),
        safeArea: EdgeInsets.only(top: 59, bottom: 34),
      );
      final spec = AnnualReportLayoutSpec.resolve(env, env.size);
      expect(spec.formFactor, AnnualReportFormFactor.compact);
      expect(spec.pinballLayoutMode, PinballLayoutMode.vertical);
      expect(spec.isHorizontalNav, isFalse);
      expect(spec.safePadding, const EdgeInsets.only(top: 59, bottom: 34));
    });

    test('resolves duoOuter with asymmetric vertical system bar and no mirroring', () {
      const env = AdaptiveEnvironmentSnapshot(
        size: Size(440, 560),
        safeArea: EdgeInsets.fromLTRB(0, 12, 54, 10),
        systemBarEdge: 'right',
        duoVerticalBar: true,
      );
      final spec = AnnualReportLayoutSpec.resolve(env, env.size);
      expect(spec.formFactor, AnnualReportFormFactor.duoOuter);
      expect(spec.pinballLayoutMode, PinballLayoutMode.vertical);
      expect(spec.isHorizontalNav, isFalse);
      expect(spec.isCompactHeight, isTrue);
      // 严禁对称镜像：左侧保持 0，右侧严格保留 54
      expect(spec.safePadding.left, 0);
      expect(spec.safePadding.right, 54);
    });

    test('resolves tablet landscape split spread', () {
      const env = AdaptiveEnvironmentSnapshot(
        size: Size(1180, 820),
        safeArea: EdgeInsets.only(top: 24, bottom: 20),
      );
      final spec = AnnualReportLayoutSpec.resolve(env, env.size);
      expect(spec.formFactor, AnnualReportFormFactor.split);
      expect(spec.pinballLayoutMode, PinballLayoutMode.split);
      expect(spec.isHorizontalNav, isTrue);
      expect(spec.leftPaneWidth, greaterThan(400));
      expect(spec.rightPaneWidth, greaterThan(400));
    });

    test('resolves bookFolded avoiding exact vertical hinge gap', () {
      const env = AdaptiveEnvironmentSnapshot(
        size: Size(900, 740),
        safeArea: EdgeInsets.fromLTRB(10, 20, 10, 20),
        reservedRegions: <AdaptiveRegion>[
          AdaptiveRegion(
            frame: Rect.fromLTWH(438, 0, 24, 740),
            kind: AdaptiveRegionKind.division,
            active: true,
          ),
        ],
      );
      final spec = AnnualReportLayoutSpec.resolve(env, env.size);
      expect(spec.formFactor, AnnualReportFormFactor.bookFolded);
      expect(spec.pinballLayoutMode, PinballLayoutMode.split);
      expect(spec.isHorizontalNav, isTrue);
      expect(spec.verticalHingeGap, closeTo(24.0, 0.1));
      expect(
        spec.leftPaneWidth + spec.verticalHingeGap + spec.rightPaneWidth,
        closeTo(spec.contentSize.width, 0.5),
      );
    });

    test('resolves tabletop avoiding horizontal hinge and edge occlusion', () {
      const env = AdaptiveEnvironmentSnapshot(
        size: Size(760, 820),
        safeArea: EdgeInsets.fromLTRB(0, 16, 0, 20),
        reservedRegions: <AdaptiveRegion>[
          AdaptiveRegion(
            frame: Rect.fromLTWH(0, 398, 760, 24),
            kind: AdaptiveRegionKind.division,
            active: true,
          ),
          AdaptiveRegion(
            frame: Rect.fromLTWH(340, 8, 80, 30),
            kind: AdaptiveRegionKind.occlusion,
            active: true,
          ),
        ],
      );
      final spec = AnnualReportLayoutSpec.resolve(env, env.size);
      expect(spec.formFactor, AnnualReportFormFactor.tabletop);
      expect(spec.pinballLayoutMode, PinballLayoutMode.tabletop);
      expect(spec.isHorizontalNav, isFalse);
      expect(spec.horizontalHingeGap, closeTo(24.0, 0.1));
      // 顶部摄像头遮挡（bottom=38 + 6 = 44）自动撑开顶部安全区
      expect(spec.safePadding.top, greaterThanOrEqualTo(44));
    });

    test('duoOuter ignores corner occlusion inside right vertical bar (real iPhone Duo 466x678)', () {
      const env = AdaptiveEnvironmentSnapshot(
        size: Size(466, 678),
        safeArea: EdgeInsets.fromLTRB(0, 24, 84, 34),
        systemBarEdge: 'right',
        duoVerticalBar: true,
        reservedRegions: <AdaptiveRegion>[
          AdaptiveRegion(
            frame: Rect.fromLTWH(382, 0, 84, 174),
            kind: AdaptiveRegionKind.occlusion,
            active: true,
          ),
          AdaptiveRegion(
            frame: Rect.fromLTWH(399.67, 29.33, 37, 37),
            kind: AdaptiveRegionKind.occlusion,
            active: true,
          ),
        ],
      );
      final spec = AnnualReportLayoutSpec.resolve(env, env.size);
      expect(spec.formFactor, AnnualReportFormFactor.duoOuter);
      expect(spec.safePadding.top, 24);
      expect(spec.safePadding.right, 84);
      expect(spec.safePadding.left, 0);
      expect(spec.safePadding.bottom, 34);
    });

    test('bookFolded & tabletop align exact hinge coordinates under asymmetric safe areas', () {
      // 1) Book folded with asymmetric right vertical bar (left=0, right=84), hinge at x=[438, 462]
      const bookEnv = AdaptiveEnvironmentSnapshot(
        size: Size(900, 740),
        safeArea: EdgeInsets.fromLTRB(0, 20, 84, 20),
        reservedRegions: <AdaptiveRegion>[
          AdaptiveRegion(
            frame: Rect.fromLTWH(438, 0, 24, 740),
            kind: AdaptiveRegionKind.division,
            active: true,
          ),
        ],
      );
      final bookSpec = AnnualReportLayoutSpec.resolve(bookEnv, bookEnv.size);
      expect(bookSpec.formFactor, AnnualReportFormFactor.bookFolded);
      expect(bookSpec.safePadding.left + bookSpec.leftPaneWidth, closeTo(438.0, 0.01));
      expect(bookSpec.verticalHingeGap, closeTo(24.0, 0.01));
      expect(
        bookSpec.safePadding.left + bookSpec.leftPaneWidth + bookSpec.verticalHingeGap,
        closeTo(462.0, 0.01),
      );
      expect(bookSpec.rightPaneWidth, closeTo(900 - 84 - 462, 0.01));

      // 2) Tabletop with asymmetric top=59, bottom=34, hinge at y=[398, 422]
      const tableEnv = AdaptiveEnvironmentSnapshot(
        size: Size(760, 820),
        safeArea: EdgeInsets.fromLTRB(0, 59, 0, 34),
        reservedRegions: <AdaptiveRegion>[
          AdaptiveRegion(
            frame: Rect.fromLTWH(0, 398, 760, 24),
            kind: AdaptiveRegionKind.division,
            active: true,
          ),
        ],
      );
      final tableSpec = AnnualReportLayoutSpec.resolve(tableEnv, tableEnv.size);
      expect(tableSpec.formFactor, AnnualReportFormFactor.tabletop);
      expect(tableSpec.safePadding.top + tableSpec.topPaneHeight, closeTo(398.0, 0.01));
      expect(tableSpec.horizontalHingeGap, closeTo(24.0, 0.01));
      expect(
        tableSpec.safePadding.top + tableSpec.topPaneHeight + tableSpec.horizontalHingeGap,
        closeTo(422.0, 0.01),
      );
      expect(tableSpec.bottomPaneHeight, closeTo(820 - 34 - 422, 0.01));
    });
  });

  group('AnnualReportController', () {
    test('forces strict privacy in safe mode and locks against cycling or switching', () {
      final repo = _FakeRepository(
        reportBuilder: (cfg) => _buildSampleReport(config: cfg),
        seedPreviews: const <CloudFavoritePreviewItem>[],
      );
      final controller = AnnualReportController(
        repository: repo,
        isLoggedInOverride: false,
        isSafeModeOverride: true,
        autoLoad: false,
      );
      controller.onInit();

      expect(controller.privacyLevel.value, AnnualReportPrivacyLevel.strict);
      controller.cyclePrivacyLevel();
      expect(controller.privacyLevel.value, AnnualReportPrivacyLevel.strict);
      controller.setPrivacyLevel(AnnualReportPrivacyLevel.normal);
      expect(controller.privacyLevel.value, AnnualReportPrivacyLevel.strict);
      controller.setPrivacyLevel(AnnualReportPrivacyLevel.soft);
      expect(controller.privacyLevel.value, AnnualReportPrivacyLevel.strict);
      expect(controller.canSyncCloud, isFalse);
      expect(controller.allowCloudSync.value, isFalse);

      controller.toggleAllowCloudSync();
      expect(controller.allowCloudSync.value, isFalse);
      controller.onClose();
    });

    test('streams seed previews then sync progress waves and triggers FEVER', () async {
      final repo = _FakeRepository(
        reportBuilder: (cfg) => _buildSampleReport(config: cfg),
        seedPreviews: const <CloudFavoritePreviewItem>[
          CloudFavoritePreviewItem(
            gid: '1',
            title: 'Seed 1',
            category: 'Doujinshi',
            previewTags: <String>['stockings'],
          ),
          CloudFavoritePreviewItem(
            gid: '2',
            title: 'Seed 2',
            category: 'Manga',
            previewTags: <String>['wholesome'],
          ),
          CloudFavoritePreviewItem(
            gid: '3',
            title: 'Seed 3',
            category: 'Artist CG',
          ),
        ],
        syncWaves: const <List<CloudFavoritePreviewItem>>[
          <CloudFavoritePreviewItem>[
            CloudFavoritePreviewItem(
              gid: '10',
              title: 'Cloud 1',
              category: 'Doujinshi',
              previewTags: <String>['maid'],
            ),
          ],
        ],
      );

      final controller = AnnualReportController(
        repository: repo,
        initialYear: 2026,
        isLoggedInOverride: true,
        memberIdOverride: '42',
        displayNameOverride: 'miyuu',
        autoLoad: false,
      );
      controller.onInit();

      final emittedWaves = <List<CloudFavoritePreviewItem>>[];
      final sub = controller.pinballDropsStream.listen(emittedWaves.add);

      await controller.startCloudSyncPlayground(returnSlide: 1);
      await Future<void>.delayed(Duration.zero);

      expect(emittedWaves.length, greaterThanOrEqualTo(2));
      // 首波应立刻投放最多 2 颗本地真实种子球
      expect(emittedWaves.first.length, 2);
      expect(emittedWaves[1].first.gid, '10');
      expect(controller.syncCompleted.value, isTrue);
      expect(controller.feverCounter.value, 1);
      expect(controller.activeDataMode.value, AnnualReportDataMode.cloudFused);

      int? navigated;
      controller.enterAfterSync((idx) => navigated = idx);
      expect(controller.playgroundOpen.value, isFalse);
      expect(navigated, 1);

      await sub.cancel();
      controller.onClose();
    });
  });

  group('AnnualReportPage & PinballSyncArena widgets', () {
    testWidgets('renders empty state gracefully', (tester) async {
      final repo = _FakeRepository(
        reportBuilder: (cfg) => _buildSampleReport(config: cfg, empty: true),
        seedPreviews: const <CloudFavoritePreviewItem>[],
      );
      final controller = AnnualReportController(
        repository: repo,
        initialYear: 2026,
        isLoggedInOverride: false,
        autoLoad: false,
      )..onInit();
      await controller.initialize();

      await tester.pumpWidget(
        CupertinoApp(
          home: AnnualReportPage(controller: controller),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('2026 年还没有留下翻阅痕迹'), findsOneWidget);
      expect(find.text('查看 2025 年'), findsOneWidget);

      controller.onClose();
    });

    testWidgets('renders populated report on compact phone and tablet split', (tester) async {
      final repo = _FakeRepository(
        reportBuilder: (cfg) => _buildSampleReport(config: cfg),
        seedPreviews: const <CloudFavoritePreviewItem>[],
      );
      final controller = AnnualReportController(
        repository: repo,
        initialYear: 2026,
        isLoggedInOverride: true,
        memberIdOverride: '42',
        displayNameOverride: 'miyuu',
        autoLoad: false,
      )..onInit();
      await controller.initialize();

      // 1) Compact phone
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        CupertinoApp(
          home: AnnualReportPage(controller: controller),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));

      expect(find.text('翻开我的 2026 档案 →'), findsOneWidget);
      expect(find.text('允许同步云端收藏记录'), findsOneWidget);

      // 切换防社死到 strict 验证无报错
      controller.setPrivacyLevel(AnnualReportPrivacyLevel.strict);
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.text('社死防护已开启'), findsOneWidget);

      // 2) Tablet landscape split
      tester.view.physicalSize = const Size(1180, 820);
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.text('左右滑动或滚轮翻页'), findsOneWidget);

      controller.onClose();
    });

    testWidgets('renders PinballSyncArena in tabletop mode with dual arcade pads', (tester) async {
      final repo = _FakeRepository(
        reportBuilder: (cfg) => _buildSampleReport(config: cfg),
        seedPreviews: const <CloudFavoritePreviewItem>[],
      );
      final controller = AnnualReportController(
        repository: repo,
        initialYear: 2026,
        isLoggedInOverride: true,
        memberIdOverride: '42',
        autoLoad: false,
      )..onInit();

      const env = AdaptiveEnvironmentSnapshot(
        size: Size(760, 820),
        reservedRegions: <AdaptiveRegion>[
          AdaptiveRegion(
            frame: Rect.fromLTWH(0, 398, 760, 24),
            kind: AdaptiveRegionKind.division,
            active: true,
          ),
        ],
      );
      final layout = AnnualReportLayoutSpec.resolve(env, env.size);

      tester.view.physicalSize = env.size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        CupertinoApp(
          home: PinballSyncArena(
            controller: controller,
            layout: layout,
            palette: AnnualReportPalette.crimson,
            privacyLevel: AnnualReportPrivacyLevel.normal,
            onSkip: () {},
            onEnter: () {},
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('◀ 左弹板'), findsOneWidget);
      expect(find.text('右弹板 ▶'), findsOneWidget);

      // 点击下屏左右拍板与触发 + 落球，确认运行稳定无异常
      await tester.tap(find.text('◀ 左弹板'));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(find.text('+ 落球'));
      await tester.pump(const Duration(milliseconds: 120));

      controller.onClose();
    });

    testWidgets('StorySlideViewport renders strictly 1 slide when settled (zero ghosting across deck/flip/curtain)', (tester) async {
      const env = AdaptiveEnvironmentSnapshot(
        size: Size(393, 852),
        safeArea: EdgeInsets.only(top: 59, bottom: 34),
      );
      final layout = AnnualReportLayoutSpec.resolve(env, env.size);

      for (final motion in AnnualReportMotionStyle.values) {
        final viewportController = StorySlideViewportController();
        final summaryScrollController = ScrollController();

        await tester.pumpWidget(
          CupertinoApp(
            home: StorySlideViewport(
              key: ValueKey<AnnualReportMotionStyle>(motion),
              slides: List<Widget>.generate(
                9,
                (i) => Center(child: Text('SLIDE_MARKER_$i')),
              ),
              layout: layout,
              palette: AnnualReportPalette.crimson,
              motionStyle: motion,
              controller: viewportController,
              summaryScrollController: summaryScrollController,
              onSettledChanged: (_) {},
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 60));

        // 静止在第 0 页：第 1 页不在渲染树中
        expect(find.text('SLIDE_MARKER_0'), findsOneWidget);
        expect(find.text('SLIDE_MARKER_1'), findsNothing);

        // 跳到第 1 页并等待阻尼动画完全静止：第 0 页彻底卸载，绝不穿透
        viewportController.snapTo(1);
        for (var k = 0; k < 60; k++) {
          await tester.pump(const Duration(milliseconds: 24));
        }
        expect(find.text('SLIDE_MARKER_1'), findsOneWidget, reason: '$motion');
        expect(find.text('SLIDE_MARKER_0'), findsNothing, reason: '$motion');
        expect(find.text('SLIDE_MARKER_2'), findsNothing, reason: '$motion');

        // 跳到第 6 页并等待静止：第 5 页与第 7 页均完全卸载
        viewportController.snapTo(6);
        for (var k = 0; k < 80; k++) {
          await tester.pump(const Duration(milliseconds: 24));
        }
        expect(find.text('SLIDE_MARKER_6'), findsOneWidget, reason: '$motion');
        expect(find.text('SLIDE_MARKER_5'), findsNothing, reason: '$motion');
        expect(find.text('SLIDE_MARKER_7'), findsNothing, reason: '$motion');

        summaryScrollController.dispose();
      }
    });

    test('loadReportForSelectedYear stays offline when stale syncMeta has headFavTime == null', () async {
      final repo = _FakeRepository(
        reportBuilder: (cfg) => _buildSampleReport(config: cfg),
        seedPreviews: const <CloudFavoritePreviewItem>[],
        syncMeta: const AnnualReportSyncMetaSnapshot(
          year: 2026,
          headFavTime: null,
        ),
      );
      final controller = AnnualReportController(
        repository: repo,
        initialYear: 2026,
        isLoggedInOverride: true,
        memberIdOverride: '42',
        autoLoad: false,
      )..onInit();

      await controller.loadReportForSelectedYear();
      expect(controller.activeDataMode.value, AnnualReportDataMode.offline);
      controller.onClose();
    });
  });
}
