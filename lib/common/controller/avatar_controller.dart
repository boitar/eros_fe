import 'dart:async';

import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/network/request.dart';
import 'package:get/get.dart';

const Duration kMaxStale = Duration(days: 1);
const Duration kAvatarFailureCooldown = Duration(minutes: 2);
const Duration kAvatarCfFailureCooldown = Duration(minutes: 5);

class AvatarController extends GetxController {
  AvatarController({
    Future<User?> Function(String userId)? fetchUserInfo,
    this.failureCooldown = kAvatarFailureCooldown,
    this.cfFailureCooldown = kAvatarCfFailureCooldown,
    DateTime Function()? clock,
  })  : _fetchUserInfo = fetchUserInfo ??
            ((userId) => getUserInfo(userId, forceRefresh: true)),
        _clock = clock ?? DateTime.now;

  final Future<User?> Function(String userId) _fetchUserInfo;
  final Duration failureCooldown;
  final Duration cfFailureCooldown;
  final DateTime Function() _clock;
  final List<User> _cacheUsers = <User>[];
  final Map<String, int> _userSeq = <String, int>{};
  final Map<String, Future<User?>> _inFlight = <String, Future<User?>>{};
  final Map<String, DateTime> _failedUntil = <String, DateTime>{};
  int _mutationSeq = 0;
  int _clearedSeq = 0;

  static bool isValidUserId(String? userId) {
    final trimmed = userId?.trim() ?? '';
    return trimmed.isNotEmpty && trimmed != '0';
  }

  @override
  void onInit() {
    super.onInit();
    hiveHelper.clearUsersInfo();

    final _c = hiveCacheHelper.getUsersInfo();
    // logger.d('onInit\n${_c.map((e) => e.toJson()).join('\n')} ');
    _cacheUsers.clear();
    _cacheUsers.addAll(_c);
  }

  void clear() {
    _cacheUsers.clear();
    _userSeq.clear();
    _inFlight.clear();
    _failedUntil.clear();
    _mutationSeq++;
    _clearedSeq = _mutationSeq;
  }

  bool isInFailureCooldown(String userId) {
    final normalizedId = userId.trim();
    if (!isValidUserId(normalizedId)) {
      return false;
    }
    final until = _failedUntil[normalizedId];
    if (until == null) {
      return false;
    }
    if (_clock().isBefore(until)) {
      return true;
    }
    _failedUntil.remove(normalizedId);
    return false;
  }

  bool _isFresh(User user) =>
      _clock().millisecondsSinceEpoch - (user.lastUptTime ?? 0) <
      kMaxStale.inMilliseconds;

  User? _findFreshCachedUser(String normalizedId) {
    final cached =
        _cacheUsers.firstWhereOrNull((e) => e.memberId == normalizedId);
    if (cached == null || !_isFresh(cached)) {
      return null;
    }
    return cached;
  }

  Future<User?> getUser(String userId) {
    final normalizedId = userId.trim();
    if (!isValidUserId(normalizedId)) {
      return Future<User?>.value(null);
    }

    final userFromCache = _findFreshCachedUser(normalizedId);
    if (userFromCache != null) {
      return Future<User?>.value(userFromCache);
    }

    if (isInFailureCooldown(normalizedId)) {
      return Future<User?>.value(null);
    }

    final pending = _inFlight[normalizedId];
    if (pending != null) {
      return pending;
    }

    late final Future<User?> future;
    future = _fetchAndCacheUser(normalizedId).whenComplete(() {
      if (identical(_inFlight[normalizedId], future)) {
        _inFlight.remove(normalizedId);
      }
    });
    _inFlight[normalizedId] = future;
    return future;
  }

  Future<User?> _fetchAndCacheUser(String userId) async {
    final requestSeq = _mutationSeq;
    final userSeqAtStart = _userSeq[userId] ?? 0;

    logger.t('fetch new UserInfo $userId');
    try {
      final user = await _fetchUserInfo(userId);
      final latestUserSeq = _userSeq[userId] ?? 0;
      if (latestUserSeq > userSeqAtStart || _clearedSeq > requestSeq) {
        // A fresher cache sync (e.g. manual reload/upload) or clear() happened
        // while this request was in flight; never overwrite it with stale data.
        return _cacheUsers.firstWhereOrNull((e) => e.memberId == userId);
      }
      if (user != null) {
        _failedUntil.remove(userId);
        _addUser(user.copyWith(
          memberId: userId.oN,
          lastUptTime: _clock().millisecondsSinceEpoch.oN,
        ));
        return user;
      }
      _failedUntil[userId] = _clock().add(failureCooldown);
      return null;
    } catch (e) {
      final latestUserSeq = _userSeq[userId] ?? 0;
      if (latestUserSeq > userSeqAtStart || _clearedSeq > requestSeq) {
        return _cacheUsers.firstWhereOrNull((e) => e.memberId == userId);
      }
      final cooldown =
          isCfBlockedError(e) ? cfFailureCooldown : failureCooldown;
      _failedUntil[userId] = _clock().add(cooldown);
      logger.d(
        'fetch UserInfo $userId failed, backoff ${cooldown.inSeconds}s: $e',
      );
      return null;
    }
  }

  void _persistCacheUsers() {
    try {
      unawaited(
        hiveCacheHelper.setUsersInfo(_cacheUsers).catchError((Object _) {}),
      );
    } catch (_) {}
  }

  void _addUser(User user) {
    final _index = _cacheUsers.indexWhere((e) => e.memberId == user.memberId);
    if (_index > -1) {
      _cacheUsers[_index] = user;
    } else {
      _cacheUsers.add(user);
    }
    _persistCacheUsers();
  }

  bool isCached(String userId) {
    final normalizedId = userId.trim();
    if (!isValidUserId(normalizedId)) {
      return false;
    }
    return _findFreshCachedUser(normalizedId) != null;
  }

  String? getAvatarUrl(String userId) {
    final normalizedId = userId.trim();
    if (!isValidUserId(normalizedId)) {
      return null;
    }
    return _findFreshCachedUser(normalizedId)?.avatarUrl;
  }

  /// Syncs a refreshed/uploaded forum avatar for [memberId] into the comment
  /// avatar cache so mounted gallery comments see the latest URL immediately.
  void updateCachedUserAvatar({
    required String memberId,
    required String avatarUrl,
    String? nickName,
  }) {
    final normalizedId = memberId.trim();
    if (!isValidUserId(normalizedId)) {
      return;
    }
    _mutationSeq++;
    _userSeq[normalizedId] = _mutationSeq;
    _failedUntil.remove(normalizedId);
    _inFlight.remove(normalizedId);
    final existing =
        _cacheUsers.firstWhereOrNull((e) => e.memberId == normalizedId);
    final updated = (existing ?? kDefUser).copyWith(
      memberId: normalizedId.oN,
      avatarUrl: avatarUrl.oN,
      nickName: (nickName != null && nickName.isNotEmpty)
          ? nickName.oN
          : existing?.nickName?.oN,
      lastUptTime: _clock().millisecondsSinceEpoch.oN,
    );
    final index = _cacheUsers.indexWhere((e) => e.memberId == normalizedId);
    if (index > -1) {
      _cacheUsers[index] = updated;
    } else {
      _cacheUsers.add(updated);
    }
    _persistCacheUsers();
  }
}
