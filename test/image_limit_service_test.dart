import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/parser/home_parser.dart';
import 'package:eros_fe/common/service/image_limit_service.dart';
import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/models/eh_home.dart';
import 'package:eros_fe/network/request.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

/// Sanitized `/home.php` HTML samples (no account identifiers, cookies, or balances).
/// Based on E-Hentai's 2024-08-26+ home.php image limits text.
const String _kHomeAccountBasedHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <div class="homebox">
      <p>Due to widespread usage of bulk downloaders, high-resolution images can be limited.</p>
      <p>You are currently at <strong>0</strong> towards your account limit of <strong>50,000</strong>.</p>
      <p>You can reset your image quota by spending <strong>0</strong> GP.</p>
    </div>
  </div>
</body>
</html>
''';

const String _kHomeNormalHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <div class="homebox">
      <p>Due to widespread usage of bulk downloaders, high-resolution images can be limited.</p>
      <p>You are currently at <strong>1,240</strong> towards a limit of <strong>5,000</strong>.</p>
      <p>Reset Cost: <strong>2,480</strong> GP</p>
    </div>
  </div>
</body>
</html>
''';

const String _kHomeIpUnrestrictedHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <div class="homebox">
      <p>Due to widespread usage of bulk downloaders, high-resolution images can be limited.</p>
      <p>You are currently using IP-based limits. No restrictions are currently in effect.</p>
      <p>You can get a Bronze Star or the More Pages hathperk to tie image limits to your account. Alternatively, you can unlock a high-resolution quota for 24 hours by spending <strong>20,000</strong> GP. Note that for the latter, clearing your cookies will revert you to IP-based limits.</p>
    </div>
  </div>
</body>
</html>
''';

const String _kHomeIpRestrictedHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <div class="homebox">
      <p>Due to widespread usage of bulk downloaders, high-resolution images can be limited.</p>
      <p>Due to a high request rate, your IP is currently restricted to lower-resolution images.</p>
      <p>You can get a Bronze Star or the More Pages hathperk to tie image limits to your account. Alternatively, you can unlock a high-resolution quota for 24 hours by spending <strong>20,000</strong> GP. Note that for the latter, clearing your cookies will revert you to IP-based limits.</p>
    </div>
  </div>
</body>
</html>
''';

const String _kHomeIpRestrictedNoCostHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <div class="homebox">
      <p>You are currently using ip-based limits and high-resolution images are restricted.</p>
    </div>
  </div>
</body>
</html>
''';

const String _kHomeBrokenHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox"><p>This page requires you to log on.</p></div>
</body>
</html>
''';

const String _kHomeMalformedNumbersHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <div class="homebox">
      <p>You are currently at <strong>N/A</strong> towards a limit of <strong>5,000</strong>.</p>
      <p>Reset Cost: <strong>2,480</strong> GP</p>
    </div>
  </div>
</body>
</html>
''';

const String _kHomeIncompleteHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <div class="homebox">
      <p>You are currently at <strong>1,240</strong>.</p>
    </div>
  </div>
</body>
</html>
''';

class _MemoryQuotaStorage implements ImageLimitStorage {
  ImageLimitCacheEntry? entry;
  Completer<void>? writeGate;
  int writeCount = 0;

  @override
  ImageLimitCacheEntry? read() => entry;

  @override
  Future<void> write(ImageLimitCacheEntry next) async {
    if (writeGate != null) {
      await writeGate!.future;
    }
    writeCount++;
    entry = next;
  }

  @override
  Future<void> clear() async {
    entry = null;
  }
}

