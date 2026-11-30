import 'dart:async';

import 'package:eros_fe/index.dart';
import 'package:eros_fe/network/request.dart';
import 'package:get/get.dart';

const Duration kMaxStale = Duration(days: 1);

class AvatarController extends GetxController {
  AvatarController({
    Future<User?> Function(String userId)? fetchUserInfo,
  }) : _fetchUserInfo = fetchUserInfo ??
            ((userId) => getUserInfo(userId, forceRefresh: true));

  final Future<User?> Function(String userId) _fetchUserInfo;
  final List<User> _cacheUsers = <User>[];
  final Map<String, int> _userSeq = <String, int>{};
  int _mutationSeq = 0;
  int _clearedSeq = 0;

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
    _mutationSeq++;
    _clearedSeq = _mutationSeq;
  }

  Future<User?> getUser(String userId) async {
    // logger.d('userId $userId');
    final userFromCache =
        _cacheUsers.firstWhereOrNull((e) => e.memberId == userId);

    final nowTime = DateTime.now().millisecondsSinceEpoch;
    if (userFromCache != null &&
        nowTime - (userFromCache.lastUptTime ?? 0) < kMaxStale.inMilliseconds) {
      return userFromCache;
    }

    final requestSeq = _mutationSeq;
    final userSeqAtStart = _userSeq[userId] ?? 0;

    logger.t('fetch new UserInfo $userId');
    final user = await _fetchUserInfo(userId);
    final latestUserSeq = _userSeq[userId] ?? 0;
    if (latestUserSeq > userSeqAtStart || _clearedSeq > requestSeq) {
      // A fresher cache sync (e.g. manual reload/upload) or clear() happened
      // while this request was in flight; never overwrite it with stale data.
      return _cacheUsers.firstWhereOrNull((e) => e.memberId == userId);
    }
    if (user != null) {
      _addUser(user.copyWith(
        memberId: userId.oN,
        lastUptTime: DateTime.now().millisecondsSinceEpoch.oN,
      ));
    }

    // logger.d('${_cacheUsers.map((e) => e.toJson()).join('\n')} ');

    return user;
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
    return _cacheUsers.any((e) => e.memberId == userId);
  }

  String? getAvatarUrl(String userId) {
    return _cacheUsers.firstWhereOrNull((e) => e.memberId == userId)?.avatarUrl;
  }

  /// Syncs a refreshed/uploaded forum avatar for [memberId] into the comment
  /// avatar cache so mounted gallery comments see the latest URL immediately.
  void updateCachedUserAvatar({
    required String memberId,
    required String avatarUrl,
    String? nickName,
  }) {
    if (memberId.isEmpty) {
      return;
    }
    _mutationSeq++;
    _userSeq[memberId] = _mutationSeq;
    final existing =
        _cacheUsers.firstWhereOrNull((e) => e.memberId == memberId);
    final updated = (existing ?? kDefUser).copyWith(
      memberId: memberId.oN,
      avatarUrl: avatarUrl.oN,
      nickName: (nickName != null && nickName.isNotEmpty)
          ? nickName.oN
          : existing?.nickName?.oN,
      lastUptTime: DateTime.now().millisecondsSinceEpoch.oN,
    );
    final index = _cacheUsers.indexWhere((e) => e.memberId == memberId);
    if (index > -1) {
      _cacheUsers[index] = updated;
    } else {
      _cacheUsers.add(updated);
    }
    _persistCacheUsers();
  }
}
