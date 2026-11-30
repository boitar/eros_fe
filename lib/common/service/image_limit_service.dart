import 'dart:async';
import 'dart:convert';

import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/models/base/eh_models.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/store/hive/hive.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// Lifecycle phase of an image-limit reset inside [ImageLimitService].
///
/// Stored on the service (rather than local widget state) so folding/unfolding
/// a Duo screen or switching sheets keeps in-flight state intact.
enum ImageLimitResetPhase {
  idle,
  insufficient,
  nothingToReset,
  submitting,
  verifying,
  done,
  failed,
}

typedef ImageLimitFetcher = Future<EhHome?> Function({bool refresh});
typedef ImageLimitResetter = Future<void> Function(EhHome current);

@immutable
class ImageLimitCacheEntry {
  const ImageLimitCacheEntry({
    required this.home,
    required this.memberId,
    this.syncedAt,
  });

  factory ImageLimitCacheEntry.fromJson(Map<String, dynamic> json) {
    final rawHome = json['home'];
    final home = rawHome is Map<String, dynamic>
        ? _parseStrictEhHome(rawHome)
        : const EhHome();
    final syncedRaw = json['syncedAtMs'];
    final syncedMs = syncedRaw is int
        ? syncedRaw
        : int.tryParse('${syncedRaw ?? ''}');
    return ImageLimitCacheEntry(
      home: home,
      memberId: '${json['memberId'] ?? ''}'.trim(),
      syncedAt: syncedMs != null && syncedMs > 0
          ? DateTime.fromMillisecondsSinceEpoch(syncedMs)
          : null,
    );
  }

  static int? _strictNonNegativeInt(Object? raw) {
    if (raw == null) {
      return null;
    }
    if (raw is int) {
      return raw >= 0 ? raw : null;
    }
    if (raw is String) {
      final parsed = int.tryParse(raw.trim());
      return parsed != null && parsed >= 0 ? parsed : null;
    }
    return null;
  }

  static bool? _strictBool(Object? raw) {
    if (raw == null) {
      return null;
    }
    if (raw is bool) {
      return raw;
    }
    if (raw is String) {
      return bool.tryParse(raw.trim(), caseSensitive: false);
    }
    return null;
  }

  static EhHome _parseStrictEhHome(Map<String, dynamic> json) {
    final currentRaw = json['currentLimit'];
    final totalRaw = json['totLimit'];
    final resetRaw = json['resetCost'];
    final unlockRaw = json['unlockCost'];
    final hdRaw = json['high-resolutionLimited'];
    final ipBasedRaw = json['ipBasedLimits'];
    final hdRestrictedRaw = json['hdRestricted'];
    final modPowerRaw = json['moderationPower'];

    final current = _strictNonNegativeInt(currentRaw);
    final total = _strictNonNegativeInt(totalRaw);
    final reset = _strictNonNegativeInt(resetRaw);
    final unlock = _strictNonNegativeInt(unlockRaw);
    final hdLimited = _strictBool(hdRaw);
    final ipBased = _strictBool(ipBasedRaw);
    final hdRestricted = _strictBool(hdRestrictedRaw);
    final moderationPower = _strictNonNegativeInt(modPowerRaw);

    // Reject corrupted non-null numeric or boolean fields rather than coercing.
    if ((currentRaw != null && current == null) ||
        (totalRaw != null && total == null) ||
        (resetRaw != null && reset == null) ||
        (unlockRaw != null && unlock == null) ||
        (ipBasedRaw != null && ipBased == null) ||
        (hdRestrictedRaw != null && hdRestricted == null) ||
        (modPowerRaw != null && moderationPower == null)) {
      return const EhHome();
    }

    return EhHome(
      currentLimit: current,
      totLimit: total,
      resetCost: reset,
      highResolutionLimited: hdLimited,
      unlockCost: unlock,
      ipBasedLimits: ipBased,
      hdRestricted: hdRestricted,
      moderationPower: moderationPower,
    );
  }