void main() {
  late Directory tempDir;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('eros_image_limit_test_');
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

  group('EhHome derived getters, parserEhHome & no-cache network options', () {
    test('computes ratio, remaining, isNear, isExhausted, and isHdLocked', () {
      const ok = EhHome(currentLimit: 1200, totLimit: 5000, resetCost: 2400);
      expect(ok.ratio, closeTo(0.24, 1e-6));
      expect(ok.remaining, 3800);
      expect(ok.isNear, isFalse);
      expect(ok.isExhausted, isFalse);
      expect(ok.isHdLocked, isFalse);
      expect(ok.hasQuotaData, isTrue);

      const near = EhHome(currentLimit: 4000, totLimit: 5000, resetCost: 8000);
      expect(near.ratio, closeTo(0.8, 1e-6));
      expect(near.remaining, 1000);
      expect(near.isNear, isTrue);
      expect(near.isExhausted, isFalse);

      const full = EhHome(currentLimit: 5000, totLimit: 5000, resetCost: 10000);
      expect(full.ratio, 1.0);
      expect(full.remaining, 0);
      expect(full.isNear, isFalse);
      expect(full.isExhausted, isTrue);

      const ipUnrestricted = EhHome(
        ipBasedLimits: true,
        hdRestricted: false,
        highResolutionLimited: false,
        unlockCost: 20000,
      );
      expect(ipUnrestricted.isIpBased, isTrue);
      expect(ipUnrestricted.isIpUnrestricted, isTrue);
      expect(ipUnrestricted.isHdLocked, isFalse);
      expect(ipUnrestricted.hasQuotaData, isTrue);
      expect(ipUnrestricted.isNear, isFalse);
      expect(ipUnrestricted.isExhausted, isFalse);

      const hdLocked = EhHome(
        ipBasedLimits: true,
        hdRestricted: true,
        highResolutionLimited: true,
        unlockCost: 20000,
      );
      expect(hdLocked.isIpBased, isTrue);
      expect(hdLocked.isIpUnrestricted, isFalse);
      expect(hdLocked.isHdLocked, isTrue);
      expect(hdLocked.hasQuotaData, isTrue);
      expect(hdLocked.ratio, 0.0);
      expect(hdLocked.isExhausted, isFalse);

      // Legacy pre-3-state JSON (high-resolutionLimited without ipBasedLimits)
      // must NOT falsely flag isHdLocked and is treated as stale cache so fresh
      // 3-state home.php data is fetched.
      final legacyEntry = ImageLimitCacheEntry.fromJson(const <String, dynamic>{
        'memberId': '10001',
        'home': <String, dynamic>{
          'high-resolutionLimited': true,
          'unlockCost': 20000,
        },
      });
      expect(legacyEntry.home.isHdLocked, isFalse);
      expect(legacyEntry.home.hasQuotaData, isFalse);

      // New 3-state JSON round-trips cleanly.
      final ipRoundTrip = ImageLimitCacheEntry.fromJson(
        const ImageLimitCacheEntry(
          home: ipUnrestricted,
          memberId: '10001',
        ).toJson(),
      );
      expect(ipRoundTrip.home, ipUnrestricted);
      expect(ipRoundTrip.home.hasQuotaData, isTrue);
      expect(ipRoundTrip.home.isHdLocked, isFalse);

      // Missing currentLimit is NOT valid normal quota data.
      const incomplete = EhHome(totLimit: 5000);
      expect(incomplete.hasQuotaData, isFalse);

      // Corrupted cache JSON numeric or boolean fields are rejected.
      final corrupt = ImageLimitCacheEntry.fromJson(const <String, dynamic>{
        'memberId': '10001',
        'home': <String, dynamic>{
          'currentLimit': 'bad',
          'totLimit': 5000,
          'resetCost': 0,
        },
      });
      expect(corrupt.home.hasQuotaData, isFalse);

      final corruptUnlock = ImageLimitCacheEntry.fromJson(
        const <String, dynamic>{
          'memberId': '10001',
          'home': <String, dynamic>{
            'ipBasedLimits': true,
            'hdRestricted': true,
            'unlockCost': 'nan',
          },
        },
      );
      expect(corruptUnlock.home.hasQuotaData, isFalse);
    });

    test('parserEhHome distinguishes account-based, IP-unrestricted, and IP-restricted HTML and rejects malformed HTML',
        () {
      // 1) Account-based (even with 2024-08-26 opening sentence).
      final account = parserEhHome(_kHomeAccountBasedHtml);
      expect(account.ipBasedLimits, isFalse);
      expect(account.hdRestricted, isFalse);
      expect(account.isIpBased, isFalse);
      expect(account.isHdLocked, isFalse);
      expect(account.currentLimit, 0);
      expect(account.totLimit, 50000);
      expect(account.resetCost, 0);
      expect(account.hasQuotaData, isTrue);

      final normal = parserEhHome(_kHomeNormalHtml);
      expect(normal.currentLimit, 1240);
      expect(normal.totLimit, 5000);
      expect(normal.resetCost, 2480);
      expect(normal.isIpBased, isFalse);
      expect(normal.isHdLocked, isFalse);

      // 2) IP-based unrestricted: has "IP-based limits" AND "No restrictions are currently in effect".
      final ipFree = parserEhHome(_kHomeIpUnrestrictedHtml);
      expect(ipFree.ipBasedLimits, isTrue);
      expect(ipFree.hdRestricted, isFalse);
      expect(ipFree.isIpBased, isTrue);
      expect(ipFree.isIpUnrestricted, isTrue);
      expect(ipFree.isHdLocked, isFalse);
      expect(ipFree.unlockCost, 20000);
      expect(ipFree.hasQuotaData, isTrue);

      // Case-insensitive matching works regardless of casing.
      final ipFreeMixedCase = parserEhHome(
        _kHomeIpUnrestrictedHtml
            .replaceAll('IP-based limits', 'ip-BASED LIMITS')
            .replaceAll(
              'No restrictions are currently in effect',
              'NO RESTRICTIONS ARE CURRENTLY IN EFFECT',
            ),
      );
      expect(ipFreeMixedCase.isIpUnrestricted, isTrue);
      expect(ipFreeMixedCase.isHdLocked, isFalse);

      // 3) IP-based restricted: has "IP-based limits" WITHOUT "No restrictions are currently in effect".
      final ipLocked = parserEhHome(_kHomeIpRestrictedHtml);
      expect(ipLocked.ipBasedLimits, isTrue);
      expect(ipLocked.hdRestricted, isTrue);
      expect(ipLocked.isIpBased, isTrue);
      expect(ipLocked.isIpUnrestricted, isFalse);
      expect(ipLocked.isHdLocked, isTrue);
      expect(ipLocked.unlockCost, 20000);
      expect(ipLocked.hasQuotaData, isTrue);

      // IP-based restricted without a <strong> cost number still parses cleanly.
      final ipLockedNoCost = parserEhHome(_kHomeIpRestrictedNoCostHtml);
      expect(ipLockedNoCost.isIpBased, isTrue);
      expect(ipLockedNoCost.isHdLocked, isTrue);
      expect(ipLockedNoCost.unlockCost, isNull);
      expect(ipLockedNoCost.hasQuotaData, isTrue);

      for (final badHtml in <String>[
        _kHomeBrokenHtml,
        _kHomeMalformedNumbersHtml,
        _kHomeIncompleteHtml,
      ]) {
        expect(
          () => parserEhHome(badHtml),
          throwsA(
            isA<EhError>().having((e) => e.type, 'type', EhErrorType.parse),
          ),
        );
      }
    });

    test('parserEhHome extracts optional Moderation Power and keeps legacy JSON compatible', () {
      const htmlWithModPower = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <h2>Image Limits</h2>
    <div class="homebox">
      <p>You are currently at <strong>120</strong> towards a limit of <strong>5,000</strong>.</p>
      <p>Reset Cost: <strong>240</strong> GP</p>
    </div>
    <h2>Moderation Power</h2>
    <div class="homebox">
      <div style="font-weight:bold; font-size:10pt;">Current Moderation Power</div>
      <div style="font-weight:bold; font-size:14pt;">1,024</div>
      <table><tr><td>Base</td><td>+1</td></tr><tr><td>Awards</td><td>+10</td></tr></table>
    </div>
  </div>
</body>
</html>
''';
      final parsedAccount = parserEhHome(htmlWithModPower);
      expect(parsedAccount.moderationPower, 1024);
      expect(parsedAccount.currentLimit, 120);

      const htmlIpWithModPower = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <div class="homebox">
      <p>You are currently using IP-based limits. No restrictions are currently in effect.</p>
      <p>Spend <strong>20,000</strong> GP to unlock.</p>
    </div>
    <div class="homebox">
      <table><tr><td>Current Moderation Power:</td><td><span>24</span></td></tr></table>
    </div>
  </div>
</body>
</html>
''';
      final parsedIp = parserEhHome(htmlIpWithModPower);
      expect(parsedIp.isIpUnrestricted, isTrue);
      expect(parsedIp.moderationPower, 24);

      // Missing Moderation Power section yields null cleanly.
      expect(parserEhHome(_kHomeNormalHtml).moderationPower, isNull);

      // Legacy JSON without moderationPower deserializes cleanly.
      final legacyHome = EhHome.fromJson(const <String, dynamic>{
        'currentLimit': 100,
        'totLimit': 5000,
        'resetCost': 200,
        'ipBasedLimits': false,
        'hdRestricted': false,
      });
      expect(legacyHome.moderationPower, isNull);
      expect(legacyHome.hasQuotaData, isTrue);

      // New JSON with moderationPower round-trips through ImageLimitCacheEntry.
      final roundTrip = ImageLimitCacheEntry.fromJson(
        ImageLimitCacheEntry(home: parsedAccount, memberId: '10001').toJson(),
      );
      expect(roundTrip.home.moderationPower, 1024);
      expect(roundTrip.home, parsedAccount);
    });

    test('buildNoCacheNetworkOptions disables both cache reads/writes and error fallback',
        () {
      final opts = buildNoCacheNetworkOptions();
      final parsed = CacheOptions.fromExtra(
        RequestOptions(path: 'https://e-hentai.org/home.php', extra: opts.extra),
      );
      expect(parsed, isNotNull);
      expect(parsed!.policy, CachePolicy.noCache);
      expect(parsed.hitCacheOnErrorExcept, isNull);
    });
  });

  group('ImageLimitService throttle, races, account switching & reset verification',
      () {
    test('throttles within 60s, deduplicates non-refresh bursts, and forces new request on refresh: true',
        () async {
      DateTime now = DateTime.utc(2026, 11, 29, 10, 0, 0);
      int calls = 0;
      final firstCompleter = Completer<EhHome?>();
      final secondCompleter = Completer<EhHome?>();
      final storage = _MemoryQuotaStorage();

      final service = ImageLimitService(
        fetcher: ({bool refresh = false}) {
          calls++;
          if (calls == 1) {
            return firstCompleter.future;
          }
          if (calls == 2) {
            return secondCompleter.future;
          }
          return Future<EhHome?>.value(
            const EhHome(currentLimit: 2000, totLimit: 5000, resetCost: 4000),
          );
        },
        storage: storage,
        clock: () => now,
        memberIdProvider: () => 'member_1',
      )..onInit();

      // 5 concurrent non-refresh fetches share 1 request.
      final futures = List<Future<EhHome?>>.generate(5, (_) => service.fetch());
      expect(calls, 1);

      // Explicit refresh: true while fetch #1 is in flight starts a fresh request #2!
      final forcedRefresh = service.fetch(refresh: true);
      expect(calls, 2);

      // Fetch #1 finishes AFTER fetch #2 started -> ignored, cannot stomp on #2.
      firstCompleter.complete(
        const EhHome(currentLimit: 5000, totLimit: 5000, resetCost: 10000),
      );
      await Future.wait(futures);
      expect(service.home.value, isNull);
      expect(service.isLoading.value, isTrue);

      secondCompleter.complete(
        const EhHome(currentLimit: 1000, totLimit: 5000, resetCost: 2000),
      );
      final refreshed = await forcedRefresh;
      expect(refreshed?.currentLimit, 1000);
      expect(service.home.value?.currentLimit, 1000);
      expect(service.isLoading.value, isFalse);

      // Within 60s window -> throttled.
      now = now.add(const Duration(seconds: 30));
      expect((await service.fetch())?.currentLimit, 1000);
      expect(calls, 2);

      // Past 60s window -> triggers call #3.
      now = now.add(const Duration(seconds: 61));
      expect((await service.fetch())?.currentLimit, 2000);
      expect(calls, 3);
    });

    test('A -> B -> A account switch isolates stale in-flight fetches and storage',
        () async {
      final storage = _MemoryQuotaStorage();
      String member = 'member_a';
      final fetchACompleter = Completer<EhHome?>();
      final fetchBCompleter = Completer<EhHome?>();

      final service = ImageLimitService(
        fetcher: ({bool refresh = false}) {
          if (member == 'member_a' && !fetchACompleter.isCompleted) {
            return fetchACompleter.future;
          }
          if (member == 'member_b') {
            return fetchBCompleter.future;
          }
          return Future<EhHome?>.value(
            const EhHome(currentLimit: 300, totLimit: 5000, resetCost: 600),
          );
        },
        storage: storage,
        clock: () => DateTime.utc(2026, 11, 29, 10, 0),
        memberIdProvider: () => member,
      )..onInit();

      // Start fetch for A.
      final futureA = service.fetch();
      expect(service.isLoading.value, isTrue);

      // Switch to B before A finishes -> clears state & starts B's fetch.
      member = 'member_b';
      await service.handleAccountChanged('member_b');
      final futureB = service.fetch();
      expect(service.isLoading.value, isTrue);

      // A's stale fetch resolves now -> MUST NOT leak into B or clear B's isLoading!
      fetchACompleter.complete(
        const EhHome(currentLimit: 4999, totLimit: 5000, resetCost: 9998),
      );
      await futureA;
      expect(service.home.value, isNull);
      expect(storage.entry, isNull);
      expect(service.isLoading.value, isTrue);

      // B finishes -> stored under member_b.
      fetchBCompleter.complete(
        const EhHome(currentLimit: 100, totLimit: 5000, resetCost: 200),
      );
      await futureB;
      expect(service.home.value?.currentLimit, 100);
      expect(storage.entry?.memberId, 'member_b');
      expect(service.isLoading.value, isFalse);

      // Switch back to A -> clears B immediately and fetches fresh A.
      member = 'member_a';
      await service.handleAccountChanged('member_a');
      expect(service.home.value, isNull);
      expect(storage.entry, isNull);
      await service.fetch();
      expect(service.home.value?.currentLimit, 300);
      expect(storage.entry?.memberId, 'member_a');
    });

    test('direct reset requires currentLimit == 0 after POST (rejects partial drop)',
        () async {
      bool postCalled = false;
      int nextAfterPost = 2500; // Non-zero -> must fail verification!
      final service = ImageLimitService(
        fetcher: ({bool refresh = false}) async => postCalled
            ? EhHome(
                currentLimit: nextAfterPost,
                totLimit: 5000,
                resetCost: nextAfterPost * 2,
              )
            : const EhHome(currentLimit: 5000, totLimit: 5000, resetCost: 10000),
        resetter: (_) async {
          postCalled = true;
        },
        storage: _MemoryQuotaStorage(),
        clock: () => DateTime.utc(2026, 11, 29, 12, 0),
        memberIdProvider: () => 'member_a',
      )..onInit();

      await service.fetch();
      expect(await service.resetLimits(), isFalse);
      expect(service.phase.value, ImageLimitResetPhase.failed);

      // Now simulate true reset to 0.
      postCalled = false;
      nextAfterPost = 0;
      service.home.value = const EhHome(
        currentLimit: 5000,
        totLimit: 5000,
        resetCost: 10000,
      );
      service.resetPhaseIfNotBusy();
      expect(await service.resetLimits(), isTrue);
      expect(service.phase.value, ImageLimitResetPhase.done);
    });

    test('computes insufficient and nothingToReset phases and blocks fake reset', () async {
      final service = ImageLimitService(
        fetcher: ({bool refresh = false}) async =>
            const EhHome(currentLimit: 5000, totLimit: 5000, resetCost: 10000),
        storage: _MemoryQuotaStorage(),
        clock: () => DateTime.utc(2026, 11, 29, 12, 0),
        memberIdProvider: () => 'member_a',
      )..onInit();

      expect(service.supportsDirectReset, isFalse);
      await service.fetch();
      expect(await service.resetLimits(), isFalse);

      service.gpBalance.value = 5000;
      service.resetPhaseIfNotBusy();
      expect(service.phase.value, ImageLimitResetPhase.insufficient);

      service.home.value = const EhHome(
        currentLimit: 0,
        totLimit: 5000,
        resetCost: 0,
      );
      service.resetPhaseIfNotBusy();
      expect(service.phase.value, ImageLimitResetPhase.nothingToReset);
    });
  });
}
