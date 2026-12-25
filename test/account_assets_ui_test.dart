import 'dart:async';

import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/controller/tag_trans_controller.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/parser/dawn_reward_parser.dart';
import 'package:eros_fe/common/service/account_assets_service.dart';
import 'package:eros_fe/common/service/auth_session_service.dart';
import 'package:eros_fe/common/service/dawn_reward_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/fav_rule_service.dart';
import 'package:eros_fe/common/service/image_limit_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/models/fav_rule.dart';
import 'package:eros_fe/pages/setting/account_session_page.dart';
import 'package:eros_fe/pages/setting/eh_setting_page.dart';
import 'package:eros_fe/pages/tab/controller/setting_controller.dart';
import 'package:eros_fe/pages/tab/view/setting_page.dart';
import 'package:eros_fe/widget/account_assets_strip.dart';
import 'package:eros_fe/widget/daily_reward_badge.dart';
import 'package:eros_fe/widget/daily_reward_tile.dart';
import 'package:eros_fe/widget/image_limit_sheet.dart';
import 'package:eros_fe/widget/image_limit_tile.dart';
import 'package:eros_fe/widget/top_banner_queue.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubSettings extends GetxService implements EhSettingService {
  final RxBool _liquidGlass = false.obs;
  final RxBool _autoClaimDawn = true.obs;
  final RxBool _pureDark = false.obs;
  final RxBool _isSiteEx = false.obs;
  final RxBool _isSafeMode = false.obs;
  final RxBool _isClipboardLink = false.obs;
  final Rx<ListModeEnum> _listMode = ListModeEnum.list.obs;
  final Rx<ViewMode> _viewMode = ViewMode.leftToRight.obs;
  final RxBool _linkRedirect = false.obs;
  final RxBool _redirectThumbLink = false.obs;
  final RxBool _autoSelectProfile = false.obs;

  @override
  bool get liquidGlass => _liquidGlass.value;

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
  RxBool get isSiteEx => _isSiteEx;

  @override
  RxBool get isSafeMode => _isSafeMode;

  @override
  RxBool get isClipboardLink => _isClipboardLink;

  @override
  RxBool isFavLongTap = false.obs;

  @override
  Rx<ListModeEnum> get listMode => _listMode;

  @override
  Rx<ViewMode> get viewMode => _viewMode;

  @override
  bool get linkRedirect => _linkRedirect.value;

  @override
  set linkRedirect(bool val) => _linkRedirect.value = val;

  @override
  bool get redirectThumbLink => _redirectThumbLink.value;

  @override
  set redirectThumbLink(bool val) => _redirectThumbLink.value = val;

  @override
  bool get autoSelectProfile => _autoSelectProfile.value;

  @override
  set autoSelectProfile(bool val) => _autoSelectProfile.value = val;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubUserController extends GetxController implements UserController {
  _StubUserController({
    bool loggedIn = true,
    String memberId = '10001',
    String nickName = 'bobin5',
  }) : user = (loggedIn
               ? User(
                   username: nickName,
                   nickName: nickName,
                   memberId: memberId,
                   passHash: '0123456789abcdef0123456789abcdef',
                   igneous: 'a1b2c3d4e5f60718',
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

class _StubFavRuleService extends GetxService implements FavRuleService {
  final Rx<FavRuleConfig> _config = const FavRuleConfig().obs;

  @override
  FavRuleConfig get config => _config.value;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubTagTransController extends GetxController
    implements TagTransController {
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

class _MemoryAssetsStorage implements AccountAssetsStorage {
  AccountAssetsCacheEntry? entry;

  @override
  AccountAssetsCacheEntry? read() => entry;

  @override
  Future<void> write(AccountAssetsCacheEntry next) async => entry = next;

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

const String _kDawnClaimHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div id="eventpane">
    <p>It is the dawn of a new day!</p>
    <p>You gain 30 EXP, 372 Credits!</p>
  </div>
  <div id="newsouter"></div>
</body>
</html>
''';

const String _kExchangeSampleHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <div>Available: 32,480 Credits</div>
    <div>Available: 148 kGP</div>
  </div>
</body>
</html>
''';

const String _kHathSampleHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <p>You currently have <strong>124</strong> Hath.</p>
  </div>
</body>
</html>
''';

Widget _wrapApp(
  Widget home, {
  Locale locale = const Locale('zh', 'CN'),
  Brightness brightness = Brightness.light,
  double textScale = 1.0,
}) {
  return CupertinoApp(
    locale: locale,
    theme: CupertinoThemeData(brightness: brightness),
    supportedLocales: L10n.delegate.supportedLocales,
    localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
      L10n.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
        disableAnimations: true,
      ),
      child: child!,
    ),
    home: CupertinoPageScaffold(child: home),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    Global.packageInfo = PackageInfo(
      appName: 'Eros-FE',
      packageName: 'cn.honjow.fehv',
      version: '1.11.2',
      buildNumber: '571',
    );
    Get.testMode = true;
    Get.reset();
    Get.put<EhSettingService>(_StubSettings(), permanent: true);
    Get.put<ThemeService>(ThemeService(), permanent: true);
    Get.put<UserController>(_StubUserController(), permanent: true);
    Get.put<AuthSessionService>(
      AuthSessionService(traceProbe: () async => null),
      permanent: true,
    );
  });

  tearDown(() {
    PlatformCapabilities.debugHostPlatformOverride = null;
    Get.reset();
  });

  group('AccountAssetsStrip 5 states & accessibility', () {
    testWidgets('renders normal, large compact + full semantics, skeleton, partial failure, and stale cache fallback without overflow on 382pt @ 2x textScale', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(382, 700);
      addTearDown(tester.view.reset);

      DateTime now = DateTime.utc(2026, 11, 30, 10, 12, 0);
      int refreshTaps = 0;

      final assetsSvc = AccountAssetsService(
        exchangeFetcher: () async => _kExchangeSampleHtml,
        hathFetcher: () async => _kHathSampleHtml,
        storage: _MemoryAssetsStorage(),
        clock: () => now,
        memberIdProvider: () => '10001',
      )..onInit();
      addTearDown(assetsSvc.onClose);

      final limitSvc = ImageLimitService(
        fetcher: ({bool refresh = false}) async =>
            const EhHome(currentLimit: 100, totLimit: 5000, resetCost: 200),
        storage: _MemoryQuotaStorage(),
        clock: () => now,
        memberIdProvider: () => '10001',
      )..onInit();
      addTearDown(limitSvc.onClose);

      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrapApp(
            Column(
              children: <Widget>[
                AccountAssetsSectionHeader(
                  assetsService: assetsSvc,
                  imageLimitService: limitSvc,
                  onRefresh: () => refreshTaps++,
                ),
                AccountAssetsStrip(service: assetsSvc),
              ],
            ),
            textScale: 2.0,
          ),
        );

        // Verify 44×44pt refresh button hit area.
        final refreshRect = tester.getRect(
          find.byKey(const ValueKey<String>('account-assets-refresh-button')),
        );
        expect(refreshRect.width, greaterThanOrEqualTo(44));
        expect(refreshRect.height, greaterThanOrEqualTo(44));

        // 1) Loading skeleton state.
        assetsSvc.isLoadingExchange.value = true;
        assetsSvc.isLoadingHath.value = true;
        assetsSvc.isLoading.value = true;
        await tester.pump();
        expect(
          find.byKey(const ValueKey<String>('account-assets-skeleton-gp')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('account-assets-skeleton-credits')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('account-assets-skeleton-hath')),
          findsOneWidget,
        );
        expect(find.text('正在同步…'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 2) Normal state.
        assetsSvc.isLoadingExchange.value = false;
        assetsSvc.isLoadingHath.value = false;
        assetsSvc.isLoading.value = false;
        assetsSvc.assets.value = EhAccountAssets(
          gpBalance: 148000,
          creditsBalance: 32480,
          hathBalance: 124,
          syncedAt: now,
        );
        await tester.pump();
        expect(find.text('148,000'), findsOneWidget);
        expect(find.text('148 kGP'), findsOneWidget);
        expect(find.text('32,480'), findsOneWidget);
        expect(find.text('124'), findsOneWidget);
        expect(find.text('可用'), findsNWidgets(2));
        expect(find.text('刚刚更新'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey<String>('account-assets-refresh-button')),
        );
        expect(refreshTaps, 1);

        // 3) Large numbers compact display with full exact accessibility value.
        assetsSvc.assets.value = EhAccountAssets(
          gpBalance: 12480000,
          creditsBalance: 985420,
          hathBalance: 1842,
          syncedAt: now,
        );
        await tester.pump();
        expect(find.text('12.48M'), findsOneWidget);
        expect(find.text('12,480 kGP'), findsOneWidget);
        expect(find.text('985,420'), findsOneWidget);
        expect(find.text('1,842'), findsOneWidget);
        expect(
          tester
              .getSemantics(
                find.byKey(const ValueKey<String>('account-assets-cell-gp')),
              )
              .label,
          contains('12,480,000'),
        );
        expect(tester.takeException(), isNull);

        // 4) Partial failure: Hath fails, GP/Credits stay populated.
        assetsSvc.assets.value = EhAccountAssets(
          gpBalance: 148000,
          creditsBalance: 32480,
          hathBalance: null,
          syncedAt: now,
        );
        assetsSvc.hathFailed.value = true;
        assetsSvc.exchangeFailed.value = false;
        await tester.pump();
        expect(find.text('148,000'), findsOneWidget);
        expect(find.text('32,480'), findsOneWidget);
        expect(find.text('—'), findsOneWidget);
        expect(find.text('暂未获取'), findsOneWidget);
        expect(find.text('部分更新'), findsOneWidget);

        // 5) Offline stale cache fallback.
        assetsSvc.assets.value = EhAccountAssets(
          gpBalance: 148000,
          creditsBalance: 32480,
          hathBalance: 124,
          syncedAt: now.subtract(const Duration(minutes: 12)),
        );
        assetsSvc.exchangeFailed.value = true;
        assetsSvc.hathFailed.value = true;
        assetsSvc.exchangeFromCache.value = true;
        assetsSvc.hathFromCache.value = true;
        await tester.pump();
        expect(find.text('缓存'), findsNWidgets(3));
        expect(find.text('12 分钟前 · 刷新失败'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    });
  });

  group('ImageLimitSheet bidirectional GP/Credits lighting', () {
    testWidgets('opening showImageLimitSheet fetches exchange only and displays real balances instead of em-dash', (tester) async {
      int exCalls = 0;
      int hathCalls = 0;
      final now = DateTime.utc(2026, 11, 30, 10, 0);

      final limitSvc = ImageLimitService(
        fetcher: ({bool refresh = false}) async => const EhHome(
          currentLimit: 4350,
          totLimit: 5000,
          resetCost: 8700,
        ),
        storage: _MemoryQuotaStorage(),
        clock: () => now,
        memberIdProvider: () => '10001',
      )..onInit();
      addTearDown(limitSvc.onClose);
      await limitSvc.fetch();

      final assetsSvc = AccountAssetsService(
        exchangeFetcher: () async {
          exCalls++;
          return _kExchangeSampleHtml;
        },
        hathFetcher: () async {
          hathCalls++;
          return _kHathSampleHtml;
        },
        storage: _MemoryAssetsStorage(),
        clock: () => now,
        memberIdProvider: () => '10001',
        imageLimitService: limitSvc,
      )..onInit();
      addTearDown(assetsSvc.onClose);

      await tester.pumpWidget(
        _wrapApp(
          Center(
            child: Builder(
              builder: (context) => CupertinoButton(
                child: const Text('open'),
                onPressed: () => showImageLimitSheet(
                  context,
                  service: limitSvc,
                  assetsService: assetsSvc,
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(exCalls, 1);
      expect(hathCalls, 0);
      expect(find.text('148,000 GP'), findsOneWidget);
      expect(find.text('32,480'), findsOneWidget);
      expect(find.text('—'), findsNothing);
    });

    testWidgets('browser-return asset refresh still fires after sheet unmount, handles early resume, and cancels on account switch', (tester) async {
      int exCalls = 0;
      String activeMember = '10001';
      final now = DateTime.utc(2026, 11, 30, 10, 0);
      Completer<bool>? pendingLaunch;

      final limitSvc = ImageLimitService(
        fetcher: ({bool refresh = false}) async => const EhHome(
          currentLimit: 4350,
          totLimit: 5000,
          resetCost: 8700,
        ),
        storage: _MemoryQuotaStorage(),
        clock: () => now,
        memberIdProvider: () => activeMember,
      )..onInit();
      addTearDown(limitSvc.onClose);
      await limitSvc.fetch();

      final assetsSvc = AccountAssetsService(
        exchangeFetcher: () async {
          exCalls++;
          return exCalls == 1
              ? _kExchangeSampleHtml
              : '''
<!DOCTYPE html>
<html><body><div class="stuffbox">
  <div>Available: 40,000 Credits</div>
  <div>Available: 200 kGP</div>
</div></body></html>
''';
        },
        hathFetcher: () async => _kHathSampleHtml,
        storage: _MemoryAssetsStorage(),
        clock: () => now,
        memberIdProvider: () => activeMember,
        imageLimitService: limitSvc,
      )..onInit();
      addTearDown(assetsSvc.onClose);

      await tester.pumpWidget(
        _wrapApp(
          Center(
            child: Builder(
              builder: (context) => CupertinoButton(
                child: const Text('open'),
                onPressed: () => showImageLimitSheet(
                  context,
                  service: limitSvc,
                  assetsService: assetsSvc,
                  urlLauncher: (_) {
                    final launch = pendingLaunch;
                    if (launch != null) {
                      return launch.future;
                    }
                    return Future<bool>.value(true);
                  },
                ),
              ),
            ),
          ),
        ),
      );

      // 1) Open sheet, launch browser, dismiss sheet BEFORE resume -> resume still refreshes assets!
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(exCalls, 1);

      await tester.tap(
        find.byKey(const ValueKey<String>('image-limit-browser-reset-button')),
      );
      await tester.pumpAndSettle();

      // Dismiss sheet completely before AppLifecycleState.resumed fires.
      Navigator.of(
        tester.element(find.byKey(const ValueKey<String>('image-limit-sheet'))),
      ).pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('image-limit-sheet')), findsNothing);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(exCalls, 2);
      expect(assetsSvc.assets.value?.gpBalance, 200000);
      expect(limitSvc.gpBalance.value, 200000);

      // 2) Early resume arriving BEFORE urlLauncher Future completes still refreshes on success.
      pendingLaunch = Completer<bool>();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('image-limit-browser-reset-button')),
      );
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(exCalls, 2);
      pendingLaunch.complete(true);
      await tester.pumpAndSettle();
      expect(exCalls, 3);
      pendingLaunch = null;

      // 3) Pending browser-return refresh is cleared on account switch and does NOT fire for new member.
      await tester.tap(
        find.byKey(const ValueKey<String>('image-limit-browser-reset-button')),
      );
      await tester.pumpAndSettle();
      activeMember = '20002';
      await assetsSvc.handleAccountChanged('20002');
      await limitSvc.handleAccountChanged('20002');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(exCalls, 3);
    });
  });

  group('DailyRewardBadge 5 states & multi-locale clarity', () {
    testWidgets('merges claimed and elsewhere into green 已签, shows pending, checking, and hides when off', (tester) async {
      final now = DateTime.utc(2026, 11, 30, 4, 0);
      final settings = Get.find<EhSettingService>() as _StubSettings;
      final dawnSvc = DawnRewardService(
        newsFetcher: () async => _kDawnClaimHtml,
        sessionVerifier: () async => true,
        storage: _MemoryDawnStorage(),
        clock: () => now,
        memberIdProvider: () => '10001',
        enabledProvider: () => settings.autoClaimDawn,
      )..onInit();

      await tester.pumpWidget(
        _wrapApp(
          Center(
            child: DailyRewardBadge(service: dawnSvc, settingService: settings),
          ),
        ),
      );

      // 1) Pending state -> amber 待签.
      expect(find.text('待签'), findsOneWidget);
      expect(find.byType(EhSvgIcon), findsOneWidget);

      // 2) Checking state -> grey 检查中.
      dawnSvc.isChecking.value = true;
      await tester.pump();
      expect(find.text('检查中'), findsOneWidget);

      // 3) Claimed locally -> green 已签.
      dawnSvc.isChecking.value = false;
      dawnSvc.currentRecord.value = DawnAccountRecord(
        utcDay: formatDawnUtcDay(now),
        claimedElsewhere: false,
        claimedAt: now,
        reward: const DawnReward(exp: 30, credits: 372),
      );
      await tester.pump();
      expect(find.text('已签'), findsOneWidget);

      // 4) Claimed elsewhere -> SAME unified green 已签 (no source leak).
      dawnSvc.currentRecord.value = DawnAccountRecord(
        utcDay: formatDawnUtcDay(now),
        claimedElsewhere: true,
        claimedAt: now,
      );
      await tester.pump();
      expect(find.text('已签'), findsOneWidget);
      expect(find.textContaining('别处'), findsNothing);

      // 5) Disabled -> SizedBox.shrink().
      settings.autoClaimDawn = false;
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('daily-reward-badge')),
        findsNothing,
      );
    });

    testWidgets('all 6 locales show intuitive non-abstract badge labels without overflow on 382pt narrow row', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(382, 678);
      addTearDown(tester.view.reset);

      final now = DateTime.utc(2026, 11, 30, 4, 0);
      final settings = Get.find<EhSettingService>() as _StubSettings;
      final dawnSvc = DawnRewardService(
        newsFetcher: () async => _kDawnClaimHtml,
        sessionVerifier: () async => true,
        storage: _MemoryDawnStorage(),
        clock: () => now,
        memberIdProvider: () => '10001',
        enabledProvider: () => settings.autoClaimDawn,
      )..onInit();

      const cases = <(Locale, String, String)>[
        (Locale('zh', 'CN'), '已签', '待签'),
        (Locale('zh', 'TW'), '已簽', '待簽'),
        (Locale('en'), 'Checked in', 'Not checked in'),
        (Locale('ja'), '受取済', '未受取'),
        (Locale('ko', 'KR'), '출석함', '미출석'),
        (Locale('ru'), 'Получено', 'Не получено'),
      ];

      for (final (locale, claimedLabel, pendingLabel) in cases) {
        dawnSvc.currentRecord.value = null;
        await tester.pumpWidget(
          _wrapApp(
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Row(
                children: <Widget>[
                  const Flexible(
                    child: Text(
                      'very_long_eh_username_test',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DailyRewardBadge(
                    service: dawnSvc,
                    settingService: settings,
                    margin: const EdgeInsetsDirectional.only(start: 8),
                  ),
                ],
              ),
            ),
            locale: locale,
          ),
        );
        expect(find.text(pendingLabel), findsOneWidget);
        expect(tester.takeException(), isNull);

        dawnSvc.currentRecord.value = DawnAccountRecord(
          utcDay: formatDawnUtcDay(now),
          claimedElsewhere: true,
          claimedAt: now,
        );
        await tester.pump();
        expect(find.text(claimedLabel), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('DailyRewardTile manual check-in & 44pt switch isolation', () {
    testWidgets('tapping row body triggers checkAndClaim(force: true) only in pending state, enqueues banner, and switch 44pt zone stays isolated', (tester) async {
      final now = DateTime.utc(2026, 11, 30, 4, 0);
      final settings = Get.find<EhSettingService>() as _StubSettings;
      final queue = TopBannerQueue();
      int checkCalls = 0;

      final dawnSvc = DawnRewardService(
        newsFetcher: () async {
          checkCalls++;
          return _kDawnClaimHtml;
        },
        sessionVerifier: () async => true,
        storage: _MemoryDawnStorage(),
        clock: () => now,
        memberIdProvider: () => '10001',
        enabledProvider: () => settings.autoClaimDawn,
        bannerQueue: queue,
      )..onInit();

      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrapApp(
            DailyRewardTile(service: dawnSvc, settingService: settings),
          ),
        );

        // Uses vector EhSvgIcon (sunrise), never Unicode symbols.
        expect(
          find.descendant(
            of: find.byKey(const ValueKey<String>('daily-reward-tile')),
            matching: find.byType(EhSvgIcon),
          ),
          findsOneWidget,
        );

        // Minimum row height >= 52pt and switch hit area >= 44×44pt.
        final tileRect = tester.getRect(
          find.byKey(const ValueKey<String>('daily-reward-tile')),
        );
        expect(tileRect.height, greaterThanOrEqualTo(52));

        final switchHitFinder = find.byKey(
          const ValueKey<String>('daily-reward-switch-hit-area'),
        );
        final switchHitRect = tester.getRect(switchHitFinder);
        expect(switchHitRect.width, greaterThanOrEqualTo(44));
        expect(switchHitRect.height, greaterThanOrEqualTo(44));

        // Switch exposes explicit localized label & toggled state for screen readers.
        expect(
          tester.getSemantics(switchHitFinder),
          matchesSemantics(
            label: '每日登录奖励',
            hasToggledState: true,
            isToggled: true,
            hasTapAction: true,
          ),
        );

        final rowActionRect = tester.getRect(
          find.byKey(const ValueKey<String>('daily-reward-row-action')),
        );
        expect(rowActionRect.right, lessThanOrEqualTo(switchHitRect.left));

        // Tapping switch hit area toggles autoClaimDawn WITHOUT triggering manual check.
        await tester.tap(switchHitFinder);
        await tester.pump();
        expect(settings.autoClaimDawn, isFalse);
        expect(checkCalls, 0);

        expect(
          tester.getSemantics(switchHitFinder),
          matchesSemantics(
            label: '每日登录奖励',
            hasToggledState: true,
            isToggled: false,
            hasTapAction: true,
          ),
        );

        // Re-enable switch -> back to pending (not triggering because StubSettings isn't wired to Dawn worker when enabledProvider is passed).
        await tester.tap(
          find.byKey(const ValueKey<String>('daily-reward-switch')),
        );
        await tester.pump();
        expect(settings.autoClaimDawn, isTrue);
        expect(checkCalls, 0);

        // Tapping left row body in pending state triggers checkAndClaim(force: true) & enqueues banner!
        await tester.tap(
          find.byKey(const ValueKey<String>('daily-reward-row-action')),
        );
        await tester.pumpAndSettle();
        expect(checkCalls, 1);
        expect(dawnSvc.currentDayStatus(), DawnDayStatus.claimed);
        expect(queue.active.value, isNotNull);
        expect(find.textContaining('+30 EXP · +372 Credits'), findsOneWidget);

        // Tapping left row body again while already claimed does NOT re-request.
        await tester.tap(
          find.byKey(const ValueKey<String>('daily-reward-row-action')),
        );
        await tester.pumpAndSettle();
        expect(checkCalls, 1);
      } finally {
        semantics.dispose();
      }
    });
  });

  group('AccountSessionPage unified card, Moderation Power, Settings badge & EhSettingPage deduplication', () {
    testWidgets('AccountSessionPage renders unified Assets -> ImageLimit -> DailyReward card, Moderation Power visibility, and 3-way refresh', (tester) async {
      PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(382, 844);
      addTearDown(tester.view.reset);

      int homeCalls = 0;
      int exCalls = 0;
      int hathCalls = 0;
      final now = DateTime.utc(2026, 11, 30, 10, 0);

      final limitSvc = ImageLimitService(
        fetcher: ({bool refresh = false}) async {
          homeCalls++;
          return const EhHome(
            ipBasedLimits: true,
            hdRestricted: false,
            highResolutionLimited: false,
            unlockCost: 20000,
            moderationPower: 24,
          );
        },
        storage: _MemoryQuotaStorage(),
        clock: () => now,
        memberIdProvider: () => '10001',
      )..onInit();
      addTearDown(limitSvc.onClose);

      final assetsSvc = AccountAssetsService(
        exchangeFetcher: () async {
          exCalls++;
          return _kExchangeSampleHtml;
        },
        hathFetcher: () async {
          hathCalls++;
          return _kHathSampleHtml;
        },
        storage: _MemoryAssetsStorage(),
        clock: () => now,
        memberIdProvider: () => '10001',
        imageLimitService: limitSvc,
      )..onInit();
      addTearDown(assetsSvc.onClose);

      final dawnSvc = DawnRewardService(
        newsFetcher: () async => _kDawnClaimHtml,
        sessionVerifier: () async => true,
        storage: _MemoryDawnStorage(),
        clock: () => now,
        memberIdProvider: () => '10001',
        enabledProvider: () => true,
      )..onInit();

      await tester.pumpWidget(
        _wrapApp(
          AccountSessionPage(
            imageLimitService: limitSvc,
            accountAssetsService: assetsSvc,
            dawnRewardService: dawnSvc,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Auto-fetched all 3 sources on entry.
      expect(homeCalls, 1);
      expect(exCalls, 1);
      expect(hathCalls, 1);

      // Order inside unified card: AccountAssetsStrip -> ImageLimitTile -> DailyRewardTile.
      final stripRect = tester.getRect(
        find.byKey(const ValueKey<String>('account-assets-strip')),
      );
      final limitRect = tester.getRect(
        find.byKey(const ValueKey<String>('image-limit-tile')),
      );
      final dawnRect = tester.getRect(
        find.byKey(const ValueKey<String>('daily-reward-tile')),
      );
      expect(stripRect.bottom, lessThanOrEqualTo(limitRect.top + 1));
      expect(limitRect.bottom, lessThanOrEqualTo(dawnRect.top + 1));

      // Moderation Power is displayed when parsed.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey<String>('account-moderation-power-row')),
        150,
      );
      expect(find.text('管理权重'), findsOneWidget);
      expect(find.text('24'), findsOneWidget);

      // When moderationPower is null, the row hides automatically.
      limitSvc.home.value = const EhHome(
        ipBasedLimits: true,
        hdRestricted: false,
        highResolutionLimited: false,
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('account-moderation-power-row')),
        findsNothing,
      );

      // Scroll back up and tap 44pt refresh button -> forces 3-way refresh.
      await tester.ensureVisible(
        find.byKey(const ValueKey<String>('account-assets-refresh-button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('account-assets-refresh-button')),
      );
      await tester.pumpAndSettle();
      expect(homeCalls, 2);
      expect(exCalls, 2);
      expect(hathCalls, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('EhSettingPage removes duplicate DailyRewardTile and keeps ImageLimitTile', (tester) async {
      Get.put<FavRuleService>(_StubFavRuleService(), permanent: true);
      Get.put<TagTransController>(_StubTagTransController(), permanent: true);
      Get.put<LocaleService>(LocaleService(), permanent: true);
      final limitSvc = Get.put<ImageLimitService>(
        ImageLimitService(
          fetcher: ({bool refresh = false}) async => const EhHome(
            ipBasedLimits: true,
            hdRestricted: false,
            highResolutionLimited: false,
          ),
          storage: _MemoryQuotaStorage(),
          memberIdProvider: () => '10001',
        )..onInit(),
        permanent: true,
      );
      addTearDown(limitSvc.onClose);

      await tester.pumpWidget(_wrapApp(const EhSettingPage()));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.byType(ImageLimitTile), findsOneWidget);
      expect(find.byType(DailyRewardTile), findsNothing);
    });

    testWidgets('SettingTab shows DailyRewardBadge beside signed-in username on mobile without disturbing subtitle', (tester) async {
      PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(382, 678);
      addTearDown(tester.view.reset);

      final now = DateTime.utc(2026, 11, 30, 4, 0);
      Get.put<SettingViewController>(SettingViewController());
      final dawnSvc = Get.put<DawnRewardService>(
        DawnRewardService(
          newsFetcher: () async => _kDawnClaimHtml,
          sessionVerifier: () async => true,
          storage: _MemoryDawnStorage(),
          clock: () => now,
          memberIdProvider: () => '10001',
          enabledProvider: () => true,
        )..onInit(),
        permanent: true,
      );
      dawnSvc.currentRecord.value = DawnAccountRecord(
        utcDay: formatDawnUtcDay(now),
        claimedElsewhere: true,
        claimedAt: now,
      );

      await tester.pumpWidget(_wrapApp(const SettingTab()));
      await tester.pumpAndSettle();

      expect(find.text('bobin5'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('daily-reward-badge')),
        findsOneWidget,
      );
      expect(find.text('已签'), findsOneWidget);
      expect(find.textContaining('E-Hentai ·'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Split settings master header and desktop AccountSessionPage show DailyRewardBadge, unified assets card, and Moderation Power', (tester) async {
      PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.macOS;
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(1100, 800);
      addTearDown(tester.view.reset);

      final now = DateTime.utc(2026, 11, 30, 4, 0);
      Get.put<SettingViewController>(SettingViewController());
      final dawnSvc = Get.put<DawnRewardService>(
        DawnRewardService(
          newsFetcher: () async => _kDawnClaimHtml,
          sessionVerifier: () async => true,
          storage: _MemoryDawnStorage(),
          clock: () => now,
          memberIdProvider: () => '10001',
          enabledProvider: () => true,
        )..onInit(),
        permanent: true,
      );
      dawnSvc.currentRecord.value = null; // Pending state

      await tester.pumpWidget(_wrapApp(const SettingTab()));
      await tester.pumpAndSettle();

      expect(find.text('bobin5'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('daily-reward-badge')),
        findsOneWidget,
      );
      expect(find.text('待签'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final limitSvc = ImageLimitService(
        fetcher: ({bool refresh = false}) async => const EhHome(
          currentLimit: 1200,
          totLimit: 5000,
          resetCost: 2400,
          moderationPower: 108,
        ),
        storage: _MemoryQuotaStorage(),
        clock: () => now,
        memberIdProvider: () => '10001',
      )..onInit();
      addTearDown(limitSvc.onClose);

      final assetsSvc = AccountAssetsService(
        exchangeFetcher: () async => _kExchangeSampleHtml,
        hathFetcher: () async => _kHathSampleHtml,
        storage: _MemoryAssetsStorage(),
        clock: () => now,
        memberIdProvider: () => '10001',
        imageLimitService: limitSvc,
      )..onInit();
      addTearDown(assetsSvc.onClose);

      await tester.pumpWidget(
        _wrapApp(
          AccountSessionPage(
            imageLimitService: limitSvc,
            accountAssetsService: assetsSvc,
            dawnRewardService: dawnSvc,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('account-assets-strip')),
        findsOneWidget,
      );
      expect(find.text('148,000'), findsOneWidget);
      expect(find.text('32,480'), findsOneWidget);
      expect(find.text('124'), findsOneWidget);
      expect(find.byType(ImageLimitTile), findsOneWidget);
      expect(find.byType(DailyRewardTile), findsOneWidget);
      expect(find.text('管理权重'), findsOneWidget);
      expect(find.text('108'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
