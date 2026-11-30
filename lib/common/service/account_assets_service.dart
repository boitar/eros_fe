import 'dart:async';
import 'dart:convert';

import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/parser/account_assets_parser.dart';
import 'package:eros_fe/common/service/image_limit_service.dart';
import 'package:eros_fe/models/user.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/store/hive/hive.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:hive_flutter/hive_flutter.dart';

typedef AccountExchangeRawFetcher = Future<String> Function();
typedef AccountHathPerksRawFetcher = Future<String> Function();

/// Immutable snapshot of an E-Hentai account's currency balances.
@immutable
class EhAccountAssets {
  const EhAccountAssets({
    this.gpBalance,
    this.creditsBalance,
    this.hathBalance,
    this.syncedAt,
    this.exchangeSyncedAt,
    this.hathSyncedAt,
  });

  factory EhAccountAssets.fromJson(Map<String, dynamic> json) {
    final gpRaw = json['gpBalance'];
    final creditsRaw = json['creditsBalance'];
    final hathRaw = json['hathBalance'];
    final syncedRaw = json['syncedAtMs'];
    final exchangeSyncedRaw = json['exchangeSyncedAtMs'];
    final hathSyncedRaw = json['hathSyncedAtMs'];

    final gp = _strictNonNegativeInt(gpRaw);
    final credits = _strictNonNegativeInt(creditsRaw);
    final hath = _strictNonNegativeInt(hathRaw);
    final syncedMs = _strictNonNegativeInt(syncedRaw);
    final exchangeSyncedMs = _strictNonNegativeInt(exchangeSyncedRaw);
    final hathSyncedMs = _strictNonNegativeInt(hathSyncedRaw);

    if ((gpRaw != null && gp == null) ||
        (creditsRaw != null && credits == null) ||
        (hathRaw != null && hath == null) ||
        (syncedRaw != null && syncedMs == null) ||
        (exchangeSyncedRaw != null && exchangeSyncedMs == null) ||
        (hathSyncedRaw != null && hathSyncedMs == null)) {
      return const EhAccountAssets();
    }

    return EhAccountAssets(
      gpBalance: gp,
      creditsBalance: credits,
      hathBalance: hath,
      syncedAt: syncedMs != null && syncedMs > 0
          ? DateTime.fromMillisecondsSinceEpoch(syncedMs)
          : null,
      exchangeSyncedAt: exchangeSyncedMs != null && exchangeSyncedMs > 0
          ? DateTime.fromMillisecondsSinceEpoch(exchangeSyncedMs)
          : null,
      hathSyncedAt: hathSyncedMs != null && hathSyncedMs > 0
          ? DateTime.fromMillisecondsSinceEpoch(hathSyncedMs)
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

  /// Total GP balance (`kGP * 1000` from `/exchange.php?t=gp`).
  final int? gpBalance;

  /// Available Credits balance from `/exchange.php?t=gp`.
  final int? creditsBalance;

  /// Available Hath balance from `/hathperks.php`.
  final int? hathBalance;

  /// Timestamp of the last successful sync for any asset source.
  final DateTime? syncedAt;

  /// Timestamp of the last successful `/exchange.php?t=gp` sync.
  final DateTime? exchangeSyncedAt;

  /// Timestamp of the last successful `/hathperks.php` sync.
  final DateTime? hathSyncedAt;

  int? get kGpBalance => gpBalance == null ? null : gpBalance! ~/ 1000;

  bool get hasAnyBalance =>
      gpBalance != null || creditsBalance != null || hathBalance != null;

  EhAccountAssets copyWith({
    int? gpBalance,
    bool clearGp = false,
    int? creditsBalance,
    bool clearCredits = false,
    int? hathBalance,
    bool clearHath = false,
    DateTime? syncedAt,
    bool clearSyncedAt = false,
    DateTime? exchangeSyncedAt,
    bool clearExchangeSyncedAt = false,
    DateTime? hathSyncedAt,
    bool clearHathSyncedAt = false,
  }) => EhAccountAssets(
    gpBalance: clearGp ? null : (gpBalance ?? this.gpBalance),
    creditsBalance: clearCredits
        ? null
        : (creditsBalance ?? this.creditsBalance),
    hathBalance: clearHath ? null : (hathBalance ?? this.hathBalance),
    syncedAt: clearSyncedAt ? null : (syncedAt ?? this.syncedAt),
    exchangeSyncedAt: clearExchangeSyncedAt
        ? null
        : (exchangeSyncedAt ?? this.exchangeSyncedAt),
    hathSyncedAt: clearHathSyncedAt
        ? null
        : (hathSyncedAt ?? this.hathSyncedAt),
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (gpBalance != null) 'gpBalance': gpBalance,
    if (creditsBalance != null) 'creditsBalance': creditsBalance,
    if (hathBalance != null) 'hathBalance': hathBalance,
    if (syncedAt != null) 'syncedAtMs': syncedAt!.millisecondsSinceEpoch,
    if (exchangeSyncedAt != null)
      'exchangeSyncedAtMs': exchangeSyncedAt!.millisecondsSinceEpoch,
    if (hathSyncedAt != null)
      'hathSyncedAtMs': hathSyncedAt!.millisecondsSinceEpoch,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EhAccountAssets &&
          gpBalance == other.gpBalance &&
          creditsBalance == other.creditsBalance &&
          hathBalance == other.hathBalance &&
          syncedAt == other.syncedAt &&
          exchangeSyncedAt == other.exchangeSyncedAt &&
          hathSyncedAt == other.hathSyncedAt;

  @override
  int get hashCode => Object.hash(
    gpBalance,
    creditsBalance,
    hathBalance,
    syncedAt,
    exchangeSyncedAt,
    hathSyncedAt,
  );
}

@immutable
class AccountAssetsCacheEntry {
  const AccountAssetsCacheEntry({
    required this.memberId,
    required this.assets,
  });

  factory AccountAssetsCacheEntry.fromJson(Map<String, dynamic> json) {
    final rawAssets = json['assets'];
    final assets = rawAssets is Map<String, dynamic>
        ? EhAccountAssets.fromJson(rawAssets)
        : const EhAccountAssets();
    return AccountAssetsCacheEntry(
      memberId: '${json['memberId'] ?? ''}'.trim(),
      assets: assets,
    );
  }

  final String memberId;
  final EhAccountAssets assets;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'memberId': memberId,
    'assets': assets.toJson(),
  };
}

abstract class AccountAssetsStorage {
  AccountAssetsCacheEntry? read();
  Future<void> write(AccountAssetsCacheEntry entry);
  Future<void> clear();
}

/// Persists account balances and owning `memberId` as a single atomic JSON
/// record under [ehAccountAssetsCacheKey] in [configBox].
class HiveAccountAssetsStorage implements AccountAssetsStorage {
  const HiveAccountAssetsStorage();

  @override
  AccountAssetsCacheEntry? read() {
    try {
      if (!Hive.isBoxOpen(configBox)) {
        return null;
      }
      final raw = Hive.box<String>(configBox).get(ehAccountAssetsCacheKey);
      if (raw == null || raw.isEmpty) {
        return null;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      final entry = AccountAssetsCacheEntry.fromJson(decoded);
      if (entry.memberId.isEmpty || !entry.assets.hasAnyBalance) {
        return null;
      }
      return entry;
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(AccountAssetsCacheEntry entry) async {
    try {
      if (!Hive.isBoxOpen(configBox)) {
        return;
      }
      await Hive.box<String>(
        configBox,
      ).put(ehAccountAssetsCacheKey, jsonEncode(entry.toJson()));
    } on Object catch (error) {
      debugPrint('AccountAssetsService: failed to persist cache: $error');
    }
  }

  @override
  Future<void> clear() async {
    try {
      if (!Hive.isBoxOpen(configBox)) {
        return;
      }
      await Hive.box<String>(configBox).delete(ehAccountAssetsCacheKey);
    } on Object catch (error) {
      debugPrint('AccountAssetsService: failed to clear cache: $error');
    }
  }
}

class _PendingAssetsBrowserLaunch {
  _PendingAssetsBrowserLaunch({required this.sessionEpoch});

  final int sessionEpoch;
  bool resumedBeforeFinish = false;
}

/// On-demand, concurrent, soft-throttled manager for E-Hentai account balances
/// (GP, Credits from `/exchange.php?t=gp`, and Hath from `/hathperks.php`).
///
/// Never initiates requests during app startup, gallery browsing, or Settings
/// home; only runs when explicitly triggered by `AccountSessionPage` or
/// `ImageLimitSheet`.
class AccountAssetsService extends GetxService with WidgetsBindingObserver {
  AccountAssetsService({
    AccountExchangeRawFetcher? exchangeFetcher,
    AccountHathPerksRawFetcher? hathFetcher,
    AccountAssetsStorage? storage,
    DateTime Function()? clock,
    this.memberIdProvider,
    this.imageLimitService,
  }) : _exchangeFetcher = exchangeFetcher ?? _defaultExchangeFetcher,
       _hathFetcher = hathFetcher ?? _defaultHathFetcher,
       _storage = storage ?? const HiveAccountAssetsStorage(),
       _clock = clock ?? DateTime.now;

  static Future<String> _defaultExchangeFetcher() => getEhExchangeGpRaw();
  static Future<String> _defaultHathFetcher() => getEhHathPerksRaw();

  /// Soft throttle window between automatic refreshes.
  static const Duration throttleWindow = Duration(minutes: 2);

  static AccountAssetsService ensure() {
    if (Get.isRegistered<AccountAssetsService>()) {
      return Get.find<AccountAssetsService>();
    }
    return Get.put<AccountAssetsService>(
      AccountAssetsService(),
      permanent: true,
    );
  }

  final AccountExchangeRawFetcher _exchangeFetcher;
  final AccountHathPerksRawFetcher _hathFetcher;
  final AccountAssetsStorage _storage;
  final DateTime Function() _clock;
  @visibleForTesting
  final String? Function()? memberIdProvider;
  @visibleForTesting
  final ImageLimitService? imageLimitService;

  final Rx<EhAccountAssets?> assets = Rx<EhAccountAssets?>(null);
  final RxBool isLoading = false.obs;
  final RxBool isLoadingExchange = false.obs;
  final RxBool isLoadingHath = false.obs;
  final RxBool exchangeFailed = false.obs;
  final RxBool hathFailed = false.obs;
  final RxBool exchangeFromCache = false.obs;
  final RxBool hathFromCache = false.obs;

  int _sessionEpoch = 0;
  String _lastKnownMemberId = '';
  DateTime? _exchangeSyncedAt;
  DateTime? _hathSyncedAt;

  Future<bool>? _inFlightExchange;
  int _inFlightExchangeEpoch = 0;
  int _exchangeSeq = 0;
  int _activeExchangeId = 0;

  Future<bool>? _inFlightHath;
  int _inFlightHathEpoch = 0;
  int _hathSeq = 0;
  int _activeHathId = 0;

  Worker? _userWorker;
  bool _observingLifecycle = false;

  /// Preserved on the long-lived service so dismissing `ImageLimitSheet`
  /// before returning from the external browser still refreshes GP / Credits.
  bool pendingBrowserReturnRefresh = false;
  int _browserLaunchSeq = 0;
  final Map<int, _PendingAssetsBrowserLaunch> _pendingBrowserLaunches =
      <int, _PendingAssetsBrowserLaunch>{};

  DateTime get now => _clock();

  /// Registers an external browser launch tied to the current account epoch
  /// and returns its monotonic token.
  int beginBrowserReturnRefresh() {
    _syncMemberEpochIfNeeded();
    final token = ++_browserLaunchSeq;
    _pendingBrowserLaunches[token] = _PendingAssetsBrowserLaunch(
      sessionEpoch: _sessionEpoch,
    );
    return token;
  }

  /// Completes a browser launch identified by [token]. Stale tokens from a
  /// previous account/session are ignored.
  void finishBrowserReturnRefresh(int token, {required bool launched}) {
    final entry = _pendingBrowserLaunches.remove(token);
    if (entry == null || entry.sessionEpoch != _sessionEpoch) {
      return;
    }
    if (!launched || !_syncMemberEpochIfNeeded()) {
      return;
    }
    if (entry.sessionEpoch != _sessionEpoch) {
      return;
    }
    if (entry.resumedBeforeFinish) {
      unawaited(fetchExchangeOnly(refresh: true));
      return;
    }
    pendingBrowserReturnRefresh = true;
  }

  /// Consumes and clears [pendingBrowserReturnRefresh], returning `true` if a
  /// browser-return refresh was pending for the current account.
  bool consumePendingBrowserReturnRefresh() {
    if (!_syncMemberEpochIfNeeded() || !pendingBrowserReturnRefresh) {
      pendingBrowserReturnRefresh = false;
      return false;
    }
    pendingBrowserReturnRefresh = false;
    return true;
  }

  bool get isPartialFailure =>
      (exchangeFailed.value && !hathFailed.value) ||
      (!exchangeFailed.value && hathFailed.value);

  bool get isAllFailed => exchangeFailed.value && hathFailed.value;

  bool get isStaleFallback =>
      isAllFailed && (assets.value?.hasAnyBalance ?? false);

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

  ImageLimitService? _resolveImageLimitService() {
    if (imageLimitService != null) {
      return imageLimitService;
    }
    if (Get.isRegistered<ImageLimitService>()) {
      return Get.find<ImageLimitService>();
    }
    return null;
  }

  void _syncBalancesToImageLimit(
    EhAccountAssets? next, {
    bool overwriteNull = false,
  }) {
    final target = _resolveImageLimitService();
    if (target == null) {
      return;
    }
    target.applyAccountBalances(
      gp: next?.gpBalance,
      credits: next?.creditsBalance,
      overwriteNull: overwriteNull,
    );
  }

  void _syncLoadingFlag() {
    isLoading.value = isLoadingExchange.value || isLoadingHath.value;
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
    if (!_syncMemberEpochIfNeeded()) {
      return;
    }
    for (final entry in _pendingBrowserLaunches.values) {
      if (entry.sessionEpoch == _sessionEpoch) {
        entry.resumedBeforeFinish = true;
      }
    }
    if (consumePendingBrowserReturnRefresh()) {
      unawaited(fetchExchangeOnly(refresh: true));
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
    assets.value = cached.assets;
    final hasExchange =
        cached.assets.gpBalance != null && cached.assets.creditsBalance != null;
    if (hasExchange) {
      _exchangeSyncedAt = cached.assets.exchangeSyncedAt;
      exchangeFromCache.value = false;
    }
    if (cached.assets.hathBalance != null) {
      _hathSyncedAt = cached.assets.hathSyncedAt;
      hathFromCache.value = false;
    }
    _syncBalancesToImageLimit(cached.assets);
  }

  /// Resets in-memory and persisted balances on account switch or sign-out and
  /// invalidates any pre-switch in-flight requests.
  Future<void> handleAccountChanged(String nextMemberId) async {
    final normalized = nextMemberId.trim();
    if (normalized == _lastKnownMemberId) {
      return;
    }
    _resetForMember(normalized);
    await _storage.clear();
  }

  void _resetForMember(String normalized) {
    _sessionEpoch++;
    _lastKnownMemberId = normalized;
    _exchangeSyncedAt = null;
    _hathSyncedAt = null;
    _inFlightExchange = null;
    _inFlightHath = null;
    _activeExchangeId = 0;
    _activeHathId = 0;
    pendingBrowserReturnRefresh = false;
    _pendingBrowserLaunches.clear();
    assets.value = null;
    isLoadingExchange.value = false;
    isLoadingHath.value = false;
    isLoading.value = false;
    exchangeFailed.value = false;
    hathFailed.value = false;
    exchangeFromCache.value = false;
    hathFromCache.value = false;
    _syncBalancesToImageLimit(null, overwriteNull: true);
  }

  bool _syncMemberEpochIfNeeded() {
    final member = _currentMemberId();
    if (member != _lastKnownMemberId) {
      _resetForMember(member);
      unawaited(_storage.clear());
    }
    return member.isNotEmpty;
  }

  /// Concurrently fetches `/exchange.php?t=gp` and `/hathperks.php` with
  /// independent error isolation and 2-minute soft throttling.
  Future<EhAccountAssets?> fetchAll({bool refresh = false}) async {
    if (!_syncMemberEpochIfNeeded()) {
      return null;
    }
    final memberAtStart = _currentMemberId();
    final epochAtStart = _sessionEpoch;

    await Future.wait<void>(<Future<void>>[
      _fetchExchange(
        refresh: refresh,
        memberAtStart: memberAtStart,
        epochAtStart: epochAtStart,
      ).then((_) {}, onError: (_) {}),
      _fetchHath(
        refresh: refresh,
        memberAtStart: memberAtStart,
        epochAtStart: epochAtStart,
      ).then((_) {}, onError: (_) {}),
    ]);

    if (epochAtStart != _sessionEpoch ||
        memberAtStart != _currentMemberId()) {
      return null;
    }
    return assets.value;
  }

  /// Fetches only `/exchange.php?t=gp` (used by `ImageLimitSheet`) to populate
  /// GP & Credits balances without triggering `/hathperks.php`.
  Future<EhAccountAssets?> fetchExchangeOnly({bool refresh = false}) async {
    if (!_syncMemberEpochIfNeeded()) {
      return null;
    }
    final memberAtStart = _currentMemberId();
    final epochAtStart = _sessionEpoch;

    await _fetchExchange(
      refresh: refresh,
      memberAtStart: memberAtStart,
      epochAtStart: epochAtStart,
    );

    if (epochAtStart != _sessionEpoch ||
        memberAtStart != _currentMemberId()) {
      return null;
    }
    return assets.value;
  }

  bool _isExchangeFresh() {
    final syncedAt = _exchangeSyncedAt;
    final current = assets.value;
    if (syncedAt == null || current == null) {
      return false;
    }
    if (current.gpBalance == null || current.creditsBalance == null) {
      return false;
    }
    if (exchangeFailed.value) {
      return false;
    }
    return _clock().difference(syncedAt) < throttleWindow;
  }

  bool _isHathFresh() {
    final syncedAt = _hathSyncedAt;
    final current = assets.value;
    if (syncedAt == null || current == null || current.hathBalance == null) {
      return false;
    }
    if (hathFailed.value) {
      return false;
    }
    return _clock().difference(syncedAt) < throttleWindow;
  }

  Future<bool> _fetchExchange({
    required bool refresh,
    required String memberAtStart,
    required int epochAtStart,
  }) {
    if (!refresh) {
      if (_inFlightExchange != null &&
          _inFlightExchangeEpoch == epochAtStart) {
        return _inFlightExchange!;
      }
      if (_isExchangeFresh()) {
        _syncBalancesToImageLimit(assets.value);
        return Future<bool>.value(true);
      }
    }

    final reqId = ++_exchangeSeq;
    _activeExchangeId = reqId;
    final future = _performExchangeFetch(
      memberAtStart: memberAtStart,
      epochAtStart: epochAtStart,
      reqId: reqId,
    );
    _inFlightExchange = future;
    _inFlightExchangeEpoch = epochAtStart;
    future.whenComplete(() {
      if (identical(_inFlightExchange, future)) {
        _inFlightExchange = null;
      }
    });
    return future;
  }

  Future<bool> _performExchangeFetch({
    required String memberAtStart,
    required int epochAtStart,
    required int reqId,
  }) async {
    isLoadingExchange.value = true;
    _syncLoadingFlag();
    try {
      final html = await _exchangeFetcher();
      if (!_isActiveExchange(epochAtStart, memberAtStart, reqId)) {
        return false;
      }
      final parsed = parseExchangeGpAssets(html);
      if (parsed == null || !parsed.isComplete) {
        throw StateError('Unable to parse complete exchange.php GP/Credits assets');
      }
      final fetchedAt = _clock();
      final prev = assets.value ?? const EhAccountAssets();
      final next = prev.copyWith(
        gpBalance: parsed.gpBalance,
        creditsBalance: parsed.creditsBalance,
        syncedAt: fetchedAt,
        exchangeSyncedAt: fetchedAt,
      );
      _exchangeSyncedAt = fetchedAt;
      exchangeFailed.value = false;
      exchangeFromCache.value = false;
      assets.value = next;
      _syncBalancesToImageLimit(next);
      await _persistIfCurrent(
        memberAtStart: memberAtStart,
        epochAtStart: epochAtStart,
      );
      return true;
    } on Object catch (error) {
      debugPrint('AccountAssetsService: exchange fetch failed: $error');
      if (_isActiveExchange(epochAtStart, memberAtStart, reqId)) {
        exchangeFailed.value = true;
        final current = assets.value;
        exchangeFromCache.value =
            current != null &&
            (current.gpBalance != null || current.creditsBalance != null);
      }
      return false;
    } finally {
      if (epochAtStart == _sessionEpoch && reqId == _activeExchangeId) {
        isLoadingExchange.value = false;
        _syncLoadingFlag();
      }
    }
  }

  Future<bool> _fetchHath({
    required bool refresh,
    required String memberAtStart,
    required int epochAtStart,
  }) {
    if (!refresh) {
      if (_inFlightHath != null && _inFlightHathEpoch == epochAtStart) {
        return _inFlightHath!;
      }
      if (_isHathFresh()) {
        return Future<bool>.value(true);
      }
    }

    final reqId = ++_hathSeq;
    _activeHathId = reqId;
    final future = _performHathFetch(
      memberAtStart: memberAtStart,
      epochAtStart: epochAtStart,
      reqId: reqId,
    );
    _inFlightHath = future;
    _inFlightHathEpoch = epochAtStart;
    future.whenComplete(() {
      if (identical(_inFlightHath, future)) {
        _inFlightHath = null;
      }
    });
    return future;
  }

  Future<bool> _performHathFetch({
    required String memberAtStart,
    required int epochAtStart,
    required int reqId,
  }) async {
    isLoadingHath.value = true;
    _syncLoadingFlag();
    try {
      final html = await _hathFetcher();
      if (!_isActiveHath(epochAtStart, memberAtStart, reqId)) {
        return false;
      }
      final hath = parseHathPerksBalance(html);
      if (hath == null) {
        throw StateError('Unable to parse hathperks.php Hath balance');
      }
      final fetchedAt = _clock();
      final prev = assets.value ?? const EhAccountAssets();
      final next = prev.copyWith(
        hathBalance: hath,
        syncedAt: fetchedAt,
        hathSyncedAt: fetchedAt,
      );
      _hathSyncedAt = fetchedAt;
      hathFailed.value = false;
      hathFromCache.value = false;
      assets.value = next;
      await _persistIfCurrent(
        memberAtStart: memberAtStart,
        epochAtStart: epochAtStart,
      );
      return true;
    } on Object catch (error) {
      debugPrint('AccountAssetsService: hathperks fetch failed: $error');
      if (_isActiveHath(epochAtStart, memberAtStart, reqId)) {
        hathFailed.value = true;
        hathFromCache.value = assets.value?.hathBalance != null;
      }
      return false;
    } finally {
      if (epochAtStart == _sessionEpoch && reqId == _activeHathId) {
        isLoadingHath.value = false;
        _syncLoadingFlag();
      }
    }
  }

  bool _isActiveExchange(int epochAtStart, String memberAtStart, int reqId) =>
      epochAtStart == _sessionEpoch &&
      memberAtStart == _currentMemberId() &&
      reqId == _activeExchangeId;

  bool _isActiveHath(int epochAtStart, String memberAtStart, int reqId) =>
      epochAtStart == _sessionEpoch &&
      memberAtStart == _currentMemberId() &&
      reqId == _activeHathId;

  Future<void> _persistIfCurrent({
    required String memberAtStart,
    required int epochAtStart,
  }) async {
    final current = assets.value;
    if (current == null ||
        !current.hasAnyBalance ||
        epochAtStart != _sessionEpoch ||
        memberAtStart != _currentMemberId()) {
      return;
    }
    await _storage.write(
      AccountAssetsCacheEntry(memberId: memberAtStart, assets: current),
    );
  }
}
