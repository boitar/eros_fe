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
  });
}

class _ThrowingTranslateHost extends FakeImageTranslateHost {
  @override
  Future<SourceTestResult> testSource(
    TranslateSourceDraft draft, {
    String? apiKey,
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
