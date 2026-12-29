import 'package:eros_fe/adaptive/adaptive_environment.dart';
import 'package:eros_fe/annual_report/annual_report.dart';
import 'package:eros_fe/annual_report/ui/widgets/report_charts.dart';
import 'package:eros_fe/annual_report/ui/widgets/report_slides.dart';
import 'package:eros_fe/common/controller/image_block_controller.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/widget/auth_expiry_top_banner.dart';
import 'package:eros_fe/widget/image/eh_network_image.dart';
import 'package:eros_fe/widget/top_banner_queue.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _StubEhSettingService extends GetxService implements EhSettingService {
  @override
  bool get enablePHashCheck => false;

  @override
  bool get enableQRCodeCheck => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _StubImageBlockController extends GetxController
    implements ImageBlockController {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

AnnualReportGalleryItem _historyItem({
  required String gid,
  required String title,
  required int lastViewTimeMs,
  int filecount = 60,
  String category = 'Doujinshi',
  String favcat = '',
  List<({String namespace, String key})> tags = const [],
}) {
  return AnnualReportGalleryItem(
    gid: gid,
    token: 'tok$gid',
    englishTitle: title,
    japaneseTitle: title,
    category: category,
    filecount: filecount,
    rating: 4.7,
    lastViewTime: lastViewTimeMs,
    favcat: favcat,
    imgUrl: 'https://ehgt.org/t/$gid.jpg',
    hasFullDetailTags: true,
    tags: tags
        .map(
          (t) => AnnualReportTagInput(
            namespace: t.namespace,
            key: t.key,
          ),
        )
        .toList(growable: false),
  );
}

AnnualReportSessionItem _session({
  required String gid,
  required int startMs,
  required int endMs,
  required int durationSec,
  int pagesRead = 12,
  int maxPageIndex = 11,
  int totalPages = 40,
  bool completed = false,
}) {
  return AnnualReportSessionItem(
    gid: gid,
    startTime: startMs,
    endTime: endMs,
    durationSec: durationSec,
    pagesRead: pagesRead,
    maxPageIndex: maxPageIndex,
    totalPages: totalPages,
    completed: completed,
  );
}

void main() {
  group('30-minute reading session coalescing', () {
    test('merges same-gid fragments within 30 minutes into 1 reading session',
        () {
      final base = DateTime(2026, 12, 10, 1, 0).millisecondsSinceEpoch;
      final input = AnnualReportAggregateInput(
        config: const AnnualReportConfig(year: 2026),
        generatedAtMs: base,
        historyItems: <AnnualReportGalleryItem>[
          _historyItem(
            gid: '1001',
            title: 'Late Night Doujin',
            lastViewTimeMs: base,
          ),
        ],
        readingSessions: <AnnualReportSessionItem>[
          // 01:00 ~ 01:05
          _session(
            gid: '1001',
            startMs: base,
            endMs: base + const Duration(minutes: 5).inMilliseconds,
            durationSec: 300,
            pagesRead: 15,
            completed: false,
          ),
          // 01:15 ~ 01:22 (10 分钟后切回 -> 合并为同一次)
          _session(
            gid: '1001',
            startMs: base + const Duration(minutes: 15).inMilliseconds,
            endMs: base + const Duration(minutes: 22).inMilliseconds,
            durationSec: 420,
            pagesRead: 25,
            completed: true,
          ),
          // 01:40 ~ 01:43 (18 分钟后再次点开 -> 仍合并为同一次)
          _session(
            gid: '1001',
            startMs: base + const Duration(minutes: 40).inMilliseconds,
            endMs: base + const Duration(minutes: 43).inMilliseconds,
            durationSec: 180,
            pagesRead: 5,
            completed: false,
          ),
        ],
      );

      final report = AnnualReportAggregator.aggregate(input);
      final tele = report.sessionTelemetry;
      expect(tele.hasSessionTelemetry, isTrue);
      expect(tele.sessionCount, 1);
      expect(tele.totalDurationSec, 900);
      expect(tele.earliestSessionTimeMs, base);
      expect(tele.topRereads, isEmpty);
      expect(tele.mostRereadGallery, isNull);
    });

    test('counts separate sessions when gap exceeds 30 minutes', () {
      final t1 = DateTime(2026, 12, 10, 1, 0).millisecondsSinceEpoch;
      final t2 = DateTime(2026, 12, 11, 2, 0).millisecondsSinceEpoch;
      final input = AnnualReportAggregateInput(
        config: const AnnualReportConfig(year: 2026),
        generatedAtMs: t2,
        historyItems: <AnnualReportGalleryItem>[
          _historyItem(
            gid: '2001',
            title: 'True Reread Champion',
            lastViewTimeMs: t2,
          ),
        ],
        readingSessions: <AnnualReportSessionItem>[
          _session(
            gid: '2001',
            startMs: t1,
            endMs: t1 + const Duration(minutes: 10).inMilliseconds,
            durationSec: 600,
            pagesRead: 30,
          ),
          _session(
            gid: '2001',
            startMs: t2,
            endMs: t2 + const Duration(minutes: 8).inMilliseconds,
            durationSec: 480,
            pagesRead: 28,
            completed: true,
          ),
        ],
      );

      final report = AnnualReportAggregator.aggregate(input);
      final tele = report.sessionTelemetry;
      expect(tele.sessionCount, 2);
      expect(tele.totalDurationSec, 1080);
      expect(tele.earliestSessionTimeMs, t1);
      expect(tele.mostRereadGallery, isNotNull);
      expect(tele.mostRereadGallery!.gid, '2001');
      expect(tele.mostRereadGallery!.sessionCount, 2);
    });
  });

  group('Expanded noise XP filter & Bayesian Top 5 / Secret Top 3 insights', () {
    test('filters expanded generic noise XP tags with or without namespace', () {
      const blocked = <(String, String)>[
        ('other', 'nudity only'),
        ('other', 'other:nudity only'),
        ('other', 'no penetration'),
        ('other', 'non-nude'),
        ('other', 'bar censor'),
        ('other', 'light censorship'),
        ('other', 'whiteout'),
        ('other', 'rough translation'),
        ('other', 'extraneous'),
        ('female', 'sole female'),
      ];
      for (final pair in blocked) {
        expect(
          AnnualReportTagRules.isNoiseXpTag(pair.$1, pair.$2),
          isTrue,
          reason: 'Expected ${pair.$1}:${pair.$2} to be filtered as noise',
        );
      }
      expect(AnnualReportTagRules.isNoiseXpTag('female', 'stockings'), isFalse);
      expect(AnnualReportTagRules.isNoiseXpTag('female', 'maid'), isFalse);
    });

    test(
        'ranks Bayesian fatal Top 5, mutually exclusive secret Top 3, and composite commentary',
        () {
      final ts = DateTime(2026, 6, 15, 2, 10).millisecondsSinceEpoch;
      final items = <AnnualReportGalleryItem>[];
      var gid = 3000;

      void addTagSamples(
        String key,
        int total,
        int faved, {
        bool withNoise = true,
      }) {
        for (var i = 0; i < total; i++) {
          gid++;
          items.add(
            _historyItem(
              gid: '$gid',
              title: 'Gallery $gid',
              lastViewTimeMs: ts + gid * 1000,
              favcat: i < faved ? '0' : '',
              tags: <({String namespace, String key})>[
                (namespace: 'female', key: key),
                if (withNoise) (namespace: 'other', key: 'nudity only'),
                if (withNoise) (namespace: 'other', key: 'bar censor'),
              ],
            ),
          );
        }
      }

      // 高收藏率致命开关候选（样本均 >= 5）
      addTagSamples('maid', 8, 7); // 87.5%
      addTagSamples('stockings', 7, 5); // 71.4%
      addTagSamples('glasses', 6, 4); // 66.7%
      addTagSamples('kemonomimi', 6, 4); // 66.7%
      addTagSamples('ponytail', 5, 3); // 60.0%
      addTagSamples('twintails', 5, 3); // 60.0%

      // 高频但极低收藏率偷刷候选
      addTagSamples('netorare', 10, 0); // 0%
      addTagSamples('mind break', 9, 1); // 11.1%
      addTagSamples('corruption', 8, 0); // 0%

      final report = AnnualReportAggregator.aggregate(
        AnnualReportAggregateInput(
          config: const AnnualReportConfig(year: 2026),
          generatedAtMs: ts,
          historyItems: items,
          tagTranslations: const <String, String>{
            'female:maid': '女仆',
            'female:stockings': '丝袜',
            'female:glasses': '眼镜',
            'female:kemonomimi': '兽耳',
            'female:ponytail': '马尾',
            'female:twintails': '双马尾',
            'female:netorare': '牛头人',
            'female:mind break': '精神崩溃',
            'female:corruption': '堕落',
          },
        ),
      );

      // 噪声标签绝不进入榜单
      final xpKeys = report.topXpTags.map((e) => e.key).toSet();
      expect(xpKeys.contains('nudity only'), isFalse);
      expect(xpKeys.contains('bar censor'), isFalse);

      final insights = report.xpContrastInsights;
      expect(insights.topFatalSwitches.length, 5);
      expect(insights.topFatalSwitches.first.key, 'maid');
      expect(insights.fatalSwitchTag?.key, 'maid');

      expect(insights.topSecretCravings.length, inInclusiveRange(1, 3));
      final fatalKeys = insights.topFatalSwitches.map((e) => e.key).toSet();
      for (final s in insights.topSecretCravings) {
        expect(fatalKeys.contains(s.key), isFalse);
      }

      // 综合锐评：普通版含真实标签词，社死防护版完全脱敏
      expect(insights.compositeCommentary, isNotEmpty);
      expect(insights.compositeCommentary, contains('女仆'));
      expect(insights.safeCompositeCommentary, isNotEmpty);
      expect(insights.safeCompositeCommentary, isNot(contains('女仆')));
      expect(insights.safeCompositeCommentary, isNot(contains('牛头人')));

      // 标题生成器在正常版会结合核心 XP，安全版完全不含敏感词
      expect(report.titles.normal.title, isNotEmpty);
      expect(report.titles.safe.title, isNot(contains('女仆')));
      expect(report.titles.safe.title, isNot(contains('牛头人')));
    });
  });

  group('AnnualReportDiscoveryStore persistence & 24h cooldown', () {
    test(
        'resolves target year, enforces record threshold, opened state & 24h cooldown',
        () async {
      final memory = <String, String>{};
      final store = AnnualReportDiscoveryStore(
        readString: (k) => memory[k],
        writeString: (k, v) async {
          memory[k] = v;
          return true;
        },
      );

      // 12 月看当年，1 月及年中看上年
      expect(store.resolvePromptTargetYear(DateTime(2026, 12, 27)), 2026);
      expect(store.resolvePromptTargetYear(DateTime(2027, 1, 15)), 2026);
      expect(store.resolvePromptTargetYear(DateTime(2026, 5, 1)), 2025);

      final now = DateTime(2026, 12, 27, 20, 0);

      // 不足 5 条或开启 safeMode 不展示
      expect(
        store.shouldShowLaunchBanner(
          targetYear: 2026,
          recordCount: 4,
          isSafeMode: false,
          now: now,
        ),
        isFalse,
      );
      expect(
        store.shouldShowLaunchBanner(
          targetYear: 2026,
          recordCount: 20,
          isSafeMode: true,
          now: now,
        ),
        isFalse,
      );
      expect(
        store.shouldShowLaunchBanner(
          targetYear: 2026,
          recordCount: 5,
          isSafeMode: false,
          now: now,
        ),
        isTrue,
      );

      // 关闭后 24 小时内静默，24 小时后可再次提示
      await store.dismissLaunchBanner(now);
      expect(
        store.shouldShowLaunchBanner(
          targetYear: 2026,
          recordCount: 12,
          isSafeMode: false,
          now: now.add(const Duration(hours: 23, minutes: 59)),
        ),
        isFalse,
      );
      expect(
        store.shouldShowLaunchBanner(
          targetYear: 2026,
          recordCount: 12,
          isSafeMode: false,
          now: now.add(const Duration(hours: 24, minutes: 1)),
        ),
        isTrue,
      );

      // 翻开该年份后不再弹出
      await store.markYearOpened(2026);
      expect(store.isYearOpened(2026), isTrue);
      expect(
        store.shouldShowLaunchBanner(
          targetYear: 2026,
          recordCount: 12,
          isSafeMode: false,
          now: now.add(const Duration(days: 5)),
        ),
        isFalse,
      );

      // 历史页横幅按年份折叠
      expect(store.isHistoryBannerCollapsed(2026), isFalse);
      await store.collapseHistoryBanner(2026);
      expect(store.isHistoryBannerCollapsed(2026), isTrue);
      expect(store.isHistoryBannerCollapsed(2027), isFalse);
    });
  });

  group('Cold-start floating invite capsule widget', () {
    setUp(() {
      Get.testMode = true;
    });

    testWidgets('shows floating capsule and writes 24h cooldown on dismiss',
        (tester) async {
      final memory = <String, String>{};
      final fixedNow = DateTime(2027, 1, 15, 10, 0);
      final store = AnnualReportDiscoveryStore(
        readString: (k) => memory[k],
        writeString: (k, v) async {
          memory[k] = v;
          return true;
        },
        clock: () => fixedNow,
      );
      final queue = TopBannerQueue();
      final targetYear = store.resolveActiveSeasonYear(fixedNow)!;
      expect(targetYear, 2026);

      await tester.pumpWidget(
        CupertinoApp(
          home: AuthExpiryTopBannerHost(
            queue: queue,
            enableAutoUpdateCheck: false,
            enableAnnualReportPrompt: true,
            annualReportCheckDelay: Duration.zero,
            discoveryStore: store,
            annualReportRecordCounter: (_) async => 18,
            child: const CupertinoPageScaffold(
              child: Center(child: Text('Main Content')),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 600));

      expect(
        find.byKey(const ValueKey<String>('annual-report-invite-top-banner')),
        findsOneWidget,
      );
      expect(find.text('$targetYear 年度阅读特刊已出刊'), findsOneWidget);
      expect(find.text('翻开'), findsOneWidget);

      // 点击关闭写入 24h 冷却并收起横幅
      await tester.tap(
        find.byKey(const ValueKey<String>('annual-report-invite-dismiss')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(
        find.byKey(const ValueKey<String>('annual-report-invite-top-banner')),
        findsNothing,
      );
      expect(
        store.shouldShowLaunchBanner(
          targetYear: targetYear,
          recordCount: 18,
          isSafeMode: false,
        ),
        isFalse,
      );
    });
  });

  group('Direction A Zine visual & multi-form-factor zero-overflow tests', () {
    AnnualReportData buildSampleReport() {
      final ts = DateTime(2026, 12, 10, 2, 15).millisecondsSinceEpoch;
      final items = <AnnualReportGalleryItem>[];
      var gid = 5000;
      for (final tag
          in const ['maid', 'stockings', 'glasses', 'kemonomimi', 'ponytail']) {
        for (var i = 0; i < 6; i++) {
          gid++;
          items.add(
            _historyItem(
              gid: '$gid',
              title: 'Sample Gallery $gid',
              lastViewTimeMs: ts - i * 86400000,
              filecount: gid == 5001 ? 1998 : 64,
              favcat: i < 4 ? '0' : '',
              tags: <({String namespace, String key})>[
                (namespace: 'artist', key: 'artist_${i % 3}'),
                (namespace: 'female', key: tag),
              ],
            ),
          );
        }
      }
      for (var i = 0; i < 7; i++) {
        gid++;
        items.add(
          _historyItem(
            gid: '$gid',
            title: 'Secret Tag Gallery $gid',
            lastViewTimeMs: ts - i * 43200000,
            favcat: '',
            tags: const <({String namespace, String key})>[
              (namespace: 'female', key: 'netorare'),
            ],
          ),
        );
      }

      return AnnualReportAggregator.aggregate(
        AnnualReportAggregateInput(
          config: const AnnualReportConfig(year: 2026),
          generatedAtMs: ts,
          historyItems: items,
          readingSessions: <AnnualReportSessionItem>[
            _session(
              gid: '5001',
              startMs: ts - const Duration(days: 2).inMilliseconds,
              endMs: ts - const Duration(days: 2).inMilliseconds + 600000,
              durationSec: 600,
              pagesRead: 40,
            ),
            _session(
              gid: '5001',
              startMs: ts,
              endMs: ts + 720000,
              durationSec: 720,
              pagesRead: 48,
              completed: true,
            ),
          ],
          tagTranslations: const <String, String>{
            'female:maid': '女仆',
            'female:stockings': '丝袜',
            'female:glasses': '眼镜',
            'female:kemonomimi': '兽耳',
            'female:ponytail': '马尾',
            'female:netorare': '牛头人',
          },
        ),
      );
    }

    testWidgets(
        'Slide 1 separates thickest exhibition card and local telemetry card',
        (tester) async {
      final report = buildSampleReport();
      final layout = AnnualReportLayoutSpec.resolve(
        const AdaptiveEnvironmentSnapshot(
          size: Size(390, 844),
          safeArea: EdgeInsets.fromLTRB(0, 59, 0, 34),
        ),
        const Size(390, 844),
      );

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            backgroundColor: AnnualReportPalette.crimson.bg,
            child: VolumeStorySlide(
              report: report,
              layout: layout,
              palette: AnnualReportPalette.crimson,
              privacyLevel: AnnualReportPrivacyLevel.normal,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('年度最厚持久战'), findsOneWidget);
      expect(find.text('1998P'), findsAtLeastNWidgets(1));
      expect(find.text('本机阅读计时'), findsOneWidget);
      expect(find.textContaining('自 12/08 启用'), findsOneWidget);
      expect(find.textContaining('30 分钟内锁屏或切后台自动合并'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Slide 5 defaults to composite XP verdict and switches Fatal Top 5 / Secret Top 3',
        (tester) async {
      final report = buildSampleReport();
      final layout = AnnualReportLayoutSpec.resolve(
        const AdaptiveEnvironmentSnapshot(
          size: Size(1024, 768),
          safeArea: EdgeInsets.all(20),
        ),
        const Size(1024, 768),
      );

      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            backgroundColor: AnnualReportPalette.crimson.bg,
            child: XpPersonaSlide(
              report: report,
              layout: layout,
              palette: AnnualReportPalette.crimson,
              privacyLevel: AnnualReportPrivacyLevel.normal,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('已排除泛用标签'), findsOneWidget);
      expect(find.text('综合前五 XP 鉴定结论'), findsOneWidget);
      expect(find.text('致命 Top 5'), findsOneWidget);
      expect(find.text('偷刷 Top 3'), findsOneWidget);

      // 点击某个标签 -> 切换单标签点评，显示「回到综合点评」
      await tester.tap(find.textContaining('#女仆').first);
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.text('回到综合点评'), findsOneWidget);

      await tester.tap(find.text('回到综合点评'));
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.text('综合前五 XP 鉴定结论'), findsOneWidget);

      // 切换右侧至「偷刷 Top 3」
      await tester.tap(find.text('偷刷 Top 3'));
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.text('嘴上不收 · 偷偷在刷'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Cover interactive 3D fan deck switches center card and emits tint',
        (tester) async {
      final report = buildSampleReport();
      Color? capturedTint;
      final layout = AnnualReportLayoutSpec.resolve(
        const AdaptiveEnvironmentSnapshot(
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
          ],
        ),
        const Size(466, 678),
      );

      tester.view.physicalSize = const Size(466, 678);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            backgroundColor: AnnualReportPalette.washi.bg,
            child: CoverStorySlide(
              year: 2026,
              userName: 'miyuu',
              report: report,
              layout: layout,
              palette: AnnualReportPalette.washi,
              privacyLevel: AnnualReportPrivacyLevel.normal,
              canSyncCloud: true,
              allowCloudSync: true,
              onToggleAllowCloudSync: () {},
              onOpenArchive: () {},
              onAmbientTintChanged: (c) => capturedTint = c,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('极密档案 · NO.26'), findsOneWidget);
      final leftCardRect = tester.getRect(
        find.byKey(const ValueKey<String>('cover-fan-card-0')),
      );
      await tester.tapAt(
        Offset(leftCardRect.left + 12, leftCardRect.center.dy),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(capturedTint, isNotNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'all 4 Direction A skins render PosterCardSlide across bookFolded & tabletop without overflow',
        (tester) async {
      final report = buildSampleReport();
      final layouts = <AnnualReportLayoutSpec>[
        AnnualReportLayoutSpec.resolve(
          const AdaptiveEnvironmentSnapshot(
            size: Size(1044, 820),
            safeArea: EdgeInsets.fromLTRB(0, 24, 0, 20),
            reservedRegions: <AdaptiveRegion>[
              AdaptiveRegion(
                frame: Rect.fromLTWH(510, 0, 24, 820),
                kind: AdaptiveRegionKind.division,
                active: true,
              ),
            ],
          ),
          const Size(1044, 820),
        ),
        AnnualReportLayoutSpec.resolve(
          const AdaptiveEnvironmentSnapshot(
            size: Size(760, 864),
            safeArea: EdgeInsets.fromLTRB(0, 24, 0, 20),
            reservedRegions: <AdaptiveRegion>[
              AdaptiveRegion(
                frame: Rect.fromLTWH(0, 420, 760, 24),
                kind: AdaptiveRegionKind.division,
                active: true,
              ),
            ],
          ),
          const Size(760, 864),
        ),
      ];

      for (final preset in AnnualReportThemePreset.values) {
        for (final layout in layouts) {
          tester.view.physicalSize = layout.viewportSize;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            CupertinoApp(
              home: CupertinoPageScaffold(
                backgroundColor: preset.palette.bg,
                child: PosterCardSlide(
                  year: 2026,
                  userName: 'miyuu',
                  report: report,
                  layout: layout,
                  palette: preset.palette,
                  privacyLevel: AnnualReportPrivacyLevel.normal,
                  posterBoundaryKey: GlobalKey(),
                  onCyclePrivacy: () {},
                  onJumpToSummary: () {},
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 250));
          expect(find.text('EX-LIBRIS · 2026 鉴定书'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }
    });

    testWidgets(
        'EhReportCoverCard renders dual-layer BoxFit.contain full cover by default without cropping',
        (tester) async {
      Get.testMode = true;
      Get.put<EhSettingService>(_StubEhSettingService());
      Get.put<ImageBlockController>(_StubImageBlockController());
      addTearDown(() {
        Get.delete<ImageBlockController>(force: true);
        Get.delete<EhSettingService>(force: true);
      });

      await tester.pumpWidget(
        const CupertinoApp(
          home: CupertinoPageScaffold(
            child: Center(
              child: EhReportCoverCard(
                imageUrl: 'https://ehgt.org/t/demo_cover.jpg',
                palette: AnnualReportPalette.crimson,
                privacyLevel: AnnualReportPrivacyLevel.normal,
                width: 120,
                height: 170,
                showOverlayScrim: false,
              ),
            ),
          ),
        ),
      );

      final fullImgFinder =
          find.byKey(const ValueKey<String>('eh-report-cover-full-image'));
      expect(fullImgFinder, findsOneWidget);
      final fullImg = tester.widget<EhNetworkImage>(fullImgFinder);
      expect(fullImg.fit, BoxFit.contain);
      // 底层模糊衬纸 + 前景 BoxFit.contain 共两层 EhNetworkImage
      expect(find.byType(EhNetworkImage), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Full uncropped cover presentation across Slide 0, 1, 4, 7 & exporter with zero overflow on all 5 form factors',
        (tester) async {
      final report = buildSampleReport();
      final allFormFactors = <AnnualReportLayoutSpec>[
        // 1) 手机竖屏
        AnnualReportLayoutSpec.resolve(
          const AdaptiveEnvironmentSnapshot(
            size: Size(390, 844),
            safeArea: EdgeInsets.fromLTRB(0, 59, 0, 34),
          ),
          const Size(390, 844),
        ),
        // 2) iPhone Duo 外屏
        AnnualReportLayoutSpec.resolve(
          const AdaptiveEnvironmentSnapshot(
            size: Size(466, 678),
            safeArea: EdgeInsets.fromLTRB(0, 24, 84, 34),
            systemBarEdge: 'right',
            duoVerticalBar: true,
          ),
          const Size(466, 678),
        ),
        // 3) Duo 书本半折
        AnnualReportLayoutSpec.resolve(
          const AdaptiveEnvironmentSnapshot(
            size: Size(1044, 820),
            safeArea: EdgeInsets.fromLTRB(0, 24, 0, 20),
            reservedRegions: <AdaptiveRegion>[
              AdaptiveRegion(
                frame: Rect.fromLTWH(510, 0, 24, 820),
                kind: AdaptiveRegionKind.division,
                active: true,
              ),
            ],
          ),
          const Size(1044, 820),
        ),
        // 4) Duo 桌面半折
        AnnualReportLayoutSpec.resolve(
          const AdaptiveEnvironmentSnapshot(
            size: Size(760, 864),
            safeArea: EdgeInsets.fromLTRB(0, 24, 0, 20),
            reservedRegions: <AdaptiveRegion>[
              AdaptiveRegion(
                frame: Rect.fromLTWH(0, 420, 760, 24),
                kind: AdaptiveRegionKind.division,
                active: true,
              ),
            ],
          ),
          const Size(760, 864),
        ),
        // 5) 平板横屏
        AnnualReportLayoutSpec.resolve(
          const AdaptiveEnvironmentSnapshot(
            size: Size(1180, 820),
            safeArea: EdgeInsets.fromLTRB(0, 24, 0, 20),
          ),
          const Size(1180, 820),
        ),
      ];

      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final layout in allFormFactors) {
        tester.view.physicalSize = layout.viewportSize;
        tester.view.devicePixelRatio = 1.0;

        // Slide 0：扇形卡堆下方展示居中作品标题，卡内无底部文字遮罩
        await tester.pumpWidget(
          CupertinoApp(
            home: CupertinoPageScaffold(
              backgroundColor: AnnualReportPalette.crimson.bg,
              child: CoverStorySlide(
                year: 2026,
                userName: 'miyuu',
                report: report,
                layout: layout,
                palette: AnnualReportPalette.crimson,
                privacyLevel: AnnualReportPrivacyLevel.normal,
                canSyncCloud: true,
                allowCloudSync: true,
                onToggleAllowCloudSync: () {},
                onOpenArchive: () {},
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('当前展陈：'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Slide 1：年度最厚持久战展柜挂载完整竖版封面框
        await tester.pumpWidget(
          CupertinoApp(
            home: CupertinoPageScaffold(
              backgroundColor: AnnualReportPalette.crimson.bg,
              child: VolumeStorySlide(
                report: report,
                layout: layout,
                palette: AnnualReportPalette.crimson,
                privacyLevel: AnnualReportPrivacyLevel.normal,
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        final slide1Frame = find.byKey(
          const ValueKey<String>('exhibition-full-cover-frame'),
        );
        expect(slide1Frame, findsOneWidget);
        expect(tester.takeException(), isNull);

        // Slide 4：本命画师/原作展柜挂载完整竖版封面框（strict 下自动隐藏）
        await tester.pumpWidget(
          CupertinoApp(
            home: CupertinoPageScaffold(
              backgroundColor: AnnualReportPalette.crimson.bg,
              child: CreatorsParodiesSlide(
                report: report,
                layout: layout,
                palette: AnnualReportPalette.crimson,
                privacyLevel: AnnualReportPrivacyLevel.normal,
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          find.byKey(const ValueKey<String>('exhibition-full-cover-frame')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // Slide 7：鉴定卡三联封面采用 0.72 竖版比例（height > width）
        await tester.pumpWidget(
          CupertinoApp(
            home: CupertinoPageScaffold(
              backgroundColor: AnnualReportPalette.crimson.bg,
              child: PosterCardSlide(
                year: 2026,
                userName: 'miyuu',
                report: report,
                layout: layout,
                palette: AnnualReportPalette.crimson,
                privacyLevel: AnnualReportPrivacyLevel.normal,
                posterBoundaryKey: GlobalKey(),
                onCyclePrivacy: () {},
                onJumpToSummary: () {},
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        final posterCover = find.byKey(
          const ValueKey<String>('poster-triptych-cover-0'),
        );
        expect(posterCover, findsOneWidget);
        final posterCoverSize = tester.getSize(posterCover);
        expect(posterCoverSize.height, greaterThan(posterCoverSize.width));
        expect(tester.takeException(), isNull);
      }

      // 校验 strict 社死防护下展柜隐藏左侧封面框
      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            backgroundColor: AnnualReportPalette.crimson.bg,
            child: CreatorsParodiesSlide(
              report: report,
              layout: allFormFactors.first,
              palette: AnnualReportPalette.crimson,
              privacyLevel: AnnualReportPrivacyLevel.strict,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        find.byKey(const ValueKey<String>('exhibition-full-cover-frame')),
        findsNothing,
      );

      // 校验导出器精简鉴定卡三联封面使用 0.72 竖版比例
      tester.view.physicalSize = const Size(500, 900);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(
        CupertinoApp(
          home: SingleChildScrollView(
            child: SizedBox(
              width: 420,
              child: AnnualReportExportCanvas(
                report: report,
                year: 2026,
                userName: 'miyuu',
                palette: AnnualReportPalette.crimson,
                privacyLevel: AnnualReportPrivacyLevel.normal,
                kind: AnnualReportExportKind.certificate,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final exportCover = find.byKey(
        const ValueKey<String>('export-triptych-cover-0'),
      );
      expect(exportCover, findsOneWidget);
      final exportCoverSize = tester.getSize(exportCover);
      expect(exportCoverSize.height, greaterThan(exportCoverSize.width));
      expect(tester.takeException(), isNull);
    });
  });
}
