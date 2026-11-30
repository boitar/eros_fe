import 'dart:async';

import 'package:eros_fe/adaptive/adaptive_environment.dart';
import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/parser/dawn_reward_parser.dart';
import 'package:eros_fe/common/service/dawn_reward_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/image_limit_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/base/eh_models.dart';
import 'package:eros_fe/pages/image_view/view/view_widget.dart';
import 'package:eros_fe/widget/daily_reward_tile.dart';
import 'package:eros_fe/widget/eh_sheet.dart';
import 'package:eros_fe/widget/image_limit_sheet.dart';
import 'package:eros_fe/widget/image_limit_tile.dart';
import 'package:eros_fe/widget/top_banner_queue.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _StubSettings extends GetxService implements EhSettingService {
  final RxBool _autoClaimDawn = true.obs;
  final RxBool _pureDark = false.obs;

  @override
  bool get liquidGlass => false;

  @override
  bool get isPureDarkTheme => _pureDark.value;

  @override
  RxBool get pureDarkThemeObs => _pureDark;

  @override
  bool get autoClaimDawn => _autoClaimDawn.value;

  @override
  set autoClaimDawn(bool val) => _autoClaimDawn.value = val;

  @override
  RxBool get autoClaimDawnObs => _autoClaimDawn;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubUserController extends GetxController implements UserController {
  _StubUserController({bool loggedIn = true, String memberId = '10001'})
      : user = (loggedIn
                ? User(
                    username: 'tester',
                    memberId: memberId,
                    passHash: '0123456789abcdef0123456789abcdef',
                  )
                : const User())
            .obs;

  @override
  final Rx<User> user;

  @override
  bool get isLogin =>
      (user.value.memberId?.isNotEmpty ?? false) &&
      (user.value.passHash?.isNotEmpty ?? false);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MemoryQuotaStorage implements ImageLimitStorage {
  ImageLimitCacheEntry? entry;

  @override
  ImageLimitCacheEntry? read() => entry;

  @override
  Future<void> write(ImageLimitCacheEntry next) async => entry = next;

  @override
  Future<void> clear() async => entry = null;
}

class _MemoryDawnStorage implements DawnRewardStorage {
  Map<String, DawnAccountRecord> data = <String, DawnAccountRecord>{};

  @override
  Map<String, DawnAccountRecord> readAll() =>
      Map<String, DawnAccountRecord>.from(data);

  @override
  Future<void> writeAll(Map<String, DawnAccountRecord> records) async {
    data = Map<String, DawnAccountRecord>.from(records);
  }
}

class _MountCounterChild extends StatefulWidget {
  const _MountCounterChild({required this.onInit});

  final VoidCallback onInit;

  @override
  State<_MountCounterChild> createState() => _MountCounterChildState();
}

class _MountCounterChildState extends State<_MountCounterChild> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) {
    return Navigator(
      onGenerateRoute: (_) => CupertinoPageRoute<void>(
        builder: (_) => const Center(child: Text('nested-nav-root')),
      ),
    );
  }
}

