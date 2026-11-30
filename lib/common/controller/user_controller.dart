import 'dart:async';
import 'dart:io' as io;
import 'dart:math' as math;

import 'package:eros_fe/common/controller/avatar_controller.dart';
import 'package:eros_fe/common/controller/base_controller.dart';
import 'package:eros_fe/common/controller/favorite_state_store.dart';
import 'package:eros_fe/common/controller/gallerycache_controller.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/extension.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/pages/tab/controller/favorite/favorite_tabbar_controller.dart';
import 'package:eros_fe/utils/avatar_store.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:eros_fe/widget/image/eh_cached_network_image.dart';
import 'package:eros_fe/widget/liquid_glass_popup.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_inappwebview/flutter_inappwebview.dart' as inapp;
import 'package:get/get.dart';
import 'package:webview_cookie_manager_plus/webview_cookie_manager_plus.dart';

/// Result status of manually reloading the user's forum avatar.
enum AvatarReloadStatus {
  /// Forum returned a non-empty avatar URL and local caches were evicted.
  updated,

  /// Forum currently has no avatar set; previous remote avatar was cleared.
  forumEmptyCleared,

  /// Forum currently has no avatar set; user's local custom avatar was kept.
  forumEmptyKeptLocal,

  /// A newer avatar mutation superseded this reload before it completed.
  superseded,
}

@immutable
class AvatarReloadResult {
  const AvatarReloadResult({
    required this.status,
    this.avatarUrl,
    this.nickName,
  });

  final AvatarReloadStatus status;
  final String? avatarUrl;
  final String? nickName;
}

class UserController extends ProfileController {
  UserController({
    Future<User?> Function(String)? loadAvatarProfile,
    Future<String> Function(String, String)? saveAvatarFile,
    Future<bool> Function(String, void Function())? uploadAvatar,
    Future<void> Function(String url, {String? cacheKey})? evictAvatarCache,
  })  : _loadAvatarProfile = loadAvatarProfile ??
            ((memberId) => getUserInfo(memberId, forceRefresh: true)),
        _saveAvatarFile = saveAvatarFile ??
            ((path, owner) => AvatarStore.saveFromFile(path, memberId: owner)),
        _uploadAvatar = uploadAvatar ??
            ((path, check) => uploadAvatarToForum(path, checkAccount: check)),
        _evictAvatarCache = evictAvatarCache ??
            ((url, {String? cacheKey}) =>
                evictEhCachedImage(url, cacheKey: cacheKey));

  final Future<User?> Function(String) _loadAvatarProfile;
  final Future<String> Function(String, String) _saveAvatarFile;
  final Future<bool> Function(String, void Function()) _uploadAvatar;
  final Future<void> Function(String url, {String? cacheKey}) _evictAvatarCache;
  (String?, String?)? _avatarIdentity;
  int _avatarRevision = 0;
  int _avatarOperation = 0;
  static final String _processAvatarSalt =
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '_${math.Random().nextInt(0x7fffffff).toRadixString(36)}';
  static int _globalAvatarSessionSeq = 0;

  static String _nextAvatarCacheEpoch() =>
      '${_processAvatarSalt}_${++_globalAvatarSessionSeq}';

  int _reloadGeneration = 0;
  bool _avatarClosed = false;
  User _lastUserForFavorites = kDefUser;
  bool _updatingAvatarMetadata = false;
  String _avatarCacheEpoch = _nextAvatarCacheEpoch();
  String? _lastVersionedRemoteCacheKey;

  /// Monotonically incremented whenever the signed-in user's avatar changes or
  /// is forcibly reloaded, so mounted [UserAvatarImage] widgets repaint even
  /// when the forum reuses the exact same avatar URL.
  final RxInt avatarVersion = 0.obs;

  /// True while a manual forum avatar reload is in flight.
  final RxBool avatarReloading = false.obs;

  bool get isLocalAvatar => AvatarStore.isLocalAvatarPath(user.value.avatarUrl);

  bool get hasAvatar => user.value.avatarUrl?.trim().isNotEmpty ?? false;

  String _versionedRemoteCacheKey(String resolvedUrl, int version) =>
      '${resolvedUrl.handleUrl}#v$version-$_avatarCacheEpoch';

  void _retireLastVersionedRemoteCacheKey() {
    final obsoleteKey = _lastVersionedRemoteCacheKey;
    _lastVersionedRemoteCacheKey = null;
    if (obsoleteKey != null && obsoleteKey.isNotEmpty) {
      unawaited(
        AvatarImagePinCache.removeObsoleteVersionedDiskKey(obsoleteKey),
      );
    }
  }

