import 'package:eros_fe/pages/image_view/view/reader_slide_out.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('shouldPopReaderSlide', () {
    test('uses shortened axisExtent / 9 distance threshold on regular screens',
        () {
      const Size pageSize = Size(400, 720); // 720 / 9 = 80.0 (< 96.0 cap)
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 79.9),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
        ),
        isFalse,
      );
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 80.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
        ),
        isTrue,
      );
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, -80.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
        ),
        isTrue,
      );
    });

    test('caps distance threshold at 96pt on tall or large viewports', () {
      const Size tallPage = Size(430, 1200); // 1200 / 9 = 133.3 -> capped 96
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 95.9),
          pageSize: tallPage,
          slideAxis: SlideAxis.vertical,
        ),
        isFalse,
      );
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 96.0),
          pageSize: tallPage,
          slideAxis: SlideAxis.vertical,
        ),
        isTrue,
      );
    });

    test('scales down distance threshold on short landscape viewports', () {
      const Size landscapePage = Size(844, 390); // 390 / 9 = 43.33
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 43.0),
          pageSize: landscapePage,
          slideAxis: SlideAxis.vertical,
        ),
        isFalse,
      );
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 44.0),
          pageSize: landscapePage,
          slideAxis: SlideAxis.vertical,
        ),
        isTrue,
      );
    });

    test('pops on same-direction fling >= 550 px/s with >= 24pt displacement',
        () {
      const Size pageSize = Size(400, 900);
      // Forward downward fling with 24pt offset -> pop.
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 24.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
          velocity: const Velocity(pixelsPerSecond: Offset(0, 550.0)),
        ),
        isTrue,
      );
      // Forward upward fling with -24pt offset -> pop.
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, -24.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
          velocity: const Velocity(pixelsPerSecond: Offset(0, -600.0)),
        ),
        isTrue,
      );
      // Too small displacement (< 24pt) -> do not pop.
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 23.5),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
          velocity: const Velocity(pixelsPerSecond: Offset(0, 900.0)),
        ),
        isFalse,
      );
      // Too slow velocity (< 550 px/s) and below distance threshold -> no pop.
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 40.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
          velocity: const Velocity(pixelsPerSecond: Offset(0, 549.0)),
        ),
        isFalse,
      );
    });

    test('cancels dismissal when user flings strongly back toward origin', () {
      const Size pageSize = Size(400, 900);
      // Dragged well past 96pt downward, then flicked strongly upward.
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 160.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
          velocity: const Velocity(pixelsPerSecond: Offset(0, -550.0)),
        ),
        isFalse,
      );
      // Dragged upward past 96pt, then flicked strongly downward.
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, -160.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
          velocity: const Velocity(pixelsPerSecond: Offset(0, 700.0)),
        ),
        isFalse,
      );
      // Slow reverse velocity still respects exceeded distance threshold.
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 160.0),
          pageSize: pageSize,
          slideAxis: SlideAxis.vertical,
          velocity: const Velocity(pixelsPerSecond: Offset(0, -300.0)),
        ),
        isTrue,
      );
    });

    test('supports horizontal and both axes and guards empty sizes', () {
      expect(
        shouldPopReaderSlide(
          offset: const Offset(50, 0),
          pageSize: const Size(450, 800),
          slideAxis: SlideAxis.horizontal,
        ),
        isTrue,
      );
      expect(
        shouldPopReaderSlide(
          offset: const Offset(18, 18),
          pageSize: const Size(400, 800),
          slideAxis: SlideAxis.both,
          velocity: const Velocity(pixelsPerSecond: Offset(500, 500)),
        ),
        isTrue,
      );
      expect(
        shouldPopReaderSlide(
          offset: const Offset(100, 100),
          pageSize: const Size(400, 800),
          slideAxis: SlideAxis.both,
          velocity: const Velocity(pixelsPerSecond: Offset(-600, -600)),
        ),
        isFalse,
      );
      expect(
        shouldPopReaderSlide(
          offset: const Offset(0, 100),
          pageSize: Size.zero,
          slideAxis: SlideAxis.vertical,
        ),
        isFalse,
      );
    });

    test('readerSlideEndHandler returns false safely when state is null', () {
      expect(readerSlideEndHandler(const Offset(0, 200)), isFalse);
    });
  });

  testWidgets('readerSlideEndHandler integrates with ExtendedImageSlidePage',
      (WidgetTester tester) async {
    final GlobalKey<ExtendedImageSlidePageState> slideKey =
        GlobalKey<ExtendedImageSlidePageState>();
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      CupertinoApp(
        home: ExtendedImageSlidePage(
          key: slideKey,
          slideAxis: SlideAxis.vertical,
          slideType: SlideType.wholePage,
          slideEndHandler: readerSlideEndHandler,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();

    final ExtendedImageSlidePageState state = slideKey.currentState!;
    expect(
      readerSlideEndHandler(
        const Offset(0, 96),
        state: state,
        details: ScaleEndDetails(),
      ),
      isTrue,
    );
    expect(
      readerSlideEndHandler(
        const Offset(0, 30),
        state: state,
        details: ScaleEndDetails(
          velocity: const Velocity(pixelsPerSecond: Offset(0, 600)),
        ),
      ),
      isTrue,
    );
    expect(
      readerSlideEndHandler(
        const Offset(0, 140),
        state: state,
        details: ScaleEndDetails(
          velocity: const Velocity(pixelsPerSecond: Offset(0, -600)),
        ),
      ),
      isFalse,
    );
  });
}
