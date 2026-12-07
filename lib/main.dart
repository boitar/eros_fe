import 'dart:async';

import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/controller/auto_lock_controller.dart';
import 'package:eros_fe/common/controller/download_controller.dart';
import 'package:eros_fe/common/controller/log_controller.dart';
import 'package:eros_fe/common/controller/tag_trans_controller.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/debug/offline_sheets.dart';
import 'package:eros_fe/debug/offline_acceptance.dart';
import 'package:eros_fe/debug/offline_accessibility.dart';
import 'package:eros_fe/debug/offline_avatar.dart';
import 'package:eros_fe/debug/offline_downloads.dart';
import 'package:eros_fe/debug/offline_favorites.dart';
import 'package:eros_fe/debug/offline_glass.dart';
import 'package:eros_fe/debug/offline_grid_tags.dart';
import 'package:eros_fe/debug/offline_group_index.dart';
import 'package:eros_fe/debug/offline_haptics.dart';
import 'package:eros_fe/debug/offline_history.dart';
import 'package:eros_fe/debug/offline_sharing.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/translate/contract/host.dart';
import 'package:eros_fe/translate/service/image_translate_service.dart';
import 'package:eros_fe/translate/service/registration.dart';
import 'package:eros_fe/widget/appkit_glass.dart';
import 'package:eros_fe/widget/appkit_interaction.dart';
import 'package:eros_fe/widget/flutter_glass.dart';
import 'package:eros_fe/widget/macos_window_chrome.dart';
import 'package:eros_fe/widget/system_ui_overlay.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_windowmanager_plus/flutter_windowmanager_plus.dart';
import 'package:get/get.dart';
import 'package:logger/logger.dart';
import 'package:oktoast/oktoast.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'get_init.dart';
import 'widget/desktop.dart';

