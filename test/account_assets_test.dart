import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/parser/account_assets_parser.dart';
import 'package:eros_fe/common/service/account_assets_service.dart';
import 'package:eros_fe/common/service/image_limit_service.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/models/eh_home.dart';
import 'package:eros_fe/network/app_dio/pdio.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/widget/account_assets_strip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

/// Sanitized `/exchange.php?t=gp` and `/hathperks.php` fixtures (no real user
/// IDs, cookies, or balances).
const String _kExchangeNormalHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <h1>GP Exchange</h1>
    <div>
      <div>Available: 32,480 Credits</div>
      <div>Available: 148 kGP</div>
    </div>
  </div>
</body>
</html>
''';

const String _kExchangeLargeHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <div>Available: <strong>985,420</strong> Credits</div>
    <div>Available: <strong>12,480</strong> kGP</div>
  </div>
</body>
</html>
''';

const String _kExchangeZeroHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <div>Available: 0 Credits</div>
    <div>Available: 0 kGP</div>
  </div>
</body>
</html>
''';

const String _kHathPerksNormalHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <h1>Hath Perks</h1>
    <p>You currently have <strong>124</strong> Hath.</p>
    <table>
      <tr><td>Ads-Be-Gone</td><td>100 Hath</td></tr>
      <tr><td>More Thumbs</td><td>50 Hath</td></tr>
      <tr><td>Page Enlargement</td><td>20 Hath</td></tr>
    </table>
  </div>
</body>
</html>
''';

const String _kHathPerksLargeHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <p>You currently have 1,842.50 Hath.</p>
    <table><tr><td>Multi-Page Viewer</td><td>100 Hath</td></tr></table>
  </div>
</body>
</html>
''';

const String _kHathPerksTableOnlyHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <table>
      <tr><td>Ads-Be-Gone</td><td>100 Hath</td></tr>
      <tr><td>More Thumbs</td><td>50 Hath</td></tr>
    </table>
  </div>
</body>
</html>
''';

const String _kLoginRequiredHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <p>This page requires you to log on.</p>
  </div>
