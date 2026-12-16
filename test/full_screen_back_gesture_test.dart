import 'package:eros_fe/adaptive/route_cover.dart';
import 'package:eros_fe/route/eh_observer.dart';
import 'package:eros_fe/route/full_screen_back_gesture.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart'
    show DefaultMaterialLocalizations, SelectionArea;
import 'package:flutter/rendering.dart' show SelectedContent;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _GestureCountObserver extends NavigatorObserver {
  int startCount = 0;
  int stopCount = 0;
  int popCount = 0;

  @override
  void didStartUserGesture(
    Route<dynamic> route,
    Route<dynamic>? previousRoute,
  ) {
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
    ValueGetter<bool>? edgeEnabled,
    TextDirection textDirection = TextDirection.ltr,
    EdgeInsets padding = EdgeInsets.zero,
    bool opaqueSecondPage = true,
    bool fullscreenDialog = false,
    bool canPop = true,
    Transition? routeTransition,
    Widget? secondChild,
    GlobalKey<NavigatorState>? navigatorKey,
    EhNavigatorObserver? coverObserver,
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = viewport;
    addTearDown(tester.view.reset);

    final FullScreenBackCupertinoTransition transition =
        FullScreenBackCupertinoTransition(
      edgeEnabled: edgeEnabled == null
          ? null
          : (BuildContext _, PageRoute<dynamic> _) => edgeEnabled(),
      fullScreenEnabled: (BuildContext _, PageRoute<dynamic> _) =>
          fullScreenEnabled(),
    );

    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(size: viewport, padding: padding),
        child: GetCupertinoApp(
          navigatorKey: navigatorKey,
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            DefaultMaterialLocalizations.delegate,
            DefaultCupertinoLocalizations.delegate,
            DefaultWidgetsLocalizations.delegate,
          ],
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
                          transition: routeTransition,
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

    final TestGesture gesture = await tester.startGesture(
      const Offset(200, 400),
    );
    await gesture.moveBy(
      const Offset(20, 0),
      timeStamp: const Duration(milliseconds: 50),
    );
    await tester.pump();
    await gesture.moveBy(
      const Offset(112, 0),
      timeStamp: const Duration(milliseconds: 400),
    );
    await tester.pump();
    expect(observer.startCount, 1);
    expect(observer.stopCount, 0);
    await gesture.moveBy(
      Offset.zero,
      timeStamp: const Duration(milliseconds: 700),
    );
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

    final TestGesture gesture = await tester.startGesture(
      const Offset(200, 400),
    );
    await gesture.moveBy(
      const Offset(20, 0),
      timeStamp: const Duration(milliseconds: 50),
    );
    await tester.pump();
    await gesture.moveBy(
      const Offset(88, 0),
      timeStamp: const Duration(milliseconds: 450),
    );
    await tester.pump();
    await gesture.moveBy(
      Offset.zero,
      timeStamp: const Duration(milliseconds: 800),
    );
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

    final TestGesture gesture = await tester.startGesture(
      const Offset(180, 400),
    );
    await gesture.moveBy(
      const Offset(20, 0),
      timeStamp: const Duration(milliseconds: 20),
    );
    await tester.pump();
    await gesture.moveBy(
      const Offset(180, 0),
      timeStamp: const Duration(milliseconds: 120),
    );
    await tester.pump();
    await gesture.moveBy(
      const Offset(-25, 0),
      timeStamp: const Duration(milliseconds: 145),
    );
    await gesture.moveBy(
      const Offset(-25, 0),
      timeStamp: const Duration(milliseconds: 170),
    );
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

    await tester.dragFrom(const Offset(150, 400), const Offset(160, 0));
    await tester.pumpAndSettle();
    expect(find.text('Second Page'), findsOneWidget);
    expect(observer.startCount, 0);

    final TestGesture gesture = await tester.startGesture(
      const Offset(260, 400),
    );
    await gesture.moveBy(
      const Offset(-20, 0),
      timeStamp: const Duration(milliseconds: 40),
    );
    await tester.pump();
    await gesture.moveBy(
      const Offset(-120, 0),
      timeStamp: const Duration(milliseconds: 240),
    );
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

    await tester.dragFrom(const Offset(200, 400), const Offset(180, 0));
    await tester.pumpAndSettle();
    expect(find.text('Second Page'), findsOneWidget);
    expect(observer.startCount, 0);

    final TestGesture edgeGesture = await tester.startGesture(
      const Offset(10, 400),
    );
    await edgeGesture.moveBy(
      const Offset(20, 0),
      timeStamp: const Duration(milliseconds: 40),
    );
    await tester.pump();
    await edgeGesture.moveBy(
      const Offset(220, 0),
      timeStamp: const Duration(milliseconds: 300),
    );
    await tester.pump();
    await edgeGesture.up(timeStamp: const Duration(milliseconds: 340));
    await tester.pumpAndSettle();

    expect(find.text('First Page'), findsOneWidget);
    expect(observer.startCount, 1);
    expect(observer.stopCount, 1);
  });

  testWidgets('edgeEnabled=false blocks both 20pt edge and interior swipes',
      (WidgetTester tester) async {
    final _GestureCountObserver observer = _GestureCountObserver();
    await pumpTwoPageApp(
      tester,
      edgeEnabled: () => false,
      fullScreenEnabled: () => true,
      observer: observer,
    );

    await tester.dragFrom(const Offset(10, 400), const Offset(220, 0));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(200, 400), const Offset(180, 0));
    await tester.pumpAndSettle();

    expect(find.text('Second Page'), findsOneWidget);
    expect(observer.startCount, 0);
    expect(observer.stopCount, 0);
  });

  testWidgets(
      'edge and interior dual-recognizer competition at x=10 starts and pops once',
      (WidgetTester tester) async {
    final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();
    final _GestureCountObserver observer = _GestureCountObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer,
      navigatorKey: navKey,
    );

    final TestGesture gesture = await tester.startGesture(
      const Offset(10, 400),
    );
    await gesture.moveBy(
      const Offset(20, 0),
      timeStamp: const Duration(milliseconds: 40),
    );
    await tester.pump();
    await gesture.moveBy(
      const Offset(130, 0),
      timeStamp: const Duration(milliseconds: 240),
    );
    await tester.pump();
    await gesture.moveBy(
      Offset.zero,
      timeStamp: const Duration(milliseconds: 500),
    );
    await gesture.up(timeStamp: const Duration(milliseconds: 520));
    await tester.pumpAndSettle();

    expect(find.text('First Page'), findsOneWidget);
    expect(find.text('Second Page'), findsNothing);
    expect(observer.startCount, 1);
    expect(observer.stopCount, 1);
    expect(observer.popCount, 1);
    expect(navKey.currentState!.userGestureInProgress, isFalse);
  });

  testWidgets(
      'mouse drag selects SelectionArea text from both interior and left edge without popping',
      (WidgetTester tester) async {
    final _GestureCountObserver observer = _GestureCountObserver();
    String selectedText = '';
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer,
      secondChild: CupertinoPageScaffold(
        child: SelectionArea(
          onSelectionChanged: (SelectedContent? content) {
            selectedText = content?.plainText ?? '';
          },
          child: const Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: EdgeInsets.only(left: 4),
              child: Text(
                'Selectable left-edge gallery description line for mouse drag',
                style: TextStyle(fontSize: 16),
              ),
            ),
          ),
        ),
      ),
    );

    final Rect textRect = tester.getRect(find.byType(Text));
    // Drag with mouse starting at x = 8 (inside the 20pt left edge strip!).
    final TestGesture edgeMouse = await tester.startGesture(
      Offset(8, textRect.center.dy),
      kind: PointerDeviceKind.mouse,
    );
    await edgeMouse.moveBy(const Offset(200, 0));
    await tester.pump();
    await edgeMouse.up();
    await tester.pumpAndSettle();

    expect(find.byType(SelectionArea), findsOneWidget);
    expect(observer.startCount, 0);
    expect(observer.stopCount, 0);
    expect(selectedText.trim(), isNotEmpty);

    // Drag with mouse starting in interior as well.
    selectedText = '';
    final TestGesture interiorMouse = await tester.startGesture(
      Offset(120, textRect.center.dy),
      kind: PointerDeviceKind.mouse,
    );
    await interiorMouse.moveBy(const Offset(160, 0));
    await tester.pump();
    await interiorMouse.up();
    await tester.pumpAndSettle();

    expect(find.byType(SelectionArea), findsOneWidget);
    expect(observer.startCount, 0);
    expect(selectedText.trim(), isNotEmpty);
  });

  testWidgets(
      'PointerCancel past 28% and late second finger mid-drag both spring back without popping',
      (WidgetTester tester) async {
    final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();
    final _GestureCountObserver observer = _GestureCountObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer,
      navigatorKey: navKey,
    );

    // 1) Drag to ~50% (well past 28% threshold), then PointerCancelEvent -> MUST spring back!
    final TestGesture cancelPastThreshold = await tester.startGesture(
      const Offset(100, 400),
    );
    await cancelPastThreshold.moveBy(
      const Offset(20, 0),
      timeStamp: const Duration(milliseconds: 30),
    );
    await tester.pump();
    await cancelPastThreshold.moveBy(
      const Offset(200, 0),
      timeStamp: const Duration(milliseconds: 160),
    );
    await tester.pump();
    expect(observer.startCount, 1);
    expect(observer.stopCount, 0);

    await cancelPastThreshold.cancel();
    await tester.pumpAndSettle();
    expect(find.text('Second Page'), findsOneWidget);
    expect(observer.startCount, 1);
    expect(observer.stopCount, 1);
    expect(observer.popCount, 0);
    expect(navKey.currentState!.userGestureInProgress, isFalse);

    // 2) Drag past 28% threshold (~45%), then a second finger touches down -> MUST cancel & spring back!
    final TestGesture finger1 = await tester.startGesture(
      const Offset(100, 400),
    );
    await finger1.moveBy(
      const Offset(20, 0),
      timeStamp: const Duration(milliseconds: 30),
    );
    await tester.pump();
    await finger1.moveBy(
      const Offset(180, 0),
      timeStamp: const Duration(milliseconds: 160),
    );
    await tester.pump();
    expect(observer.startCount, 2);
    expect(observer.stopCount, 1);

    final TestGesture finger2 = await tester.startGesture(
      const Offset(260, 420),
    );
    await tester.pump();
    // Further moves by either finger must NOT pop or re-trigger.
    await finger1.moveBy(const Offset(120, 0));
    await finger2.moveBy(const Offset(120, 0));
    await tester.pump();
    await finger1.up();
    await finger2.up();
    await tester.pumpAndSettle();

    expect(find.text('Second Page'), findsOneWidget);
    expect(observer.startCount, 2);
    expect(observer.stopCount, 2);
    expect(observer.popCount, 0);
    expect(navKey.currentState!.userGestureInProgress, isFalse);
  });

  testWidgets('multi-touch before drag locks in aborts recognition cleanly',
      (WidgetTester tester) async {
    final _GestureCountObserver observer = _GestureCountObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer,
    );

    final TestGesture finger1 = await tester.startGesture(
      const Offset(180, 400),
    );
    final TestGesture finger2 = await tester.startGesture(
      const Offset(240, 400),
    );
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

  testWidgets(
      'pairs didStopUserGesture across external pop, pushReplacement, and removeRoute during rebound',
      (WidgetTester tester) async {
    final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();
    final _GestureCountObserver observer = _GestureCountObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer,
      navigatorKey: navKey,
    );

    // 1) Programmatic pop while dragging.
    final TestGesture g1 = await tester.startGesture(const Offset(200, 400));
    await g1.moveBy(const Offset(20, 0));
    await tester.pump();
    await g1.moveBy(const Offset(50, 0));
    await tester.pump();
    expect(observer.startCount, 1);
    navKey.currentState!.pop();
    await tester.pump();
    await g1.up();
    await tester.pumpAndSettle();
    expect(find.text('First Page'), findsOneWidget);
    expect(observer.startCount, 1);
    expect(observer.stopCount, 1);
    expect(navKey.currentState!.userGestureInProgress, isFalse);

    // 2) Programmatic pushReplacement while dragging.
    await tester.tap(find.text('First Page'));
    await tester.pumpAndSettle();
    final TestGesture g2 = await tester.startGesture(const Offset(200, 400));
    await g2.moveBy(const Offset(20, 0));
    await tester.pump();
    await g2.moveBy(const Offset(50, 0));
    await tester.pump();
    expect(observer.startCount, 2);
    navKey.currentState!.pushReplacement(
      CupertinoPageRoute<void>(
        builder: (_) => const CupertinoPageScaffold(
          child: Center(child: Text('Replaced Page')),
        ),
      ),
    );
    await tester.pump();
    await g2.up();
    await tester.pumpAndSettle();
    expect(find.text('Replaced Page'), findsOneWidget);
    expect(observer.startCount, 2);
    expect(observer.stopCount, 2);
    expect(navKey.currentState!.userGestureInProgress, isFalse);

    // 3) removeRoute during rebound animation (after finger up, while animating back to 1.0).
    navKey.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('First Page'));
    await tester.pumpAndSettle();

    final TestGesture g3 = await tester.startGesture(const Offset(200, 400));
    await g3.moveBy(
      const Offset(20, 0),
      timeStamp: const Duration(milliseconds: 30),
    );
    await tester.pump();
    await g3.moveBy(
      const Offset(70, 0),
      timeStamp: const Duration(milliseconds: 120),
    );
    await tester.pump();
    await g3.moveBy(
      Offset.zero,
      timeStamp: const Duration(milliseconds: 420),
    );
    await g3.up(timeStamp: const Duration(milliseconds: 440));
    await tester.pump(const Duration(milliseconds: 30));
    // Still animating rebound -> userGestureInProgress is true.
    expect(navKey.currentState!.userGestureInProgress, isTrue);

    final Route<dynamic> topRoute = ModalRoute.of(
      tester.element(find.text('Second Page')),
    )!;
    navKey.currentState!.removeRoute(topRoute);
    await tester.pumpAndSettle();
    expect(observer.startCount, 3);
    expect(observer.stopCount, 3);
    expect(navKey.currentState!.userGestureInProgress, isFalse);
  });

  testWidgets(
      'opaque route reveals underlying route during drag and single-step jump',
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
    expect(secondRoute.overlayEntries.first.opaque, isTrue);
    expect(find.text('First Page'), findsNothing);

    final TestGesture gesture = await tester.startGesture(
      const Offset(200, 400),
    );
    await gesture.moveBy(
      const Offset(40, 0),
      timeStamp: const Duration(milliseconds: 40),
    );
    await tester.pump();
    // Immediately after first effective move -> underlying route visible!
    expect(secondRoute.overlayEntries.first.opaque, isFalse);
    expect(find.text('First Page'), findsOneWidget);

    await gesture.moveBy(
      Offset.zero,
      timeStamp: const Duration(milliseconds: 400),
    );
    await gesture.up(timeStamp: const Duration(milliseconds: 420));
    await tester.pumpAndSettle();
    expect(secondRoute.overlayEntries.first.opaque, isTrue);
    expect(find.text('First Page'), findsNothing);

    final TestGesture jumpGesture = await tester.startGesture(
      const Offset(100, 400),
    );
    await jumpGesture.moveBy(const Offset(500, 0));
    await tester.pump();
    expect(secondRoute.overlayEntries.first.opaque, isFalse);
    expect(find.text('First Page'), findsOneWidget);
    await jumpGesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Second Page'), findsNothing);
  });

  testWidgets(
      'RouteCoverClip treats FullScreenBackCupertinoTransition as sliding even when transition is fadeIn',
      (WidgetTester tester) async {
    final _GestureCountObserver observer = _GestureCountObserver();
    final EhNavigatorObserver coverObserver = EhNavigatorObserver();
    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer,
      coverObserver: coverObserver,
      opaqueSecondPage: false,
      // Explicitly pass Transition.fadeIn to exercise the customTransition
      // branch of _slides(Route) in lib/adaptive/route_cover.dart.
      routeTransition: Transition.fadeIn,
    );

    final Finder firstClipFinder = find
        .ancestor(
          of: find.text('First Page', skipOffstage: false),
          matching: find.byType(RouteCoverClip, skipOffstage: false),
        )
        .first;
    expect(
      RouteCoverClip.debugVisibleRectOf(tester.renderObject(firstClipFinder)),
      Rect.zero,
    );

    final TestGesture gesture = await tester.startGesture(
      const Offset(200, 400),
    );
    await gesture.moveBy(
      const Offset(20, 0),
      timeStamp: const Duration(milliseconds: 40),
    );
    await tester.pump();
    await gesture.moveBy(
      const Offset(98, 0),
      timeStamp: const Duration(milliseconds: 120),
    );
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

  testWidgets(
      'R2-B1: second finger on revealed underlying route area cancels edge and interior drags past 28%',
      (WidgetTester tester) async {
    for (final (String label, Offset startPos, double dragDx, Offset finger2Pos)
        in <(String, Offset, double, Offset)>[
      ('edge', const Offset(10, 400), 200.0, const Offset(20, 400)),
      ('interior', const Offset(200, 400), 190.0, const Offset(40, 400)),
    ]) {
      final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();
      final _GestureCountObserver observer = _GestureCountObserver();
      await pumpTwoPageApp(
        tester,
        fullScreenEnabled: () => true,
        observer: observer,
        navigatorKey: navKey,
      );

      final TestGesture finger1 = await tester.startGesture(startPos);
      await finger1.moveBy(
        const Offset(25, 0),
        timeStamp: const Duration(milliseconds: 30),
      );
      await tester.pump();
      await finger1.moveBy(
        Offset(dragDx - 25, 0),
        timeStamp: const Duration(milliseconds: 200),
      );
      await tester.pump();

      expect(observer.startCount, 1, reason: '$label should start once');
      expect(navKey.currentState!.userGestureInProgress, isTrue);

      // Second finger lands at x=20 / x=40 on the REVEALED underlying route
      // (outside the translated top page's hit-test box).
      final TestGesture finger2 = await tester.startGesture(finger2Pos);
      await tester.pump();
      await finger1.up(timeStamp: const Duration(milliseconds: 260));
      await finger2.up(timeStamp: const Duration(milliseconds: 280));
      await tester.pumpAndSettle();

      expect(
        find.text('Second Page'),
        findsOneWidget,
        reason: '$label must not mis-pop when 2nd finger hits underlying area',
      );
      expect(observer.startCount, 1);
      expect(observer.stopCount, 1);
      expect(observer.popCount, 0);
      expect(navKey.currentState!.userGestureInProgress, isFalse);

      // Subsequent normal single-finger back swipe still succeeds cleanly.
      final TestGesture nextSwipe = await tester.startGesture(startPos);
      await nextSwipe.moveBy(
        const Offset(25, 0),
        timeStamp: const Duration(milliseconds: 30),
      );
      await tester.pump();
      await nextSwipe.moveBy(
        const Offset(130, 0),
        timeStamp: const Duration(milliseconds: 200),
      );
      await tester.pump();
      await nextSwipe.up(timeStamp: const Duration(milliseconds: 240));
      await tester.pumpAndSettle();

      expect(find.text('Second Page'), findsNothing);
      expect(observer.startCount, 2);
      expect(observer.stopCount, 2);
      expect(observer.popCount, 1);
      expect(navKey.currentState!.userGestureInProgress, isFalse);
    }
  });

  testWidgets(
      'R2-B2: unmounting FullScreenBackGestureParticipant or swapping host mid-drag cancels cleanly without leaking userGestureInProgress',
      (WidgetTester tester) async {
    // Part A: Unmounting active participant mid-drag (both below and past 28%).
    for (final double dragDx in <double>[60.0, 190.0]) {
      final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();
      final _GestureCountObserver observer = _GestureCountObserver();
      final ValueNotifier<bool> mountParticipant = ValueNotifier<bool>(true);
      addTearDown(mountParticipant.dispose);

      await pumpTwoPageApp(
        tester,
        fullScreenEnabled: () => true,
        observer: observer,
        navigatorKey: navKey,
        secondChild: CupertinoPageScaffold(
          child: ValueListenableBuilder<bool>(
            valueListenable: mountParticipant,
            builder: (BuildContext _, bool mounted, Widget? _) {
              if (!mounted) {
                return const Center(child: Text('Participant Unmounted'));
              }
              return const FullScreenBackGestureParticipant(
                child: SizedBox.expand(
                  child: Center(child: Text('Active Participant')),
                ),
              );
            },
          ),
        ),
      );

      final TestGesture drag = await tester.startGesture(
        const Offset(200, 400),
      );
      await drag.moveBy(
        const Offset(40, 0),
        timeStamp: const Duration(milliseconds: 25),
      );
      await tester.pump();
      await drag.moveBy(
        Offset(dragDx - 40, 0),
        timeStamp: const Duration(milliseconds: 180),
      );
      await tester.pump();

      expect(observer.startCount, 1);
      expect(navKey.currentState!.userGestureInProgress, isTrue);

      // Unmount participant mid-drag while pointer is still down.
      mountParticipant.value = false;
      await tester.pump();
      await tester.pumpAndSettle();
      await drag.up(timeStamp: const Duration(milliseconds: 260));
      await tester.pumpAndSettle();

      expect(find.text('Participant Unmounted'), findsOneWidget);
      expect(observer.startCount, 1);
      expect(observer.stopCount, 1);
      expect(observer.popCount, 0);
      expect(navKey.currentState!.userGestureInProgress, isFalse);

      // Remount participant -> next normal back swipe pops cleanly.
      mountParticipant.value = true;
      await tester.pump();
      final TestGesture nextDrag = await tester.startGesture(
        const Offset(200, 400),
      );
      await nextDrag.moveBy(
        const Offset(160, 0),
        timeStamp: const Duration(milliseconds: 120),
      );
      await tester.pump();
      await nextDrag.up(timeStamp: const Duration(milliseconds: 160));
      await tester.pumpAndSettle();

      expect(find.text('Active Participant'), findsNothing);
      expect(observer.startCount, 2);
      expect(observer.stopCount, 2);
      expect(observer.popCount, 1);
      expect(navKey.currentState!.userGestureInProgress, isFalse);
    }

    // Part B: Swapping ancestor FullScreenBackGestureScope host mid-drag.
    final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();
    final _GestureCountObserver observer = _GestureCountObserver();
    final ValueNotifier<bool> overrideHost = ValueNotifier<bool>(false);
    addTearDown(overrideHost.dispose);
    final _FakeGestureHost replacementHost = _FakeGestureHost();
    final GlobalKey participantKey = GlobalKey();

    await pumpTwoPageApp(
      tester,
      fullScreenEnabled: () => true,
      observer: observer,
      navigatorKey: navKey,
      secondChild: CupertinoPageScaffold(
        child: ValueListenableBuilder<bool>(
          valueListenable: overrideHost,
          builder: (BuildContext _, bool useReplacement, Widget? child) {
            if (useReplacement) {
              return FullScreenBackGestureScope(
                host: replacementHost,
                child: child!,
              );
            }
            return child!;
          },
          child: FullScreenBackGestureParticipant(
            key: participantKey,
            child: const SizedBox.expand(
              child: Center(child: Text('Swappable Host Participant')),
            ),
          ),
        ),
      ),
    );

    final TestGesture drag = await tester.startGesture(const Offset(200, 400));
    await drag.moveBy(
      const Offset(180, 0),
      timeStamp: const Duration(milliseconds: 120),
    );
    await tester.pump();
    expect(observer.startCount, 1);
    expect(navKey.currentState!.userGestureInProgress, isTrue);

    // Swap scope host mid-drag (same participant State stays mounted, triggers didChangeDependencies).
    overrideHost.value = true;
    await tester.pump();
    await tester.pumpAndSettle();
    await drag.up(timeStamp: const Duration(milliseconds: 180));
    await tester.pumpAndSettle();

    expect(find.text('Swappable Host Participant'), findsOneWidget);
    expect(observer.startCount, 1);
    expect(observer.stopCount, 1);
    expect(observer.popCount, 0);
    expect(navKey.currentState!.userGestureInProgress, isFalse);
    expect(replacementHost.startCount, 0);

    // Restore original host -> next normal swipe exits cleanly.
    overrideHost.value = false;
    await tester.pump();
    final TestGesture nextDrag = await tester.startGesture(
      const Offset(200, 400),
    );
    await nextDrag.moveBy(
      const Offset(160, 0),
      timeStamp: const Duration(milliseconds: 120),
    );
    await tester.pump();
    await nextDrag.up(timeStamp: const Duration(milliseconds: 160));
    await tester.pumpAndSettle();

    expect(find.text('Swappable Host Participant'), findsNothing);
    expect(observer.startCount, 2);
    expect(observer.stopCount, 2);
    expect(observer.popCount, 1);
    expect(navKey.currentState!.userGestureInProgress, isFalse);
  });
}

class _FakeGestureHost implements FullScreenBackGestureHost {
  int startCount = 0;

  @override
  int get activePointerCount => 0;

  @override
  bool canStartInteriorGesture() => false;

  @override
  void handleDragCancel(Object owner, {bool fromDispose = false}) {}

  @override
  void handleDragEnd(Object owner, double velocityDx) {}

  @override
  void handleDragStart(Object owner) {
    startCount++;
  }

  @override
  void handleDragUpdate(Object owner, double dx) {}

  @override
  void registerAbortCallback(VoidCallback onAbort) {}

  @override
  TextDirection get textDirection => TextDirection.ltr;

  @override
  void unregisterAbortCallback(VoidCallback onAbort) {}
}