Future<void> main() async {
  // BindingBase.debugZoneErrorsAreFatal = true;
  // runZonedGuarded<Future<void>>(() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppKitGlassRuntime.initialize();
  await MacOSWindowChrome.initialize();
  await FlutterGlassRuntime.initialize();
  await initializeOfflineAcceptance();
  final dsn = await getSentryDsn();

  Get.lazyPut(() => LogService(), fenix: true);

  await Global.init();
  await initializeOfflineDownloads();
  initializeOfflineFavorites();
  await initializeOfflineSharing();
  await initializeOfflineHistory();
  await initializeOfflineGroupIndex();
  initializeOfflineAccessibility();
  await initializeOfflineHaptics();
  await initializeOfflineAvatar();
  await initializeOfflineGridTags();
  await initializeOfflineGlass();
  getinit();
  try {
    await registerImageTranslate();
  } catch (e, stack) {
    logger.e('registerImageTranslate failed', error: e, stackTrace: stack);
  }
  await probeOfflineHaptics();
  await Global.proxyInit();

  if (Get.find<EhSettingService>().debugMode || kDebugMode) {
    Logger.level = Level.debug;
    logger.t('Level.debug');
  } else {
    Logger.level = Level.error;
  }
  resetLogLevel();
  if (!offlineAcceptanceEnabled) {
    updateTagTranslate();
  }

  if (dsn != null && dsn.isNotEmpty) {
    await SentryFlutter.init(
      (SentryFlutterOptions options) {
        options
          ..dsn = dsn
          // ..debug = kDebugMode
          ..diagnosticLevel = SentryLevel.warning;
      },
      appRunner: () {
        runApp(const MyApp());
        scheduleOfflineSheetPreview();
      },
    );
  } else {
    runApp(const MyApp());
    scheduleOfflineSheetPreview();
  }

  if (GetPlatform.isDesktop) {
    doWhenWindowReady(() {
      const minSize = Size(400, 400);
      appWindow.minSize = minSize;
      // Wide enough for the sidebar, the list and a detail pane.
      appWindow.size = const Size(1280, 820);
      appWindow.alignment = Alignment.center;
      appWindow.title = L10n.current.app_title;
      appWindow.show();
    });

    // setWindowTitle(L10n.of(Get.context!).app_title);
  }
  // }, (Object error, StackTrace stackTrace) async {
  //   if (error is EhError && error.type == EhErrorType.image509) {
  //     debugPrint('EhErrorType.image509');
  //     return;
  //   }
  //   if (error is NetworkException) {
  //     debugPrint('NetworkException');
  //     return;
  //   }
  //   if (error is CancelException) {
  //     debugPrint('CancelException');
  //     return;
  //   }
  //
  //   debugPrint(
  //       'runZonedGuarded: Caught error in my root zone.\n$error\n$stackTrace');
  //
  //   if (!kDebugMode) {
  //     await Sentry.captureException(error, stackTrace: stackTrace);
  //   }
  // });
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  final _appKitModalObserver = AppKitModalObserver(root: true);
  final LocaleService localeService = Get.find();
  final ThemeService themeService = Get.find();
  final EhSettingService _ehSettingService = Get.find();
  final AutoLockController _autoLockController = Get.find();

  late final AppLifecycleListener _listener;
  late AppLifecycleState? _state;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _autoLockController.checkLock();

    _state = SchedulerBinding.instance.lifecycleState;
    _listener = AppLifecycleListener(
      onShow: () {
        _handleTransition('show');
        // Get.toNamed(EHRoutes.unlockPage);
        // _autoLockController.checkLock();
      },
      onResume: () async {
        _handleTransition('resume');

        await _autoLockController.checkLock();

        // resumed 时清除 FLAG_SECURE ,避免无法截屏
        FlutterWindowManagerPlus.clearFlags(
            FlutterWindowManagerPlus.FLAG_SECURE);

        if (context.mounted) {
          _ehSettingService.chkClipboardLink(context);
        }

        if (Get.isRegistered<DownloadController>()) {
          unawaited(
            Get.find<DownloadController>().resumeBackgroundSuspendedTasks(),
          );
        }
      },
      onHide: () {
        _handleTransition('hide');
        _autoLockController.paused();
      },
      onInactive: () {
        _handleTransition('inactive');
        // 添加 FLAG_SECURE
        _ehSettingService.applyBlurredInRecentTasks();
      },
      onPause: () => _handleTransition('pause'),
      onDetach: () => _handleTransition('detach'),
      onRestart: () => _handleTransition('restart'),
    );
  }

  void _handleTransition(String name) {
    logger.d('########################## main $name');
  }

  @override
  void dispose() {
    _appKitModalObserver.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _listener.dispose();
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    themeService.platformBrightness.value =
        View.of(context).platformDispatcher.platformBrightness;
    themeService.syncNativeAppearance();
  }

  @override
  void didHaveMemoryPressure() {
    if (Get.isRegistered<ImageTranslateHost>()) {
      final host = Get.find<ImageTranslateHost>();
      if (host is ImageTranslateService) {
        unawaited(host.modelAssets.onMemoryWarning());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget cupertinoApp() {
      return Obx(() {
        return GetCupertinoApp(
          debugShowCheckedModeBanner: false,
          onGenerateTitle: (BuildContext context) => L10n.of(context).app_title,
          navigatorObservers: [
            _appKitModalObserver,
            SentryNavigatorObserver(),
            FlutterSmartDialog.observer,
            MainNavigatorObserver(),
          ],
          // builder: kReleaseMode
          //     ? FlutterSmartDialog.init(
          //         styleBuilder: (child) => child,
          //       )
          //     : null,
          // builder: FlutterSmartDialog.init(
          //   styleBuilder: (child) {
          //     if (GetPlatform.isDesktop) {
          //       return Desktop(child: child);
          //     } else {
          //       return child;
          //     }
          //   },
          // ),
          builder: SystemUIOverlay.init(
            builder: FlutterSmartDialog.init(
              styleBuilder: (child) {
                if (PlatformCapabilities.uiKitGlass) {
                  return child;
                }
                final settings = Get.find<EhSettingService>();
                if (GetPlatform.isDesktop) {
                  return Obx(() => FlutterGlassRuntime.wrap(
                      Desktop(child: child),
                      enabled: settings.liquidGlass,
                      material: settings.glassMaterial));
                } else {
                  return Obx(() => FlutterGlassRuntime.wrap(child,
                      enabled: settings.liquidGlass,
                      material: settings.glassMaterial));
                }
              },
            ),
          ),

          getPages: AppPages.routes,
          defaultTransition: Transition.cupertino,
          initialRoute: EHRoutes.root,
          theme: themeService.themeData,
          locale: localeService.locale,
          enableLog: false,
          logWriterCallback: loggerGetx,
          supportedLocales: <Locale>[
            ...L10n.delegate.supportedLocales,
          ],
          localizationsDelegates: const [
            // 本地化的代理类
            L10n.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],

          localeResolutionCallback: (_, Iterable<Locale> supportedLocales) {
            final Locale locale = PlatformDispatcher.instance.locale;

            return localeService.locale ??
                supportedLocales.firstWhere(
                  (Locale sl) => sl.languageCode == locale.languageCode,
                  orElse: () => supportedLocales.first,
                );
          },
        );
      });
    }

    return OKToast(
      child: offlineGridTagsOverlay(offlineHapticsOverlay(cupertinoApp())),
    );
  }
}

Future<void> updateTagTranslate() async {
  await 10.seconds.delay();
  final EhSettingService ehSettingService = Get.find();
  final TagTransController tagTransController = Get.find();

  if (ehSettingService.tagTranslateDataUpdateMode ==
      TagTranslateDataUpdateMode.everyStartApp) {
    logger.t('updateTagTranslate everyStartApp');
    if (await tagTransController.checkUpdate()) {
      await tagTransController.updateDB();
    }
  }
}