</body>
</html>
''';

class _MemoryAssetsStorage implements AccountAssetsStorage {
  AccountAssetsCacheEntry? entry;
  int clearCount = 0;

  @override
  AccountAssetsCacheEntry? read() => entry;

  @override
  Future<void> write(AccountAssetsCacheEntry next) async {
    entry = next;
  }

  @override
  Future<void> clear() async {
    clearCount++;
    entry = null;
  }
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

class _CapturingHttpClient extends Fake implements DioHttpClient {
  _CapturingHttpClient(this.responseHtml);

  final String responseHtml;
  String? capturedUrl;
  Options? capturedOptions;

  @override
  Future<DioHttpResponse> get(
    String uri, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    HttpTransformer? httpTransformer,
    ProgressCallback? onReceiveProgress,
  }) async {
    capturedUrl = uri;
    capturedOptions = options;
    return DioHttpResponse<String>.success(responseHtml);
  }
}

void main() {
  late Directory tempDir;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('eros_account_assets_test_');
    Global.tempPath = tempDir.path;
  });

  tearDownAll(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  setUp(() {
    Get.testMode = true;
    Get.reset();
  });

  tearDown(Get.reset);

  group('account_assets_parser pure HTML parsers', () {
    test('parseExchangeGpAssets extracts Credits and kGP * 1000 across normal, tagged, large, and zero HTML', () {
      final normal = parseExchangeGpAssets(_kExchangeNormalHtml);
      expect(normal, isNotNull);
      expect(normal!.creditsBalance, 32480);
      expect(normal.gpBalance, 148000);

      final large = parseExchangeGpAssets(_kExchangeLargeHtml);
      expect(large, isNotNull);
      expect(large!.creditsBalance, 985420);
      expect(large.gpBalance, 12480000);

      final zero = parseExchangeGpAssets(_kExchangeZeroHtml);
      expect(zero, isNotNull);
      expect(zero!.creditsBalance, 0);
      expect(zero.gpBalance, 0);

      // Rejects login pages, Cloudflare challenges, partial/negative values, and empty/malformed HTML.
      expect(parseExchangeGpAssets(_kLoginRequiredHtml), isNull);
      expect(
        parseExchangeGpAssets('<html><body>Just a moment...</body></html>'),
        isNull,
      );
      expect(
        parseExchangeGpAssets(
          '<html><body><div>Available: 32,480 Credits</div><div>Available: -50 kGP</div></body></html>',
        ),
        isNull,
      );
      expect(
        parseExchangeGpAssets(
          '<html><body><div>Available: ??? Credits</div><div>Available: 148 kGP</div></body></html>',
        ),
        isNull,
      );
      expect(
        parseExchangeGpAssets(
          '<html><body><div>Available: 32,480 Credits</div></body></html>',
        ),
        isNull,
      );
      expect(
        parseExchangeGpAssets(
          '<html><body><div>Available: 32,480 Credits</div><div>Available: 1,,2 kGP</div></body></html>',
        ),
        isNull,
      );
      expect(
        parseExchangeGpAssets(
          '<html><body><div>Available: 12,34 Credits</div><div>Available: 148 kGP</div></body></html>',
        ),
        isNull,
      );
      expect(
        parseExchangeGpAssets(
          '<html><body><div>Available: 32,480 Credits</div><div>Available: 1,234, kGP</div></body></html>',
        ),
        isNull,
      );
      expect(parseExchangeGpAssets(''), isNull);
      expect(parseExchangeGpAssets('<html><body>Hello</body></html>'), isNull);
    });

    test('parseHathPerksBalance extracts Hath balance and ignores perk price table rows', () {
      expect(parseHathPerksBalance(_kHathPerksNormalHtml), 124);
      expect(parseHathPerksBalance(_kHathPerksLargeHtml), 1842);
      expect(
        parseHathPerksBalance(
          '<html><body><div class="stuffbox"><p>You currently have 0 Hath.</p></div></body></html>',
        ),
        0,
      );
      expect(
        parseHathPerksBalance(
          '<html><body><div class="stuffbox"><div>Available: 42 Hath</div></div></body></html>',
        ),
        42,
      );

      // Perk cost rows alone and malformed digit groupings must NEVER be accepted.
      expect(parseHathPerksBalance(_kHathPerksTableOnlyHtml), isNull);
      expect(
        parseHathPerksBalance(
          '<html><body><div class="stuffbox"><p>You currently have 1,,2 Hath.</p></div></body></html>',
        ),
        isNull,
      );
      expect(
        parseHathPerksBalance(
          '<html><body><div class="stuffbox"><p>You currently have 12,34 Hath.</p></div></body></html>',
        ),
        isNull,
      );
      expect(parseHathPerksBalance(_kLoginRequiredHtml), isNull);
      expect(
        parseHathPerksBalance('<html><body>cf-browser-verification</body></html>'),
        isNull,
      );
      expect(parseHathPerksBalance(''), isNull);
    });

    test('GP and asset number formatting compact millions cleanly', () {
      expect(formatAccountGpDisplay(0), '0');
      expect(formatAccountGpDisplay(148000), '148,000');
      expect(formatAccountGpDisplay(999000), '999,000');
      expect(formatAccountGpDisplay(1000000), '1M');
      expect(formatAccountGpDisplay(12480000), '12.48M');
      expect(formatAccountGpDisplay(1500000000), '1.5B');
      expect(formatAccountAssetCount(985420), '985,420');
      expect(formatAccountAssetCount(1842), '1,842');
      expect(formatAccountAssetCount(25400000), '25.4M');
    });
  });

  group('getEhExchangeGpRaw & getEhHathPerksRaw network contracts', () {
    test('target e-hentai.org with noCache and no error-cache fallback', () async {
      final exClient = _CapturingHttpClient(_kExchangeNormalHtml);
      final exHtml = await getEhExchangeGpRaw(httpClient: exClient);
      expect(exHtml, _kExchangeNormalHtml);
      expect(exClient.capturedUrl, '${EHConst.EH_BASE_URL}/exchange.php?t=gp');
      final exCache = CacheOptions.fromExtra(
        RequestOptions(
          path: exClient.capturedUrl!,
          extra: exClient.capturedOptions?.extra,
        ),
      );
      expect(exCache?.policy, CachePolicy.noCache);
      expect(exCache?.hitCacheOnErrorExcept, isNull);

      final hathClient = _CapturingHttpClient(_kHathPerksNormalHtml);
      final hathHtml = await getEhHathPerksRaw(httpClient: hathClient);
      expect(hathHtml, _kHathPerksNormalHtml);
      expect(hathClient.capturedUrl, '${EHConst.EH_BASE_URL}/hathperks.php');
      final hathCache = CacheOptions.fromExtra(
        RequestOptions(
          path: hathClient.capturedUrl!,
          extra: hathClient.capturedOptions?.extra,
        ),
      );
      expect(hathCache?.policy, CachePolicy.noCache);
      expect(hathCache?.hitCacheOnErrorExcept, isNull);
    });
  });

  group('AccountAssetsService concurrency, throttle, failure isolation, cache & ImageLimitService write-back', () {
    test('fetches concurrently, soft-throttles for 2 min, and writes balances back to ImageLimitService', () async {
      DateTime now = DateTime.utc(2026, 11, 30, 10, 0, 0);
      int exCalls = 0;
      int hathCalls = 0;
      final exCompleter = Completer<String>();
      final hathCompleter = Completer<String>();
      final storage = _MemoryAssetsStorage();

      final imageLimitSvc = ImageLimitService(
        fetcher: ({bool refresh = false}) async => const EhHome(
          currentLimit: 4000,
          totLimit: 5000,
          resetCost: 8000,
        ),
        storage: _MemoryQuotaStorage(),
        clock: () => now,
        memberIdProvider: () => 'member_1',
      )..onInit();
      await imageLimitSvc.fetch();

      final service = AccountAssetsService(
        exchangeFetcher: () {
          exCalls++;
          if (exCalls == 1) {
            return exCompleter.future;
          }
          return Future<String>.value(_kExchangeLargeHtml);
        },
        hathFetcher: () {
          hathCalls++;
          if (hathCalls == 1) {
            return hathCompleter.future;
          }
          return Future<String>.value(_kHathPerksLargeHtml);
        },
        storage: storage,
        clock: () => now,
        memberIdProvider: () => 'member_1',
        imageLimitService: imageLimitSvc,
      )..onInit();

      // Zero requests on init (strictly on-demand).
      expect(exCalls, 0);
      expect(hathCalls, 0);

      // Concurrent fetchAll starts BOTH requests immediately without blocking each other.
      final future = service.fetchAll();
      expect(exCalls, 1);
      expect(hathCalls, 1);
      expect(service.isLoading.value, isTrue);

      // Exchange resolves first -> GP/Credits & ImageLimitService update immediately even while Hath is still in flight.
      exCompleter.complete(_kExchangeNormalHtml);
      await Future<void>.delayed(Duration.zero);
      expect(service.assets.value?.gpBalance, 148000);
      expect(service.assets.value?.creditsBalance, 32480);
      expect(imageLimitSvc.gpBalance.value, 148000);
      expect(imageLimitSvc.creditsBalance.value, 32480);
      expect(service.isLoading.value, isTrue);

      hathCompleter.complete(_kHathPerksNormalHtml);
      final result = await future;
      expect(result?.hathBalance, 124);
      expect(service.isLoading.value, isFalse);
      expect(storage.entry?.memberId, 'member_1');
      expect(storage.entry?.assets.gpBalance, 148000);
      expect(storage.entry?.assets.hathBalance, 124);

      // Within 2-minute throttle -> zero new network requests.
      now = now.add(const Duration(seconds: 90));
      await service.fetchAll();
      expect(exCalls, 1);
      expect(hathCalls, 1);

      // Explicit refresh: true bypasses throttle.
      await service.fetchAll(refresh: true);
      expect(exCalls, 2);
      expect(hathCalls, 2);
      expect(service.assets.value?.gpBalance, 12480000);
      expect(service.assets.value?.hathBalance, 1842);
      expect(imageLimitSvc.gpBalance.value, 12480000);
      expect(imageLimitSvc.creditsBalance.value, 985420);

      // Past 2-minute window -> refreshes again automatically.
      now = now.add(const Duration(minutes: 2, seconds: 1));
      await service.fetchAll();
      expect(exCalls, 3);
      expect(hathCalls, 3);
    });

    test('partial failure isolates failed source without blocking the other, and full failure falls back to cache', () async {
      DateTime now = DateTime.utc(2026, 11, 30, 10, 0, 0);
      bool failExchange = false;
      bool failHath = true;
      final storage = _MemoryAssetsStorage();

      final service = AccountAssetsService(
        exchangeFetcher: () async {
          if (failExchange) {
            throw StateError('exchange timeout');
          }
          return _kExchangeNormalHtml;
        },
        hathFetcher: () async {
          if (failHath) {
            throw StateError('hath timeout');
          }
          return _kHathPerksNormalHtml;
        },
        storage: storage,
        clock: () => now,
        memberIdProvider: () => 'member_1',
      )..onInit();

      // 1) Partial failure: Hath fails, GP/Credits succeed.
      await service.fetchAll();
      expect(service.assets.value?.gpBalance, 148000);
      expect(service.assets.value?.creditsBalance, 32480);
      expect(service.assets.value?.hathBalance, isNull);
      expect(service.isPartialFailure, isTrue);
      expect(service.isAllFailed, isFalse);

      // 2) Full success populates Hath too.
      failHath = false;
      now = now.add(const Duration(minutes: 5));
      await service.fetchAll(refresh: true);
      expect(service.assets.value?.hathBalance, 124);
      expect(service.isPartialFailure, isFalse);
      final lastSuccessAt = service.assets.value!.syncedAt!;

      // 3) Offline full failure keeps cached values & original syncedAt!
      failExchange = true;
      failHath = true;
      now = now.add(const Duration(minutes: 12));
      await service.fetchAll(refresh: true);
      expect(service.isAllFailed, isTrue);
      expect(service.isStaleFallback, isTrue);
      expect(service.exchangeFromCache.value, isTrue);
      expect(service.hathFromCache.value, isTrue);
      expect(service.assets.value?.gpBalance, 148000);
      expect(service.assets.value?.creditsBalance, 32480);
      expect(service.assets.value?.hathBalance, 124);
      expect(service.assets.value?.syncedAt, lastSuccessAt);
    });

    test('persists cache per memberId and isolates A -> B -> A account switches', () async {
      final storage = _MemoryAssetsStorage();
      final cachedAt = DateTime.utc(2026, 11, 30, 9, 59, 0);
      storage.entry = AccountAssetsCacheEntry(
        memberId: 'member_a',
        assets: EhAccountAssets(
          gpBalance: 148000,
          creditsBalance: 32480,
          hathBalance: 124,
          syncedAt: cachedAt,
        ),
      );

      String activeMember = 'member_a';
      final staleACompleter = Completer<String>();
      final imageLimitSvc = ImageLimitService(
        fetcher: ({bool refresh = false}) async => const EhHome(
          currentLimit: 1000,
          totLimit: 5000,
          resetCost: 2000,
        ),
        storage: _MemoryQuotaStorage(),
        memberIdProvider: () => activeMember,
      )..onInit();

      final service = AccountAssetsService(
        exchangeFetcher: () {
          if (activeMember == 'member_a') {
            return staleACompleter.future;
          }
          return Future<String>.value(_kExchangeZeroHtml);
        },
        hathFetcher: () async => _kHathPerksNormalHtml,
        storage: storage,
        clock: () => DateTime.utc(2026, 11, 30, 10, 0, 0),
        memberIdProvider: () => activeMember,
        imageLimitService: imageLimitSvc,
      )..onInit();

      // Restores same-member cache on init & syncs ImageLimitService immediately.
      expect(service.assets.value?.gpBalance, 148000);
      expect(imageLimitSvc.gpBalance.value, 148000);

      // Start forced refresh for A, then switch to B before A resolves.
      final pendingA = service.fetchAll(refresh: true);
      activeMember = 'member_b';
      await service.handleAccountChanged('member_b');

      expect(service.assets.value, isNull);
      expect(storage.entry, isNull);
      expect(imageLimitSvc.gpBalance.value, isNull);
      expect(imageLimitSvc.creditsBalance.value, isNull);

      // A's stale response completes now -> MUST NOT leak into B!
      staleACompleter.complete(_kExchangeLargeHtml);
      await pendingA;
      expect(service.assets.value, isNull);
      expect(storage.entry, isNull);

      // Fetch for B stores B's balances cleanly.
      await service.fetchAll();
      expect(service.assets.value?.gpBalance, 0);
      expect(storage.entry?.memberId, 'member_b');
    });

    test('fetchExchangeOnly skips hathperks.php and updates ImageLimitService insufficient phase', () async {
      int exCalls = 0;
      int hathCalls = 0;
      final imageLimitSvc = ImageLimitService(
        fetcher: ({bool refresh = false}) async => const EhHome(
          currentLimit: 5000,
          totLimit: 5000,
          resetCost: 10000,
        ),
        storage: _MemoryQuotaStorage(),
        memberIdProvider: () => 'member_1',
      )..onInit();
      await imageLimitSvc.fetch();

      final service = AccountAssetsService(
        exchangeFetcher: () async {
          exCalls++;
          return _kExchangeZeroHtml; // 0 GP < 10,000 reset cost -> insufficient
        },
        hathFetcher: () async {
          hathCalls++;
          return _kHathPerksNormalHtml;
        },
        storage: _MemoryAssetsStorage(),
        clock: () => DateTime.utc(2026, 11, 30, 10, 0, 0),
        memberIdProvider: () => 'member_1',
        imageLimitService: imageLimitSvc,
      )..onInit();

      await service.fetchExchangeOnly();
      expect(exCalls, 1);
      expect(hathCalls, 0);
      expect(imageLimitSvc.gpBalance.value, 0);
      expect(imageLimitSvc.creditsBalance.value, 0);
      expect(imageLimitSvc.phase.value, ImageLimitResetPhase.insufficient);
    });

    test('persists exchange and Hath freshness separately across restart so exchange-only refresh never throttles stale Hath', () async {
      DateTime now = DateTime.utc(2026, 11, 30, 10, 0, 0);
      String? persistedJson;
      final storage = _MemoryAssetsStorage();

      final firstService = AccountAssetsService(
        exchangeFetcher: () async => _kExchangeNormalHtml,
        hathFetcher: () async => _kHathPerksNormalHtml,
        storage: storage,
        clock: () => now,
        memberIdProvider: () => 'member_1',
      )..onInit();
      addTearDown(firstService.onClose);

      // T0: initial fetchAll populates both exchange and Hath at 10:00.
      await firstService.fetchAll();
      expect(storage.entry?.assets.exchangeSyncedAt, now);
      expect(storage.entry?.assets.hathSyncedAt, now);

      // T0 + 10m: exchange-only refresh updates exchangeSyncedAt to 10:10
      // while leaving hathSyncedAt at 10:00.
      now = now.add(const Duration(minutes: 10));
      await firstService.fetchExchangeOnly();
      expect(storage.entry?.assets.exchangeSyncedAt, now);
      expect(
        storage.entry?.assets.hathSyncedAt,
        DateTime.utc(2026, 11, 30, 10, 0, 0),
      );

      // Simulate full JSON persistence round-trip across app restart.
      persistedJson = storage.entry!.toJson().toString();
      expect(persistedJson, isNotEmpty);
      final restartedStorage = _MemoryAssetsStorage()
        ..entry = AccountAssetsCacheEntry.fromJson(storage.entry!.toJson());

      int exCallsAfterRestart = 0;
      int hathCallsAfterRestart = 0;
      now = now.add(const Duration(seconds: 30)); // 10:10:30 (exchange 30s old, Hath 10m30s old)
      final restartedService = AccountAssetsService(
        exchangeFetcher: () async {
          exCallsAfterRestart++;
          return _kExchangeLargeHtml;
        },
        hathFetcher: () async {
          hathCallsAfterRestart++;
          return _kHathPerksLargeHtml;
        },
        storage: restartedStorage,
        clock: () => now,
        memberIdProvider: () => 'member_1',
      )..onInit();
      addTearDown(restartedService.onClose);

      await restartedService.fetchAll();
      expect(exCallsAfterRestart, 0);
      expect(hathCallsAfterRestart, 1);
      expect(restartedService.assets.value?.gpBalance, 148000);
      expect(restartedService.assets.value?.hathBalance, 1842);

      // Legacy cache with only shared syncedAt (missing source-specific timestamps)
      // displays cached balances immediately but refreshes both sources rather than throttling.
      final legacyStorage = _MemoryAssetsStorage()
        ..entry = AccountAssetsCacheEntry(
          memberId: 'member_1',
          assets: EhAccountAssets(
            gpBalance: 148000,
            creditsBalance: 32480,
            hathBalance: 124,
            syncedAt: now.subtract(const Duration(seconds: 10)),
          ),
        );
      int legacyExCalls = 0;
      int legacyHathCalls = 0;
      final legacyService = AccountAssetsService(
        exchangeFetcher: () async {
          legacyExCalls++;
          return _kExchangeLargeHtml;
        },
        hathFetcher: () async {
          legacyHathCalls++;
          return _kHathPerksLargeHtml;
        },
        storage: legacyStorage,
        clock: () => now,
        memberIdProvider: () => 'member_1',
      )..onInit();
      addTearDown(legacyService.onClose);

      expect(legacyService.assets.value?.gpBalance, 148000);
      expect(legacyService.assets.value?.hathBalance, 124);
      await legacyService.fetchAll();
      expect(legacyExCalls, 1);
      expect(legacyHathCalls, 1);
      expect(legacyService.assets.value?.gpBalance, 12480000);
      expect(legacyService.assets.value?.hathBalance, 1842);
    });

    test('partial or negative exchange HTML fails cleanly instead of presenting stale GP as current', () async {
      DateTime now = DateTime.utc(2026, 11, 30, 10, 0, 0);
      String exchangeHtml = _kExchangeNormalHtml;
      final storage = _MemoryAssetsStorage();

      final service = AccountAssetsService(
        exchangeFetcher: () async => exchangeHtml,
        hathFetcher: () async => _kHathPerksNormalHtml,
        storage: storage,
        clock: () => now,
        memberIdProvider: () => 'member_1',
      )..onInit();
      addTearDown(service.onClose);

      await service.fetchAll();
      final initialSyncedAt = service.assets.value!.exchangeSyncedAt;
      expect(service.assets.value?.gpBalance, 148000);
      expect(service.assets.value?.creditsBalance, 32480);

      // Next refresh returns valid Credits alongside negative/malformed kGP.
      exchangeHtml = '''
<!DOCTYPE html>
<html><body><div class="stuffbox">
  <div>Available: 99,999 Credits</div>
  <div>Available: -12 kGP</div>
</div></body></html>
''';
      now = now.add(const Duration(minutes: 5));
      await service.fetchExchangeOnly(refresh: true);

      expect(service.exchangeFailed.value, isTrue);
      expect(service.exchangeFromCache.value, isTrue);
      expect(service.assets.value?.gpBalance, 148000);
      expect(service.assets.value?.creditsBalance, 32480);
      expect(service.assets.value?.exchangeSyncedAt, initialSyncedAt);
    });
  });
}
