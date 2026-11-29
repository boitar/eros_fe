import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/parser/dawn_reward_parser.dart';
import 'package:eros_fe/common/service/dawn_reward_service.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/models/user.dart';
import 'package:eros_fe/network/app_dio/pdio.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/pages/setting/account_session_page.dart';
import 'package:eros_fe/widget/top_banner_queue.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _TestUserController extends GetxController implements UserController {
  _TestUserController(User initial) : user = initial.obs;

  @override
  final Rx<User> user;

  @override
  bool get isLogin =>
      (user.value.memberId?.trim().isNotEmpty ?? false) &&
      (user.value.passHash?.trim().isNotEmpty ?? false);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Sanitized HTML fixtures (no memberId, username, cookies, or balances).
const String _kHtmlDawnBasic = '''
<!DOCTYPE html>
<html>
<body>
  <div id="eventpane">
    <p>It is the dawn of a new day!</p>
    <p>Reflecting on your journey so far, you find that you are a little wiser. You gain 20 EXP, 500 Credits!</p>
  </div>
  <div id="newsouter"></div>
</body>
</html>
''';

const String _kHtmlDawnAllRewards = '''
<!DOCTYPE html>
<html>
<body>
  <div id="eventpane">
    <p>It is the dawn of a new day!</p>
    <p>You gain 1,250 EXP, 3,400 Credits, 250 GP and 2 Hath!</p>
  </div>
  <div id="newsouter"></div>
</body>
</html>
''';

const String _kHtmlRandomEncounterOnly = '''
<!DOCTYPE html>
<html>
<body>
  <div id="eventpane">
    <p>You have encountered a monster!</p>
    <p>Click here to fight in the HentaiVerse.</p>
  </div>
  <div id="newsouter"></div>
</body>
</html>
''';

const String _kHtmlNoEventPane = '''
<!DOCTYPE html>
<html>
<body>
  <div id="newsouter">
    <div id="newsinner">
      <h1>E-Hentai News</h1>
      <p>Regular site announcement without any event popup.</p>
    </div>
  </div>
</body>
</html>
''';

