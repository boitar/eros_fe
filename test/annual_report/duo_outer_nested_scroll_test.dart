import 'package:eros_fe/adaptive/adaptive_environment.dart';
import 'package:eros_fe/annual_report/annual_report.dart';
import 'package:eros_fe/annual_report/ui/widgets/report_slides.dart';
import 'package:eros_fe/annual_report/ui/widgets/story_slide_viewport.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

AnnualReportData _buildRichDuoReport() {
  final ts = DateTime(2026, 12, 15, 2, 10).millisecondsSinceEpoch;
  final items = <AnnualReportGalleryItem>[];
  var gid = 7000;
  const artists = <String>[
    'kurokawa_izumi',
    'shirogane_ryo',
    'akatsuki_ren',
    'tsukishima_aoi',
    'minazuki_haru',
  ];
  const tags = <String>[
    'maid',
    'stockings',
    'glasses',
    'kemonomimi',
    'ponytail',
    'twintails',
    'kimono',
    'uniform',
    'netorare',
    'corruption',
  ];

  for (var a = 0; a < artists.length; a++) {
    for (var i = 0; i < 6; i++) {
      gid++;
      items.add(
        AnnualReportGalleryItem(
          gid: '$gid',
          token: 'tok$gid',
          englishTitle: 'Rich Duo Gallery $gid',
          japaneseTitle: '特刊精选画册 #$gid',
          category: i.isEven ? 'Doujinshi' : 'Manga',
          language: 'chinese',
          filecount: 48 + i * 10,
          rating: 4.8,
          lastViewTime: ts - (a * 6 + i) * 86400000,
          favcat: i < 4 ? '${a % 3}' : '',
          imgUrl: 'https://ehgt.org/t/$gid.jpg',
          hasFullDetailTags: true,
          tags: <AnnualReportTagInput>[
            AnnualReportTagInput(namespace: 'artist', key: artists[a]),
            AnnualReportTagInput(namespace: 'female', key: tags[(a + i) % 8]),
            if (i >= 4)
              AnnualReportTagInput(
                namespace: 'female',
                key: tags[8 + (i % 2)],
              ),
          ],
        ),
      );
    }
  }

  final raw = AnnualReportAggregator.aggregate(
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
        'female:kimono': '和服',
        'female:uniform': '制服',
        'female:netorare': '牛头人',
        'female:corruption': '堕落',
      },
    ),
  );

  // 注入长词条 intro 与 commentary，确保在 Duo 外屏（466x678）的 04 页产生真实可滚动高度。
  final enrichedCreators = raw.topCreators
      .map(
        (c) => c.copyWith(
          intro:
              '${c.name} 是你本年度深夜暗房里最常重逢的画师之一，线条张力极强、分镜节奏细腻且极具个人辨识度，无论单篇还是系列长篇都能让你一口气刷到底。',
          commentary:
              '今年光 TA 一个人就占据了你整整 ${c.readCount} 次深夜点开，属于刷到封面就会条件反射点进去收藏的绝对本命。',
          safeCommentary: '本年度稳定排名前列的常驻创作者。',
        ),
      )
      .toList(growable: false);

  return raw.copyWith(topCreators: enrichedCreators);
}

List<Widget> _buildAllSlides({
  required AnnualReportData report,
  required AnnualReportLayoutSpec layout,
  required ScrollController summaryScrollController,
}) {
  const palette = AnnualReportPalette.crimson;
  const privacy = AnnualReportPrivacyLevel.normal;
  return <Widget>[
    CoverStorySlide(
      year: 2026,
      userName: 'miyuu',
      report: report,
      layout: layout,
      palette: palette,
      privacyLevel: privacy,
      canSyncCloud: true,
      allowCloudSync: true,
      onToggleAllowCloudSync: () {},
      onOpenArchive: () {},
    ),
    VolumeStorySlide(
      report: report,
      layout: layout,
      palette: palette,
      privacyLevel: privacy,
    ),
    RhythmStorySlide(
      report: report,
      layout: layout,
      palette: palette,
    ),
    CategoryLanguageSlide(
      report: report,
      layout: layout,
      palette: palette,
    ),
    CreatorsParodiesSlide(
      report: report,
      layout: layout,
      palette: palette,
      privacyLevel: privacy,
    ),
    XpPersonaSlide(
      report: report,
      layout: layout,
      palette: palette,
      privacyLevel: privacy,
    ),
    StashStorySlide(
      report: report,
      layout: layout,
      palette: palette,
      privacyLevel: privacy,
      canSyncCloud: true,
      onSyncCloudPressed: () {},
    ),
    PosterCardSlide(
      year: 2026,
      userName: 'miyuu',
      report: report,
      layout: layout,
      palette: palette,
      privacyLevel: privacy,
      posterBoundaryKey: GlobalKey(),
      onCyclePrivacy: () {},
      onJumpToSummary: () {},
    ),
    FullYearSummarySlide(
      year: 2026,
      userName: 'miyuu',
      report: report,
      layout: layout,
      palette: palette,
      privacyLevel: privacy,
      scrollController: summaryScrollController,
      summaryBoundaryKey: GlobalKey(),
      onCyclePrivacy: () {},
      onReplay: () {},
    ),
  ];
}

