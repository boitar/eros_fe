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

/// Sanitized `/home.php` HTML samples (no account identifiers or balances).
const String _kHomeNormalHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <div class="homebox">
      <p>You are currently at <strong>1,240</strong> towards a limit of <strong>5,000</strong>.</p>
      <p>Reset Cost: <strong>2,480</strong> GP</p>
    </div>
  </div>
</body>
</html>
''';

const String _kHomeHdLockedHtml = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <div class="homebox">
      <p>Viewing high-resolution images can be limited for this network.</p>
      <p>Unlock Cost: <strong>10,000</strong> GP</p>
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

      const hdLocked = EhHome(
        highResolutionLimited: true,
        unlockCost: 10000,
      );
      expect(hdLocked.isHdLocked, isTrue);
      expect(hdLocked.hasQuotaData, isTrue);
      expect(hdLocked.ratio, 0.0);
      expect(hdLocked.isExhausted, isFalse);

      // Missing currentLimit is NOT valid normal quota data.
      const incomplete = EhHome(totLimit: 5000);
      expect(incomplete.hasQuotaData, isFalse);

      // Corrupted cache JSON numeric fields are rejected instead of coerced to 0.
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
            'high-resolutionLimited': true,
            'unlockCost': 'nan',
          },
        },
      );
      expect(corruptUnlock.home.hasQuotaData, isFalse);
    });

    test('parserEhHome parses valid HTML and rejects malformed or incomplete HTML',
        () {
      final normal = parserEhHome(_kHomeNormalHtml);
      expect(normal.currentLimit, 1240);
      expect(normal.totLimit, 5000);
      expect(normal.resetCost, 2480);
      expect(normal.isHdLocked, isFalse);

      final locked = parserEhHome(_kHomeHdLockedHtml);
      expect(locked.isHdLocked, isTrue);
      expect(locked.unlockCost, 10000);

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
