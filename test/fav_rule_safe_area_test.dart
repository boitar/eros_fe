import 'package:eros_fe/adaptive/adaptive_environment.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/const/eh_palette.dart';
import 'package:eros_fe/const/theme_colors.dart';
import 'package:eros_fe/utils/liquid_glass.dart';
import 'package:eros_fe/widget/fav_rule_safe_area.dart';
import 'package:eros_fe/widget/liquid_glass_popup.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _TestSettings extends GetxService implements EhSettingService {
  @override
  bool get isPureDarkTheme => false;

  @override
  bool get liquidGlass => false;

  @override
  bool get liquidGlassMaterial => false;

  @override
  final RxBool vibrate = false.obs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TestTheme extends GetxService implements ThemeService {
  @override
  ThemesModeEnum get themeModel => ThemesModeEnum.darkMode;

  @override
  EhPalette get palette => EhPalette.graphite;

  @override
  CupertinoThemeData? get themeData =>
      const CupertinoThemeData(brightness: Brightness.dark);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<({EdgeInsets insets, Rect bounds})> _pumpAndResolveGeometry(
  WidgetTester tester, {
  required Size screenSize,
  EdgeInsets padding = EdgeInsets.zero,
  EdgeInsets? viewPadding,
  EdgeInsets viewInsets = EdgeInsets.zero,
  AdaptiveEnvironmentSnapshot? snapshot,
}) async {
  tester.view.physicalSize = screenSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  late EdgeInsets resolvedInsets;
  late Rect resolvedBounds;
  final body = Builder(
    builder: (context) {
      resolvedInsets = resolvePopupSafeInsets(context);
      resolvedBounds = resolveSinglePaneSafeBounds(context);
      return const SizedBox.expand();
    },
  );

  await tester.pumpWidget(
    CupertinoApp(
      key: UniqueKey(),
      home: MediaQuery(
        data: MediaQueryData(
          size: screenSize,
          padding: padding,
          viewPadding: viewPadding ?? padding,
          viewInsets: viewInsets,
        ),
        child: snapshot == null
            ? body
            : AdaptiveEnvironmentScope(
                snapshot: snapshot,
                child: body,
              ),
      ),
    ),
  );
  await tester.pump();
  return (insets: resolvedInsets, bounds: resolvedBounds);
}

Future<Rect> _pumpModalFloatingSheetAndMeasure(
  WidgetTester tester, {
  required Size screenSize,
  EdgeInsets padding = EdgeInsets.zero,
  EdgeInsets? viewPadding,
  EdgeInsets viewInsets = EdgeInsets.zero,
  Map<Object?, Object?>? nativeSnapshot,
  double maxWidth = 480,
  double heightFactor = 0.84,
  Widget? sheetChild,
}) async {
  tester.view.physicalSize = screenSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  if (nativeSnapshot != null) {
    final envService = Get.isRegistered<AdaptiveEnvironmentService>()
        ? Get.find<AdaptiveEnvironmentService>()
        : Get.put<AdaptiveEnvironmentService>(AdaptiveEnvironmentService());
    envService.acceptNativeSnapshot(nativeSnapshot);
  }

  const sheetContentKey = ValueKey<String>('test-safe-sheet-content');

  await tester.pumpWidget(
    CupertinoApp(
      key: UniqueKey(),
      theme: const CupertinoThemeData(brightness: Brightness.dark),
      builder: (context, child) {
        final base = MediaQuery.of(context);
        return MediaQuery(
          data: base.copyWith(
            size: screenSize,
            padding: padding,
            viewPadding: viewPadding ?? padding,
            viewInsets: viewInsets,
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: Builder(
        builder: (context) => CupertinoPageScaffold(
          child: Center(
            child: CupertinoButton(
              onPressed: () {
                showCupertinoModalPopup<void>(
                  context: context,
                  builder: (sheetContext) => buildSafeFloatingSheet(
                    context: sheetContext,
                    maxWidth: maxWidth,
                    heightFactor: heightFactor,
                    child: sheetChild ??
                        const SizedBox(
                          key: sheetContentKey,
                          width: double.infinity,
                          height: 220,
                        ),
                  ),
                );
              },
              child: const Text('OpenSheet'),
            ),
          ),
        ),
      ),
    ),
  );

  await tester.tap(find.text('OpenSheet'));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);

  return tester.getRect(find.byType(LiquidGlassPopupSurface));
}

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('eros/accessibility-settings'),
      (_) async => null,
    );
    Get.testMode = true;
    Get.put<EhSettingService>(_TestSettings());
    Get.put<ThemeService>(_TestTheme());
  });

  tearDown(() async {
    (LiquidGlassAccessibilitySettings.reduceTransparency
            as ValueNotifier<bool?>)
        .value = null;
    await LiquidGlassAccessibilitySettings.stopWatching();
    Get.reset();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('eros/accessibility-settings'),
      null,
    );
  });

  group('resolvePopupSafeInsets occlusion classification & source merging', () {
    testWidgets(
      'merges distinct MediaQuery.padding and AdaptiveEnvironment.safeArea per edge',
      (tester) async {
        const size = Size(469, 667);
        final res = await _pumpAndResolveGeometry(
          tester,
          screenSize: size,
          padding: const EdgeInsets.fromLTRB(12, 20, 6, 18),
          viewPadding: const EdgeInsets.fromLTRB(12, 20, 6, 30),
          snapshot: const AdaptiveEnvironmentSnapshot(
            size: size,
            safeArea: EdgeInsets.fromLTRB(4, 52, 28, 10),
          ),
        );

        // MediaQuery wins on left (12 > 4) and bottom via viewPadding (30 > 18 > 10);
        // AdaptiveEnvironment wins on top (52 > 20) and right (28 > 6).
        expect(res.insets, const EdgeInsets.fromLTRB(12, 52, 28, 30));
        expect(res.bounds, const Rect.fromLTRB(12, 52, 441, 637));
      },
    );

    testWidgets(
      'portrait top-right shallow status/island occlusion only contributes to top',
      (tester) async {
        const size = Size(469, 667);
        final res = await _pumpAndResolveGeometry(
          tester,
          screenSize: size,
          snapshot: const AdaptiveEnvironmentSnapshot(
            size: size,
            reservedRegions: <AdaptiveRegion>[
              AdaptiveRegion(
                frame: Rect.fromLTWH(310, 0, 159, 58),
                kind: AdaptiveRegionKind.occlusion,
              ),
            ],
          ),
        );

        expect(res.insets.top, 58.0);
        expect(res.insets.left, 0.0);
        expect(res.insets.right, 0.0);
        expect(res.insets.bottom, 0.0);
      },
    );

    testWidgets(
      'portrait top-left shallow occlusion only contributes to top',
      (tester) async {
        const size = Size(469, 667);
        final res = await _pumpAndResolveGeometry(
          tester,
          screenSize: size,
          snapshot: const AdaptiveEnvironmentSnapshot(
            size: size,
            reservedRegions: <AdaptiveRegion>[
              AdaptiveRegion(
                frame: Rect.fromLTWH(0, 0, 140, 54),
                kind: AdaptiveRegionKind.occlusion,
              ),
            ],
          ),
        );

        expect(res.insets.top, 54.0);
        expect(res.insets.left, 0.0);
        expect(res.insets.right, 0.0);
        expect(res.insets.bottom, 0.0);
      },
    );

    testWidgets(
      'corner narrow-tall 20x90 occlusions classify as side bars instead of top/bottom',
      (tester) async {
        const size = Size(469, 667);

        final topRightTall = await _pumpAndResolveGeometry(
          tester,
          screenSize: size,
          snapshot: const AdaptiveEnvironmentSnapshot(
            size: size,
            reservedRegions: <AdaptiveRegion>[
              AdaptiveRegion(
                frame: Rect.fromLTWH(449, 0, 20, 90),
                kind: AdaptiveRegionKind.occlusion,
              ),
            ],
          ),
        );
        expect(topRightTall.insets.right, 20.0);
        expect(topRightTall.insets.top, 0.0);
        expect(topRightTall.insets.left, 0.0);
        expect(topRightTall.insets.bottom, 0.0);

        final topLeftTall = await _pumpAndResolveGeometry(
          tester,
          screenSize: size,
          snapshot: const AdaptiveEnvironmentSnapshot(
            size: size,
            reservedRegions: <AdaptiveRegion>[
              AdaptiveRegion(
                frame: Rect.fromLTWH(0, 0, 20, 90),
                kind: AdaptiveRegionKind.occlusion,
              ),
            ],
          ),
        );
        expect(topLeftTall.insets.left, 20.0);
        expect(topLeftTall.insets.top, 0.0);
        expect(topLeftTall.insets.right, 0.0);

        final bottomRightTall = await _pumpAndResolveGeometry(
          tester,
          screenSize: size,
          snapshot: const AdaptiveEnvironmentSnapshot(
            size: size,
            reservedRegions: <AdaptiveRegion>[
              AdaptiveRegion(
                frame: Rect.fromLTWH(449, 577, 20, 90),
                kind: AdaptiveRegionKind.occlusion,
              ),
            ],
          ),
        );
        expect(bottomRightTall.insets.right, 20.0);
        expect(bottomRightTall.insets.bottom, 0.0);
        expect(bottomRightTall.insets.left, 0.0);
      },
    );

    testWidgets(
      'bottom-corner shallow occlusion stays cleared during mid-keyboard animation without double-padding at full keyboard',
      (tester) async {
        const size = Size(469, 667);
        const snapshot = AdaptiveEnvironmentSnapshot(
          size: size,
          safeArea: EdgeInsets.only(bottom: 34),
          reservedRegions: <AdaptiveRegion>[
            AdaptiveRegion(
              frame: Rect.fromLTWH(310, 620, 159, 47),
              kind: AdaptiveRegionKind.occlusion,
            ),
          ],
        );

        // 1) Keyboard closed: clears 47pt bottom occlusion, zero side insets.
        final closed = await _pumpAndResolveGeometry(
          tester,
          screenSize: size,
          padding: const EdgeInsets.only(bottom: 34),
          snapshot: snapshot,
        );
        expect(closed.insets.bottom, 47.0);
        expect(closed.insets.left, 0.0);
        expect(closed.insets.right, 0.0);
        expect(closed.bounds.bottom, 620.0);

        // 2) Mid-animation keyboard (20pt < 47pt occlusion): still clears full 47pt.
        final midKeyboard = await _pumpAndResolveGeometry(
          tester,
          screenSize: size,
          padding: const EdgeInsets.only(bottom: 14),
          viewPadding: const EdgeInsets.only(bottom: 34),
          viewInsets: const EdgeInsets.only(bottom: 20),
          snapshot: snapshot,
        );
        expect(midKeyboard.insets.bottom, 47.0);
        expect(midKeyboard.insets.left, 0.0);
        expect(midKeyboard.insets.right, 0.0);
        expect(midKeyboard.bounds.bottom, 620.0);

        // 3) Full keyboard (300pt > 47pt): insets stays static (47pt, not 347pt),
        //    and single-pane bounds takes max(300, 47) = 300pt with no double-padding.
        final fullKeyboard = await _pumpAndResolveGeometry(
          tester,
          screenSize: size,
          padding: EdgeInsets.zero,
          viewPadding: const EdgeInsets.only(bottom: 34),
          viewInsets: const EdgeInsets.only(bottom: 300),
          snapshot: snapshot,
        );
        expect(fullKeyboard.insets.bottom, 47.0);
        expect(fullKeyboard.insets.left, 0.0);
        expect(fullKeyboard.insets.right, 0.0);
        expect(fullKeyboard.bounds.bottom, 367.0);
      },
    );

    testWidgets(
      'landscape left and right Dynamic Island occlusions still contribute to left and right',
      (tester) async {
        const size = Size(852, 393);

        final leftIsland = await _pumpAndResolveGeometry(
          tester,
          screenSize: size,
          snapshot: const AdaptiveEnvironmentSnapshot(
            size: size,
            reservedRegions: <AdaptiveRegion>[
              AdaptiveRegion(
                frame: Rect.fromLTWH(0, 130, 59, 133),
                kind: AdaptiveRegionKind.occlusion,
              ),
            ],
          ),
        );
        expect(leftIsland.insets.left, 59.0);
        expect(leftIsland.insets.top, 0.0);
        expect(leftIsland.insets.right, 0.0);

        final rightIsland = await _pumpAndResolveGeometry(
          tester,
          screenSize: size,
          snapshot: const AdaptiveEnvironmentSnapshot(
            size: size,
            reservedRegions: <AdaptiveRegion>[
              AdaptiveRegion(
                frame: Rect.fromLTWH(793, 130, 59, 133),
                kind: AdaptiveRegionKind.occlusion,
              ),
            ],
          ),
        );
        expect(rightIsland.insets.right, 59.0);
        expect(rightIsland.insets.top, 0.0);
        expect(rightIsland.insets.left, 0.0);
      },
    );

    testWidgets(
      'Duo full-height vertical side system bar occlusions still contribute to right and left',
      (tester) async {
        const size = Size(469, 667);

        final rightBar = await _pumpAndResolveGeometry(
          tester,
          screenSize: size,
          snapshot: const AdaptiveEnvironmentSnapshot(
            size: size,
            reservedRegions: <AdaptiveRegion>[
              AdaptiveRegion(
                frame: Rect.fromLTWH(397, 0, 72, 667),
                kind: AdaptiveRegionKind.occlusion,
              ),
            ],
          ),
        );
        expect(rightBar.insets.right, 72.0);
        expect(rightBar.insets.left, 0.0);
        expect(rightBar.insets.top, 0.0);

        final leftBarPlusTopRightCorner = await _pumpAndResolveGeometry(
          tester,
          screenSize: size,
          snapshot: const AdaptiveEnvironmentSnapshot(
            size: size,
            reservedRegions: <AdaptiveRegion>[
              AdaptiveRegion(
                frame: Rect.fromLTWH(0, 0, 72, 667),
                kind: AdaptiveRegionKind.occlusion,
              ),
              AdaptiveRegion(
                frame: Rect.fromLTWH(310, 0, 159, 58),
                kind: AdaptiveRegionKind.occlusion,
              ),
            ],
          ),
        );
        expect(leftBarPlusTopRightCorner.insets.left, 72.0);
        expect(leftBarPlusTopRightCorner.insets.top, 58.0);
        expect(leftBarPlusTopRightCorner.insets.right, 0.0);
      },
    );
  });

  group('buildSafeFloatingSheet centering, bottom gap, and ultra-short viewports',
      () {
    testWidgets(
      'portrait 469x667 with top-right occlusion centers symmetrically with 8pt side margins',
      (tester) async {
        const size = Size(469, 667);
        // Deliberately keep MediaQuery.padding zero so AdaptiveEnvironment
        // safeArea + occlusion are exercised independently.
        final sheetRect = await _pumpModalFloatingSheetAndMeasure(
          tester,
          screenSize: size,
          padding: EdgeInsets.zero,
          nativeSnapshot: <Object?, Object?>{
            'width': 469.0,
            'height': 667.0,
            'safeLeft': 0.0,
            'safeTop': 24.0,
            'safeRight': 0.0,
            'safeBottom': 34.0,
            'layoutVersion': 1,
            'nativeSupported': true,
            'reservedRegions': <Map<String, Object>>[
              <String, Object>{
                'x': 310.0,
                'y': 0.0,
                'width': 159.0,
                'height': 58.0,
                'kind': 'occlusion',
                'active': true,
              },
            ],
          },
        );

        expect(sheetRect.left, closeTo(8.0, 0.5));
        expect(size.width - sheetRect.right, closeTo(8.0, 0.5));
        expect(sheetRect.center.dx, closeTo(size.width / 2, 0.5));
        // Home indicator (34 from AdaptiveEnvironment) + 8pt breathing gap = 42pt.
        expect(sheetRect.bottom, closeTo(size.height - 42.0, 0.5));
      },
    );

    testWidgets(
      'portrait with floating TabBar bottom safe area (84pt) keeps 8pt breathing gap',
      (tester) async {
        const size = Size(469, 667);
        // MediaQuery carries the 84pt TabBar bottom inset while native snapshot
        // carries only the 34pt window safeBottom and the top-right occlusion.
        final sheetRect = await _pumpModalFloatingSheetAndMeasure(
          tester,
          screenSize: size,
          padding: const EdgeInsets.only(top: 20, bottom: 84),
          nativeSnapshot: <Object?, Object?>{
            'width': 469.0,
            'height': 667.0,
            'safeLeft': 0.0,
            'safeTop': 20.0,
            'safeRight': 0.0,
            'safeBottom': 34.0,
            'layoutVersion': 1,
            'nativeSupported': true,
            'reservedRegions': <Map<String, Object>>[
              <String, Object>{
                'x': 310.0,
                'y': 0.0,
                'width': 159.0,
                'height': 58.0,
                'kind': 'occlusion',
                'active': true,
              },
            ],
          },
        );

        expect(sheetRect.left, closeTo(8.0, 0.5));
        expect(size.width - sheetRect.right, closeTo(8.0, 0.5));
        expect(sheetRect.bottom, lessThanOrEqualTo(size.height - 92.0 + 0.5));
        expect(sheetRect.bottom, closeTo(size.height - 92.0, 0.5));
      },
    );

    testWidgets(
      'no bottom safe area keeps 8pt bottom margin',
      (tester) async {
        const size = Size(469, 667);

        final noSafeRect = await _pumpModalFloatingSheetAndMeasure(
          tester,
          screenSize: size,
        );
        expect(noSafeRect.bottom, closeTo(size.height - 8.0, 0.5));
      },
    );

    testWidgets(
      'mid-keyboard clears bottom-corner occlusion and full keyboard never double-pads',
      (tester) async {
        const size = Size(469, 667);

        // Mid-animation keyboard (20pt) with 47pt bottom occlusion -> clears 47 + 8 = 55pt.
        final midKeyboardRect = await _pumpModalFloatingSheetAndMeasure(
          tester,
          screenSize: size,
          padding: const EdgeInsets.only(bottom: 14),
          viewPadding: const EdgeInsets.only(bottom: 34),
          viewInsets: const EdgeInsets.only(bottom: 20),
          nativeSnapshot: <Object?, Object?>{
            'width': 469.0,
            'height': 667.0,
            'safeLeft': 0.0,
            'safeTop': 0.0,
            'safeRight': 0.0,
            'safeBottom': 34.0,
            'layoutVersion': 1,
            'nativeSupported': true,
            'reservedRegions': <Map<String, Object>>[
              <String, Object>{
                'x': 310.0,
                'y': 620.0,
                'width': 159.0,
                'height': 47.0,
                'kind': 'occlusion',
                'active': true,
              },
            ],
          },
        );
        expect(midKeyboardRect.bottom, closeTo(size.height - 55.0, 0.5));

        // Full keyboard (300pt) with 34pt safeArea + 47pt occlusion -> 300 + 8 = 308pt (no 334/347 double-padding).
        final fullKeyboardRect = await _pumpModalFloatingSheetAndMeasure(
          tester,
          screenSize: size,
          padding: EdgeInsets.zero,
          viewPadding: const EdgeInsets.only(bottom: 34),
          viewInsets: const EdgeInsets.only(bottom: 300),
          nativeSnapshot: <Object?, Object?>{
            'width': 469.0,
            'height': 667.0,
            'safeLeft': 0.0,
            'safeTop': 0.0,
            'safeRight': 0.0,
            'safeBottom': 34.0,
            'layoutVersion': 2,
            'nativeSupported': true,
            'reservedRegions': <Map<String, Object>>[
              <String, Object>{
                'x': 310.0,
                'y': 620.0,
                'width': 159.0,
                'height': 47.0,
                'kind': 'occlusion',
                'active': true,
              },
            ],
          },
        );
        expect(fullKeyboardRect.bottom, closeTo(size.height - 308.0, 0.5));
      },
    );

    testWidgets(
      'ultra-short 118pt viewport with 34pt bottom inset shrinks extra gap to prevent Column header overflow',
      (tester) async {
        const size = Size(469, 118);
        final sheetRect = await _pumpModalFloatingSheetAndMeasure(
          tester,
          screenSize: size,
          padding: const EdgeInsets.only(bottom: 34),
          heightFactor: 0.88,
          sheetChild: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SizedBox(
                height: 68,
                width: double.infinity,
                child: Center(child: Text('FixedSheetHeader')),
              ),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: List<Widget>.generate(
                      4,
                      (index) => SizedBox(
                        height: 36,
                        child: Text('Row $index'),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );

        expect(find.text('FixedSheetHeader'), findsOneWidget);
        // baseAvailableHeight = 118 - 12 - 34 = 72pt < 120pt -> extra gap shrinks to 0,
        // leaving full 72pt so the 68pt fixed header + Flexible scroll body never overflows.
        expect(sheetRect.bottom, closeTo(size.height - 34.0, 0.5));
        expect(sheetRect.height, greaterThanOrEqualTo(68.0));
        expect(sheetRect.height, lessThanOrEqualTo(72.0 + 0.5));
      },
    );

    testWidgets(
      'wide screen 768x1024 centers maxWidth 480 sheet horizontally',
      (tester) async {
        const size = Size(768, 1024);
        final sheetRect = await _pumpModalFloatingSheetAndMeasure(
          tester,
          screenSize: size,
          maxWidth: 480,
          padding: const EdgeInsets.only(top: 24, bottom: 20),
        );

        expect(sheetRect.width, closeTo(480.0, 0.5));
        expect(sheetRect.left, closeTo(144.0, 0.5));
        expect(size.width - sheetRect.right, closeTo(144.0, 0.5));
        expect(sheetRect.center.dx, closeTo(size.width / 2, 0.5));
        expect(sheetRect.bottom, closeTo(size.height - 28.0, 0.5));
      },
    );
  });

  group('resolveSinglePaneSafeBounds Duo hinge division', () {
    testWidgets(
      'vertical book fold splits unobstructed panes without straddling hinge',
      (tester) async {
        const size = Size(1104, 820);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        late Rect defaultPane;
        late Rect rightAnchoredPane;

        await tester.pumpWidget(
          CupertinoApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: size,
                padding: EdgeInsets.fromLTRB(16, 24, 68, 24),
                viewPadding: EdgeInsets.fromLTRB(16, 24, 68, 24),
              ),
              child: AdaptiveEnvironmentScope(
                snapshot: const AdaptiveEnvironmentSnapshot(
                  size: size,
                  safeArea: EdgeInsets.fromLTRB(16, 24, 68, 24),
                  reservedRegions: <AdaptiveRegion>[
                    AdaptiveRegion(
                      frame: Rect.fromLTWH(540, 0, 24, 820),
                      kind: AdaptiveRegionKind.division,
                    ),
                  ],
                ),
                child: Builder(
                  builder: (context) {
                    defaultPane = resolveSinglePaneSafeBounds(context);
                    rightAnchoredPane = resolveSinglePaneSafeBounds(
                      context,
                      preferredAnchor: const Rect.fromLTWH(640, 200, 120, 120),
                    );
                    return const SizedBox.expand();
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(defaultPane, const Rect.fromLTRB(16, 24, 540, 796));
        expect(rightAnchoredPane, const Rect.fromLTRB(564, 24, 1036, 796));
      },
    );

    testWidgets(
      'horizontal tabletop fold keeps bounds strictly on one side of crease',
      (tester) async {
        const size = Size(760, 760);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        late Rect upperPane;
        late Rect lowerPane;

        await tester.pumpWidget(
          CupertinoApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: size,
                padding: EdgeInsets.fromLTRB(16, 24, 16, 24),
                viewPadding: EdgeInsets.fromLTRB(16, 24, 16, 24),
              ),
              child: AdaptiveEnvironmentScope(
                snapshot: const AdaptiveEnvironmentSnapshot(
                  size: size,
                  safeArea: EdgeInsets.fromLTRB(16, 24, 16, 24),
                  reservedRegions: <AdaptiveRegion>[
                    AdaptiveRegion(
                      frame: Rect.fromLTWH(0, 368, 760, 24),
                      kind: AdaptiveRegionKind.division,
                    ),
                  ],
                ),
                child: Builder(
                  builder: (context) {
                    upperPane = resolveSinglePaneSafeBounds(
                      context,
                      preferredAnchor: const Rect.fromLTWH(120, 120, 100, 80),
                    );
                    lowerPane = resolveSinglePaneSafeBounds(
                      context,
                      preferredAnchor: const Rect.fromLTWH(120, 500, 100, 80),
                    );
                    return const SizedBox.expand();
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(upperPane, const Rect.fromLTRB(16, 24, 744, 368));
        expect(lowerPane, const Rect.fromLTRB(16, 392, 744, 736));
      },
    );
  });
}
