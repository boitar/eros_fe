import 'dart:io';
import 'dart:typed_data';

import 'package:eros_fe/adaptive/adaptive_environment.dart';
import 'package:eros_fe/annual_report/annual_report.dart';
import 'package:eros_fe/annual_report/ui/widgets/pinball_sync_arena.dart';
import 'package:eros_fe/annual_report/ui/widgets/report_charts.dart';
import 'package:eros_fe/annual_report/ui/widgets/report_slides.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/route/app_pages.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _StubLocalSource implements LocalReportSource {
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

class _StageB2FakeRepository extends AnnualReportRepository {
  _StageB2FakeRepository(this.data)
      : super(
          localSource: _StubLocalSource(),
          store: InMemoryAnnualReportStore(),
          runInIsolate: false,
        );

  final AnnualReportData data;

  @override
  Future<AvailableReportYears> getAvailableYears({String? memberId}) async =>
      const AvailableReportYears(years: <int>[2026, 2025]);

  @override
  Future<AnnualReportSyncMetaSnapshot?> getSyncMeta({
    required String memberId,
    int? year,
  }) async =>
      null;

  @override
  Future<AnnualReportData> generateReport(
    AnnualReportConfig config, {
    bool useIsolate = true,
  }) async =>
      data;
}

AnnualReportData _buildRichReport() {
  const config = AnnualReportConfig(
    year: 2026,
    mode: AnnualReportDataMode.cloudFused,
    memberId: '42',
  );
  const highlight = GalleryHighlight(
    gid: '90001',
    token: 'deadbeef01',
    title: 'Secret Explicit Title 90001',
    imgUrl: '',
    category: 'Doujinshi',
    filecount: 148,
    rating: 4.9,
    timestampMs: 1767225600000,
    sessionCount: 5,
    totalDurationSec: 2100,
    pagesRead: 148,
    completed: true,
    isFavorited: true,
    pickReason: RepresentativePickReason.mostReread,
  );
  const fatalTag = TagRankItem(
    namespace: 'female',
    key: 'stockings',
    translatedName: '长筒袜',
    readCount: 22,
    favCount: 18,
    totalCount: 24,
    favConversionRate: 0.82,
    representative: highlight,
    intro: '及膝或过膝袜饰。',
    commentary: '见一本收一本的绝对开关。',
    safeCommentary: '年度转化率最高的细分主题。',
  );
  const secretTag = TagRankItem(
    namespace: 'female',
    key: 'yandere',
    translatedName: '病娇',
    readCount: 14,
    favCount: 1,
    totalCount: 14,
    favConversionRate: 0.07,
    commentary: '嘴上不收偷偷在刷。',
    safeCommentary: '高频浏览对照主题。',
  );

  return AnnualReportData(
    config: config,
    generatedAtMs: 1767225600000,
    overview: const AnnualReportOverview(
      totalBrowsed: 180,
      actuallyOpened: 132,
      estimatedPagesRead: 6420,
      completedCount: 84,
      completionRate: 0.64,
      averagePages: 48.6,
      totalFileSizeBytes: 4 * 1024 * 1024 * 1024,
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
          browsedCount: i == 9 ? 32 : 10 + (i % 5) * 2,
          cloudFavCount: 6,
          estimatedPages: 400 + i * 30,
        ),
      ),
      mostActiveMonth: 10,
      mostActiveMonthCount: 32,
      busiestDay: const DailyPeak(
        dateKey: '2026-10-12',
        year: 2026,
        month: 10,
        day: 12,
        count: 11,
      ),
    ),
    hourlyStats: HourlyStats(
      hourCounts: List<int>.generate(24, (h) => h == 2 ? 28 : 4),
      peakHour: 2,
      peakPeriodLabel: '深夜 (00:00-05:59)',
      peakPeriodStartHour: 0,
      peakPeriodEndHour: 5,
      lateNightCount: 72,
      lateNightRatio: 0.40,
    ),
    categories: const <CategoryStat>[
      CategoryStat(
        category: 'Doujinshi',
        readCount: 110,
        readRatio: 0.61,
        favCount: 36,
        favRatio: 0.60,
      ),
      CategoryStat(
        category: 'Manga',
        readCount: 45,
        readRatio: 0.25,
        favCount: 15,
        favRatio: 0.25,
      ),
      CategoryStat(
        category: 'Artist CG',
        readCount: 25,
        readRatio: 0.14,
        favCount: 9,
        favRatio: 0.15,
      ),
    ],
    languages: const <LanguageStat>[
      LanguageStat(
        language: 'chinese',
        displayName: '中文',
        readCount: 120,
        readRatio: 0.67,
        favCount: 36,
        favRatio: 0.60,
        favReadDeltaRatio: -0.07,
      ),
      LanguageStat(
        language: 'japanese',
        displayName: '日语原文',
        readCount: 60,
        readRatio: 0.33,
        favCount: 24,
        favRatio: 0.40,
        favReadDeltaRatio: 0.07,
      ),
    ],
    topCreators: const <CreatorRankItem>[
      CreatorRankItem(
        name: 'SensitiveArtistName',
        canonicalKey: 'sensitiveartistname',
        role: 'artist',
        namespace: 'artist',
        readCount: 19,
        favCount: 15,
        totalCount: 21,
        representative: highlight,
        intro: '细节刻画极具张力的画师。',
        commentary: '单人包揽了你 19 次翻牌。',
        safeCommentary: '本年度出现频次最高的创作者。',
      ),
    ],
    topParodies: const <TagRankItem>[],
    topCharacters: const <TagRankItem>[],
    topXpTags: const <TagRankItem>[fatalTag, secretTag],
    xpContrastInsights: const XpContrastInsights(
      fatalSwitchTag: fatalTag,
      secretCravingTag: secretTag,
    ),
    titles: const AnnualTitlePair(
      normal: AnnualTitle(
        personaKey: 'midnight_explicit',
        title: '凌晨两点的长筒袜收藏狂',
        subtitle: '越夜越清醒，见长筒袜就收藏。',
        badges: <String>['深夜常客'],
      ),
      safe: AnnualTitle(
        personaKey: 'midnight_safe',
        title: '深夜静谧阅览者',
        subtitle: '偏好在夜间高效沉浸阅读。',
        badges: <String>['夜间阅读'],
      ),
    ),
    collectionRecap: const CollectionRecap(
      historyFavoritedCount: 44,
      historyFavConversionRate: 0.24,
      localFavTotalCount: 20,
      localFavYearAddedCount: 7,
      localFavTimestampedCount: 7,
      downloadGalleryCount: 15,
      downloadTotalPages: 1120,
      hasCloudFavorites: true,
      cloudFavYearAddedCount: 60,
      favcatDistribution: <FavcatDistributionItem>[
        FavcatDistributionItem(
          favcat: '0',
          title: '殿堂私藏',
          colorValue: 0xFFFF4D79,
          yearAddedCount: 36,
          totalSnapshotCount: 120,
          ratio: 0.6,
        ),
      ],
      noteHighlights: <FavNoteHighlight>[
        FavNoteHighlight(
          gid: '90001',
          token: 'deadbeef01',
          title: 'Secret Explicit Title 90001',
          imgUrl: '',
          favcat: '0',
          favTitle: '殿堂私藏',
          note: '极品收藏私密备注内容',
        ),
      ],
    ),
    sessionTelemetry: const SessionTelemetryStats(
      hasSessionTelemetry: true,
      sessionCount: 24,
      totalDurationSec: 7200,
      averageDurationSec: 300,
      totalSessionPagesRead: 880,
      longestStreakDays: 8,
    ),
    coverage: const DataCoverageInfo(
      mode: AnnualReportDataMode.cloudFused,
      year: 2026,
      hasCloudFavorites: true,
      cloudRecordCount: 60,
      cloudYearSealed: false,
      cloudPartialSync: false,
      localFavTotalCount: 20,
      localFavTimestampedCount: 7,
      hasSessionTelemetry: true,
      notes: <String>[],
    ),
  );
}

