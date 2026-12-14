import 'package:eros_fe/adaptive/route_cover.dart';
import 'package:eros_fe/route/eh_observer.dart';
import 'package:eros_fe/route/full_screen_back_gesture.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _GestureCountObserver extends NavigatorObserver {
  int startCount = 0;
  int stopCount = 0;
  int popCount = 0;

  @override
  void didStartUserGesture(Route<dynamic> route, Route<dynamic>? previousRoute) {
    startCount++;
  }

  @override
  void didStopUserGesture() {
    stopCount++;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    popCount++;
  }
}

void main() {
  const Size viewport = Size(400, 800);

  setUp(() {
    Get.testMode = true;
  });

  tearDown(Get.reset);

  Future<void> pumpTwoPageApp(
    WidgetTester tester, {
    required ValueGetter<bool> fullScreenEnabled,
    required _GestureCountObserver observer,
    TextDirection textDirection = TextDirection.ltr,
    EdgeInsets padding = EdgeInsets.zero,
    bool opaqueSecondPage = true,
    bool fullscreenDialog = false,
    bool canPop = true,
    Widget? secondChild,
    GlobalKey<NavigatorState>? navigatorKey,
    EhNavigatorObserver? coverObserver,
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = viewport;
    addTearDown(tester.view.reset);

    final FullScreenBackCupertinoTransition transition =
        FullScreenBackCupertinoTransition(
      fullScreenEnabled: (BuildContext _, PageRoute<dynamic> _) =>
          fullScreenEnabled(),
    );

    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(size: viewport, padding: padding),
        child: GetCupertinoApp(
          navigatorKey: navigatorKey,
          builder: (BuildContext context, Widget? child) => Directionality(
            textDirection: textDirection,
            child: child!,
          ),
          navigatorObservers: <NavigatorObserver>[
              observer,
              if (coverObserver != null) coverObserver,
            ],
            home: Builder(
              builder: (BuildContext context) {
                Widget base = CupertinoPageScaffold(
                  child: Center(
                    child: CupertinoButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          GetPageRoute<void>(
                            opaque: opaqueSecondPage,
                            fullscreenDialog: fullscreenDialog,
                            customTransition: transition,
                            popGesture: false,
                            page: () {
                              Widget page = secondChild ??
                                  const CupertinoPageScaffold(
                                    child: Center(child: Text('Second Page')),
                                  );
                              if (!canPop) {
                                page = PopScope(canPop: false, child: page);
                              }
                              if (coverObserver != null) {
                                page = CoveredPage(
                                  observer: coverObserver,
                                  child: page,
                                );
                              }
                              return page;
                            },
                          ),
                        );
                      },
                      child: const Text('First Page'),
                    ),
                  ),
                );
                if (coverObserver != null) {
                  base = CoveredPage(observer: coverObserver, child: base);
                }
                return base;
              },
            ),
          ),
        ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('First Page'));
    await tester.pumpAndSettle();
  }

  testWidgets('mid-screen right swipe pops at ~28% threshold and pairs gesture',
      (WidgetTester tester) async {
    final _GestureCountObserver observer = _GestureCountObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer,
    );
    expect(find.text('Second Page'), findsOneWidget);

    // Drag slowly across 18pt slop + 114pt (28.5% of 400pt) -> should pop.
    final TestGesture gesture = await tester.startGesture(const Offset(200, 400));
    await gesture.moveBy(const Offset(20, 0), timeStamp: const Duration(milliseconds: 50));
    await tester.pump();
    await gesture.moveBy(const Offset(112, 0), timeStamp: const Duration(milliseconds: 400));
    await tester.pump();
    expect(observer.startCount, 1);
    expect(observer.stopCount, 0);
    // Hold briefly before lifting so velocity is ~0 and distance decides.
    await gesture.moveBy(Offset.zero, timeStamp: const Duration(milliseconds: 700));
    await gesture.up(timeStamp: const Duration(milliseconds: 720));
    await tester.pumpAndSettle();

    expect(find.text('First Page'), findsOneWidget);
    expect(find.text('Second Page'), findsNothing);
    expect(observer.startCount, 1);
    expect(observer.stopCount, 1);
    expect(observer.popCount, 1);
  });

  testWidgets('mid-screen right swipe below 28% springs back and stays',
      (WidgetTester tester) async {
    final _GestureCountObserver observer = _GestureCountObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer,
    );

    // Drag slowly across 18pt slop + 90pt (22.5% < 28%) -> should snap back.
    final TestGesture gesture = await tester.startGesture(const Offset(200, 400));
    await gesture.moveBy(const Offset(20, 0), timeStamp: const Duration(milliseconds: 50));
    await tester.pump();
    await gesture.moveBy(const Offset(88, 0), timeStamp: const Duration(milliseconds: 450));
    await tester.pump();
    await gesture.moveBy(Offset.zero, timeStamp: const Duration(milliseconds: 800));
    await gesture.up(timeStamp: const Duration(milliseconds: 820));
    await tester.pumpAndSettle();

    expect(find.text('Second Page'), findsOneWidget);
    expect(observer.startCount, 1);
    expect(observer.stopCount, 1);
    expect(observer.popCount, 0);
  });

  testWidgets('forward fling pops before 28% distance threshold',
      (WidgetTester tester) async {
    final _GestureCountObserver observer = _GestureCountObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer,
    );

    // Quick fling of 70pt (< 28% of 400pt) at 600 px/s (1.5 widths/s >= 0.65).
    await tester.flingFrom(const Offset(200, 400), const Offset(70, 0), 600);
    await tester.pumpAndSettle();

    expect(find.text('First Page'), findsOneWidget);
    expect(find.text('Second Page'), findsNothing);
    expect(observer.startCount, 1);
    expect(observer.stopCount, 1);
  });

  testWidgets('reverse fling cancels dismissal even past 28% distance',
      (WidgetTester tester) async {
    final _GestureCountObserver observer = _GestureCountObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer,
    );

    final TestGesture gesture = await tester.startGesture(const Offset(180, 400));
    // Drag well past 28% (to ~45%).
    await gesture.moveBy(const Offset(20, 0), timeStamp: const Duration(milliseconds: 20));
    await tester.pump();
    await gesture.moveBy(const Offset(180, 0), timeStamp: const Duration(milliseconds: 120));
    await tester.pump();
    // Fling rapidly backward toward the left edge (~ -1000 px/s = -2.5 widths/s).
    await gesture.moveBy(const Offset(-25, 0), timeStamp: const Duration(milliseconds: 145));
    await gesture.moveBy(const Offset(-25, 0), timeStamp: const Duration(milliseconds: 170));
    await gesture.up(timeStamp: const Duration(milliseconds: 175));
    await tester.pumpAndSettle();

    expect(find.text('Second Page'), findsOneWidget);
    expect(observer.startCount, 1);
    expect(observer.stopCount, 1);
    expect(observer.popCount, 0);
  });

  testWidgets('opposite-direction drag is rejected and never starts gesture',
      (WidgetTester tester) async {
    final _GestureCountObserver observer = _GestureCountObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer,
    );

    await tester.dragFrom(const Offset(260, 400), const Offset(-180, 0));
    await tester.pumpAndSettle();

    expect(find.text('Second Page'), findsOneWidget);
    expect(observer.startCount, 0);
    expect(observer.stopCount, 0);
  });

  testWidgets('supports RTL directionality (right-to-left pops, LTR rejected)',
      (WidgetTester tester) async {
    final _GestureCountObserver observer = _GestureCountObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer,
      textDirection: TextDirection.rtl,
    );

    // Left-to-right drag in RTL must be rejected.
    await tester.dragFrom(const Offset(150, 400), const Offset(160, 0));
    await tester.pumpAndSettle();
    expect(find.text('Second Page'), findsOneWidget);
    expect(observer.startCount, 0);

    // Right-to-left drag in RTL pops at shortened threshold.
    final TestGesture gesture = await tester.startGesture(const Offset(260, 400));
    await gesture.moveBy(const Offset(-20, 0), timeStamp: const Duration(milliseconds: 40));
    await tester.pump();
    await gesture.moveBy(const Offset(-120, 0), timeStamp: const Duration(milliseconds: 240));
    await tester.pump();
    await gesture.up(timeStamp: const Duration(milliseconds: 260));
    await tester.pumpAndSettle();

    expect(find.text('First Page'), findsOneWidget);
    expect(observer.startCount, 1);
    expect(observer.stopCount, 1);
  });

  testWidgets('disabled full-screen blocks interior but keeps 20pt edge swipe',
      (WidgetTester tester) async {
    final _GestureCountObserver observer = _GestureCountObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => false,
      observer: observer,
    );

    // Mid-screen right swipe must NOT trigger.
    await tester.dragFrom(const Offset(200, 400), const Offset(180, 0));
    await tester.pumpAndSettle();
    expect(find.text('Second Page'), findsOneWidget);
    expect(observer.startCount, 0);

    // Left-edge swipe (x = 10 <= 20pt) STILL pops using classic Cupertino swipe.
    final TestGesture edgeGesture = await tester.startGesture(const Offset(10, 400));
    await edgeGesture.moveBy(const Offset(20, 0), timeStamp: const Duration(milliseconds: 40));
    await tester.pump();
    await edgeGesture.moveBy(const Offset(220, 0), timeStamp: const Duration(milliseconds: 300));
    await tester.pump();
    await edgeGesture.up(timeStamp: const Duration(milliseconds: 340));
    await tester.pumpAndSettle();

    expect(find.text('First Page'), findsOneWidget);
    expect(observer.startCount, 1);
    expect(observer.stopCount, 1);
  });

  testWidgets('mouse drag in interior does not trigger full-screen back',
      (WidgetTester tester) async {
    final _GestureCountObserver observer = _GestureCountObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer,
    );

    final TestGesture mouse = await tester.startGesture(
      const Offset(200, 400),
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveBy(const Offset(20, 0));
    await tester.pump();
    await mouse.moveBy(const Offset(180, 0));
    await tester.pump();
    await mouse.up();
    await tester.pumpAndSettle();

    expect(find.text('Second Page'), findsOneWidget);
    expect(observer.startCount, 0);
    expect(observer.stopCount, 0);
  });

  testWidgets('multi-touch gesture aborts back recognition for pinch safety',
      (WidgetTester tester) async {
    final _GestureCountObserver observer = _GestureCountObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer,
    );

    final TestGesture finger1 = await tester.startGesture(const Offset(180, 400));
    final TestGesture finger2 = await tester.startGesture(const Offset(240, 400));
    await finger1.moveBy(const Offset(140, 0));
    await finger2.moveBy(const Offset(140, 0));
    await tester.pump();
    await finger1.up();
    await finger2.up();
    await tester.pumpAndSettle();

    expect(find.text('Second Page'), findsOneWidget);
    expect(observer.startCount, 0);
    expect(observer.stopCount, 0);
  });

  testWidgets('respects PopScope doNotPop and fullscreenDialog preconditions',
      (WidgetTester tester) async {
    final _GestureCountObserver observer1 = _GestureCountObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer1,
      canPop: false,
    );
    await tester.dragFrom(const Offset(200, 400), const Offset(180, 0));
    await tester.pumpAndSettle();
    expect(find.text('Second Page'), findsOneWidget);
    expect(observer1.startCount, 0);

    await tester.pumpWidget(const SizedBox.shrink());

    final _GestureCountObserver observer2 = _GestureCountObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer2,
      fullscreenDialog: true,
    );
    await tester.dragFrom(const Offset(200, 400), const Offset(180, 0));
    await tester.pumpAndSettle();
    expect(find.text('Second Page'), findsOneWidget);
    expect(observer2.startCount, 0);
  });

  testWidgets('pairs didStopUserGesture on pointer cancel and mid-drag dispose',
      (WidgetTester tester) async {
    final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();
    final _GestureCountObserver observer = _GestureCountObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer,
      navigatorKey: navKey,
    );

    // 1) PointerCancelEvent mid-drag -> snaps back and pairs stop.
    final TestGesture cancelGesture =
        await tester.startGesture(const Offset(200, 400));
    await cancelGesture.moveBy(const Offset(20, 0));
    await tester.pump();
    await cancelGesture.moveBy(const Offset(60, 0));
    await tester.pump();
    expect(observer.startCount, 1);
    expect(observer.stopCount, 0);
    await cancelGesture.cancel();
    await tester.pumpAndSettle();
    expect(observer.startCount, 1);
    expect(observer.stopCount, 1);
    expect(navKey.currentState!.userGestureInProgress, isFalse);

    // 2) Route forcibly removed while drag is active -> dispose pairs stop.
    final TestGesture disposeGesture =
        await tester.startGesture(const Offset(200, 400));
    await disposeGesture.moveBy(const Offset(20, 0));
    await tester.pump();
    await disposeGesture.moveBy(const Offset(60, 0));
    await tester.pump();
    expect(observer.startCount, 2);
    expect(observer.stopCount, 1);
    expect(navKey.currentState!.userGestureInProgress, isTrue);

    final Route<dynamic> topRoute = ModalRoute.of(
      tester.element(find.text('Second Page')),
    )!;
    navKey.currentState!.removeRoute(topRoute);
    await tester.pumpAndSettle();
    await disposeGesture.up();
    await tester.pumpAndSettle();

    expect(observer.startCount, 2);
    expect(observer.stopCount, 2);
    expect(navKey.currentState!.userGestureInProgress, isFalse);
  });

  testWidgets('opaque route reveals underlying route during drag and single-step jump',
      (WidgetTester tester) async {
    final _GestureCountObserver observer = _GestureCountObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer,
      opaqueSecondPage: true,
    );

    final ModalRoute<dynamic> secondRoute = ModalRoute.of(
      tester.element(find.text('Second Page')),
    )!;
    // At rest, opaque route hides the underlying route.
    expect(secondRoute.overlayEntries.first.opaque, isTrue);
    expect(find.text('First Page'), findsNothing);

    // Begin dragging: underlying route becomes visible immediately.
    final TestGesture gesture = await tester.startGesture(const Offset(200, 400));
    await gesture.moveBy(const Offset(20, 0), timeStamp: const Duration(milliseconds: 40));
    await tester.pump();
    await gesture.moveBy(const Offset(40, 0), timeStamp: const Duration(milliseconds: 100));
    await tester.pump();
    expect(secondRoute.overlayEntries.first.opaque, isFalse);
    expect(find.text('First Page'), findsOneWidget);

    // Cancel drag -> opaque restores to true once settled.
    await gesture.moveBy(Offset.zero, timeStamp: const Duration(milliseconds: 400));
    await gesture.up(timeStamp: const Duration(milliseconds: 420));
    await tester.pumpAndSettle();
    expect(secondRoute.overlayEntries.first.opaque, isTrue);
    expect(find.text('First Page'), findsNothing);

    // Single-step full-screen jump (1.0 -> 0.0) still clears opaque = false.
    final TestGesture jumpGesture =
        await tester.startGesture(const Offset(100, 400));
    await jumpGesture.moveBy(const Offset(500, 0));
    await tester.pump();
    expect(secondRoute.overlayEntries.first.opaque, isFalse);
    expect(find.text('First Page'), findsOneWidget);
    await jumpGesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Second Page'), findsNothing);
  });

  testWidgets('RouteCoverClip treats FullScreenBackCupertinoTransition as sliding',
      (WidgetTester tester) async {
    final _GestureCountObserver observer = _GestureCountObserver();
    final EhNavigatorObserver coverObserver = EhNavigatorObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer,
      coverObserver: coverObserver,
      opaqueSecondPage: false,
    );

    final Finder firstClipFinder = find
        .ancestor(
          of: find.text('First Page', skipOffstage: false),
          matching: find.byType(RouteCoverClip, skipOffstage: false),
        )
        .first;
    // Fully covered by a sliding route -> visible rect is Rect.zero.
    expect(
      RouteCoverClip.debugVisibleRectOf(tester.renderObject(firstClipFinder)),
      Rect.zero,
    );

    // While dragged halfway right, exposed strip on the left matches covering.left.
    final TestGesture gesture = await tester.startGesture(const Offset(200, 400));
    await gesture.moveBy(const Offset(20, 0), timeStamp: const Duration(milliseconds: 40));
    await tester.pump();
    await gesture.moveBy(const Offset(98, 0), timeStamp: const Duration(milliseconds: 120));
    await tester.pump();
    final Rect? visible = RouteCoverClip.debugVisibleRectOf(
      tester.renderObject(firstClipFinder),
    );
    expect(visible, isNotNull);
    expect(visible!.left, 0.0);
    expect(visible.width, closeTo(100.0, 2.0));

    await gesture.cancel();
    await tester.pumpAndSettle();
  });
}