  /// Cache key for the current user's remote avatar URL at [version].
  /// Returns `null` when [version] is 0 or [resolvedUrl] is not the active
  /// user's avatar (e.g. another member's comment avatar).
  ///
  /// Includes a per-account-session & per-process epoch so signing out and back
  /// in (or restarting the app) never reuses an evicted or prior-session
  /// versioned disk cache entry.
  String? avatarCacheKeyFor(String resolvedUrl, {int? version}) {
    final effectiveVersion = version ?? avatarVersion.value;
    if (effectiveVersion <= 0) {
      return null;
    }
    final activeUrl = user.value.avatarUrl?.trim() ?? '';
    if (!AvatarStore.isRemoteAvatarUrl(activeUrl)) {
      return null;
    }
    if (resolvedUrl.handleUrl != activeUrl.handleUrl) {
      return null;
    }
    return _versionedRemoteCacheKey(resolvedUrl, effectiveVersion);
  }

  /// Safe reactive accessors for callers that may run against minimal test
  /// doubles implementing [UserController].
  static RxInt? maybeAvatarVersionRx(UserController controller) {
    try {
      return controller.avatarVersion;
    } catch (_) {
      return null;
    }
  }

  static RxBool? maybeAvatarReloadingRx(UserController controller) {
    try {
      return controller.avatarReloading;
    } catch (_) {
      return null;
    }
  }

  static Rx<User>? maybeUserRx(UserController controller) {
    try {
      return controller.user;
    } catch (_) {
      return null;
    }
  }

  void _prewarmActiveAvatar() {
    if (_avatarClosed || !isLogin) {
      return;
    }
    final raw = user.value.avatarUrl?.trim() ?? '';
    if (raw.isEmpty) {
      return;
    }
    final resolved = AvatarStore.resolveLocalPath(raw);
    if (resolved.isEmpty) {
      return;
    }
    final cacheKey = AvatarStore.isRemoteAvatarUrl(resolved)
        ? avatarCacheKeyFor(resolved)
        : null;
    unawaited(AvatarImagePinCache.prewarmFromDisk(resolved, cacheKey: cacheKey));
  }

  void _observeAvatarIdentity() {
    final identity = (user.value.memberId, user.value.passHash);
    if (_avatarIdentity != identity) {
      final hadPrevious = _avatarIdentity != null;
      _avatarIdentity = identity;
      _avatarRevision++;
      _avatarOperation++;
      _reloadGeneration++;
      avatarReloading.value = false;
      if (hadPrevious) {
        avatarVersion.value = 0;
        _avatarCacheEpoch = _nextAvatarCacheEpoch();
        AvatarImagePinCache.clear();
        _retireLastVersionedRemoteCacheKey();
      }
      _prewarmActiveAvatar();
    }
  }

  AvatarAccountToken captureAvatarAccount() {
    _observeAvatarIdentity();
    if (_avatarClosed || !isLogin) {
      throw EhError(error: 'Not logged in');
    }
    return AvatarAccountToken(user.value.memberId!, _avatarRevision);
  }

  void checkAvatarAccount(AvatarAccountToken account) {
    _observeAvatarIdentity();
    if (_avatarClosed ||
        !isLogin ||
        account.revision != _avatarRevision ||
        account.memberId != user.value.memberId) {
      throw EhError(error: 'Account changed; choose the avatar again');
    }
  }

  bool get isLogin =>
      (user.value.memberId?.isNotEmpty ?? false) &&
      (user.value.passHash?.isNotEmpty ?? false);

  // bool get isLogin => user.value.username?.isNotEmpty ?? false;

  Rx<User> user = kDefUser.obs;

  final EhSettingService _ehSettingService = Get.find();

  void _logOut() {
    user(kDefUser);
    try {
      final WebviewCookieManager cookieManager = WebviewCookieManager();
      cookieManager.clearCookies().catchError((Object _) {});
    } catch (_) {}
    try {
      inapp.CookieManager.instance()
          .deleteAllCookies()
          .catchError((Object _) => false);
    } catch (_) {}
  }