Future<void> _settleViewport(WidgetTester tester) async {
  for (var i = 0; i < 45; i++) {
    await tester.pump(const Duration(milliseconds: 24));
  }
}

void main() {
  group('iPhone Duo outer & tabletop nested vertical scroll handoff', () {
    testWidgets(
      'duoOuter (466x678): slides smoothly past scrollable Slide 04 -> 05 -> 06, retreats 04 -> 03, and ignores fling momentum',
      (tester) async {
        const duoSize = Size(466, 678);
        tester.view.physicalSize = duoSize;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final layout = AnnualReportLayoutSpec.resolve(
          const AdaptiveEnvironmentSnapshot(
            size: duoSize,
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
          duoSize,
        );
        expect(layout.formFactor, AnnualReportFormFactor.duoOuter);
        expect(layout.isHorizontalNav, isFalse);

        final report = _buildRichDuoReport();
        final viewportController = StorySlideViewportController();
        final summaryScrollController = ScrollController();
        addTearDown(summaryScrollController.dispose);
        var settledIndex = 0;

        await tester.pumpWidget(
          CupertinoApp(
            builder: (context, child) => MediaQuery(
              // 模拟真机中文 PingFang 行高与动态字号，确保 04/05 页真实超出 Duo 外屏可视高
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.25),
              ),
              child: child!,
            ),
            home: CupertinoPageScaffold(
              backgroundColor: AnnualReportPalette.crimson.bg,
              child: StorySlideViewport(
                slides: _buildAllSlides(
                  report: report,
                  layout: layout,
                  summaryScrollController: summaryScrollController,
                ),
                layout: layout,
                palette: AnnualReportPalette.crimson,
                motionStyle: AnnualReportMotionStyle.deck,
                controller: viewportController,
                summaryScrollController: summaryScrollController,
                onSettledChanged: (i) => settledIndex = i,
              ),
            ),
          ),
        );
        await tester.pump();

        // 1) 定位到 04 页（CreatorsParodiesSlide），确认真实存在内层竖向溢出（maxScrollExtent > 0）
        viewportController.snapTo(4);
        await _settleViewport(tester);
        expect(settledIndex, 4);
        expect(find.text('04 / 本命羁绊'), findsOneWidget);

        final scrollableFinder = find.descendant(
          of: find.byType(CreatorsParodiesSlide),
          matching: find.byType(Scrollable),
        );
        expect(scrollableFinder, findsOneWidget);
        final scrollableState = tester.state<ScrollableState>(scrollableFinder);
        expect(
          scrollableState.position.maxScrollExtent,
          greaterThan(20.0),
          reason: '04 页在 Duo 外屏必须产生真实内层滚动以复现原卡页场景',
        );

        // 2) 中段快速轻甩到底部（松手惯性撞底 dragDetails == null）绝不误跳过 04 页
        final dragCenter = Offset(duoSize.width * 0.4, duoSize.height * 0.55);
        await tester.flingFrom(dragCenter, const Offset(0, -80), 900);
        await _settleViewport(tester);
        expect(settledIndex, 4);
        expect(
          scrollableState.position.pixels,
          greaterThan(0),
        );

        // 3) 从 04 页底部做一次主动手指贴屏上推 -> 顺利翻到 05 页（XpPersonaSlide）
        scrollableState.position.jumpTo(scrollableState.position.maxScrollExtent);
        await tester.pump();
        await tester.dragFrom(dragCenter, const Offset(0, -180));
        await _settleViewport(tester);
        expect(settledIndex, 5);
        expect(find.text('05 / XP 公开处刑'), findsOneWidget);

        // 3b) 验证中段拖到底不松手继续上推（越过 24px 温和死区）也能顺滑翻页，绝不卡死
        viewportController.snapTo(4);
        await _settleViewport(tester);
        expect(settledIndex, 4);
        final midScrollState = tester.state<ScrollableState>(
          find.descendant(
            of: find.byType(CreatorsParodiesSlide),
            matching: find.byType(Scrollable),
          ),
        );
        midScrollState.position.jumpTo(
          (midScrollState.position.maxScrollExtent - 18.0).clamp(
            0.0,
            midScrollState.position.maxScrollExtent,
          ),
        );
        await tester.pump();
        await tester.dragFrom(dragCenter, const Offset(0, -240));
        await _settleViewport(tester);
        expect(settledIndex, 5);

        // 4) 从 05 页继续下滑到底并推进到 06 页（StashStorySlide）
        final xpScrollFinder = find.descendant(
          of: find.byType(XpPersonaSlide),
          matching: find.byType(Scrollable),
        );
        if (xpScrollFinder.evaluate().isNotEmpty) {
          final xpPos = tester.state<ScrollableState>(xpScrollFinder).position;
          xpPos.jumpTo(xpPos.maxScrollExtent);
          await tester.pump();
        }
        await tester.dragFrom(dragCenter, const Offset(0, -180));
        await _settleViewport(tester);
        expect(settledIndex, 6);
        expect(find.text('06 / 秘密收藏夹'), findsOneWidget);

        // 5) 回到 04 页顶部，真实竖向下拉 -> 顺利退回 03 页（CategoryLanguageSlide）
        viewportController.snapTo(4);
        await _settleViewport(tester);
        expect(settledIndex, 4);
        final backScrollFinder = find.descendant(
          of: find.byType(CreatorsParodiesSlide),
          matching: find.byType(Scrollable),
        );
        tester.state<ScrollableState>(backScrollFinder).position.jumpTo(0);
        await tester.pump();
        await tester.dragFrom(dragCenter, const Offset(0, 180));
        await _settleViewport(tester);
        expect(settledIndex, 3);
        expect(find.text('03 / 分类与语言'), findsOneWidget);

        // 6) 末页（Slide 8 长卷）在顶部下拉 -> 顺利回到 Slide 7（PosterCardSlide）
        viewportController.snapTo(8);
        await _settleViewport(tester);
        expect(settledIndex, 8);
        expect(summaryScrollController.offset, closeTo(0.0, 1.0));
        await tester.dragFrom(dragCenter, const Offset(0, 180));
        await _settleViewport(tester);
        expect(settledIndex, 7);
        expect(find.text('07 / 精简鉴定卡片'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'tabletop (760x864): scrollable pane hands off at bottom boundary from Slide 04 -> 05',
      (tester) async {
        const tabletopSize = Size(760, 864);
        tester.view.physicalSize = tabletopSize;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final layout = AnnualReportLayoutSpec.resolve(
          const AdaptiveEnvironmentSnapshot(
            size: tabletopSize,
            safeArea: EdgeInsets.fromLTRB(0, 24, 0, 20),
            reservedRegions: <AdaptiveRegion>[
              AdaptiveRegion(
                frame: Rect.fromLTWH(0, 420, 760, 24),
                kind: AdaptiveRegionKind.division,
                active: true,
              ),
            ],
          ),
          tabletopSize,
        );
        expect(layout.formFactor, AnnualReportFormFactor.tabletop);
        expect(layout.isHorizontalNav, isFalse);

        final report = _buildRichDuoReport();
        final viewportController = StorySlideViewportController();
        final summaryScrollController = ScrollController();
        addTearDown(summaryScrollController.dispose);
        var settledIndex = 0;

        await tester.pumpWidget(
          CupertinoApp(
            builder: (context, child) => MediaQuery(
              // 模拟真机中文 PingFang 行高与动态字号，确保 04/05 页真实超出 Duo 外屏可视高
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.25),
              ),
              child: child!,
            ),
            home: CupertinoPageScaffold(
              backgroundColor: AnnualReportPalette.crimson.bg,
              child: StorySlideViewport(
                slides: _buildAllSlides(
                  report: report,
                  layout: layout,
                  summaryScrollController: summaryScrollController,
                ),
                layout: layout,
                palette: AnnualReportPalette.crimson,
                motionStyle: AnnualReportMotionStyle.deck,
                controller: viewportController,
                summaryScrollController: summaryScrollController,
                onSettledChanged: (i) => settledIndex = i,
              ),
            ),
          ),
        );
        await tester.pump();

        viewportController.snapTo(4);
        await _settleViewport(tester);
        expect(settledIndex, 4);

        // 下半屏（primary/secondary 之一）滚至底部后继续上推，翻至 05 页
        final scrollables = find.descendant(
          of: find.byType(CreatorsParodiesSlide),
          matching: find.byType(Scrollable),
        );
        expect(scrollables, findsNWidgets(2));
        for (final el in scrollables.evaluate()) {
          final state = (el as StatefulElement).state as ScrollableState;
          if (state.position.maxScrollExtent > 0) {
            state.position.jumpTo(state.position.maxScrollExtent);
          }
        }
        await tester.pump();

        await tester.dragFrom(
          Offset(tabletopSize.width * 0.5, tabletopSize.height * 0.72),
          const Offset(0, -200),
        );
        await _settleViewport(tester);
        expect(settledIndex, 5);
        expect(find.text('05 / XP 公开处刑'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