Widget _wrapApp(
  Widget home, {
  AdaptiveEnvironmentSnapshot? env,
  EdgeInsets padding = EdgeInsets.zero,
  double textScale = 1.0,
}) {
  return CupertinoApp(
    locale: const Locale('zh', 'CN'),
    supportedLocales: L10n.delegate.supportedLocales,
    localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
      L10n.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    builder: (context, child) {
      Widget built = MediaQuery(
        data: MediaQuery.of(context).copyWith(
          padding: padding,
          viewPadding: padding,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: child!,
      );
      if (env != null) {
        built = AdaptiveEnvironmentScope(snapshot: env, child: built);
      }
      return built;
    },
    home: CupertinoPageScaffold(child: home),
  );
}

void main() {
  setUp(() {
    Get.testMode = true;
    Get.reset();
    Get.put<EhSettingService>(_StubSettings(), permanent: true);
    Get.put<ThemeService>(ThemeService(), permanent: true);
    Get.put<UserController>(_StubUserController(), permanent: true);
  });

  tearDown(() {
    PlatformCapabilities.debugHostPlatformOverride = null;
    Get.reset();
  });

  group('ImageLimitTile 6 states, account switch & sign-out visibility', () {
    testWidgets('hides completely when user is signed out', (tester) async {
      Get.replace<UserController>(_StubUserController(loggedIn: false));
      final svc = ImageLimitService(
        fetcher: ({bool refresh = false}) async =>
            const EhHome(currentLimit: 100, totLimit: 5000, resetCost: 200),
        storage: _MemoryQuotaStorage(),
      )..onInit();

      await tester.pumpWidget(
        _wrapApp(ImageLimitTile(service: svc, autoFetch: false)),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey<String>('image-limit-tile')), findsNothing);
    });

    testWidgets('renders all 6 states and auto-fetches on account switch while mounted',
        (tester) async {
      int fetchCount = 0;
      final userCtrl = Get.find<UserController>() as _StubUserController;
      final svc = ImageLimitService(
        fetcher: ({bool refresh = false}) async {
          fetchCount++;
          return const EhHome(
            currentLimit: 1200,
            totLimit: 5000,
            resetCost: 2400,
          );
        },
        storage: _MemoryQuotaStorage(),
      )..onInit();

      await tester.pumpWidget(
        _wrapApp(ImageLimitTile(service: svc, autoFetch: true)),
      );
      await tester.pumpAndSettle();
      expect(fetchCount, 1);
      expect(find.text('已用 1,200 / 5,000'), findsOneWidget);

      // Switching account while mounted triggers fresh fetch automatically.
      userCtrl.user.value = const User(
        username: 'tester2',
        memberId: '20002',
        passHash: 'fedcba9876543210fedcba9876543210',
      );
      await tester.pumpAndSettle();
      expect(fetchCount, 2);

      // Verify all visual states.
      svc.home.value = null;
      svc.isLoading.value = true;
      await tester.pump();
      expect(find.text('正在同步…'), findsOneWidget);
      expect(find.byType(QuotaMeter), findsNothing);

      svc.isLoading.value = false;
      svc.errorMessage.value = 'network error';
      await tester.pump();
      expect(find.text('同步失败 · 点按重试'), findsOneWidget);

      svc.home.value = const EhHome(
        currentLimit: 4200,
        totLimit: 5000,
        resetCost: 8400,
      );
      await tester.pump();
      expect(find.textContaining('接近上限'), findsOneWidget);
      expect(find.byType(QuotaMeter), findsOneWidget);

      svc.home.value = const EhHome(
        currentLimit: 5000,
        totLimit: 5000,
        resetCost: 10000,
      );
      await tester.pump();
      expect(find.textContaining('已用尽'), findsOneWidget);

      svc.home.value = const EhHome(
        ipBasedLimits: true,
        hdRestricted: false,
        highResolutionLimited: false,
        unlockCost: 20000,
      );
      await tester.pump();
      expect(find.text('按 IP 计算 · 当前不受限'), findsOneWidget);
      expect(find.byType(QuotaMeter), findsNothing);
      final ipFreeText = tester.widget<Text>(find.text('按 IP 计算 · 当前不受限'));
      expect(
        ipFreeText.style?.color?.toARGB32(),
        isNot(CupertinoColors.systemRed.color.toARGB32()),
      );

      svc.home.value = const EhHome(
        ipBasedLimits: true,
        hdRestricted: true,
        highResolutionLimited: true,
        unlockCost: 20000,
      );
      await tester.pump();
      expect(find.text('高清图受限'), findsOneWidget);
      expect(find.byType(QuotaMeter), findsNothing);
      final ipLockedText = tester.widget<Text>(find.text('高清图受限'));
      expect(
        ipLockedText.style?.color?.toARGB32(),
        CupertinoColors.systemRed.color.toARGB32(),
      );
    });
  });

  group('showImageLimitSheet browser reset, resume refresh, busy lock & Duo layout',
      () {
    testWidgets('launches external browser and refreshes when returning to foreground',
        (tester) async {
      String? launchedUrl;
      int fetchCalls = 0;
      final now = DateTime.utc(2026, 11, 29, 10, 0);
      final svc = ImageLimitService(
        fetcher: ({bool refresh = false}) async {
          fetchCalls++;
          return const EhHome(
            currentLimit: 5000,
            totLimit: 5000,
            resetCost: 10000,
          );
        },
        storage: _MemoryQuotaStorage(),
        clock: () => now,
      )..onInit();
      await svc.fetch();
      expect(fetchCalls, 1);

      await tester.pumpWidget(
        _wrapApp(
          Center(
            child: Builder(
              builder: (context) => CupertinoButton(
                child: const Text('open'),
                onPressed: () => showImageLimitSheet(
                  context,
                  service: svc,
                  urlLauncher: (url) async {
                    launchedUrl = url;
                    return true;
                  },
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      // Single close icon with 44pt hit area.
      final closeFinder = find.descendant(
        of: find.byType(EhSheetHeader),
        matching: find.byIcon(CupertinoIcons.xmark),
      );
      expect(closeFinder, findsOneWidget);
      expect(find.text('—'), findsNWidgets(2));
      expect(find.text('在网页中重置'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('image-limit-browser-reset-button')),
      );
      await tester.pumpAndSettle();
      expect(launchedUrl, kEhHomePageUrl);

      // Simulate returning from browser -> triggers refresh automatically.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(fetchCalls, 2);
    });

    testWidgets('locks barrier, back route, close button & drag while submitting',
        (tester) async {
      final resetCompleter = Completer<void>();
      bool postFinished = false;
      bool reloaded = false;
      final now = DateTime.utc(2026, 11, 29, 10, 0);

      final svc = ImageLimitService(
        fetcher: ({bool refresh = false}) async => postFinished
            ? const EhHome(currentLimit: 0, totLimit: 5000, resetCost: 0)
            : const EhHome(
                currentLimit: 5000,
                totLimit: 5000,
                resetCost: 10000,
              ),
        resetter: (_) async {
          await resetCompleter.future;
          postFinished = true;
        },
        storage: _MemoryQuotaStorage(),
        clock: () => now,
      )..onInit();
      await svc.fetch();

      await tester.pumpWidget(
        _wrapApp(
          Center(
            child: Builder(
              builder: (context) => CupertinoButton(
                child: const Text('open'),
                onPressed: () => showImageLimitSheet(
                  context,
                  service: svc,
                  reloadSer: 3,
                  onReloadAfterReset: () => reloaded = true,
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey<String>('image-limit-direct-reset-button')),
      );
      await tester.pump();
      expect(svc.phase.value, ImageLimitResetPhase.submitting);

      // Barrier tap, back pop, close button tap, and downward drag MUST NOT dismiss.
      await tester.tapAt(const Offset(5, 5));
      await tester.binding.handlePopRoute();
      await tester.tap(find.byIcon(CupertinoIcons.xmark));
      await tester.fling(
        find.byType(EhSheetHeader),
        const Offset(0, 200),
        1000,
      );
      await tester.pump();
      expect(find.byType(EhSheetSurface), findsOneWidget);

      resetCompleter.complete();
      await tester.pumpAndSettle();

      expect(svc.phase.value, ImageLimitResetPhase.done);
      expect(reloaded, isTrue);
      expect(find.text('额度已重置，正在重新载入本页'), findsOneWidget);
      expect(find.text('返回阅读'), findsOneWidget);
    });

    testWidgets('IP-based unrestricted sheet shows neutral copy, optional 24h unlock note, no GP/Credits dashes, and View in Browser button',
        (tester) async {
      String? launchedUrl;
      final svc = ImageLimitService(
        fetcher: ({bool refresh = false}) async => const EhHome(
          ipBasedLimits: true,
          hdRestricted: false,
          highResolutionLimited: false,
          unlockCost: 20000,
        ),
        storage: _MemoryQuotaStorage(),
        clock: () => DateTime.utc(2026, 11, 29, 10, 0),
      )..onInit();
      addTearDown(svc.onClose);
      await svc.fetch();

      await tester.pumpWidget(
        _wrapApp(
          Center(
            child: Builder(
              builder: (context) => CupertinoButton(
                child: const Text('open'),
                onPressed: () => showImageLimitSheet(
                  context,
                  service: svc,
                  urlLauncher: (url) async {
                    launchedUrl = url;
                    return true;
                  },
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('按 IP 计算 · 当前不受限'), findsOneWidget);
      expect(
        find.text('你的额度按网络 IP 计算，同一 IP 的其他用户也会共用。当前没有限制。'),
        findsOneWidget,
      );
      expect(
        find.text('可花费 20,000 GP 解锁 24 小时账户额度（清除 Cookie 后失效）'),
        findsOneWidget,
      );
      expect(find.text('在网页中查看'), findsOneWidget);
      expect(find.text('在网页中重置'), findsNothing);
      expect(find.text('GP 余额'), findsNothing);
      expect(find.text('Credits 余额'), findsNothing);
      expect(find.byType(QuotaMeter), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey<String>('image-limit-browser-view-button')),
      );
      await tester.pump();
      expect(launchedUrl, kEhHomePageUrl);
    });

    testWidgets('IP-based restricted sheet shows red warning, 1280x explanation, hides empty GP/Credits rows, and Unlock in Browser button',
        (tester) async {
      String? launchedUrl;
      final svc = ImageLimitService(
        fetcher: ({bool refresh = false}) async => const EhHome(
          ipBasedLimits: true,
          hdRestricted: true,
          highResolutionLimited: true,
          unlockCost: 20000,
        ),
        storage: _MemoryQuotaStorage(),
        clock: () => DateTime.utc(2026, 11, 29, 10, 0),
      )..onInit();
      addTearDown(svc.onClose);
      await svc.fetch();

      await tester.pumpWidget(
        _wrapApp(
          Center(
            child: Builder(
              builder: (context) => CupertinoButton(
                child: const Text('open'),
                onPressed: () => showImageLimitSheet(
                  context,
                  service: svc,
                  urlLauncher: (url) async {
                    launchedUrl = url;
                    return true;
                  },
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('高清图受限'), findsOneWidget);
      expect(
        find.text('当前 IP 只能看标清图（1280x），会随时间恢复；也可花 20,000 GP 解锁 24 小时账户额度。'),
        findsOneWidget,
      );
      expect(find.text('解锁费用'), findsOneWidget);
      expect(find.text('20,000 GP'), findsOneWidget);
      expect(find.text('GP 余额'), findsNothing);
      expect(find.text('Credits 余额'), findsNothing);
      expect(find.text('在网页中解锁'), findsOneWidget);
      expect(find.text('在网页中重置'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey<String>('image-limit-browser-reset-button')),
      );
      await tester.pump();
      expect(launchedUrl, kEhHomePageUrl);
    });

    testWidgets('Duo inner landscape fallback without reservedRegions anchors to right half <= 367pt',
        (tester) async {
      PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(951, 744);
      addTearDown(tester.view.reset);

      // No reservedRegions and duoVerticalBar == false -> fallback still keeps right pane.
      const fallbackEnv = AdaptiveEnvironmentSnapshot(
        size: Size(951, 744),
      );

      final svc = ImageLimitService(
        fetcher: ({bool refresh = false}) async =>
            const EhHome(currentLimit: 1200, totLimit: 5000, resetCost: 2400),
        storage: _MemoryQuotaStorage(),
        clock: () => DateTime.utc(2026, 11, 29, 10, 0),
      )..onInit();
      await svc.fetch();

      await tester.pumpWidget(
        _wrapApp(
          Center(
            child: Builder(
              builder: (context) => CupertinoButton(
                child: const Text('open'),
                onPressed: () => showImageLimitSheet(context, service: svc),
              ),
            ),
          ),
          env: fallbackEnv,
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final rect = tester.getRect(find.byType(EhSheetSurface));
      expect(rect.left, greaterThanOrEqualTo(951 / 2 + 12));
      expect(rect.width, lessThanOrEqualTo(EhSheetTokens.duoInnerMaxWidth));
      expect(rect.bottom, lessThanOrEqualTo(744 - EhSheetTokens.inset));
    });

    testWidgets('Duo outer screen honors native 84pt vertical bar even when MediaQuery padding is zero',
        (tester) async {
      PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(466, 678);
      addTearDown(tester.view.reset);

      const duoOuterEnv = AdaptiveEnvironmentSnapshot(
        size: Size(466, 678),
        safeArea: EdgeInsets.only(right: 84),
        systemBarEdge: 'right',
        duoVerticalBar: true,
        nativeSupported: true,
      );

      final svc = ImageLimitService(
        fetcher: ({bool refresh = false}) async =>
            const EhHome(currentLimit: 1200, totLimit: 5000, resetCost: 2400),
        storage: _MemoryQuotaStorage(),
        clock: () => DateTime.utc(2026, 11, 29, 10, 0),
      )..onInit();
      await svc.fetch();

      await tester.pumpWidget(
        _wrapApp(
          Center(
            child: Builder(
              builder: (context) => CupertinoButton(
                child: const Text('open'),
                onPressed: () => showImageLimitSheet(context, service: svc),
              ),
            ),
          ),
          env: duoOuterEnv,
          // Deliberately zero MediaQuery padding to verify native safeArea fallback!
          padding: EdgeInsets.zero,
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final rect = tester.getRect(find.byType(EhSheetSurface));
      expect(rect.right, lessThanOrEqualTo(466 - 84 - 8));
      expect(rect.left, greaterThanOrEqualTo(8));
    });

    testWidgets('iPad landscape stays centered and does NOT trigger Duo right-pane fallback',
        (tester) async {
      PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1180, 820);
      addTearDown(tester.view.reset);

      final svc = ImageLimitService(
        fetcher: ({bool refresh = false}) async =>
            const EhHome(currentLimit: 1200, totLimit: 5000, resetCost: 2400),
        storage: _MemoryQuotaStorage(),
        clock: () => DateTime.utc(2026, 11, 29, 10, 0),
      )..onInit();
      await svc.fetch();

      await tester.pumpWidget(
        _wrapApp(
          Center(
            child: Builder(
              builder: (context) => CupertinoButton(
                child: const Text('open'),
                onPressed: () => showImageLimitSheet(context, service: svc),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final rect = tester.getRect(find.byType(EhSheetSurface));
      // Centered horizontally on iPad landscape.
      expect(rect.center.dx, closeTo(1180 / 2, 2));
    });

    testWidgets('guest opening sheet from Reader 509 still sees caption and browser reset button',
        (tester) async {
      Get.replace<UserController>(_StubUserController(loggedIn: false));
      final svc = ImageLimitService(
        fetcher: ({bool refresh = false}) async => null,
        storage: _MemoryQuotaStorage(),
        memberIdProvider: () => '',
      )..onInit();

      await tester.pumpWidget(
        _wrapApp(
          Center(
            child: Builder(
              builder: (context) => CupertinoButton(
                child: const Text('open'),
                onPressed: () => showImageLimitSheet(context, service: svc),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('image-limit-browser-reset-button')),
        findsOneWidget,
      );
      expect(find.text('在网页中重置'), findsOneWidget);
      expect(
        find.text(L10n.of(tester.element(find.text('在网页中重置'))).image_limits_sheet_caption),
        findsOneWidget,
      );
    });

    testWidgets('browser launch still refreshes quota on resume even if sheet unmounts before launcher completes',
        (tester) async {
      final launchCompleter = Completer<bool>();
      int fetchCount = 0;
      final svc = ImageLimitService(
        fetcher: ({bool refresh = false}) async {
          fetchCount++;
          if (fetchCount == 1) {
            return const EhHome(
              currentLimit: 1200,
              totLimit: 5000,
              resetCost: 2400,
            );
          }
          return const EhHome(
            currentLimit: 0,
            totLimit: 5000,
            resetCost: 0,
          );
        },
        storage: _MemoryQuotaStorage(),
        clock: () => DateTime.utc(2026, 11, 29, 10, 0),
      )..onInit();
      addTearDown(svc.onClose);
      await svc.fetch();
      expect(fetchCount, 1);

      await tester.pumpWidget(
        _wrapApp(
          Center(
            child: Builder(
              builder: (context) => CupertinoButton(
                child: const Text('open'),
                onPressed: () => showImageLimitSheet(
                  context,
                  service: svc,
                  urlLauncher: (_) => launchCompleter.future,
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey<String>('image-limit-browser-reset-button')),
      );
      await tester.pump();

      // Unmount the sheet (e.g., Duo fold/recreate) BEFORE urlLauncher resolves.
      await tester.pumpWidget(const SizedBox.shrink());
      expect(svc.pendingBrowserReturnRefresh, isFalse);

      // Now urlLauncher completes -> service flag MUST still be persisted!
      launchCompleter.complete(true);
      await tester.pump();
      expect(svc.pendingBrowserReturnRefresh, isTrue);

      // App returns from external browser even with sheet unmounted -> service
      // lifecycle observer MUST trigger a fresh fetch immediately!
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(fetchCount, 2);
      expect(svc.pendingBrowserReturnRefresh, isFalse);
      expect(svc.home.value?.currentLimit, 0);
    });

    testWidgets('resumed arriving BEFORE urlLauncher Future completes still triggers immediate refresh on success (and skips on failure)',
        (tester) async {
      final launchCompleter = Completer<bool>();
      int fetchCount = 0;
      final svc = ImageLimitService(
        fetcher: ({bool refresh = false}) async {
          fetchCount++;
          return fetchCount == 1
              ? const EhHome(
                  currentLimit: 3200,
                  totLimit: 5000,
                  resetCost: 6400,
                )
              : const EhHome(currentLimit: 0, totLimit: 5000, resetCost: 0);
        },
        storage: _MemoryQuotaStorage(),
        clock: () => DateTime.utc(2026, 11, 29, 10, 0),
      )..onInit();
      addTearDown(svc.onClose);
      await svc.fetch();
      expect(fetchCount, 1);

      await tester.pumpWidget(
        _wrapApp(
          Center(
            child: Builder(
              builder: (context) => CupertinoButton(
                child: const Text('open'),
                onPressed: () => showImageLimitSheet(
                  context,
                  service: svc,
                  urlLauncher: (_) => launchCompleter.future,
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey<String>('image-limit-browser-reset-button')),
      );
      await tester.pump();

      // AppLifecycleState.resumed arrives BEFORE urlLauncher resolves!
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(fetchCount, 1);

      // Once urlLauncher confirms success, refresh fires immediately.
      launchCompleter.complete(true);
      await tester.pump();
      expect(fetchCount, 2);
      expect(svc.pendingBrowserReturnRefresh, isFalse);
      expect(svc.home.value?.currentLimit, 0);

      // Launch failure after an early resume must NOT trigger a spurious fetch.
      final failedToken = svc.beginBrowserResetLaunch();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      svc.finishBrowserResetLaunch(failedToken, launched: false);
      await tester.pump();
      expect(fetchCount, 2);
      expect(svc.pendingBrowserReturnRefresh, isFalse);

      // Concurrent double-tap: resumed arrives while BOTH launches are pending,
      // launch #1 fails, launch #2 succeeds -> launch #1's failure MUST NOT
      // clear launch #2's early-resume refresh!
      final t1 = svc.beginBrowserResetLaunch();
      final t2 = svc.beginBrowserResetLaunch();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      svc.finishBrowserResetLaunch(t1, launched: false);
      await tester.pump();
      expect(fetchCount, 2);
      svc.finishBrowserResetLaunch(t2, launched: true);
      await tester.pump();
      expect(fetchCount, 3);
      expect(svc.pendingBrowserReturnRefresh, isFalse);

      // Out-of-order two successful launches: A starts, resumed arrives, B
      // starts and finishes first (arming pendingBrowserReturnRefresh for B),
      // then A finishes and triggers immediate refresh — A MUST NOT clear B's
      // armed flag so returning from B still refreshes!
      final tokenA = svc.beginBrowserResetLaunch();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final tokenB = svc.beginBrowserResetLaunch();
      svc.finishBrowserResetLaunch(tokenB, launched: true);
      expect(svc.pendingBrowserReturnRefresh, isTrue);
      svc.finishBrowserResetLaunch(tokenA, launched: true);
      await tester.pump();
      expect(fetchCount, 4);
      expect(svc.pendingBrowserReturnRefresh, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(fetchCount, 5);
      expect(svc.pendingBrowserReturnRefresh, isFalse);

      // Account switch via real UserController.user mutation while a launch is
      // in-flight: stale completion from old account MUST NOT arm refresh or
      // refresh the new account.
      final staleToken = svc.beginBrowserResetLaunch();
      final userCtrl = Get.find<UserController>();
      userCtrl.user(const User(memberId: '20002', passHash: 'hash_new'));
      await tester.pump();
      svc.finishBrowserResetLaunch(staleToken, launched: true);
      await tester.pump();
      expect(svc.pendingBrowserReturnRefresh, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(fetchCount, 5);
    });

    testWidgets('EhSheetHeader keeps close button semantics separate from title text on iOS mobile gesture path',
        (tester) async {
      PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => PlatformCapabilities.debugHostPlatformOverride = null);
      final semanticsHandle = tester.ensureSemantics();
      try {
        final svc = ImageLimitService(
          fetcher: ({bool refresh = false}) async =>
              const EhHome(currentLimit: 100, totLimit: 5000, resetCost: 200),
          storage: _MemoryQuotaStorage(),
          clock: () => DateTime.utc(2026, 11, 29, 10, 0),
        )..onInit();
        addTearDown(svc.onClose);
        await svc.fetch();

        await tester.pumpWidget(
          _wrapApp(
            Center(
              child: Builder(
                builder: (context) => CupertinoButton(
                  child: const Text('open'),
                  onPressed: () => showImageLimitSheet(context, service: svc),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        // Tapping by the close button's semantics label inside EhSheetHeader MUST
        // dismiss the sheet and stay isolated from the header title/subtitle.
        final closeFinder = find.descendant(
          of: find.byType(EhSheetHeader),
          matching: find.bySemanticsLabel('关闭'),
        );
        expect(closeFinder, findsOneWidget);
        expect(tester.getSemantics(closeFinder).label, '关闭');
        expect(tester.getRect(closeFinder).width, lessThanOrEqualTo(52));
        await tester.tap(closeFinder);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('image-limit-sheet')),
          findsNothing,
        );
      } finally {
        semanticsHandle.dispose();
      }
    });
  });

  group('ViewErr509', () {
    testWidgets('renders without overflow in short viewport with 2x text scale',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 240);
      addTearDown(tester.view.reset);

      bool reloaded = false;
      bool openedSheet = false;

      await tester.pumpWidget(
        _wrapApp(
          ColoredBox(
            color: CupertinoColors.black,
            child: ViewErr509(
              ser: 5,
              onReload: () => reloaded = true,
              onOpenQuotaSheet: () => openedSheet = true,
            ),
          ),
          textScale: 2.0,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('图片额度已用完'), findsOneWidget);
      expect(find.text('509'), findsNothing);

      await tester.ensureVisible(
        find.byKey(const ValueKey<String>('view-err-509-reload')),
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('view-err-509-reload')),
      );
      expect(reloaded, isTrue);

      await tester.ensureVisible(
        find.byKey(const ValueKey<String>('view-err-509-reset')),
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('view-err-509-reset')),
      );
      expect(openedSheet, isTrue);
    });
  });

  group('DailyRewardTile & TopBannerQueue stability', () {
    testWidgets('DailyRewardTile displays all 4 states including elsewhere wording',
        (tester) async {
      final now = DateTime.utc(2026, 11, 29, 2, 0);
      final settings = Get.find<EhSettingService>() as _StubSettings;
      final dawnSvc = DawnRewardService(
        newsFetcher: () async => '',
        sessionVerifier: () async => true,
        storage: _MemoryDawnStorage(),
        clock: () => now,
        memberIdProvider: () => '10001',
        enabledProvider: () => settings.autoClaimDawn,
      )..onInit();

      await tester.pumpWidget(
        _wrapApp(
          DailyRewardTile(service: dawnSvc, settingService: settings),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('每日登录奖励'), findsOneWidget);
      expect(find.textContaining('点按立即检查'), findsOneWidget);

      dawnSvc.currentRecord.value = DawnAccountRecord(
        utcDay: formatDawnUtcDay(now),
        claimedElsewhere: false,
        claimedAt: now,
        reward: const DawnReward(exp: 20, credits: 500),
      );
      await tester.pump();
      expect(find.textContaining('已领取'), findsOneWidget);
      expect(find.textContaining('+20 EXP · +500 Credits'), findsOneWidget);

      dawnSvc.currentRecord.value = DawnAccountRecord(
        utcDay: formatDawnUtcDay(now),
        claimedElsewhere: true,
        claimedAt: now,
      );
      await tester.pump();
      expect(find.text('今天已签'), findsOneWidget);
      expect(find.text('今天已在别处领取'), findsNothing);

      await tester.tap(find.byKey(const ValueKey<String>('daily-reward-switch')));
      await tester.pump();
      expect(settings.autoClaimDawn, isFalse);
      expect(find.text('已关闭'), findsOneWidget);
    });

    testWidgets('TopBannerOverlayHost never remounts child navigation tree and completes mid-exit on dispose',
        (tester) async {
      final queue = TopBannerQueue();
      int childInitCount = 0;

      await tester.pumpWidget(
        _wrapApp(
          TopBannerOverlayHost(
            queue: queue,
            animationDuration: const Duration(milliseconds: 200),
            child: _MountCounterChild(onInit: () => childInitCount++),
          ),
        ),
      );
      expect(childInitCount, 1);

      queue.enqueueDawnReward(
        const DawnReward(exp: 20, credits: 500),
        duration: const Duration(seconds: 4),
        id: 'dawn-1',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Showing banner must NOT remount child!
      expect(childInitCount, 1);
      expect(
        find.byKey(const ValueKey<String>('dawn-reward-top-banner')),
        findsOneWidget,
      );
      expect(find.byIcon(CupertinoIcons.xmark), findsNothing);

      // Start dismissing, then dispose host mid-exit animation.
      await tester.tap(
        find.byKey(const ValueKey<String>('dawn-reward-top-banner')),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpWidget(const SizedBox.shrink());

      // Mid-exit disposal MUST have completed the active item in the queue so
      // remounting does not replay the dismissed banner.
      expect(queue.active.value, isNull);
    });

    testWidgets('queued second banner does NOT fire onShown while host is disposed mid-exit',
        (tester) async {
      final queue = TopBannerQueue();
      int secondShownCount = 0;

      await tester.pumpWidget(
        _wrapApp(
          TopBannerOverlayHost(
            queue: queue,
            animationDuration: const Duration(milliseconds: 200),
            child: const SizedBox.expand(),
          ),
        ),
      );

      queue.enqueue(
        TopBannerItem(
          id: 'banner-1',
          duration: const Duration(seconds: 4),
          builder: (context, dismiss) => GestureDetector(
            key: const ValueKey<String>('banner-1-tap'),
            onTap: () => dismiss(userDismissed: true),
            child: const Text('Banner 1'),
          ),
        ),
      );
      queue.enqueue(
        TopBannerItem(
          id: 'banner-2',
          duration: const Duration(seconds: 4),
          onShown: () => secondShownCount++,
          builder: (context, dismiss) => const Text('Banner 2'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      // Dismiss banner-1 and unmount host mid-exit.
      await tester.tap(find.byKey(const ValueKey<String>('banner-1-tap')));
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pumpWidget(const SizedBox.shrink());

      // banner-2 is promoted to active, but onShown MUST NOT fire without a mounted host!
      expect(queue.active.value?.id, 'banner-2');
      expect(secondShownCount, 0);

      // Remount host -> NOW banner-2 actually renders and fires onShown once.
      await tester.pumpWidget(
        _wrapApp(
          TopBannerOverlayHost(
            queue: queue,
            animationDuration: const Duration(milliseconds: 50),
            child: const SizedBox.expand(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('Banner 2'), findsOneWidget);
      expect(secondShownCount, 1);
    });

    testWidgets('onShown does NOT fire if host is unmounted before banner frame renders',
        (tester) async {
      final queue = TopBannerQueue();
      int shownCount = 0;

      await tester.pumpWidget(
        _wrapApp(
          TopBannerOverlayHost(
            queue: queue,
            animationDuration: const Duration(milliseconds: 50),
            child: const SizedBox.expand(),
          ),
        ),
      );

      // Enqueue banner, then immediately unmount host BEFORE pumping the
      // banner's build frame.
      queue.enqueue(
        TopBannerItem(
          id: 'banner-preframe',
          duration: const Duration(seconds: 4),
          onShown: () => shownCount++,
          builder: (context, dismiss) => const Text('Preframe Banner'),
        ),
      );
      await tester.pumpWidget(const SizedBox.shrink());

      expect(shownCount, 0);
      expect(queue.active.value?.id, 'banner-preframe');

      // Mount a fresh host -> banner renders on frame -> onShown fires once.
      await tester.pumpWidget(
        _wrapApp(
          TopBannerOverlayHost(
            queue: queue,
            animationDuration: const Duration(milliseconds: 50),
            child: const SizedBox.expand(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Preframe Banner'), findsOneWidget);
      expect(shownCount, 1);
    });
  });
}