  @override
  void onInit() {
    super.onInit();
    final stored = Global.profile.user;
    final avatar = stored.avatarUrl;
    user(avatar == null
        ? stored
        : stored.copyWith(avatarUrl: AvatarStore.resolveLocalPath(avatar).oN));
    _observeAvatarIdentity();
    _syncFavoriteAccount(user.value);
    _lastUserForFavorites = user.value;
    // logger.d('${user.toJson()}');
    everProfile<User>(
      user,
      (User value) {
        final previous = _lastUserForFavorites;
        _lastUserForFavorites = value;
        final accountChanged = previous.memberId != value.memberId ||
            previous.passHash != value.passHash;
        final favoriteCategoriesChanged =
            !listEquals(previous.favcat, value.favcat);
        _observeAvatarIdentity();
        _syncFavoriteAccount(value);
        Global.profile = Global.profile.copyWith(user: value);
        if ((accountChanged ||
                (!_updatingAvatarMetadata && favoriteCategoriesChanged)) &&
            Get.isRegistered<FavoriteTabBarController>()) {
          logger.d('everProfile User  => update FavoriteTabBarController');
          Get.find<FavoriteTabBarController>().onInit();
          Get.find<FavoriteTabBarController>().update();
        }
      },
    );
  }

  void _syncFavoriteAccount(User value) {
    final account =
        (value.passHash?.isNotEmpty ?? false) ? (value.memberId ?? '') : '';
    if (favoriteStates.setAccount(account) &&
        Get.isRegistered<GalleryCacheController>()) {
      Get.find<GalleryCacheController>().clearFavoriteAccountCaches();
    }
  }