  final EhHome home;
  final String memberId;
  final DateTime? syncedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'home': home.toJson(),
    'memberId': memberId,
    if (syncedAt != null) 'syncedAtMs': syncedAt!.millisecondsSinceEpoch,
  };
}

abstract class ImageLimitStorage {
  ImageLimitCacheEntry? read();
  Future<void> write(ImageLimitCacheEntry entry);
  Future<void> clear();
}

/// Persists quota, sync timestamp, and owning `memberId` as a single atomic
/// JSON record under [ehHomeCacheKey], so account switches cannot interleave
/// mismatched fields.
class HiveImageLimitStorage implements ImageLimitStorage {
  const HiveImageLimitStorage();

  @override
  ImageLimitCacheEntry? read() {
    try {
      if (!Hive.isBoxOpen(configBox)) {
        return null;
      }
      final box = Hive.box<String>(configBox);
      final raw = box.get(ehHomeCacheKey);
      if (raw == null || raw.isEmpty) {
        return null;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      final entry = ImageLimitCacheEntry.fromJson(decoded);
      if (entry.memberId.isEmpty || !entry.home.hasQuotaData) {
        return null;
      }
      return entry;
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(ImageLimitCacheEntry entry) async {
    try {
      if (!Hive.isBoxOpen(configBox)) {
        return;
      }
      final box = Hive.box<String>(configBox);
      await box.put(ehHomeCacheKey, jsonEncode(entry.toJson()));
    } on Object catch (error) {
      debugPrint('ImageLimitService: failed to persist cache: $error');
    }
  }

  @override
  Future<void> clear() async {
    try {
      if (!Hive.isBoxOpen(configBox)) {
        return;
      }
      final box = Hive.box<String>(configBox);
      await box.delete(ehHomeCacheKey);
      // Clean up legacy split keys if present.
      await box.delete(ehHomeKey);
      await box.delete(ehHomeSyncedAtKey);
      await box.delete(ehHomeMemberIdKey);
    } on Object catch (error) {
      debugPrint('ImageLimitService: failed to clear cache: $error');
    }
  }
}

class _PendingBrowserLaunch {
  _PendingBrowserLaunch({required this.sessionEpoch});

  final int sessionEpoch;
  bool resumedBeforeFinish = false;
}

/// Global single source of truth for E-Hentai `Image Limits` (`/home.php`).
class ImageLimitService extends GetxService with WidgetsBindingObserver {
  ImageLimitService({
    ImageLimitFetcher? fetcher,
    this.resetter,
    ImageLimitStorage? storage,
    DateTime Function()? clock,
    this.memberIdProvider,
  }) : _fetcher = fetcher ?? _defaultFetcher,
       _storage = storage ?? const HiveImageLimitStorage(),
       _clock = clock ?? DateTime.now;

  static Future<EhHome?> _defaultFetcher({bool refresh = false}) =>
      getEhHome(refresh: refresh);

  /// Minimum interval between automatic background fetches.
  static const Duration throttleWindow = Duration(seconds: 60);

  /// Age beyond which opening the sheet triggers a background refresh.
  static const Duration sheetAutoRefreshWindow = Duration(minutes: 2);

  static ImageLimitService ensure() {
    if (Get.isRegistered<ImageLimitService>()) {
      return Get.find<ImageLimitService>();
    }
    return Get.put<ImageLimitService>(ImageLimitService(), permanent: true);
  }

  final ImageLimitFetcher _fetcher;
  @visibleForTesting
  final ImageLimitResetter? resetter;
  final ImageLimitStorage _storage;
  final DateTime Function() _clock;
  @visibleForTesting
  final String? Function()? memberIdProvider;

  final Rx<EhHome?> home = Rx<EhHome?>(null);
  final Rx<DateTime?> syncedAt = Rx<DateTime?>(null);
  final Rx<ImageLimitResetPhase> phase = ImageLimitResetPhase.idle.obs;
  final RxBool isLoading = false.obs;
  final RxnString errorMessage = RxnString();

  /// Optional GP / Credits balances when known (null displays `—`).
  final RxnInt gpBalance = RxnInt();
  final RxnInt creditsBalance = RxnInt();

  /// Preserved on the service so folding/unfolding a Duo screen while the
  /// external browser is open still refreshes quota upon returning to the app.
  bool pendingBrowserReturnRefresh = false;
  int _browserLaunchSeq = 0;
  final Map<int, _PendingBrowserLaunch> _pendingBrowserLaunches =
      <int, _PendingBrowserLaunch>{};

  /// Registers a new external browser reset launch tied to the current session
  /// epoch and returns its monotonic token so overlapping launches or account
  /// switches can never interfere with one another.
  int beginBrowserResetLaunch() {
    final token = ++_browserLaunchSeq;
    _pendingBrowserLaunches[token] = _PendingBrowserLaunch(
      sessionEpoch: _sessionEpoch,
    );
    return token;
  }

  /// Completes the launch identified by [token]. Stale tokens from a previous
  /// account/session are ignored, and a failed launch never clears state owned
  /// by another concurrent or already-armed launch.
  void finishBrowserResetLaunch(int token, {required bool launched}) {
    final entry = _pendingBrowserLaunches.remove(token);
    if (entry == null || entry.sessionEpoch != _sessionEpoch) {
      return;
    }
    if (!launched) {
      return;
    }
    if (entry.resumedBeforeFinish) {
      unawaited(fetch(refresh: true));
      return;
    }
    pendingBrowserReturnRefresh = true;
  }

  Future<EhHome?>? _inFlightFetch;
  int _inFlightEpoch = 0;
  int _sessionEpoch = 0;
  int _fetchSeq = 0;
  int _activeFetchId = 0;
  Worker? _userWorker;
  String _lastKnownMemberId = '';

  DateTime get now => _clock();

  /// Whether in-app POST reset is wired. Until the real reset form contract is
  /// verified, this is `false` in production and the sheet opens `/home.php`
  /// in the system browser instead.
  bool get supportsDirectReset => resetter != null;

  bool get isResetBusy =>
      phase.value == ImageLimitResetPhase.submitting ||
      phase.value == ImageLimitResetPhase.verifying;

  bool get isStaleForSheet {
    final current = home.value;
    final at = syncedAt.value;
    if (current == null || at == null) {
      return true;
    }
    return _clock().difference(at) >= sheetAutoRefreshWindow;
  }

  /// Active reset or unlock GP cost for the current [home] snapshot.
  int? get activeCost {
    final current = home.value;
    if (current == null || current.isIpUnrestricted) {
      return null;
    }
    return current.isHdLocked ? current.unlockCost : current.resetCost;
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

  bool _observingLifecycle = false;

  /// Consumes and clears [pendingBrowserReturnRefresh], returning `true` if a
  /// browser-return refresh was pending.
  bool consumePendingBrowserReturnRefresh() {
    if (!pendingBrowserReturnRefresh) {
      return false;
    }
    pendingBrowserReturnRefresh = false;
    return true;
  }

  @override
  void onInit() {
    super.onInit();
    _lastKnownMemberId = _currentMemberId();
    _restoreFromStorage();
    _attachUserWatcher();
    try {
      WidgetsBinding.instance.addObserver(this);
      _observingLifecycle = true;
    } on Object {
      // Pure Dart unit tests without an initialized Flutter binding skip this.
    }
  }

  @override
  void onClose() {
    if (_observingLifecycle) {
      _observingLifecycle = false;
      try {
        WidgetsBinding.instance.removeObserver(this);
      } on Object {
        // Ignore teardown races if binding is no longer available.
      }
    }
    _userWorker?.dispose();
    _userWorker = null;
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      return;
    }
    for (final entry in _pendingBrowserLaunches.values) {
      if (entry.sessionEpoch == _sessionEpoch) {
        entry.resumedBeforeFinish = true;
      }
    }
    if (consumePendingBrowserReturnRefresh()) {
      unawaited(fetch(refresh: true));
    }
  }

  void _attachUserWatcher() {
    if (memberIdProvider != null || !Get.isRegistered<UserController>()) {
      return;
    }
    final userCtrl = Get.find<UserController>();
    _userWorker = ever<User>(userCtrl.user, (_) {
      unawaited(handleAccountChanged(_currentMemberId()));
    });
  }

  void _restoreFromStorage() {
    final currentMember = _lastKnownMemberId;
    if (currentMember.isEmpty) {
      return;
    }
    final cached = _storage.read();
    if (cached == null || cached.memberId != currentMember) {
      return;
    }
    home.value = cached.home;
    syncedAt.value = cached.syncedAt;
    _recomputeIdlePhase();
  }

  /// Resets in-memory & persisted quota state when logging out or switching
  /// between accounts. Increments [_sessionEpoch] so any earlier in-flight
  /// fetch or storage write cannot leak into the new session.
  Future<void> handleAccountChanged(String nextMemberId) async {
    final normalized = nextMemberId.trim();
    if (normalized == _lastKnownMemberId) {
      return;
    }
    _sessionEpoch++;
    _lastKnownMemberId = normalized;
    _inFlightFetch = null;
    _activeFetchId = 0;
    home.value = null;
    syncedAt.value = null;
    gpBalance.value = null;
    creditsBalance.value = null;
    errorMessage.value = null;
    isLoading.value = false;
    pendingBrowserReturnRefresh = false;
    _pendingBrowserLaunches.clear();
    phase.value = ImageLimitResetPhase.idle;
    await _storage.clear();
  }

  /// Fetches `/home.php` with a 60-second throttle cache and concurrent
  /// in-flight deduplication for non-refresh bursts.
  ///
  /// When [refresh] is `true`, always initiates a brand-new network request so
  /// post-reset verification or manual retries never piggyback on an earlier
  /// in-flight request.
  Future<EhHome?> fetch({bool refresh = false}) {
    final member = _currentMemberId();
    if (member != _lastKnownMemberId) {
      // Keep epoch in sync when tests mutate memberIdProvider directly.
      _sessionEpoch++;
      _lastKnownMemberId = member;
      _inFlightFetch = null;
      _activeFetchId = 0;
      home.value = null;
      syncedAt.value = null;
      errorMessage.value = null;
    }
    if (member.isEmpty) {
      return Future<EhHome?>.value(null);
    }

    if (!refresh) {
      if (_inFlightFetch != null && _inFlightEpoch == _sessionEpoch) {
        return _inFlightFetch!;
      }
      if (home.value != null &&
          syncedAt.value != null &&
          _clock().difference(syncedAt.value!) < throttleWindow) {
        return Future<EhHome?>.value(home.value);
      }
    }

    final epochAtStart = _sessionEpoch;
    final fetchId = ++_fetchSeq;
    _activeFetchId = fetchId;

    final future = _performFetch(
      refresh: refresh,
      memberAtStart: member,
      epochAtStart: epochAtStart,
      fetchId: fetchId,
    );
    _inFlightFetch = future;
    _inFlightEpoch = epochAtStart;
    future.whenComplete(() {
      if (identical(_inFlightFetch, future)) {
        _inFlightFetch = null;
      }
    });
    return future;
  }

  Future<EhHome?> _performFetch({
    required bool refresh,
    required String memberAtStart,
    required int epochAtStart,
    required int fetchId,
  }) async {
    isLoading.value = true;
    errorMessage.value = null;
    try {
      final result = await _fetcher(refresh: refresh);
      if (epochAtStart != _sessionEpoch ||
          memberAtStart != _currentMemberId() ||
          fetchId != _activeFetchId) {
        return null;
      }
      if (result == null || !result.hasQuotaData) {
        throw StateError('Empty or malformed image limit response');
      }
      final fetchedAt = _clock();
      final entry = ImageLimitCacheEntry(
        home: result,
        syncedAt: fetchedAt,
        memberId: memberAtStart,
      );
      await _storage.write(entry);
      if (epochAtStart != _sessionEpoch ||
          memberAtStart != _currentMemberId() ||
          fetchId != _activeFetchId) {
        return null;
      }
      home.value = result;
      syncedAt.value = fetchedAt;
      errorMessage.value = null;
      if (!isResetBusy && phase.value != ImageLimitResetPhase.done) {
        _recomputeIdlePhase();
      }
      return result;
    } on Object catch (error) {
      if (epochAtStart == _sessionEpoch &&
          memberAtStart == _currentMemberId() &&
          fetchId == _activeFetchId) {
        errorMessage.value = '$error';
      }
      return null;
    } finally {
      if (epochAtStart == _sessionEpoch && fetchId == _activeFetchId) {
        isLoading.value = false;
      }
    }
  }

  /// Computes the resting phase (`idle`, `nothingToReset`, or `insufficient`)
  /// from current quota and optional GP balance.
  void resetPhaseIfNotBusy() {
    if (isResetBusy) {
      return;
    }
    _recomputeIdlePhase();
  }

  /// Applies GP / Credits balances retrieved from `/exchange.php?t=gp` and
  /// updates the resting reset phase accordingly.
  void applyAccountBalances({
    int? gp,
    int? credits,
    bool overwriteNull = false,
  }) {
    if (gp != null || overwriteNull) {
      gpBalance.value = gp;
    }
    if (credits != null || overwriteNull) {
      creditsBalance.value = credits;
    }
    resetPhaseIfNotBusy();
  }

  void _recomputeIdlePhase() {
    final current = home.value;
    if (current == null || current.isIpUnrestricted) {
      phase.value = ImageLimitResetPhase.idle;
      return;
    }
    final cost = activeCost ?? 0;
    if (!current.isIpBased && (current.currentLimit ?? 0) <= 0 && cost <= 0) {
      phase.value = ImageLimitResetPhase.nothingToReset;
      return;
    }
    final gp = gpBalance.value;
    if (gp != null && cost > 0 && gp < cost) {
      phase.value = ImageLimitResetPhase.insufficient;
      return;
    }
    phase.value = ImageLimitResetPhase.idle;
  }

  /// Executes an in-app reset when a real resetter is registered.
  ///
  /// Returns `true` only when a fresh post-POST `/home.php` read for the same
  /// session confirms `currentLimit == 0` (for normal quota resets) or an
  /// unlocked valid quota snapshot (for HD unlock).
  Future<bool> resetLimits() async {
    final activeResetter = resetter;
    if (activeResetter == null || isResetBusy) {
      return false;
    }
    final current = home.value;
    if (current == null || current.isIpUnrestricted) {
      phase.value = ImageLimitResetPhase.failed;
      return false;
    }
    _recomputeIdlePhase();
    if (phase.value == ImageLimitResetPhase.nothingToReset ||
        phase.value == ImageLimitResetPhase.insufficient) {
      return false;
    }

    final epochAtStart = _sessionEpoch;
    final memberAtStart = _currentMemberId();
    errorMessage.value = null;
    phase.value = ImageLimitResetPhase.submitting;
    try {
      await activeResetter(current);
      if (epochAtStart != _sessionEpoch ||
          memberAtStart != _currentMemberId()) {
        return false;
      }
      phase.value = ImageLimitResetPhase.verifying;
      final verified = await fetch(refresh: true);
      if (epochAtStart != _sessionEpoch ||
          memberAtStart != _currentMemberId()) {
        return false;
      }
      if (verified == null || !verified.hasQuotaData) {
        phase.value = ImageLimitResetPhase.failed;
        return false;
      }
      final bool confirmed;
      if (current.isHdLocked) {
        confirmed = !verified.isHdLocked && verified.hasQuotaData;
      } else {
        confirmed =
            !verified.isHdLocked &&
            verified.currentLimit == 0 &&
            (verified.totLimit ?? 0) > 0;
      }
      if (confirmed) {
        phase.value = ImageLimitResetPhase.done;
        return true;
      }
      phase.value = ImageLimitResetPhase.failed;
      return false;
    } on Object catch (error) {
      if (epochAtStart == _sessionEpoch &&
          memberAtStart == _currentMemberId()) {
        errorMessage.value = '$error';
        phase.value = ImageLimitResetPhase.failed;
      }
      return false;
    }
  }
}
