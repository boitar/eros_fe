import 'package:eros_fe/adaptive/native_navigation.dart';
import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/component/setting/setting_menu.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/setting/image_translate/add_translate_api_page.dart';
import 'package:eros_fe/pages/setting/image_translate/image_translate_preview.dart';
import 'package:eros_fe/pages/setting/image_translate/image_translate_setting_page.dart';
import 'package:eros_fe/pages/tab/controller/setting_controller.dart';
import 'package:eros_fe/pages/tab/view/setting_page.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../support/waterfall_fixture.dart';
import '../fakes/fake_image_translate_host.dart';

void main() {
  Widget app(Widget child, {Locale locale = const Locale('zh', 'CN')}) {
    return GetCupertinoApp(
      locale: locale,
      supportedLocales: L10n.delegate.supportedLocales,
      localizationsDelegates: const [
        L10n.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      home: child,
    );
  }

  tearDown(() {
    PlatformCapabilities.debugHostPlatformOverride = null;
    Get.reset();
  });

  group('SettingTab entry placement (iOS & Android)', () {
    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets(
        'places Image Translation right below Read on $platform and reflects default source / Off',
        (tester) async {
          registerWaterfallFixture();
          PackageInfo.setMockInitialValues(
            appName: 'FEhViewer',
            packageName: 'com.honjow.fehviewer',
            version: '1.9.2',
            buildNumber: '1',
            buildSignature: '',
          );
          PlatformCapabilities.debugHostPlatformOverride = platform;
          final host = FakeImageTranslateHost();
          Get.put<ImageTranslateHost>(host);
          Get.put<SettingViewController>(SettingViewController());

          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(412, 914);
          addTearDown(tester.view.reset);

          await tester.pumpWidget(app(const SettingTab()));
          await tester.pumpAndSettle();

          final readRow = find.byKey(
            const ValueKey('setting-link-${EHRoutes.readSetting}'),
          );
          final imgTrRow = find.byKey(
            const ValueKey('setting-link-${EHRoutes.imageTranslateSetting}'),
          );
          final searchRow = find.byKey(
            const ValueKey('setting-link-${EHRoutes.searchSetting}'),
          );
          expect(readRow, findsOneWidget);
          expect(imgTrRow, findsOneWidget);
          expect(searchRow, findsOneWidget);

          // Image Translation sits strictly between Read and Search.
          expect(
            tester.getTopLeft(imgTrRow).dy,
            greaterThan(tester.getTopLeft(readRow).dy),
          );
          expect(
            tester.getTopLeft(imgTrRow).dy,
            lessThan(tester.getTopLeft(searchRow).dy),
          );

          // Shows default source name when ON, and "关" when OFF.
          expect(find.text('本机系统翻译'), findsOneWidget);
          await host.updateSettings((old) => old.copyWith(showButton: false));
          await tester.pump();
          expect(find.text('关'), findsOneWidget);
        },
      );
    }
  });

  group('ImageTranslateSettingPage', () {
    testWidgets(
      'supports master switch, source reorder, undeletable builtins, SFX lock, cloud upload warning, and live preview peek',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        final host = FakeImageTranslateHost(
          initialSettings: const ImageTranslateSettings(
            customSources: [
              TranslateSourceConfig(
                id: 'custom:mine',
                kind: TranslateSourceKind.openAiCompatible,
                displayName: '我的 GPT',
                builtin: false,
                cost: TranslateCostTier.paid,
                model: 'gpt-4o-mini',
              ),
            ],
            sourceOrder: ['system', 'google', 'custom:mine'],
          ),
        );
        addTearDown(host.dispose);

        await tester.pumpWidget(
          app(ImageTranslateSettingPage(hostOverride: host)),
        );
        await tester.pumpAndSettle();

        // Master switch toggles host.settings.showButton.
        final switchFinder = find.descendant(
          of: find.byKey(const ValueKey('img-tr-show-button-switch')),
          matching: find.byType(CupertinoSwitch),
        );
        expect(tester.widget<CupertinoSwitch>(switchFinder).value, isTrue);
        await tester.tap(switchFinder);
        await tester.pumpAndSettle();
        expect(host.settings.value.showButton, isFalse);

        // Edit sources: built-in sources have no delete button; custom source
        // has delete button and reorder updates sourceOrder.
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('img-tr-edit-sources-btn')),
          200,
        );
        await tester.tap(find.byKey(const ValueKey('img-tr-edit-sources-btn')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('img-tr-delete-system')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('img-tr-delete-google')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('img-tr-delete-custom:mine')),
          findsOneWidget,
        );

        // Move Google above System -> Google becomes first (default).
        await tester.tap(find.byKey(const ValueKey('img-tr-up-google')));
        await tester.pumpAndSettle();
        expect(host.settings.value.sourceOrder.first, 'google');

        // Delete custom source.
        await tester.tap(
          find.byKey(const ValueKey('img-tr-delete-custom:mine')),
        );
        await tester.pumpAndSettle();
        expect(host.settings.value.customSources, isEmpty);

        // Preview card calls host.renderPreview and peeks original on hold.
        final previewCard = find.byType(ImageTranslatePreviewCard);
        await tester.scrollUntilVisible(previewCard, 200);
        await tester.ensureVisible(previewCard);
        await tester.pumpAndSettle();
        expect(host.calls.any((c) => c.$1 == 'renderPreview'), isTrue);
        final gesture = await tester.startGesture(
          tester.getCenter(previewCard),
        );
        await tester.pump();
        expect(find.text('原文'), findsOneWidget);
        await gesture.up();
        await tester.pump();

        // SFX row shows keepOriginal only.
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('img-tr-sfx-row')),
          250,
        );
        expect(find.text('保留原文'), findsOneWidget);

        // Cloud recognition shows explicit full-page upload warning.
        await host.updateSettings(
          (old) => old.copyWith(recognition: RecognitionMode.cloud),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('img-tr-cloud-upload-warning')),
          250,
        );
        expect(find.textContaining('整页图片会上传'), findsWidgets);
      },
    );

    testWidgets(
      'AddTranslateApiPage tests connection and saves custom source',
      (tester) async {
        final host = FakeImageTranslateHost(
          sourceTestResult: const SourceTestResult(
            ok: true,
            sample: 'こんにちは',
            translated: '你好',
            latency: Duration(milliseconds: 420),
          ),
        );
        addTearDown(host.dispose);

        await tester.pumpWidget(app(AddTranslateApiPage(host: host)));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('add-api-name-field')),
          'DeepSeek',
        );
        await tester.enterText(
          find.byKey(const ValueKey('add-api-endpoint-field')),
          'https://api.deepseek.com/v1',
        );
        await tester.enterText(
          find.byKey(const ValueKey('add-api-key-field')),
          'sk-test-123',
        );

        // Test connection.
        await tester.tap(find.byKey(const ValueKey('add-api-test-button')));
        await tester.pumpAndSettle();
        expect(host.calls.any((c) => c.$1 == 'testSource'), isTrue);
        expect(find.textContaining('连接成功'), findsOneWidget);

        // Save custom source via Flutter trailing bar button.
        await tester.tap(find.byKey(const ValueKey('add-api-save-button')));
        await tester.pumpAndSettle();
        expect(host.settings.value.customSources, hasLength(1));
        expect(
          host.settings.value.customSources.single.displayName,
          'DeepSeek',
        );
      },
    );

    testWidgets(
      'AddTranslateApiPage exposes native Liquid Glass save action, prominent state, validation, and pop(true)',
      (tester) async {
        final host = FakeImageTranslateHost();
        addTearDown(host.dispose);
        bool? poppedResult;

        await tester.pumpWidget(
          app(
            NativeNavigationScope(
              child: Builder(
                builder: (context) => CupertinoPageScaffold(
                  child: Center(
                    child: CupertinoButton(
                      key: const ValueKey('open-add-api'),
                      onPressed: () async {
                        poppedResult = await Navigator.of(context).push<bool>(
                          CupertinoPageRoute<bool>(
                            builder: (_) => AddTranslateApiPage(host: host),
                          ),
                        );
                      },
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('open-add-api')));
        await tester.pumpAndSettle();

        // Native Liquid Glass bar exposes `addTranslateApi.save` action (enabled, not prominent yet).
        NativeNavigationAction getSaveAction() {
          final navPage = tester.widget<NativeNavigationPage>(
            find.byType(NativeNavigationPage),
          );
          return navPage.chrome.actions.singleWhere(
            (a) => a.id == 'addTranslateApi.save',
          );
        }

        final initialAction = getSaveAction();
        expect(initialAction.enabled, isTrue);
        expect(initialAction.prominent, isFalse);
        expect(initialAction.symbol, 'checkmark');

        // Tapping native save without name shows validation error and does NOT pop.
        await initialAction.onPressed!.call();
        await tester.pumpAndSettle();
        expect(poppedResult, isNull);
        expect(host.settings.value.customSources, isEmpty);
        expect(find.byType(AddTranslateApiPage), findsOneWidget);

        // Filling name makes native action prominent immediately.
        await tester.enterText(
          find.byKey(const ValueKey('add-api-name-field')),
          'Native Save API',
        );
        await tester.pumpAndSettle();
        final readyAction = getSaveAction();
        expect(readyAction.enabled, isTrue);
        expect(readyAction.prominent, isTrue);

        // Invoking native save persists source and pops with `true`.
        await readyAction.onPressed!.call();
        await tester.pumpAndSettle();
        expect(poppedResult, isTrue);
        expect(host.settings.value.customSources, hasLength(1));
        expect(
          host.settings.value.customSources.single.displayName,
          'Native Save API',
        );
      },
    );

    testWidgets(
      'AddTranslateApiPage bottom inline save button saves and pops(true)',
      (tester) async {
        final host = FakeImageTranslateHost();
        addTearDown(host.dispose);
        bool? poppedResult;

        await tester.pumpWidget(
          app(
            Builder(
              builder: (context) => CupertinoPageScaffold(
                child: Center(
                  child: CupertinoButton(
                    key: const ValueKey('open-add-api-inline'),
                    onPressed: () async {
                      poppedResult = await Navigator.of(context).push<bool>(
                        CupertinoPageRoute<bool>(
                          builder: (_) => AddTranslateApiPage(host: host),
                        ),
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('open-add-api-inline')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('add-api-name-field')),
          'Inline Save API',
        );
        await tester.pumpAndSettle();

        final inlineSave = find.byKey(
          const ValueKey('add-api-inline-save-button'),
        );
        expect(inlineSave, findsOneWidget);
        await tester.ensureVisible(inlineSave);
        await tester.tap(inlineSave);
        await tester.pumpAndSettle();

        expect(poppedResult, isTrue);
        expect(host.settings.value.customSources, hasLength(1));
        expect(
          host.settings.value.customSources.single.displayName,
          'Inline Save API',
        );
      },
    );

    testWidgets(
      'AddTranslateApiPage catches exceptions from testSource and addCustomSource and renders red errors',
      (tester) async {
        final host = _ThrowingTranslateHost();
        addTearDown(host.dispose);

        await tester.pumpWidget(app(AddTranslateApiPage(host: host)));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('add-api-name-field')),
          'Broken API',
        );
        await tester.pumpAndSettle();

        // testSource throws -> caught and rendered in test failure footer without uncaught exception.
        await tester.tap(find.byKey(const ValueKey('add-api-test-button')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.textContaining('test-boom-503'), findsOneWidget);

        // addCustomSource throws -> caught and rendered in red validation footer without popping.
        await tester.tap(
          find.byKey(const ValueKey('add-api-inline-save-button')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.textContaining('save-boom-keychain'), findsOneWidget);
        expect(find.byType(AddTranslateApiPage), findsOneWidget);
      },
    );

    testWidgets(
      'ImageTranslateSettingPage renders request timeout selector and hides timeout fallback switch when set to unlimited (0)',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(412, 1200);
        addTearDown(tester.view.reset);

        final host = FakeImageTranslateHost();
        addTearDown(host.dispose);

        await tester.pumpWidget(
          app(ImageTranslateSettingPage(hostOverride: host)),
        );
        await tester.pumpAndSettle();

        final timeoutSelector = find.byKey(
          const ValueKey('img-tr-timeout-selector'),
        );
        await tester.scrollUntilVisible(
          timeoutSelector,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -160));
        await tester.pumpAndSettle();
        expect(timeoutSelector, findsOneWidget);
        expect(find.textContaining('60 秒', findRichText: true), findsOneWidget);

        // Fallback-on-timeout switch is visible and defaults to false.
        final fallbackTile = find.byKey(
          const ValueKey('img-tr-fallback-on-timeout-switch'),
        );
        expect(fallbackTile, findsOneWidget);
        expect(host.settings.value.fallbackOnTimeout, isFalse);

        // Toggle fallback-on-timeout switch on.
        await tester.tap(
          find.descendant(
            of: fallbackTile,
            matching: find.byType(CupertinoSwitch),
          ),
        );
        await tester.pumpAndSettle();
        expect(host.settings.value.fallbackOnTimeout, isTrue);

        // Switch timeout to Unlimited (0) via SettingMenuButton<int> -> fallback switch hides & unlimited footer shows.
        final menuButton = tester.widget<SettingMenuButton<int>>(
          find.descendant(
            of: timeoutSelector,
            matching: find.byType(SettingMenuButton<int>),
          ),
        );
        expect(
          menuButton.options.map((o) => o.value).toList(),
          equals(ImageTranslateSettings.requestTimeoutOptions),
        );
        expect(
          menuButton.options.singleWhere((o) => o.value == 0).label,
          equals('不限制（一直等待）'),
        );
        menuButton.onSelected(0);
        await tester.pumpAndSettle();

        expect(host.settings.value.requestTimeoutSeconds, equals(0));
        expect(fallbackTile, findsNothing);
        expect(find.textContaining('已设为不限制超时'), findsOneWidget);
      },
    );

    testWidgets(
      'ImageTranslateSettingPage supports direct drag-to-reorder without edit mode, swipe-to-delete custom only, and custom tap edit',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(412, 1200);
        addTearDown(tester.view.reset);

        final host = FakeImageTranslateHost(
          initialSettings: ImageTranslateSettings(
            customSources: [
              TranslateSourceConfig(
                id: 'custom:mine',
                kind: TranslateSourceKind.openAiCompatible,
                displayName: '我的 DeepSeek',
                builtin: false,
                cost: TranslateCostTier.paid,
                endpoint: Uri.parse('https://api.example.com/v1'),
                model: 'deepseek-chat',
              ),
            ],
            sourceOrder: const ['system', 'google', 'custom:mine'],
          ),
        );
        addTearDown(host.dispose);

        await tester.pumpWidget(
          app(ImageTranslateSettingPage(hostOverride: host)),
        );
        await tester.pumpAndSettle();

        // Scroll sources section cleanly into view.
        final dragSystem = find.byKey(const ValueKey('img-tr-drag-system'));
        final dragGoogle = find.byKey(const ValueKey('img-tr-drag-google'));
        final dragCustom = find.byKey(
          const ValueKey('img-tr-drag-custom:mine'),
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('img-tr-edit-sources-btn')),
          200,
        );
        await tester.pumpAndSettle();

        // Normal (non-edit) mode already shows drag handles for all 3 rows,
        // hides edit-only delete/up/down buttons, and only wraps custom source in Slidable.
        expect(dragSystem, findsOneWidget);
        expect(dragGoogle, findsOneWidget);
        expect(dragCustom, findsOneWidget);
        expect(
          find.byKey(const ValueKey('img-tr-delete-custom:mine')),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('img-tr-up-google')), findsNothing);
        expect(find.byKey(const ValueKey('slidable-system')), findsNothing);
        expect(find.byKey(const ValueKey('slidable-google')), findsNothing);
        expect(
          find.byKey(const ValueKey('slidable-custom:mine')),
          findsOneWidget,
        );

        // Drag system (index 0) downward below custom:mine (index 2) via drag handle.
        final start0 = tester.getCenter(dragSystem);
        final mid1 = tester.getCenter(dragGoogle);
        final target2 = tester.getCenter(dragCustom) + const Offset(0, 64);
        final downGesture = await tester.startGesture(start0);
        await tester.pump();
        await downGesture.moveTo(mid1);
        await tester.pump(const Duration(milliseconds: 50));
        await downGesture.moveTo(target2);
        await tester.pump(const Duration(milliseconds: 100));
        await downGesture.up();
        await tester.pumpAndSettle();

        expect(
          host.settings.value.sourceOrder,
          equals(['google', 'custom:mine', 'system']),
        );
        // "默认" badge now sits on google (new index 0).
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('img-tr-source-google')),
            matching: find.text('默认'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('img-tr-source-system')),
            matching: find.text('默认'),
          ),
          findsNothing,
        );

        // Drag system (now index 2) upward above google (index 0) via drag handle.
        final start2 = tester.getCenter(dragSystem);
        final midUp = tester.getCenter(dragCustom);
        final target0 = tester.getCenter(dragGoogle) - const Offset(0, 64);
        final upGesture = await tester.startGesture(start2);
        await tester.pump();
        await upGesture.moveTo(midUp);
        await tester.pump(const Duration(milliseconds: 50));
        await upGesture.moveTo(target0);
        await tester.pump(const Duration(milliseconds: 100));
        await upGesture.up();
        await tester.pumpAndSettle();

        expect(
          host.settings.value.sourceOrder,
          equals(['system', 'google', 'custom:mine']),
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('img-tr-source-system')),
            matching: find.text('默认'),
          ),
          findsOneWidget,
        );

        // Non-edit tap on custom source opens AddTranslateApiPage in edit mode.
        await tester.tap(
          find.byKey(const ValueKey('img-tr-source-custom:mine')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AddTranslateApiPage), findsOneWidget);
        expect(find.text('编辑翻译 API'), findsOneWidget);
        Navigator.of(tester.element(find.byType(AddTranslateApiPage))).pop();
        await tester.pumpAndSettle();

        // Left-swipe custom source reveals delete SlidableAction and deletes it.
        await tester.drag(
          find.byKey(const ValueKey('slidable-custom:mine')),
          const Offset(-220, 0),
        );
        await tester.pumpAndSettle();
        final deleteAction = find.text('删除');
        expect(deleteAction, findsOneWidget);
        await tester.tap(deleteAction);
        await tester.pumpAndSettle();

        expect(host.settings.value.customSources, isEmpty);
        expect(host.settings.value.sourceOrder, equals(['system', 'google']));
      },
    );

    testWidgets(
      'aligns custom API and built-in source titles in non-edit mode, edit mode with custom sources, and edit mode after deleting all custom sources',
      (tester) async {
        PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(412, 1600);
        addTearDown(tester.view.reset);

        final host = _BuiltinWithBiliTranslateHost(
          initialSettings: const ImageTranslateSettings(
            customSources: [
              TranslateSourceConfig(
                id: 'custom:4h',
                kind: TranslateSourceKind.openAiCompatible,
                displayName: '4h',
                builtin: false,
                cost: TranslateCostTier.paid,
                model: 'gpt-5-mini',
              ),
              TranslateSourceConfig(
                id: 'custom:magpie',
                kind: TranslateSourceKind.openAiCompatible,
                displayName: 'magpie',
                builtin: false,
                cost: TranslateCostTier.paid,
                model: 'claude-sonnet',
              ),
            ],
            sourceOrder: [
              'custom:4h',
              'custom:magpie',
              'system',
              'google',
              'bili',
            ],
          ),
        );
        addTearDown(host.dispose);

        await tester.pumpWidget(
          app(ImageTranslateSettingPage(hostOverride: host)),
        );
        await tester.pumpAndSettle();

        Finder titleInRow(String rowKey, String text) => find.descendant(
          of: find.byKey(ValueKey<String>(rowKey)),
          matching: find.text(text),
        );

        // 1. Non-edit mode: custom APIs, all built-in sources, and "Add API"
        // must align on the exact same leading x coordinate, with no delete buttons.
        final normalCustom4hDx = tester
            .getTopLeft(titleInRow('img-tr-source-custom:4h', '4h'))
            .dx;
        final normalCustomMagpieDx = tester
            .getTopLeft(titleInRow('img-tr-source-custom:magpie', 'magpie'))
            .dx;
        final normalSystemDx = tester
            .getTopLeft(titleInRow('img-tr-source-system', '本机系统翻译'))
            .dx;
        final normalGoogleDx = tester
            .getTopLeft(titleInRow('img-tr-source-google', '谷歌翻译'))
            .dx;
        final normalBiliDx = tester
            .getTopLeft(titleInRow('img-tr-source-bili', '哔哩哔哩 Index'))
            .dx;
        final addApiDx = tester
            .getTopLeft(
              find.descendant(
                of: find.byKey(const ValueKey('img-tr-add-api-row')),
                matching: find.byType(Text),
              ),
            )
            .dx;

        expect(normalCustom4hDx, normalSystemDx);
        expect(normalCustomMagpieDx, normalSystemDx);
        expect(normalGoogleDx, normalSystemDx);
        expect(normalBiliDx, normalSystemDx);
        expect(addApiDx, normalSystemDx);
        expect(
          find.byKey(const ValueKey('img-tr-delete-custom:4h')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('img-tr-delete-custom:magpie')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('img-tr-delete-system')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('img-tr-delete-google')),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('img-tr-delete-bili')), findsNothing);

        // 2. Edit mode with custom sources: custom APIs show delete button,
        // built-ins do not, and ALL source titles stay flush on the same x.
        await tester.tap(find.byKey(const ValueKey('img-tr-edit-sources-btn')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('img-tr-delete-custom:4h')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('img-tr-delete-custom:magpie')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('img-tr-delete-system')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('img-tr-delete-google')),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('img-tr-delete-bili')), findsNothing);

        final editCustom4hDx = tester
            .getTopLeft(titleInRow('img-tr-source-custom:4h', '4h'))
            .dx;
        final editCustomMagpieDx = tester
            .getTopLeft(titleInRow('img-tr-source-custom:magpie', 'magpie'))
            .dx;
        final editSystemDx = tester
            .getTopLeft(titleInRow('img-tr-source-system', '本机系统翻译'))
            .dx;
        final editGoogleDx = tester
            .getTopLeft(titleInRow('img-tr-source-google', '谷歌翻译'))
            .dx;
        final editBiliDx = tester
            .getTopLeft(titleInRow('img-tr-source-bili', '哔哩哔哩 Index'))
            .dx;

        expect(editCustom4hDx, greaterThan(normalSystemDx));
        expect(editCustomMagpieDx, editCustom4hDx);
        expect(editSystemDx, editCustom4hDx);
        expect(editGoogleDx, editCustom4hDx);
        expect(editBiliDx, editCustom4hDx);

        // 3. Edit mode after deleting all custom sources: delete gutter collapses
        // and built-in titles return strictly to the non-edit leading x.
        await tester.tap(find.byKey(const ValueKey('img-tr-delete-custom:4h')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('img-tr-delete-custom:magpie')),
        );
        await tester.pumpAndSettle();

        expect(host.settings.value.customSources, isEmpty);
        final editNoCustomSystemDx = tester
            .getTopLeft(titleInRow('img-tr-source-system', '本机系统翻译'))
            .dx;
        final editNoCustomGoogleDx = tester
            .getTopLeft(titleInRow('img-tr-source-google', '谷歌翻译'))
            .dx;
        final editNoCustomBiliDx = tester
            .getTopLeft(titleInRow('img-tr-source-bili', '哔哩哔哩 Index'))
            .dx;
        expect(editNoCustomSystemDx, normalSystemDx);
        expect(editNoCustomGoogleDx, normalSystemDx);
        expect(editNoCustomBiliDx, normalSystemDx);
      },
    );
  });
}