const String _kHtmlLoginRequired = '''
<!DOCTYPE html>
<html>
<body>
  <div class="stuffbox">
    <p>This page requires you to log on.</p>
  </div>
</body>
</html>
''';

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
    tempDir = Directory.systemTemp.createTempSync('eros_dawn_reward_test_');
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

  group('UTC day boundary (Beijing UTC+8)', () {
    test('Beijing 07:59 and 08:00 map to two distinct UTC days', () {
      final bj0759 = DateTime.parse('2026-11-29T07:59:00+08:00');
      final bj0800 = DateTime.parse('2026-11-29T08:00:00+08:00');

      expect(formatDawnUtcDay(bj0759), '2026-11-28');
      expect(formatDawnUtcDay(bj0800), '2026-11-29');
      expect(formatDawnUtcDay(bj0759), isNot(formatDawnUtcDay(bj0800)));
    });

    test('Beijing 00:30 and 07:30 map to the same UTC day', () {
      final bj0030 = DateTime.parse('2026-11-29T00:30:00+08:00');
      final bj0730 = DateTime.parse('2026-11-29T07:30:00+08:00');

      expect(formatDawnUtcDay(bj0030), '2026-11-28');
      expect(formatDawnUtcDay(bj0730), '2026-11-28');
      expect(formatDawnUtcDay(bj0030), formatDawnUtcDay(bj0730));
    });

    test('service skips request between 00:30 and 07:30 BJ, claims again at 08:00 BJ',
        () async {
      DateTime now = DateTime.parse('2026-11-29T00:30:00+08:00');
      int fetchCount = 0;
      final storage = _MemoryDawnStorage();
      final queue = TopBannerQueue();

      final service = DawnRewardService(
        newsFetcher: () async {
          fetchCount++;
          return _kHtmlDawnBasic;
        },
        sessionVerifier: () async => true,
        storage: storage,
        clock: () => now,
        memberIdProvider: () => 'member_alpha',
        enabledProvider: () => true,
        bannerQueue: queue,
      )..onInit();

      expect(await service.checkAndClaim(), DawnCheckOutcome.claimed);
      expect(fetchCount, 1);

      now = DateTime.parse('2026-11-29T07:30:00+08:00');
      expect(
        await service.checkAndClaim(),
        DawnCheckOutcome.alreadyCheckedToday,
      );
      expect(fetchCount, 1);

      now = DateTime.parse('2026-11-29T07:59:00+08:00');
      expect(
        await service.checkAndClaim(),
        DawnCheckOutcome.alreadyCheckedToday,
      );
      expect(fetchCount, 1);

      now = DateTime.parse('2026-11-29T08:00:00+08:00');
      expect(await service.checkAndClaim(), DawnCheckOutcome.claimed);
      expect(fetchCount, 2);
    });
  });

  group('#eventpane HTML parser (3 sanitized scenarios + auth HTML validation)', () {
    test('1. parses Dawn of a New Day with EXP/Credits and optional GP/Hath', () {
      expect(isValidEhNewsHtml(_kHtmlDawnBasic), isTrue);
      final basic = parseDawnRewardHtml(_kHtmlDawnBasic);
      expect(basic, isNotNull);
      expect(basic!.exp, 20);
      expect(basic.credits, 500);
      expect(basic.gp, isNull);
      expect(basic.hath, isNull);
      expect(basic.summary, '+20 EXP · +500 Credits');

      final full = parseDawnRewardHtml(_kHtmlDawnAllRewards);
      expect(full, isNotNull);
      expect(full!.exp, 1250);
      expect(full.credits, 3400);
      expect(full.gp, 250);
      expect(full.hath, 2);
      expect(full.summary, '+1,250 EXP · +3,400 Credits · +250 GP · +2 Hath');
    });

    test('2. ignores HentaiVerse Random Encounter in #eventpane', () {
      expect(isValidEhNewsHtml(_kHtmlRandomEncounterOnly), isTrue);
      expect(parseDawnRewardHtml(_kHtmlRandomEncounterOnly), isNull);
    });

    test('3. returns null when #eventpane is absent and rejects login/challenge pages', () {
      expect(isValidEhNewsHtml(_kHtmlNoEventPane), isTrue);
      expect(parseDawnRewardHtml(_kHtmlNoEventPane), isNull);
      expect(isValidEhNewsHtml(_kHtmlLoginRequired), isFalse);
      expect(isValidEhNewsHtml('<html><body>Just a moment...</body></html>'), isFalse);
    });
  });

  group('DawnRewardService auth verification, concurrency & account switching', () {
    test('expired cookie returning guest HTTP 200 does NOT mark UTC day as elsewhere',
        () async {
      final now = DateTime.utc(2026, 11, 29, 2, 0);
      final storage = _MemoryDawnStorage();
      final queue = TopBannerQueue();
      bool sessionAuthenticated = false;
      String newsResponse = _kHtmlNoEventPane;

      final service = DawnRewardService(
        newsFetcher: () async => newsResponse,
        sessionVerifier: () async => sessionAuthenticated,
        storage: storage,
        clock: () => now,
        memberIdProvider: () => 'member_a',
        enabledProvider: () => true,
        bannerQueue: queue,
      )..onInit();

      // Cookie expired -> news.php returns guest HTTP 200, verifier returns false.
      expect(await service.checkAndClaim(), DawnCheckOutcome.failed);
      expect(service.currentDayStatus(), DawnDayStatus.pending);
      expect(storage.data.containsKey('member_a'), isFalse);

      // User re-authenticates later the same UTC day -> retries & claims!
      sessionAuthenticated = true;
      newsResponse = _kHtmlDawnBasic;
      expect(await service.checkAndClaim(), DawnCheckOutcome.claimed);
      expect(service.currentDayStatus(), DawnDayStatus.claimed);
      expect(queue.active.value, isNotNull);
    });

    test('silently records elsewhere for verified session without Dawn', () async {
      final now = DateTime.utc(2026, 11, 29, 2, 0);
      final storage = _MemoryDawnStorage();
      final queue = TopBannerQueue();
      int calls = 0;

      final service = DawnRewardService(
        newsFetcher: () async {
          calls++;
          return _kHtmlRandomEncounterOnly;
        },
        sessionVerifier: () async => true,
        storage: storage,
        clock: () => now,
        memberIdProvider: () => 'member_a',
        enabledProvider: () => true,
        bannerQueue: queue,
      )..onInit();

      expect(await service.checkAndClaim(), DawnCheckOutcome.claimedElsewhere);
      expect(service.currentDayStatus(), DawnDayStatus.elsewhere);
      expect(queue.active.value, isNull);
      expect(calls, 1);

      expect(
        await service.checkAndClaim(),
        DawnCheckOutcome.alreadyCheckedToday,
      );
      expect(calls, 1);
    });

    test('slow response from previous UTC day never overwrites a newer UTC day record',
        () async {
      DateTime now = DateTime.utc(2026, 11, 28, 23, 59, 50);
      final day1Completer = Completer<String>();
      final storage = _MemoryDawnStorage();
      final queue = TopBannerQueue();
      int call = 0;

      final service = DawnRewardService(
        newsFetcher: () {
          call++;
          if (call == 1) {
            return day1Completer.future;
          }
          return Future<String>.value(_kHtmlDawnAllRewards);
        },
        sessionVerifier: () async => true,
        storage: storage,
        clock: () => now,
        memberIdProvider: () => 'member_a',
        enabledProvider: () => true,
        bannerQueue: queue,
      )..onInit();

      // Start day 1 check just before midnight UTC.
      final day1Future = service.checkAndClaim();

      // Cross 00:00 UTC -> day 2 check starts and completes first.
      now = DateTime.utc(2026, 11, 29, 0, 0, 5);
      expect(await service.checkAndClaim(), DawnCheckOutcome.claimed);
      expect(service.recordFor('member_a')?.utcDay, '2026-11-29');
      expect(service.recordFor('member_a')?.reward?.exp, 1250);

      // Slow day 1 response resolves afterwards -> MUST NOT overwrite day 2!
      day1Completer.complete(_kHtmlDawnBasic);
      expect(await day1Future, DawnCheckOutcome.alreadyCheckedToday);
      expect(service.recordFor('member_a')?.utcDay, '2026-11-29');
      expect(service.recordFor('member_a')?.reward?.exp, 1250);
    });

    test('switching accounts drops previous account banners and isolates in-flight checks',
        () async {
      final now = DateTime.utc(2026, 11, 29, 4, 0);
      String activeMember = 'member_a';
      final completerA = Completer<String>();
      final storage = _MemoryDawnStorage();
      final queue = TopBannerQueue();

      final service = DawnRewardService(
        newsFetcher: () {
          if (activeMember == 'member_a') {
            return completerA.future;
          }
          return Future<String>.value(_kHtmlDawnBasic);
        },
        sessionVerifier: () async => true,
        storage: storage,
        clock: () => now,
        memberIdProvider: () => activeMember,
        enabledProvider: () => true,
        bannerQueue: queue,
      )..onInit();

      // Start A's check, then switch to B before A resolves.
      final futureA = service.checkAndClaim();
      activeMember = 'member_b';
      expect(
        await service.handleAccountChanged('member_b'),
        DawnCheckOutcome.claimed,
      );
      expect(queue.active.value?.ownerMemberId, 'member_b');

      // A's stale response completes -> discarded, never replaces B's banner!
      completerA.complete(_kHtmlDawnAllRewards);
      expect(await futureA, DawnCheckOutcome.failed);
      expect(queue.active.value?.ownerMemberId, 'member_b');
      expect(service.recordFor('member_a'), isNull);

      // Signing out clears B's banner immediately.
      activeMember = '';
      await service.handleAccountChanged('');
      expect(queue.active.value, isNull);
    });

    test('A -> B -> A and same-account re-auth do NOT coalesce onto invalidated in-flight future',
        () async {
      final now = DateTime.utc(2026, 11, 29, 4, 0);
      String activeMember = 'member_a';
      final completerOldA = Completer<String>();
      int aCalls = 0;
      final storage = _MemoryDawnStorage();
      final queue = TopBannerQueue();

      final service = DawnRewardService(
        newsFetcher: () {
          if (activeMember == 'member_a') {
            aCalls++;
            if (aCalls == 1) {
              return completerOldA.future;
            }
            return Future<String>.value(_kHtmlDawnBasic);
          }
          return Future<String>.value(_kHtmlNoEventPane);
        },
        sessionVerifier: () async => true,
        storage: storage,
        clock: () => now,
        memberIdProvider: () => activeMember,
        enabledProvider: () => true,
        bannerQueue: queue,
      )..onInit();

      // Start A's first check (stays pending).
      final oldAFuture = service.checkAndClaim();
      expect(aCalls, 1);

      // Switch A -> B -> A before oldAFuture completes.
      activeMember = 'member_b';
      await service.handleAccountChanged('member_b');

      activeMember = 'member_a';
      final newAResult = await service.handleAccountChanged('member_a');
      expect(aCalls, 2);
      expect(newAResult, DawnCheckOutcome.claimed);
      expect(service.recordFor('member_a')?.reward?.exp, 20);
      expect(queue.active.value?.ownerMemberId, 'member_a');

      // Completing the invalidated old future must be ignored cleanly.
      completerOldA.complete(_kHtmlNoEventPane);
      expect(await oldAFuture, DawnCheckOutcome.failed);
      expect(service.recordFor('member_a')?.reward?.exp, 20);
    });

    test('reward received after crossing 00:00 UTC in flight is recorded on the new UTC day',
        () async {
      DateTime now = DateTime.utc(2026, 11, 28, 23, 59, 58);
      final completer = Completer<String>();
      final storage = _MemoryDawnStorage();
      final queue = TopBannerQueue();

      final service = DawnRewardService(
        newsFetcher: () => completer.future,
        sessionVerifier: () async => true,
        storage: storage,
        clock: () => now,
        memberIdProvider: () => 'member_midnight',
        enabledProvider: () => true,
        bannerQueue: queue,
      )..onInit();

      final pending = service.checkAndClaim();
      // Server finishes awarding Dawn 4 seconds later, on 2026-11-29 UTC.
      now = DateTime.utc(2026, 11, 29, 0, 0, 2);
      completer.complete(_kHtmlDawnBasic);

      expect(await pending, DawnCheckOutcome.claimed);
      expect(service.recordFor('member_midnight')?.utcDay, '2026-11-29');
      expect(service.currentDayStatus(), DawnDayStatus.claimed);
    });

    test('cross-midnight ordering race upgrades same-day elsewhere record when actual Dawn reward arrives later',
        () async {
      DateTime now = DateTime.utc(2026, 11, 28, 23, 59, 59);
      final day1Completer = Completer<String>();
      final day2Completer = Completer<String>();
      int calls = 0;
      final storage = _MemoryDawnStorage();
      final queue = TopBannerQueue();

      final service = DawnRewardService(
        newsFetcher: () {
          calls++;
          return calls == 1 ? day1Completer.future : day2Completer.future;
        },
        sessionVerifier: () async => true,
        storage: storage,
        clock: () => now,
        memberIdProvider: () => 'member_race',
        enabledProvider: () => true,
        bannerQueue: queue,
      )..onInit();

      // Request #1 starts just before midnight UTC (hits server right after midnight).
      final req1 = service.checkAndClaim();
      // Clock crosses midnight UTC; Request #2 starts on the new UTC day.
      now = DateTime.utc(2026, 11, 29, 0, 0, 1);
      final req2 = service.checkAndClaim();
      expect(calls, 2);

      // Request #2 finishes FIRST without #eventpane -> records 2026-11-29 as elsewhere.
      day2Completer.complete(_kHtmlNoEventPane);
      expect(await req2, DawnCheckOutcome.claimedElsewhere);
      expect(service.recordFor('member_race')?.utcDay, '2026-11-29');
      expect(service.recordFor('member_race')?.claimedElsewhere, isTrue);
      expect(queue.active.value, isNull);

      // Request #1 finishes SECOND with the real Dawn #eventpane awarded after midnight ->
      // MUST upgrade the 2026-11-29 record to claimed and enqueue the Dawn banner!
      now = DateTime.utc(2026, 11, 29, 0, 0, 2);
      day1Completer.complete(_kHtmlDawnBasic);
      expect(await req1, DawnCheckOutcome.claimed);
      expect(service.recordFor('member_race')?.utcDay, '2026-11-29');
      expect(service.recordFor('member_race')?.claimedElsewhere, isFalse);
      expect(service.recordFor('member_race')?.reward?.exp, 20);
      expect(service.currentDayStatus(), DawnDayStatus.claimed);
      expect(queue.active.value?.ownerMemberId, 'member_race');
    });

    test('same-account Cloudflare-only credential update and jar-only re-auth advance epoch and never coalesce onto stale Future',
        () async {
      Get.reset();
      addTearDown(Get.reset);
      final userCtrl = _TestUserController(
        const User(
          memberId: 'member_cf',
          passHash: 'same_hash',
          cfClearance: 'cf_old',
        ),
      );
      Get.put<UserController>(userCtrl, permanent: true);

      final completer1 = Completer<String>();
      final completer2 = Completer<String>();
      final completer3 = Completer<String>();
      int calls = 0;
      final queue = TopBannerQueue();

      final service = DawnRewardService(
        newsFetcher: () {
          calls++;
          if (calls == 1) {
            return completer1.future;
          }
          if (calls == 2) {
            return completer2.future;
          }
          return completer3.future;
        },
        sessionVerifier: () async => true,
        storage: _MemoryDawnStorage(),
        clock: () => DateTime.utc(2026, 11, 29, 6, 0),
        enabledProvider: () => true,
        bannerQueue: queue,
      )..onInit();
      addTearDown(service.onClose);

      // Initial check hangs with stale cf_clearance.
      final f1 = service.checkAndClaim();
      expect(calls, 1);
      final epoch1 = service.sessionEpoch;

      // 1) Cloudflare-only re-auth changes cfClearance (memberId & passHash unchanged).
      userCtrl.user(
        const User(
          memberId: 'member_cf',
          passHash: 'same_hash',
          cfClearance: 'cf_new',
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(service.sessionEpoch, epoch1 + 1);
      expect(calls, 2);

      // 2) Jar-only re-auth where User fields stay identical still bumps epoch via handleReauthenticated().
      final epoch2 = service.sessionEpoch;
      final f3 = service.handleReauthenticated();
      expect(service.sessionEpoch, epoch2 + 1);
      expect(calls, 3);

      // Complete fresh request #3 -> claims Dawn cleanly.
      completer3.complete(_kHtmlDawnBasic);
      expect(await f3, DawnCheckOutcome.claimed);
      expect(service.recordFor('member_cf')?.reward?.exp, 20);

      // Stale pre-reauth futures completing later are ignored.
      completer1.complete(_kHtmlNoEventPane);
      completer2.complete(_kHtmlNoEventPane);
      expect(await f1, DawnCheckOutcome.failed);
      expect(service.recordFor('member_cf')?.claimedElsewhere, isFalse);
    });

    test('production performPasswordReauthWithDawnSync advances epoch once when cookie interceptor updates User before login returns',
        () async {
      Get.reset();
      addTearDown(Get.reset);
      final userCtrl = _TestUserController(
        const User(memberId: 'member_pwd', passHash: 'hash_old'),
      );
      Get.put<UserController>(userCtrl, permanent: true);

      final claimCompleter = Completer<String>();
      int calls = 0;
      final queue = TopBannerQueue();

      final service = DawnRewardService(
        newsFetcher: () {
          calls++;
          return claimCompleter.future;
        },
        sessionVerifier: () async => true,
        storage: _MemoryDawnStorage(),
        clock: () => DateTime.utc(2026, 11, 29, 7, 0),
        enabledProvider: () => true,
        bannerQueue: queue,
      )..onInit();
      addTearDown(service.onClose);

      final epochBeforeLogin = service.sessionEpoch;

      // Invoke the real production helper; inside loginAction simulate
      // EhCookieInterceptor.onResponse mutating UserController.user before
      // userLogin() resolves.
      await performPasswordReauthWithDawnSync(
        userCtrl: userCtrl,
        dawnService: service,
        loginAction: () async {
          userCtrl.user(
            const User(memberId: 'member_pwd', passHash: 'hash_new'),
          );
          await Future<void>.delayed(Duration.zero);
          return const User(memberId: 'member_pwd', passHash: 'hash_new');
        },
      );
      await Future<void>.delayed(Duration.zero);

      // Must advance epoch ONCE (not twice!) and keep the single Dawn claim alive.
      expect(service.sessionEpoch, epochBeforeLogin + 1);
      expect(calls, 1);

      claimCompleter.complete(_kHtmlDawnBasic);
      await Future<void>.delayed(Duration.zero);
      expect(service.recordFor('member_pwd')?.claimedElsewhere, isFalse);
      expect(service.recordFor('member_pwd')?.reward?.exp, 20);
      expect(queue.active.value?.ownerMemberId, 'member_pwd');
    });

    test('force: true cannot overwrite a newer UTC day or downgrade an already-claimed same-day record',
        () async {
      DateTime now = DateTime.utc(2026, 11, 29, 8, 0);
      final storage = _MemoryDawnStorage();
      final queue = TopBannerQueue();
      bool returnNoEventPane = false;

      final service = DawnRewardService(
        newsFetcher: () async =>
            returnNoEventPane ? _kHtmlNoEventPane : _kHtmlDawnBasic,
        sessionVerifier: () async => true,
        storage: storage,
        clock: () => now,
        memberIdProvider: () => 'member_force',
        enabledProvider: () => true,
        bannerQueue: queue,
      )..onInit();

      expect(await service.checkAndClaim(), DawnCheckOutcome.claimed);
      expect(service.recordFor('member_force')?.reward?.exp, 20);

      // Even with force: true, an elsewhere response cannot downgrade an already-claimed day.
      returnNoEventPane = true;
      expect(
        await service.checkAndClaim(force: true),
        DawnCheckOutcome.alreadyCheckedToday,
      );
      expect(service.recordFor('member_force')?.claimedElsewhere, isFalse);
      expect(service.recordFor('member_force')?.reward?.exp, 20);

      // Even with force: true, an older UTC day check cannot overwrite 2026-11-29.
      now = DateTime.utc(2026, 11, 28, 23, 0);
      expect(
        await service.checkAndClaim(force: true),
        DawnCheckOutcome.alreadyCheckedToday,
      );
      expect(service.recordFor('member_force')?.utcDay, '2026-11-29');
    });

    test('disabled setting performs zero network calls', () async {
      int calls = 0;
      final service = DawnRewardService(
        newsFetcher: () async {
          calls++;
          return _kHtmlDawnBasic;
        },
        sessionVerifier: () async => true,
        storage: _MemoryDawnStorage(),
        clock: () => DateTime.utc(2026, 11, 29, 4, 0),
        memberIdProvider: () => 'member_a',
        enabledProvider: () => false,
        bannerQueue: TopBannerQueue(),
      )..onInit();

      expect(service.currentDayStatus(), DawnDayStatus.off);
      expect(await service.checkAndClaim(), DawnCheckOutcome.disabled);
      expect(calls, 0);
    });
  });

  group('getEhNewsRaw production default network contract', () {
    test('uses production default noCache + no error-cache fallback on e-hentai.org/news.php',
        () async {
      final client = _CapturingHttpClient(_kHtmlNoEventPane);

      // Do NOT inject options — verify real production defaults!
      final html = await getEhNewsRaw(httpClient: client);

      expect(html, _kHtmlNoEventPane);
      expect(client.capturedUrl, '${EHConst.EH_BASE_URL}/news.php');
      final parsedCache = CacheOptions.fromExtra(
        RequestOptions(
          path: client.capturedUrl!,
          extra: client.capturedOptions?.extra,
        ),
      );
      expect(parsedCache, isNotNull);
      expect(parsedCache!.policy, CachePolicy.noCache);
      expect(parsedCache.hitCacheOnErrorExcept, isNull);
    });
  });
}
