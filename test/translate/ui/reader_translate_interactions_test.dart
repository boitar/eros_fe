import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_state.dart';
import 'package:eros_fe/pages/image_view/common.dart';
import 'package:eros_fe/pages/image_view/controller/view_controller.dart';
import 'package:eros_fe/pages/image_view/controller/view_state.dart';
import 'package:eros_fe/pages/image_view/reader_pagination.dart';
import 'package:eros_fe/pages/image_view/translate/reader_translate_bridge.dart';
import 'package:eros_fe/pages/image_view/translate/reader_translate_button.dart';
import 'package:eros_fe/pages/image_view/translate/reader_translate_menu.dart';
import 'package:eros_fe/pages/image_view/translate/reader_translate_status_overlay.dart';
import 'package:eros_fe/pages/image_view/view/view_page.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../fakes/fake_image_translate_host.dart';
import '../fakes/fake_reader_translate_controller.dart';

void main() {
  const menuChannel = MethodChannel('eros/menu');

  Widget app(Widget child, {Locale locale = const Locale('zh', 'CN')}) {
    return GetCupertinoApp(
      locale: locale,
      supportedLocales: L10n.delegate.supportedLocales,
      localizationsDelegates: const [
        L10n.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      home: CupertinoPageScaffold(child: child),
    );
  }

  tearDown(() {
    PlatformCapabilities.debugHostPlatformOverride = null;
    Get.reset();
  });

  group('ReaderTranslateButton gestures, menu, and accessibility', () {
    testWidgets(
      'tap toggles and displays checkmark for 1.5s then returns to glyph',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.android;
        final host = FakeImageTranslateHost();
        final ctrl = FakeReaderTranslateController();
        final bridge = ReaderTranslateBridge(host: host, controller: ctrl);
        addTearDown(bridge.dispose);

        await tester.pumpWidget(
          app(
            Center(
              child: ReaderTranslateButton(
                bridge: bridge,
                size: 44,
                style: TranslateButtonChromeStyle.bare,
                menuDirection: TranslateMenuDirection.topLeft,
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byKey(const ValueKey('tr-icon-glyph')), findsOneWidget);
        await tester.tap(find.byType(ReaderTranslateButton));
        await tester.pump(const Duration(milliseconds: 50));

        expect(ctrl.calls.map((c) => c.$1), contains('toggle'));
        expect(find.byKey(const ValueKey('tr-icon-check')), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 1600));
        expect(find.byKey(const ValueKey('tr-icon-glyph')), findsOneWidget);

        // First-use coach mark appears after 2.6s and auto-dismisses after 5s.
        await tester.pump(const Duration(milliseconds: 1200));
        expect(
          find.byKey(const ValueKey('reader-translate-coach-mark')),
          findsOneWidget,
        );
        await tester.pump(const Duration(milliseconds: 5200));
        expect(
          find.byKey(const ValueKey('reader-translate-coach-mark')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'moving pointer > 10px cancels long press and does not toggle',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.android;
        final host = FakeImageTranslateHost();
        final ctrl = FakeReaderTranslateController();
        final bridge = ReaderTranslateBridge(host: host, controller: ctrl);
        addTearDown(bridge.dispose);

        await tester.pumpWidget(
          app(
            Center(
              child: ReaderTranslateButton(
                bridge: bridge,
                size: 44,
                style: TranslateButtonChromeStyle.bare,
                menuDirection: TranslateMenuDirection.topLeft,
              ),
            ),
          ),
        );

        final center = tester.getCenter(find.byType(ReaderTranslateButton));
        final gesture = await tester.startGesture(center);
        await tester.pump(const Duration(milliseconds: 150));
        await gesture.moveBy(const Offset(24, 0));
        await tester.pump(const Duration(milliseconds: 400));
        await gesture.up();
        await tester.pump();

        expect(ctrl.calls, isEmpty);
        expect(
          find.byKey(const ValueKey('reader-translate-menu')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'long press when OFF shows pick-source header and selecting starts translation with that source',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.android;
        final host = FakeImageTranslateHost();
        final ctrl = FakeReaderTranslateController();
        final bridge = ReaderTranslateBridge(host: host, controller: ctrl);
        addTearDown(bridge.dispose);

        await tester.pumpWidget(
          app(
            Align(
              alignment: Alignment.bottomRight,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ReaderTranslateButton(
                  bridge: bridge,
                  size: 44,
                  style: TranslateButtonChromeStyle.bare,
                  menuDirection: TranslateMenuDirection.topLeft,
                ),
              ),
            ),
          ),
        );

        final center = tester.getCenter(find.byType(ReaderTranslateButton));
        final gesture = await tester.startGesture(center);
        await tester.pump(const Duration(milliseconds: 500));
        await gesture.up();
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('reader-translate-menu')),
          findsOneWidget,
        );
        expect(find.text('选一个来源，直接开始翻译'), findsOneWidget);
        expect(
          ctrl.calls.map((c) => c.$1),
          contains('markLongPressDiscovered'),
        );

        await tester.tap(find.text('谷歌翻译'));
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          ctrl.calls.any(
            (c) =>
                c.$1 == 'setEnabled' && c.$2[0] == true && c.$2[1] == 'google',
          ),
          isTrue,
        );
        // Drain confirm-checkmark timer cleanly.
        await tester.pump(const Duration(milliseconds: 1600));
        bridge.dispose();
      },
    );

    testWidgets('desktop right-click opens menu', (tester) async {
      PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.macOS;
      final host = FakeImageTranslateHost();
      final ctrl = FakeReaderTranslateController();
      final bridge = ReaderTranslateBridge(host: host, controller: ctrl);
      addTearDown(bridge.dispose);

      await tester.pumpWidget(
        app(
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ReaderTranslateButton(
                bridge: bridge,
                size: 32,
                hitTargetSize: 44,
                style: TranslateButtonChromeStyle.bare,
                menuDirection: TranslateMenuDirection.top,
              ),
            ),
          ),
        ),
      );

      final center = tester.getCenter(find.byType(ReaderTranslateButton));
      await tester.tapAt(center, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('reader-translate-menu')),
        findsOneWidget,
      );
    });

    testWidgets(
      'iOS tries eros/menu first and falls back to CupertinoMenuAnchor',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        final nativeCalls = <MethodCall>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          menuChannel,
          (call) async {
            nativeCalls.add(call);
            return false; // Simulate older iOS -> fallback to CupertinoMenuAnchor.
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            menuChannel,
            null,
          ),
        );

        final host = FakeImageTranslateHost();
        final ctrl = FakeReaderTranslateController();
        final bridge = ReaderTranslateBridge(host: host, controller: ctrl);
        addTearDown(bridge.dispose);

        await tester.pumpWidget(
          app(
            Align(
              alignment: Alignment.bottomRight,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ReaderTranslateButton(
                  bridge: bridge,
                  size: 44,
                  style: TranslateButtonChromeStyle.nativeGlassCircle,
                  menuDirection: TranslateMenuDirection.topLeft,
                ),
              ),
            ),
          ),
        );

        final center = tester.getCenter(find.byType(ReaderTranslateButton));
        final gesture = await tester.startGesture(center);
        await tester.pump(const Duration(milliseconds: 500));
        await gesture.up();
        await tester.pumpAndSettle();

        expect(nativeCalls, isNotEmpty);
        expect(nativeCalls.first.method, 'show');
        expect(find.byType(CupertinoMenuItem), findsWidgets);
      },
    );

    testWidgets('exposes customSemanticsActions for VoiceOver / TalkBack', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();

      final host = FakeImageTranslateHost();
      final ctrl = FakeReaderTranslateController();
      final bridge = ReaderTranslateBridge(host: host, controller: ctrl);
      addTearDown(bridge.dispose);

      await tester.pumpWidget(
        app(
          Center(
            child: ReaderTranslateButton(
              bridge: bridge,
              size: 44,
              style: TranslateButtonChromeStyle.bare,
              menuDirection: TranslateMenuDirection.topLeft,
            ),
          ),
        ),
      );

      final node = tester.getSemantics(
        find.byKey(const ValueKey('reader-translate-button')),
      );
      expect(node.getSemanticsData().customSemanticsActionIds, hasLength(3));
      semantics.dispose();
    });
  });

  group('Keyboard shortcuts B2 & B3 and Status Overlay', () {
    testWidgets(
      'T toggles translate, G toggles thumbnails, Space/Enter toggle toolbar unless button focused, Alt peeks original',
      (tester) async {
        Get.testMode = true;
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.macOS;
        Get.put<LocaleService>(LocaleService());
        final settings = Get.put<EhSettingService>(_TestSettings());
        late FakeReaderTranslateController fakeCtrl;
        final host = FakeImageTranslateHost(
          readerFactory: (_) => fakeCtrl = FakeReaderTranslateController(),
        );
        Get.put<ImageTranslateHost>(host);
        final state = _TestState(settings);
        final reader = _KeyboardTestReader(state);
        Get.put<ViewExtController>(reader);
        reader.initImageTranslate();
        addTearDown(() {
          reader.translateBridge?.dispose();
          reader.translateBridge = null;
        });

        await tester.pumpWidget(
          app(
            ViewKeyboardListener(
              child: Stack(
                children: [
                  Center(
                    child: ReaderTranslateButton(
                      bridge: reader.translateBridge!,
                      size: 32,
                      hitTargetSize: 44,
                      style: TranslateButtonChromeStyle.bare,
                      menuDirection: TranslateMenuDirection.top,
                    ),
                  ),
                  const ReaderTranslateStatusOverlay(),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        // T toggles translation (not thumbnails).
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyT);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyT);
        await tester.pump();
        expect(fakeCtrl.calls.map((c) => c.$1), contains('toggle'));
        expect(reader.thumbToggles, 0);

        // G toggles thumbnails.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyG);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyG);
        await tester.pump();
        expect(reader.thumbToggles, 1);

        // Space toggles toolbar when button is NOT focused.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(reader.centerTaps, 1);

        // Alt down/up toggles peekOriginal.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        await tester.pump();
        expect(reader.translateBridge!.peekOriginal.value, isTrue);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        await tester.pump();
        expect(reader.translateBridge!.peekOriginal.value, isFalse);

        // Focus the ReaderTranslateButton: Space now toggles translation and
        // does NOT leak to centerTap (toolbar toggle).
        final buttonFocus = tester.widget<Focus>(
          find.descendant(
            of: find.byType(ReaderTranslateButton),
            matching: find.byType(Focus),
          ),
        );
        buttonFocus.focusNode!.requestFocus();
        await tester.pump();

        final prevToggles = fakeCtrl.calls
            .where((c) => c.$1 == 'toggle')
            .length;
        await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(
          fakeCtrl.calls.where((c) => c.$1 == 'toggle').length,
          prevToggles + 1,
        );
        expect(reader.centerTaps, 1);

        // When bars are hidden and page is translating, top-right capsule shows
        // and SuggestSwitchSource offers one-tap switch to Google.
        state.showBar = false;
        reader.update([idViewBar]);
        fakeCtrl.snapshot.value = const ReaderTranslateSnapshot(
          available: true,
          enabled: true,
          activeSourceId: 'bili',
          currentSers: [1],
          currentProgress: 0.4,
          sources: fakeBuiltinSources,
          modelState: ModelDownloadState(ModelPhase.ready),
          notice: SuggestSwitchSource('bili', 'google'),
          busy: true,
        );
        fakeCtrl.setPage(
          1,
          const PageTranslateState(
            ser: 1,
            phase: PageTranslatePhase.translating,
            progress: 0.4,
          ),
        );
        await tester.pump();

        expect(
          find.byKey(const ValueKey('reader-translate-status-capsule')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('reader-translate-notice-suggest-switch')),
          findsOneWidget,
        );
        await tester.tap(find.text('改用谷歌翻译'));
        await tester.pump();
        expect(
          fakeCtrl.calls.any(
            (c) => c.$1 == 'switchSource' && c.$2.single == 'google',
          ),
          isTrue,
        );
        reader.translateBridge?.dispose();
        reader.translateBridge = null;
      },
    );

    testWidgets('T shortcut is suppressed when an EditableText has focus', (
      tester,
    ) async {
      Get.testMode = true;
      PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.macOS;
      Get.put<LocaleService>(LocaleService());
      final settings = Get.put<EhSettingService>(_TestSettings());
      late FakeReaderTranslateController fakeCtrl;
      final host = FakeImageTranslateHost(
        readerFactory: (_) => fakeCtrl = FakeReaderTranslateController(),
      );
      Get.put<ImageTranslateHost>(host);
      final state = _TestState(settings);
      final reader = _KeyboardTestReader(state);
      Get.put<ViewExtController>(reader);
      reader.initImageTranslate();
      final textCtrl = TextEditingController();
      addTearDown(() {
        textCtrl.dispose();
        reader.translateBridge?.dispose();
        reader.translateBridge = null;
      });

      await tester.pumpWidget(
        app(
          ViewKeyboardListener(
            child: Center(child: CupertinoTextField(controller: textCtrl)),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byType(CupertinoTextField));
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyT);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyT);
      await tester.pump();

      expect(fakeCtrl.calls.where((c) => c.$1 == 'toggle'), isEmpty);
    });
  });
}

class _KeyboardTestReader extends ViewExtController {
  _KeyboardTestReader(ViewExtState state) : super(state: state);

  int thumbToggles = 0;
  int centerTaps = 0;

  @override
  Future<void> switchShowThumbList() async => thumbToggles++;

  @override
  Future<void> handOnTapCent() async => centerTaps++;

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  // ignore: must_call_super
  void onReady() {}

  @override
  // ignore: must_call_super
  void onClose() {}
}

class _TestSettings extends EhSettingService {
  _TestSettings() {
    viewMode.value = ViewMode.rightToLeft;
    preloadImage.value = 3;
  }

  @override
  // ignore: must_call_super
  void onInit() {}
}

class _TestState extends Fake implements ViewExtState {
  _TestState(this.ehSettingService);

  @override
  final EhSettingService ehSettingService;
  @override
  String? gid = '1002';
  @override
  GalleryPageState? pageState;
  @override
  int fileCount = 5;
  @override
  LoadFrom loadFrom = LoadFrom.gallery;
  @override
  ViewColumnMode columnMode = ViewColumnMode.single;
  @override
  bool showBar = true;
  @override
  bool showThumbList = false;
  @override
  int currentItemIndex = 0;
  @override
  ViewMode get viewMode => ehSettingService.viewMode.value;
  @override
  ReaderPagination get pagination =>
      ReaderPagination(mode: columnMode, imageCount: fileCount);
}
