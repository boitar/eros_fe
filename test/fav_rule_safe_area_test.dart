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

Future<EdgeInsets> _pumpAndResolveSafeInsets(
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

  late EdgeInsets resolved;
  final body = Builder(
    builder: (context) {
      resolved = resolvePopupSafeInsets(context);
      return const SizedBox.expand();
    },
  );

  await tester.pumpWidget(
    CupertinoApp(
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
  return resolved;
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
}) async {
  tester.view.physicalSize = screenSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  if (nativeSnapshot != null) {
    final envService = Get.put<AdaptiveEnvironmentService>(
      AdaptiveEnvironmentService(),
    );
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
                    child: const SizedBox(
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

  group('resolvePopupSafeInsets occlusion classification', () {
    testWidgets(
      'portrait top-right shallow status/island occlusion only contributes to top',
      (tester) async {
        const size = Size(469, 667);
        final resolved = await _pumpAndResolveSafeInsets(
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

        expect(resolved.top, 58.0);
        expect(resolved.left, 0.0);
        expect(resolved.right, 0.0);
        expect(resolved.bottom, 0.0);
      },
    );

    testWidgets(
      'portrait top-left shallow occlusion only contributes to top',
      (tester) async {
        const size = Size(469, 667);
        final resolved = await _pumpAndResolveSafeInsets(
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

        expect(resolved.top, 54.0);
        expect(resolved.left, 0.0);
        expect(resolved.right, 0.0);
        expect(resolved.bottom, 0.0);
      },
    );

    testWidgets(
      'portrait bottom-corner shallow occlusion only contributes to bottom when keyboard is hidden',
      (tester) async {
        const size = Size(469, 667);
        const snapshot = AdaptiveEnvironmentSnapshot(
          size: size,
          reservedRegions: <AdaptiveRegion>[
            AdaptiveRegion(
              frame: Rect.fromLTWH(310, 620, 159, 47),
              kind: AdaptiveRegionKind.occlusion,
            ),
          ],
        );

        final noKeyboard = await _pumpAndResolveSafeInsets(
          tester,
          screenSize: size,
          snapshot: snapshot,
        );
        expect(noKeyboard.bottom, 47.0);
        expect(noKeyboard.left, 0.0);
        expect(noKeyboard.right, 0.0);
        expect(noKeyboard.top, 0.0);

        final withKeyboard = await _pumpAndResolveSafeInsets(
          tester,
          screenSize: size,
          viewInsets: const EdgeInsets.only(bottom: 260),
          snapshot: snapshot,
        );
        expect(withKeyboard.bottom, 0.0);
        expect(withKeyboard.left, 0.0);
        expect(withKeyboard.right, 0.0);
        expect(withKeyboard.top, 0.0);
      },
    );

    testWidgets(
      'landscape left and right Dynamic Island occlusions still contribute to left and right',
      (tester) async {
        const size = Size(852, 393);

        final leftIsland = await _pumpAndResolveSafeInsets(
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
        expect(leftIsland.left, 59.0);
        expect(leftIsland.top, 0.0);
        expect(leftIsland.right, 0.0);

        final rightIsland = await _pumpAndResolveSafeInsets(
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
        expect(rightIsland.right, 59.0);
        expect(rightIsland.top, 0.0);
        expect(rightIsland.left, 0.0);
      },
    );

    testWidgets(
      'Duo full-height vertical side system bar occlusions still contribute to right and left',
      (tester) async {
        const size = Size(469, 667);

        final rightBar = await _pumpAndResolveSafeInsets(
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
        expect(rightBar.right, 72.0);
        expect(rightBar.left, 0.0);
        expect(rightBar.top, 0.0);

        final leftBarPlusTopRightCorner = await _pumpAndResolveSafeInsets(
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
        expect(leftBarPlusTopRightCorner.left, 72.0);
        expect(leftBarPlusTopRightCorner.top, 58.0);
        expect(leftBarPlusTopRightCorner.right, 0.0);
      },
    );
  });

  group('buildSafeFloatingSheet centering and bottom breathing gap', () {
    testWidgets(
      'portrait 469x667 with top-right occlusion centers symmetrically with 8pt side margins',
      (tester) async {
        const size = Size(469, 667);
        final sheetRect = await _pumpModalFloatingSheetAndMeasure(
          tester,
          screenSize: size,
          padding: const EdgeInsets.only(top: 58, bottom: 34),
          nativeSnapshot: <Object?, Object?>{
            'width': 469.0,
            'height': 667.0,
            'safeLeft': 0.0,
            'safeTop': 58.0,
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
        // Home indicator (34) + 8pt breathing gap = 42pt from screen bottom.
        expect(sheetRect.bottom, closeTo(size.height - 42.0, 0.5));
      },
    );

    testWidgets(
      'portrait with floating TabBar bottom safe area (84pt) keeps 8pt breathing gap',
      (tester) async {
        const size = Size(469, 667);
        final sheetRect = await _pumpModalFloatingSheetAndMeasure(
          tester,
          screenSize: size,
          padding: const EdgeInsets.only(top: 58, bottom: 84),
          nativeSnapshot: <Object?, Object?>{
            'width': 469.0,
            'height': 667.0,
            'safeLeft': 0.0,
            'safeTop': 58.0,
            'safeRight': 0.0,
            'safeBottom': 84.0,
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
      'keyboard visible keeps 8pt breathing gap above keyboard',
      (tester) async {
        const size = Size(469, 667);

        final keyboardRect = await _pumpModalFloatingSheetAndMeasure(
          tester,
          screenSize: size,
          padding: EdgeInsets.zero,
          viewPadding: const EdgeInsets.only(bottom: 34),
          viewInsets: const EdgeInsets.only(bottom: 280),
        );
        expect(keyboardRect.bottom, closeTo(size.height - 288.0, 0.5));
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