  Future<void> showLogOutDialog(BuildContext context) async {
    return showCupertinoDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext context) {
        return EhAlertDialog(
          title: Text('Logout'),
          actions: <Widget>[
            CupertinoDialogAction(
              child: Text(L10n.of(context).cancel),
              onPressed: () {
                Get.back();
              },
            ),
            CupertinoDialogAction(
              child: Text(L10n.of(context).ok),
              onPressed: () async {
                (await Api.cookieJar).deleteAll();
                // userController.user(User());
                _logOut();
                _ehSettingService.isSiteEx.value = false;
                Get.back();
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> removeIgneous() async {
    user(user.value.copyWith(igneous: ''.oN));
    final cookieJar = await Api.cookieJar;
    final uri = Uri.parse(Api.getBaseUrl());
    final cookies = await cookieJar.loadForRequest(uri);
    cookies.removeWhere((element) {
      return element.name == 'igneous';
    });
    logger.d('removeIgneous: $cookies');
    await cookieJar.deleteAll();
    await cookieJar.saveFromResponse(uri, cookies);
  }

  void _setAvatarUser(User value) {
    final stored = Global.profile.user;
    if (stored.memberId == value.memberId &&
        stored.passHash == value.passHash) {
      // Folder names/counts may have been persisted by FavoriteSelectorController
      // since this controller last changed; an avatar edit must preserve them.
      value = value.copyWith(favcat: stored.favcat.oN);
    }
    _updatingAvatarMetadata = true;
    try {
      user(value);
    } finally {
      _updatingAvatarMetadata = false;
    }
  }

  Future<void> _evictRemoteAvatarCaches({
    required String prevUrl,
    String nextUrl = '',
    required int prevVersion,
  }) async {
    if (AvatarStore.isLocalAvatarPath(prevUrl)) {
      AvatarImagePinCache.forgetPrefix(
        'file:${AvatarStore.resolveLocalPath(prevUrl)}',
      );
    }
    final targets = <String>{
      if (AvatarStore.isRemoteAvatarUrl(prevUrl)) prevUrl.trim(),
      if (AvatarStore.isRemoteAvatarUrl(nextUrl)) nextUrl.trim(),
    };
    for (final url in targets) {
      final versionedKey = prevVersion > 0
          ? _versionedRemoteCacheKey(url, prevVersion)
          : null;
      await _evictAvatarCache(url, cacheKey: versionedKey);
    }
  }

  String _cachedCommentForumAvatar(String memberId) {
    if (!Get.isRegistered<AvatarController>()) {
      return '';
    }
    try {
      return Get.find<AvatarController>().getAvatarUrl(memberId)?.trim() ?? '';
    } catch (_) {
      return '';
    }
  }

  void _syncAvatarControllerCache({
    required String memberId,
    required String avatarUrl,
    String? nickName,
  }) {
    if (!Get.isRegistered<AvatarController>()) {
      return;
    }
    try {
      Get.find<AvatarController>().updateCachedUserAvatar(
        memberId: memberId,
        avatarUrl: avatarUrl,
        nickName: nickName,
      );
    } catch (_) {}
  }

  /// 强制从论坛拉取最新头像与昵称，主动清除旧图内存/磁盘缓存并递增版本号强制重绘。
  /// 若论坛当前未设置头像且本机正在使用自定义头像，则保留本机头像避免误清空。
  Future<AvatarReloadResult> reloadForumAvatar({
    AvatarAccountToken? account,
  }) async {
    final expected = account ?? captureAvatarAccount();
    checkAvatarAccount(expected);
    final operation = ++_avatarOperation;
    final reloadGen = ++_reloadGeneration;
    final prevUrl = user.value.avatarUrl?.trim() ?? '';
    final prevVersion = avatarVersion.value;
    avatarReloading.value = true;
    try {
      final User? info = await _loadAvatarProfile(expected.memberId);
      checkAvatarAccount(expected);
      if (operation != _avatarOperation) {
        return const AvatarReloadResult(status: AvatarReloadStatus.superseded);
      }
      final fetchedAvatar = info?.avatarUrl?.trim() ?? '';
      final fetchedNick = info?.nickName?.trim();
      final nextNick = (fetchedNick != null && fetchedNick.isNotEmpty)
          ? fetchedNick
          : user.value.nickName;

      if (fetchedAvatar.isEmpty) {
        if (AvatarStore.isLocalAvatarPath(prevUrl)) {
          final prevForumCommentAvatar =
              _cachedCommentForumAvatar(expected.memberId);
          if (AvatarStore.isRemoteAvatarUrl(prevForumCommentAvatar)) {
            await _evictRemoteAvatarCaches(
              prevUrl: prevForumCommentAvatar,
              prevVersion: prevVersion,
            );
            checkAvatarAccount(expected);
            if (operation != _avatarOperation) {
              return const AvatarReloadResult(
                  status: AvatarReloadStatus.superseded);
            }
          }
          if (nextNick != user.value.nickName) {
            _setAvatarUser(user.value.copyWith(nickName: nextNick?.oN));
          }
          _syncAvatarControllerCache(
            memberId: expected.memberId,
            avatarUrl: '',
            nickName: nextNick,
          );
          _retireLastVersionedRemoteCacheKey();
          avatarVersion.value++;
          return AvatarReloadResult(
            status: AvatarReloadStatus.forumEmptyKeptLocal,
            avatarUrl: prevUrl,
            nickName: nextNick,
          );
        }
        await _evictRemoteAvatarCaches(
          prevUrl: prevUrl,
          prevVersion: prevVersion,
        );
        checkAvatarAccount(expected);
        if (operation != _avatarOperation) {
          return const AvatarReloadResult(status: AvatarReloadStatus.superseded);
        }
        _setAvatarUser(user.value.copyWith(
          nickName: nextNick?.oN,
          avatarUrl: ''.oN,
        ));
        _syncAvatarControllerCache(
          memberId: expected.memberId,
          avatarUrl: '',
          nickName: nextNick,
        );
        _retireLastVersionedRemoteCacheKey();
        avatarVersion.value++;
        return AvatarReloadResult(
          status: AvatarReloadStatus.forumEmptyCleared,
          avatarUrl: '',
          nickName: nextNick,
        );
      }

      await _evictRemoteAvatarCaches(
        prevUrl: prevUrl,
        nextUrl: fetchedAvatar,
        prevVersion: prevVersion,
      );
      checkAvatarAccount(expected);
      if (operation != _avatarOperation) {
        return const AvatarReloadResult(status: AvatarReloadStatus.superseded);
      }
      _setAvatarUser(user.value.copyWith(
        nickName: nextNick?.oN,
        avatarUrl: fetchedAvatar.oN,
      ));
      _syncAvatarControllerCache(
        memberId: expected.memberId,
        avatarUrl: fetchedAvatar,
        nickName: nextNick,
      );
      avatarVersion.value++;
      _lastVersionedRemoteCacheKey = AvatarStore.isRemoteAvatarUrl(fetchedAvatar)
          ? _versionedRemoteCacheKey(fetchedAvatar, avatarVersion.value)
          : null;
      return AvatarReloadResult(
        status: AvatarReloadStatus.updated,
        avatarUrl: fetchedAvatar,
        nickName: nextNick,
      );
    } finally {
      if (reloadGen == _reloadGeneration) {
        avatarReloading.value = false;
      }
    }
  }

  /// 刷新当前登录用户的论坛昵称与头像
  Future<void> refreshOwnUserInfo() async {
    if (!isLogin) {
      return;
    }
    await reloadForumAvatar();
  }

  /// 设置本地头像：复制图片到应用头像目录并指向它
  Future<void> setLocalAvatar(String sourcePath) async {
    final account = captureAvatarAccount();
    final operation = ++_avatarOperation;
    final String savedPath =
        await _saveAvatarFile(sourcePath, account.memberId);
    checkAvatarAccount(account);
    if (operation == _avatarOperation) {
      setLocalAvatarPath(savedPath, account: account);
    }
  }

  /// 直接指向已存放于头像目录的本地文件
  void setLocalAvatarPath(String path, {AvatarAccountToken? account}) {
    checkAvatarAccount(account ?? captureAvatarAccount());
    final prevUrl = user.value.avatarUrl?.trim() ?? '';
    final resolvedNext = AvatarStore.resolveLocalPath(path.trim());
    if (AvatarStore.isLocalAvatarPath(prevUrl)) {
      final resolvedPrev = AvatarStore.resolveLocalPath(prevUrl);
      AvatarImagePinCache.forgetPrefix('file:$resolvedPrev');
      try {
        unawaited(ExtendedFileImageProvider(io.File(resolvedPrev))
            .evict()
            .catchError((Object _) => false));
      } catch (_) {}
    }
    if (resolvedNext.isNotEmpty) {
      AvatarImagePinCache.forgetPrefix('file:$resolvedNext');
      try {
        unawaited(ExtendedFileImageProvider(io.File(resolvedNext))
            .evict()
            .catchError((Object _) => false));
      } catch (_) {}
    }
    _retireLastVersionedRemoteCacheKey();
    _avatarOperation++;
    _setAvatarUser(user.value.copyWith(avatarUrl: path.oN));
    avatarVersion.value++;
  }

  /// 上传头像到 EH 论坛，成功后刷新论坛资料（新头像 URL 自动持久化并穿透缓存）
  Future<void> uploadForumAvatar(String filePath,
      {AvatarAccountToken? account}) async {
    final expected = account ?? captureAvatarAccount();
    checkAvatarAccount(expected);
    final operation = ++_avatarOperation;
    final prevUrl = user.value.avatarUrl?.trim() ?? '';
    final prevVersion = avatarVersion.value;
    final confirmed =
        await _uploadAvatar(filePath, () => checkAvatarAccount(expected));
    checkAvatarAccount(expected);
    if (!confirmed) {
      throw EhError(error: 'Avatar upload was not confirmed');
    }
    try {
      final info = await _loadAvatarProfile(expected.memberId);
      checkAvatarAccount(expected);
      if (info != null && operation == _avatarOperation) {
        final nextAvatar = info.avatarUrl?.trim() ?? '';
        await _evictRemoteAvatarCaches(
          prevUrl: prevUrl,
          nextUrl: nextAvatar,
          prevVersion: prevVersion,
        );
        checkAvatarAccount(expected);
        if (operation == _avatarOperation) {
          final fetchedNick = info.nickName?.trim();
          final nextNick = (fetchedNick != null && fetchedNick.isNotEmpty)
              ? fetchedNick
              : user.value.nickName;
          _setAvatarUser(user.value.copyWith(
            nickName: nextNick?.oN,
            avatarUrl: info.avatarUrl?.oN,
          ));
          _syncAvatarControllerCache(
            memberId: expected.memberId,
            avatarUrl: nextAvatar,
            nickName: nextNick,
          );
          if (AvatarStore.isRemoteAvatarUrl(nextAvatar)) {
            avatarVersion.value++;
            _lastVersionedRemoteCacheKey =
                _versionedRemoteCacheKey(nextAvatar, avatarVersion.value);
          } else {
            _retireLastVersionedRemoteCacheKey();
            avatarVersion.value++;
          }
        }
      }
    } catch (e) {
      // 上传已成功，资料刷新失败不作为整体失败
      logger.e('refresh user info after avatar upload failed: $e');
    }
    checkAvatarAccount(expected);
  }

  @override
  void onClose() {
    _avatarClosed = true;
    _avatarRevision++;
    _avatarOperation++;
    _reloadGeneration++;
    avatarReloading.value = false;
    super.onClose();
  }
}

class AvatarAccountToken {
  const AvatarAccountToken(this.memberId, this.revision);

  final String memberId;
  final int revision;
}
