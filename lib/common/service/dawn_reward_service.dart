import 'dart:async';
import 'dart:convert';

import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/parser/dawn_reward_parser.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/models/base/eh_models.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/store/hive/hive.dart';
import 'package:eros_fe/widget/top_banner_queue.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// Current day state shown in E-Hentai settings for `Daily Login Reward`.
enum DawnDayStatus {
  off,
  pending,
  claimed,
  elsewhere,
}

/// Outcome returned by [DawnRewardService.checkAndClaim].
enum DawnCheckOutcome {
  disabled,
  notLoggedIn,
  alreadyCheckedToday,
  claimed,
  claimedElsewhere,
  failed,
}

typedef DawnNewsFetcher = Future<String> Function();

/// Confirms the active HTTP session is genuinely authenticated when `news.php`
/// returns HTTP 200 without `#eventpane` (since E-Hentai serves identical
/// public News HTML to expired cookies and guests).
typedef DawnSessionVerifier = Future<bool> Function();

/// Formats [instant] into its UTC calendar date (`YYYY-MM-DD`).
///
/// E-Hentai resets daily `Dawn of a New Day` rewards at `00:00 UTC`
/// (which is `08:00` in UTC+8 / Asia/Shanghai).
String formatDawnUtcDay(DateTime instant) {
  final utc = instant.toUtc();
  final y = utc.year.toString().padLeft(4, '0');
  final m = utc.month.toString().padLeft(2, '0');
  final d = utc.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Returns the local `HH:mm` representation of `00:00 UTC` for [reference].
String formatDawnLocalResetTime(DateTime reference) {
  final utc = reference.toUtc();
  final localMidnightUtc = DateTime.utc(utc.year, utc.month, utc.day).toLocal();
  final hh = localMidnightUtc.hour.toString().padLeft(2, '0');
  final mm = localMidnightUtc.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

/// Formats a local timestamp as `HH:mm`.
String formatLocalHourMinute(DateTime instant) {
  final local = instant.toLocal();
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

@immutable
class DawnAccountRecord {
  const DawnAccountRecord({
    required this.utcDay,
    required this.claimedElsewhere,
    this.claimedAt,
    this.reward,
  });

  factory DawnAccountRecord.fromJson(Map<String, dynamic> json) {
    final claimedAtMs = json['claimedAtMs'];
    final ms = claimedAtMs is int
        ? claimedAtMs
        : int.tryParse('${claimedAtMs ?? ''}');
    final rawReward = json['reward'];
    return DawnAccountRecord(
      utcDay: '${json['utcDay'] ?? ''}',
      claimedElsewhere: json['claimedElsewhere'] == true,
      claimedAt: ms != null && ms > 0
          ? DateTime.fromMillisecondsSinceEpoch(ms)
          : null,
      reward: rawReward is Map<String, dynamic>
          ? DawnReward.fromJson(rawReward)
          : null,
    );
  }

  final String utcDay;
  final bool claimedElsewhere;
  final DateTime? claimedAt;
  final DawnReward? reward;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'utcDay': utcDay,
    'claimedElsewhere': claimedElsewhere,
    if (claimedAt != null) 'claimedAtMs': claimedAt!.millisecondsSinceEpoch,
    if (reward != null) 'reward': reward!.toJson(),
  };
}

abstract class DawnRewardStorage {
  Map<String, DawnAccountRecord> readAll();
  Future<void> writeAll(Map<String, DawnAccountRecord> records);
}

class HiveDawnRewardStorage implements DawnRewardStorage {
  const HiveDawnRewardStorage();

  static const String storageKey = 'dawn_reward_records';

  @override
  Map<String, DawnAccountRecord> readAll() {
    try {
      if (!Hive.isBoxOpen(configBox)) {
        return <String, DawnAccountRecord>{};
      }
      final raw = Hive.box<String>(configBox).get(storageKey);
      if (raw == null || raw.isEmpty) {
        return <String, DawnAccountRecord>{};
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return <String, DawnAccountRecord>{};
      }
      final result = <String, DawnAccountRecord>{};
      for (final entry in decoded.entries) {
        if (entry.value is Map<String, dynamic>) {
          result[entry.key] = DawnAccountRecord.fromJson(
            entry.value as Map<String, dynamic>,
          );
        }
      }
      return result;
    } on Object {
      return <String, DawnAccountRecord>{};
    }
  }

  @override
  Future<void> writeAll(Map<String, DawnAccountRecord> records) async {
    try {
      if (!Hive.isBoxOpen(configBox)) {
        return;
      }
      final encoded = jsonEncode(<String, dynamic>{
        for (final entry in records.entries) entry.key: entry.value.toJson(),
      });
      await Hive.box<String>(configBox).put(storageKey, encoded);
    } on Object catch (error) {
      debugPrint('DawnRewardService: failed to persist records: $error');
    }
  }
}

/// Automatically claims E-Hentai's daily `Dawn of a New Day` login reward by
/// requesting `https://e-hentai.org/news.php` at most once per UTC day per
/// account (`memberId`).
class DawnRewardService extends GetxService {
  DawnRewardService({
    DawnNewsFetcher? newsFetcher,
    DawnSessionVerifier? sessionVerifier,
    DawnRewardStorage? storage,
    DateTime Function()? clock,
    this.memberIdProvider,
    this.enabledProvider,
    this.bannerQueue,
  }) : _newsFetcher = newsFetcher ?? _defaultNewsFetcher,
       _sessionVerifier = sessionVerifier ?? _defaultSessionVerifier,
       _storage = storage ?? const HiveDawnRewardStorage(),
       _clock = clock ?? DateTime.now;

  static Future<String> _defaultNewsFetcher() => getEhNewsRaw();

  /// Confirms the session is logged in via `/home.php` (no-cache) because
  /// `e-hentai.org/news.php` returns HTTP 200 with identical public HTML when
  /// cookies are expired.
  static Future<bool> _defaultSessionVerifier() async {
    try {
      final home = await getEhHome(refresh: true);
      return home != null && home.hasQuotaData;
    } on Object {
      return false;
    }
  }

  static DawnRewardService ensure() {
    if (Get.isRegistered<DawnRewardService>()) {
      return Get.find<DawnRewardService>();
    }
    return Get.put<DawnRewardService>(DawnRewardService(), permanent: true);
  }

  final DawnNewsFetcher _newsFetcher;
  final DawnSessionVerifier _sessionVerifier;
  final DawnRewardStorage _storage;
  final DateTime Function() _clock;
  @visibleForTesting
  final String? Function()? memberIdProvider;
  @visibleForTesting
  final bool Function()? enabledProvider;
  @visibleForTesting
  final TopBannerQueue? bannerQueue;

  final Map<String, DawnAccountRecord> _records = <String, DawnAccountRecord>{};
  final Map<String, Future<DawnCheckOutcome>> _inFlightByKey =
      <String, Future<DawnCheckOutcome>>{};
  final Rx<DawnAccountRecord?> currentRecord = Rx<DawnAccountRecord?>(null);
  final RxBool isChecking = false.obs;

  int _sessionEpoch = 0;
  Worker? _userWorker;
  Worker? _settingWorker;
  String _lastMemberId = '';
  String _lastCredentialFingerprint = '';

  int get sessionEpoch => _sessionEpoch;

  DateTime get now => _clock();

  bool get isEnabled {
    if (enabledProvider != null) {
      return enabledProvider!();
    }
    if (!Get.isRegistered<EhSettingService>()) {
      return true;
    }
    try {
      return Get.find<EhSettingService>().autoClaimDawn;
    } on Object {
      return true;
    }
  }

  String _currentMemberId() {
    if (memberIdProvider != null) {
      return memberIdProvider!()?.trim() ?? '';
    }
    if (!Get.isRegistered<UserController>()) {
      return '';
    }
    final userCtrl = Get.find<UserController>();
    if (!userCtrl.isLogin) {
      return '';
    }
    return userCtrl.user.value.memberId?.trim() ?? '';
  }

  String _currentCredentialFingerprint() {
    if (memberIdProvider != null || !Get.isRegistered<UserController>()) {
      return '';
    }
    final userCtrl = Get.find<UserController>();
    if (!userCtrl.isLogin) {
      return '';
    }
    final user = userCtrl.user.value;
    final parts = <String>[
      user.passHash?.trim() ?? '',
      user.igneous?.trim() ?? '',
      user.cfClearance?.trim() ?? '',
      user.cfDuid?.trim() ?? '',
      user.sk?.trim() ?? '',
      user.userAgent?.trim() ?? '',
    ];
    if (parts.every((part) => part.isEmpty)) {
      return '';
    }
    return parts.join('|');
  }

  String _sessionSignature() =>
      '${_currentMemberId()}|${_currentCredentialFingerprint()}';

  DawnAccountRecord? recordFor(String memberId) => _records[memberId.trim()];

  /// Resolves the UI state for the active account on the current UTC day.
  DawnDayStatus currentDayStatus() {
    if (!isEnabled) {
      return DawnDayStatus.off;
    }
    final rec = currentRecord.value;
    final todayUtc = formatDawnUtcDay(_clock());
    if (rec == null || rec.utcDay != todayUtc) {
      return DawnDayStatus.pending;
    }
    if (rec.claimedElsewhere) {
      return DawnDayStatus.elsewhere;
    }
    return DawnDayStatus.claimed;
  }

  @override
  void onInit() {
    super.onInit();
    _records.addAll(_storage.readAll());
    _lastMemberId = _currentMemberId();
    _lastCredentialFingerprint = _currentCredentialFingerprint();
    currentRecord.value = _lastMemberId.isEmpty ? null : _records[_lastMemberId];
    _attachWatchers();
  }

  @override
  void onClose() {
    _userWorker?.dispose();
    _userWorker = null;
    _settingWorker?.dispose();
    _settingWorker = null;
    super.onClose();
  }

  void _attachWatchers() {
    if (memberIdProvider == null && Get.isRegistered<UserController>()) {
      final userCtrl = Get.find<UserController>();
      _userWorker = ever<User>(userCtrl.user, (_) {
        unawaited(
          handleAccountChanged(
            _currentMemberId(),
            credentialFingerprint: _currentCredentialFingerprint(),
          ),
        );
      });
    }
    if (enabledProvider == null && Get.isRegistered<EhSettingService>()) {
      try {
        final setting = Get.find<EhSettingService>();
        _settingWorker = ever<bool>(setting.autoClaimDawnObs, (enabled) {
          if (enabled && _currentMemberId().isNotEmpty) {
            unawaited(checkAndClaim());
          }
        });
      } on Object {
        // Test stubs implementing EhSettingService may omit autoClaimDawnObs.
      }
    }
  }

  void _syncCheckingFlag() {
    final active = _currentMemberId();
    if (active.isEmpty) {
      isChecking.value = false;
      return;
    }
    final prefix = '$_sessionEpoch:$active:';
    isChecking.value = _inFlightByKey.keys.any((key) => key.startsWith(prefix));
  }

  /// Syncs per-account state when switching accounts, re-authenticating
  /// (including Cloudflare-only credential refreshes), or signing out, drops
  /// stale queued banners owned by the previous account, and checks today's
  /// reward once for the newly signed-in account.
  Future<DawnCheckOutcome?> handleAccountChanged(
    String nextMemberId, {
    String? passHash,
    String? credentialFingerprint,
    bool forceReauth = false,
  }) async {
    final normalized = nextMemberId.trim();
    final effectiveFingerprint = (credentialFingerprint ??
            (passHash != null ? passHash.trim() : _currentCredentialFingerprint()))
        .trim();
    final accountChanged = normalized != _lastMemberId;
    final credentialsRefreshed =
        !accountChanged &&
        normalized.isNotEmpty &&
        (forceReauth ||
            (effectiveFingerprint.isNotEmpty &&
                effectiveFingerprint != _lastCredentialFingerprint));

    if (!accountChanged && !credentialsRefreshed) {
      return null;
    }
    _sessionEpoch++;
    _lastMemberId = normalized;
    _lastCredentialFingerprint = effectiveFingerprint;
    currentRecord.value = normalized.isEmpty ? null : _records[normalized];
    (bannerQueue ?? (Get.isRegistered<TopBannerQueue>() ? TopBannerQueue.ensure() : null))
        ?.dismissForAccount(normalized);
    _syncCheckingFlag();
    if (normalized.isEmpty) {
      return null;
    }
    return checkAndClaim();
  }

  /// Invalidates any pre-reauth in-flight Dawn check for the active account
  /// (even when `memberId` and tracked `User` fields are unchanged, e.g., a
  /// cookie-jar-only Cloudflare verification) and triggers a fresh check.
  Future<DawnCheckOutcome?> handleReauthenticated({String? memberId}) {
    final resolved = (memberId ?? _currentMemberId()).trim();
    if (resolved.isEmpty) {
      return Future<DawnCheckOutcome?>.value(null);
    }
    return handleAccountChanged(resolved, forceReauth: true);
  }

  /// Checks `https://e-hentai.org/news.php` if the active account has not yet
  /// been checked on the current UTC day.
  ///
  /// - Same UTC day already checked -> returns immediately with zero network.
  /// - `#eventpane` contains `dawn of a new day` -> saves record & enqueues
  ///   owner-bound top banner.
  /// - Valid News HTML without Dawn (including Random Encounter) -> confirms
  ///   active session via [_sessionVerifier]; only marks `elsewhere` if
  ///   authenticated. Expired cookies or unverified/challenge HTML leave today
  ///   unchecked so login recovery can claim later the same UTC day.
  /// - Older UTC day slow responses never overwrite a newer UTC day record.
  Future<DawnCheckOutcome> checkAndClaim({bool force = false}) {
    if (!isEnabled) {
      return Future<DawnCheckOutcome>.value(DawnCheckOutcome.disabled);
    }
    final memberId = _currentMemberId();
    if (memberId.isEmpty) {
      return Future<DawnCheckOutcome>.value(DawnCheckOutcome.notLoggedIn);
    }
    final todayUtc = formatDawnUtcDay(_clock());
    final existing = _records[memberId];
    if (!force &&
        existing != null &&
        existing.utcDay.compareTo(todayUtc) >= 0) {
      currentRecord.value = existing;
      return Future<DawnCheckOutcome>.value(
        DawnCheckOutcome.alreadyCheckedToday,
      );
    }

    final epochAtStart = _sessionEpoch;
    final flightKey = '$epochAtStart:$memberId:$todayUtc';
    final inFlight = _inFlightByKey[flightKey];
    if (inFlight != null) {
      return inFlight;
    }

    final sigAtStart = _sessionSignature();
    final future = _performCheck(
      memberId: memberId,
      todayUtc: todayUtc,
      epochAtStart: epochAtStart,
      sigAtStart: sigAtStart,
      force: force,
    );
    _inFlightByKey[flightKey] = future;
    _syncCheckingFlag();
    future.whenComplete(() {
      if (identical(_inFlightByKey[flightKey], future)) {
        _inFlightByKey.remove(flightKey);
      }
      _syncCheckingFlag();
    });
    return future;
  }

  bool _isSameSession(int epochAtStart, String sigAtStart) =>
      _sessionEpoch == epochAtStart && _sessionSignature() == sigAtStart;

  Future<DawnCheckOutcome> _performCheck({
    required String memberId,
    required String todayUtc,
    required int epochAtStart,
    required String sigAtStart,
    required bool force,
  }) async {
    try {
      final html = await _newsFetcher();
      if (!_isSameSession(epochAtStart, sigAtStart)) {
        return DawnCheckOutcome.failed;
      }
      if (!isValidEhNewsHtml(html)) {
        return DawnCheckOutcome.failed;
      }

      final reward = parseDawnRewardHtml(html);
      if (reward == null) {
        final authenticated = await _sessionVerifier();
        if (!_isSameSession(epochAtStart, sigAtStart) || !authenticated) {
          return DawnCheckOutcome.failed;
        }
      }

      final checkedAt = _clock();
      // If a reward was actually awarded after crossing 00:00 UTC in flight,
      // attribute it to the response's UTC day so the new day isn't later
      // overwritten as `elsewhere`; when no reward was present, stick to the
      // request's start UTC day so a pre-midnight check never skips the new day.
      final String recordUtcDay =
          reward != null ? formatDawnUtcDay(checkedAt) : todayUtc;

      // Never let a slow response overwrite a newer UTC day or downgrade an
      // already-claimed same-day record (even with `force: true`). If a
      // concurrent cross-midnight request already marked the new day as
      // `elsewhere` before the request that actually received today's Dawn
      // `#eventpane` finished, allow upgrading that same-day `elsewhere`
      // record with the real reward.
      final latestExisting = _records[memberId];
      if (latestExisting != null) {
        final dayCmp = latestExisting.utcDay.compareTo(recordUtcDay);
        if (dayCmp > 0) {
          return DawnCheckOutcome.alreadyCheckedToday;
        }
        final canUpgradeSameDayElsewhere =
            dayCmp == 0 && latestExisting.claimedElsewhere && reward != null;
        if (dayCmp == 0 && !canUpgradeSameDayElsewhere) {
          if (!force || !latestExisting.claimedElsewhere) {
            return DawnCheckOutcome.alreadyCheckedToday;
          }
        }
      }

      final record = DawnAccountRecord(
        utcDay: recordUtcDay,
        claimedElsewhere: reward == null,
        claimedAt: checkedAt,
        reward: reward,
      );
      _records[memberId] = record;
      if (_isSameSession(epochAtStart, sigAtStart)) {
        currentRecord.value = record;
      }
      await _storage.writeAll(_records);

      if (reward != null && _isSameSession(epochAtStart, sigAtStart)) {
        final queue = bannerQueue ?? TopBannerQueue.ensure();
        queue.enqueueDawnReward(
          reward,
          id: 'dawn-reward-$memberId-$recordUtcDay',
          ownerMemberId: memberId,
          shouldDisplay: () => _currentMemberId() == memberId,
        );
        return DawnCheckOutcome.claimed;
      }
      return reward != null
          ? DawnCheckOutcome.claimed
          : DawnCheckOutcome.claimedElsewhere;
    } on Object catch (error) {
      debugPrint('DawnRewardService: check failed (will retry later): $error');
      return DawnCheckOutcome.failed;
    }
  }
}