class _BuiltinWithBiliTranslateHost extends FakeImageTranslateHost {
  _BuiltinWithBiliTranslateHost({super.initialSettings});

  @override
  Future<List<SourceMenuEntry>> listSources() async {
    final base = await super.listSources();
    final byId = <String, SourceMenuEntry>{
      for (final entry in base) entry.config.id: entry,
      'bili': const SourceMenuEntry(
        TranslateSourceConfig(
          id: 'bili',
          kind: TranslateSourceKind.biliIndex,
          displayName: 'Bilibili Index',
          builtin: true,
          cost: TranslateCostTier.free,
          model: 'Index-Translate-9B',
        ),
        SourcePageStatus.notYet,
      ),
    };
    return [
      for (final id in {...settings.value.sourceOrder, ...byId.keys})
        if (byId[id] case final entry?) entry,
    ];
  }
}

class _ThrowingTranslateHost extends FakeImageTranslateHost {
  @override
  Future<SourceTestResult> testSource(
    TranslateSourceDraft draft, {
    String? apiKey,
    String? existingSourceId,
  }) async {
    throw StateError('test-boom-503');
  }

  @override
  Future<TranslateSourceConfig> addCustomSource(
    TranslateSourceDraft draft, {
    required String apiKey,
  }) async {
    throw StateError('save-boom-keychain');
  }
}