(int width, int height) _readPngDimensions(Uint8List bytes) {
  // PNG 魔数 8 字节 + IHDR 长度 4 字节 + 'IHDR' 4 字节，紧接 width(4B) 与 height(4B) 大端序。
  final bd = ByteData.sublistView(bytes);
  return (bd.getUint32(16, Endian.big), bd.getUint32(20, Endian.big));
}

bool _hasValidPngHeader(Uint8List bytes) {
  const sig = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  if (bytes.length < 24) {
    return false;
  }
  for (var i = 0; i < sig.length; i++) {
    if (bytes[i] != sig[i]) {
      return false;
    }
  }
  return true;
}

void main() {
  tearDown(() {
    Get.reset();
  });

  group('AnnualReportPosterExporter', () {
    test('computeSafePixelRatio caps tall vertical sheets to prevent OOM', () {
      final normalRatio = AnnualReportPosterExporter.computeSafePixelRatio(
        kind: AnnualReportExportKind.certificate,
        logicalWidth: 420,
        logicalHeight: 560,
      );
      expect(normalRatio, closeTo(2.5, 0.01));

      final tallRatio = AnnualReportPosterExporter.computeSafePixelRatio(
        kind: AnnualReportExportKind.verticalLongSheet,
        logicalWidth: 430,
        logicalHeight: 2200,
      );
      expect(tallRatio, lessThanOrEqualTo(2.0));
      expect(tallRatio, greaterThanOrEqualTo(1.0));
    });

    testWidgets(
      'renders valid PNG headers for all 3 export kinds and invokes save/share adapters',
      (tester) async {
        final report = _buildRichReport();
        late BuildContext hostContext;

        await tester.pumpWidget(
          CupertinoApp(
            home: Builder(
              builder: (ctx) {
                hostContext = ctx;
                return const CupertinoPageScaffold(child: SizedBox.expand());
              },
            ),
          ),
        );

        Uint8List? savedBytes;
        String? savedFileName;
        AnnualReportExportKind? savedKind;
        bool shareCalled = false;
        BuildContext? shareCtx;

        final exporter = AnnualReportPosterExporter(
          waitForPaintedFrame: () => tester.pump(),
          runRasterCapture: (capture) async =>
              (await tester.runAsync(capture))!,
          saveAdapter: (bytes, fileName, kind) async {
            savedBytes = bytes;
            savedFileName = fileName;
            savedKind = kind;
            return AnnualReportExportResult(
              kind: kind,
              success: true,
              bytesLength: bytes.length,
              message: 'saved',
            );
          },
          shareAdapter: (bytes, fileName, ctx) async {
            shareCalled = bytes.isNotEmpty && fileName.endsWith('.png');
            shareCtx = ctx;
            return true;
          },
        );

        // 1) Certificate
        final certRes = await exporter.exportAndSave(
          context: hostContext,
          report: report,
          year: 2026,
          userName: 'miyuu',
          palette: AnnualReportPalette.crimson,
          privacyLevel: AnnualReportPrivacyLevel.normal,
          kind: AnnualReportExportKind.certificate,
          pixelRatio: 1.0,
        );
        expect(certRes.success, isTrue);
        expect(savedKind, AnnualReportExportKind.certificate);
        expect(savedFileName, contains('2026_card'));
        expect(_hasValidPngHeader(savedBytes!), isTrue);

        // 2) Wide panorama (宽 > 高)
        final wideBytes = await exporter.renderPngBytes(
          context: hostContext,
          report: report,
          year: 2026,
          userName: 'miyuu',
          palette: AnnualReportPalette.midnight,
          privacyLevel: AnnualReportPrivacyLevel.soft,
          kind: AnnualReportExportKind.widePanorama,
          pixelRatio: 1.0,
        );
        expect(_hasValidPngHeader(wideBytes), isTrue);
        final (wideW, wideH) = _readPngDimensions(wideBytes);
        expect(wideW, greaterThan(wideH));

        // 3) Vertical long sheet (高 > 宽) + Share adapter with BuildContext
        final longBytes = await exporter.renderPngBytes(
          context: hostContext,
          report: report,
          year: 2026,
          userName: 'miyuu',
          palette: AnnualReportPalette.washi,
          privacyLevel: AnnualReportPrivacyLevel.strict,
          kind: AnnualReportExportKind.verticalLongSheet,
          pixelRatio: 1.0,
        );
        expect(_hasValidPngHeader(longBytes), isTrue);
        final (longW, longH) = _readPngDimensions(longBytes);
        expect(longH, greaterThan(longW));

        final shareRes = await exporter.exportAndShare(
          context: hostContext,
          report: report,
          year: 2026,
          userName: 'miyuu',
          palette: AnnualReportPalette.gallery,
          privacyLevel: AnnualReportPrivacyLevel.strict,
          kind: AnnualReportExportKind.certificate,
          pixelRatio: 1.0,
        );
        expect(shareRes.shared, isTrue);
        expect(shareCalled, isTrue);
        expect(shareCtx, isNotNull);
      },
    );

    testWidgets(
      'desktop default save writes valid PNG file into target directory',
      (tester) async {
        final report = _buildRichReport();
        late BuildContext hostContext;
        final tempDir = Directory.systemTemp.createTempSync('ar_export_test_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        await tester.pumpWidget(
          CupertinoApp(
            home: Builder(
              builder: (ctx) {
                hostContext = ctx;
                return const CupertinoPageScaffold(child: SizedBox.expand());
              },
            ),
          ),
        );

        final exporter = AnnualReportPosterExporter(
          platformOverride: TargetPlatform.macOS,
          desktopDirectoryProvider: () async => tempDir,
          waitForPaintedFrame: () => tester.pump(),
          runRasterCapture: (capture) async =>
              (await tester.runAsync(capture))!,
        );

        final pngBytes = await exporter.renderPngBytes(
          context: hostContext,
          report: report,
          year: 2026,
          userName: 'miyuu',
          palette: AnnualReportPalette.crimson,
          privacyLevel: AnnualReportPrivacyLevel.normal,
          kind: AnnualReportExportKind.certificate,
          pixelRatio: 1.0,
        );
        final res = (await tester.runAsync(
          () => exporter.savePngBytes(
            pngBytes,
            year: 2026,
            kind: AnnualReportExportKind.certificate,
            privacyLevel: AnnualReportPrivacyLevel.normal,
          ),
        ))!;
        expect(res.success, isTrue);
        expect(res.filePath, isNotNull);
        final outFile = File(res.filePath!);
        expect(await tester.runAsync(() => outFile.exists()), isTrue);
        final written = (await tester.runAsync(() => outFile.readAsBytes()))!;
        expect(_hasValidPngHeader(written), isTrue);
      },
    );

    testWidgets(
      'strict privacy export canvas excludes sensitive titles, artists, XP tags and notes',
      (tester) async {
        final report = _buildRichReport();
        for (final kind in AnnualReportExportKind.values) {
          await tester.pumpWidget(
            CupertinoApp(
              home: SingleChildScrollView(
                child: SizedBox(
                  width: kind == AnnualReportExportKind.widePanorama ? 1040 : 430,
                  child: AnnualReportPosterExporter.buildExportWidget(
                    report: report,
                    year: 2026,
                    userName: 'miyuu',
                    palette: AnnualReportPalette.crimson,
                    privacyLevel: AnnualReportPrivacyLevel.strict,
                    kind: kind,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();

          expect(find.textContaining('Secret Explicit Title'), findsNothing);
          expect(find.textContaining('SensitiveArtistName'), findsNothing);
          expect(find.textContaining('长筒袜'), findsNothing);
          expect(find.textContaining('病娇'), findsNothing);
          expect(find.textContaining('极品收藏私密备注内容'), findsNothing);
          expect(find.text('深夜静谧阅览者'), findsOneWidget);
        }
      },
    );

    testWidgets(
      'MonthlyFirepowerChart and PosterExporter render stacked local+cloud bars with legend and zero overflow',
      (tester) async {
        final migratedMonths = List<MonthlyBucket>.generate(12, (i) {
          final m = i + 1;
          if (m <= 9) {
            return MonthlyBucket(
              month: m,
              browsedCount: 0,
              cloudFavCount: m * 3,
              cloudOnlyCount: m * 3,
              estimatedPages: 0,
            );
          }
          if (m == 10) {
            return const MonthlyBucket(
              month: 10,
              browsedCount: 40,
              cloudFavCount: 25,
              cloudOnlyCount: 15,
              estimatedPages: 1200,
            );
          }
          return MonthlyBucket(
            month: m,
            browsedCount: 20,
            cloudFavCount: 5,
            cloudOnlyCount: 0,
            estimatedPages: 600,
          );
        });
        final migratedMonthlyStats = MonthlyStats(
          months: migratedMonths,
          mostActiveMonth: 10,
          mostActiveMonthCount: 55,
          busiestDay: const DailyPeak(
            dateKey: '2026-10-28',
            year: 2026,
            month: 10,
            day: 28,
            count: 14,
          ),
        );

        // 1) Narrow 320px compact widget test for MonthlyFirepowerChart (zero RenderFlex overflow)
        await tester.pumpWidget(
          CupertinoApp(
            home: Center(
              child: SizedBox(
                width: 300,
                child: MonthlyFirepowerChart(
                  monthlyStats: migratedMonthlyStats,
                  palette: AnnualReportPalette.crimson,
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('本机浏览'), findsOneWidget);
        expect(find.text('云端补齐'), findsOneWidget);
        expect(find.text('巅峰 · 10月 · 55本 (40+15云)'), findsOneWidget);

        // 点击 3 月（纯云端补齐月）
        await tester.tap(find.text('3'));
        await tester.pump();
        expect(find.text('3月 · 9 本（云端补齐）'), findsOneWidget);

        // 点击 11 月（纯本机浏览月）
        await tester.tap(find.text('11'));
        await tester.pump();
        expect(find.text('11月 · 20 本'), findsOneWidget);

        // 2) Export widePanorama & verticalLongSheet with stacked _StaticMonthlyBars
        final base = _buildRichReport();
        final migratedReport = AnnualReportData(
          config: base.config,
          generatedAtMs: base.generatedAtMs,
          overview: AnnualReportOverview(
            totalBrowsed: base.overview.totalBrowsed + 150,
            cloudOnlyFootprintCount: 150,
            actuallyOpened: base.overview.actuallyOpened,
            estimatedPagesRead: base.overview.estimatedPagesRead,
            completedCount: base.overview.completedCount,
            completionRate: base.overview.completionRate,
            averagePages: base.overview.averagePages,
            totalFileSizeBytes: base.overview.totalFileSizeBytes,
            thickestGallery: base.overview.thickestGallery,
            highestRatedGallery: base.overview.highestRatedGallery,
            firstGalleryOfYear: base.overview.firstGalleryOfYear,
            lastGalleryOfYear: base.overview.lastGalleryOfYear,
          ),
          monthlyStats: migratedMonthlyStats,
          hourlyStats: base.hourlyStats,
          categories: base.categories,
          languages: base.languages,
          topCreators: base.topCreators,
          topParodies: base.topParodies,
          topCharacters: base.topCharacters,
          topXpTags: base.topXpTags,
          xpContrastInsights: base.xpContrastInsights,
          titles: base.titles,
          collectionRecap: base.collectionRecap,
          sessionTelemetry: base.sessionTelemetry,
          coverage: base.coverage,
        );

        for (final kind in const [
          AnnualReportExportKind.widePanorama,
          AnnualReportExportKind.verticalLongSheet,
        ]) {
          await tester.pumpWidget(
            CupertinoApp(
              home: SingleChildScrollView(
                child: SizedBox(
                  width: kind == AnnualReportExportKind.widePanorama ? 1040 : 430,
                  child: AnnualReportPosterExporter.buildExportWidget(
                    report: migratedReport,
                    year: 2026,
                    userName: 'miyuu',
                    palette: AnnualReportPalette.crimson,
                    privacyLevel: AnnualReportPrivacyLevel.normal,
                    kind: kind,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('本机浏览'), findsOneWidget);
          expect(find.text('云端补齐'), findsOneWidget);
          expect(find.text('巅峰 · 10 月 (55本)'), findsOneWidget);
        }
      },
    );
  });

  group('Multi-form-factor AnnualReportPage & PinballSyncArena interactions', () {
    Widget wrapWithAdaptive({
      required AdaptiveEnvironmentSnapshot snapshot,
      required Widget child,
    }) {
      return AdaptiveEnvironmentScope(
        snapshot: snapshot,
        child: CupertinoApp(
          locale: const Locale('zh', 'CN'),
          supportedLocales: L10n.delegate.supportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            L10n.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          home: child,
        ),
      );
    }

    testWidgets(
      'iPhone Duo outer screen respects asymmetric 60pt right vertical bar safe area',
      (tester) async {
        final report = _buildRichReport();
        final controller = AnnualReportController(
          repository: _StageB2FakeRepository(report),
          initialYear: 2026,
          isLoggedInOverride: true,
          memberIdOverride: '42',
          autoLoad: false,
        )..onInit();
        await controller.initialize();
        addTearDown(controller.onClose);

        const duoOuter = AdaptiveEnvironmentSnapshot(
          size: Size(440, 560),
          safeArea: EdgeInsets.fromLTRB(0, 12, 60, 10),
          systemBarEdge: 'right',
          duoVerticalBar: true,
        );
        tester.view.physicalSize = duoOuter.size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          wrapWithAdaptive(
            snapshot: duoOuter,
            child: AnnualReportPage(controller: controller),
          ),
        );
        await tester.pump(const Duration(milliseconds: 120));

        final ctaRect = tester.getRect(find.text('翻开我的 2026 档案 →'));
        // 按钮右边界必须严格避让右侧 60pt 竖栏安全区
        expect(ctaRect.right, lessThanOrEqualTo(440 - 60));
      },
    );

    testWidgets(
      'iPhone Duo bookFolded avoids center 24pt hinge gap on split spread',
      (tester) async {
        final report = _buildRichReport();
        final controller = AnnualReportController(
          repository: _StageB2FakeRepository(report),
          initialYear: 2026,
          isLoggedInOverride: true,
          memberIdOverride: '42',
          autoLoad: false,
        )..onInit();
        await controller.initialize();
        addTearDown(controller.onClose);

        const bookEnv = AdaptiveEnvironmentSnapshot(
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
        tester.view.physicalSize = bookEnv.size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          wrapWithAdaptive(
            snapshot: bookEnv,
            child: AnnualReportPage(controller: controller),
          ),
        );
        await tester.pump(const Duration(milliseconds: 120));

        // 左侧封面主按钮必须在左栏结束线（438）之内，绝不跨越中轴折痕
        final ctaRect = tester.getRect(find.text('翻开我的 2026 档案 →'));
        expect(ctaRect.right, lessThanOrEqualTo(438));
        expect(find.text('左右滑动或滚轮翻页'), findsOneWidget);
      },
    );

    testWidgets(
      'tablet landscape navigates to Slide 9 showing dual export actions',
      (tester) async {
        final report = _buildRichReport();
        final controller = AnnualReportController(
          repository: _StageB2FakeRepository(report),
          initialYear: 2026,
          isLoggedInOverride: true,
          memberIdOverride: '42',
          autoLoad: false,
        )..onInit();
        await controller.initialize();
        addTearDown(controller.onClose);

        const tabletEnv = AdaptiveEnvironmentSnapshot(
          size: Size(1180, 820),
          safeArea: EdgeInsets.only(top: 24, bottom: 20),
        );
        tester.view.physicalSize = tabletEnv.size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          wrapWithAdaptive(
            snapshot: tabletEnv,
            child: AnnualReportPage(controller: controller),
          ),
        );
        await tester.pump(const Duration(milliseconds: 120));

        // 顶部 9 段进度条最末段直接跳到 Slide 9（全年一图流），逐帧推进弹簧吸附完成
        await tester.tap(
          find.byKey(const ValueKey<String>('annual-report-progress-8')),
        );
        for (var i = 0; i < 45; i++) {
          await tester.pump(const Duration(milliseconds: 24));
        }

        expect(find.text('导出横屏全景图'), findsOneWidget);
        expect(find.text('导出竖版长图'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(FullYearSummarySlide),
            matching: find.text('分享图片'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'PinballSyncArena passes taps through spawned balls without dragging',
      (tester) async {
        final report = _buildRichReport();
        final controller = AnnualReportController(
          repository: _StageB2FakeRepository(report),
          initialYear: 2026,
          isLoggedInOverride: true,
          memberIdOverride: '42',
          autoLoad: false,
        )..onInit();
        addTearDown(controller.onClose);

        const phoneEnv = AdaptiveEnvironmentSnapshot(
          size: Size(393, 852),
          safeArea: EdgeInsets.only(top: 50, bottom: 30),
        );
        final layout = AnnualReportLayoutSpec.resolve(phoneEnv, phoneEnv.size);
        tester.view.physicalSize = phoneEnv.size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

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

        // 触发落球后在机台中央连续点按，验证穿透击球零报错
        await tester.tap(find.text('+ 落球'));
        await tester.pump(const Duration(milliseconds: 120));
        await tester.tapAt(const Offset(196, 420));
        await tester.pump(const Duration(milliseconds: 80));
        await tester.tapAt(const Offset(196, 460));
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Route registration & 6-locale l10n coverage', () {
    test('EHRoutes.annualReport is registered as immersive fullscreen route', () {
      final matched = AppPages.routes
          .where((p) => p.name == EHRoutes.annualReport)
          .toList();
      expect(matched.length, 1);
      expect(matched.first.fullscreenDialog, isTrue);
      expect(matched.first.popGesture, isFalse);

      final generated = AppPages.onGenerateRoute(
        const RouteSettings(name: EHRoutes.annualReport),
      );
      expect(generated, isNotNull);
    });

    test('all 6 supported locales provide non-empty annual report strings', () async {
      const locales = <Locale>[
        Locale('zh', 'CN'),
        Locale('zh', 'TW'),
        Locale('en'),
        Locale('ja'),
        Locale('ko', 'KR'),
        Locale('ru'),
      ];
      for (final locale in locales) {
        final s = await L10n.load(locale);
        expect(s.annual_report_title, isNotEmpty, reason: '$locale title');
        expect(s.annual_report_export_wide, isNotEmpty, reason: '$locale wide');
        expect(s.annual_report_export_long, isNotEmpty, reason: '$locale long');
        expect(
          s.annual_report_year_archive(2026),
          contains('2026'),
          reason: '$locale year archive',
        );
      }
    });
  });
}
