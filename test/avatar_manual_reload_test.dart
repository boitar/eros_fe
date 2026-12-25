import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/controller/avatar_controller.dart';
import 'package:eros_fe/common/controller/image_block_controller.dart';
import 'package:eros_fe/common/controller/tag_trans_controller.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/service/account_assets_service.dart';
import 'package:eros_fe/common/service/auth_session_service.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/dawn_reward_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/fav_rule_service.dart';
import 'package:eros_fe/common/service/image_limit_service.dart';
import 'package:eros_fe/common/service/layout_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/const/eh_palette.dart';
import 'package:eros_fe/const/theme_colors.dart';
import 'package:eros_fe/extension.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/index.dart'
    show AvatarBorderRadiusType, AvatarType, TextAvatarsType;
import 'package:eros_fe/models/fav_rule.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/pages/gallery/controller/comment_controller.dart';
import 'package:eros_fe/pages/gallery/view/comment_item.dart';
import 'package:eros_fe/pages/setting/account_session_page.dart';
import 'package:eros_fe/pages/setting/avatar_manage.dart';
import 'package:eros_fe/pages/setting/eh_setting_page.dart';
import 'package:eros_fe/utils/avatar_store.dart';
import 'package:eros_fe/utils/avatar_upload_retry.dart';
import 'package:eros_fe/utils/cf_verification.dart';
import 'package:eros_fe/widget/image/eh_cached_network_image.dart';
import 'package:eros_fe/widget/image/eh_network_image.dart';
import 'package:eros_fe/widget/user_avatar_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';

import 'support/avatar_fixture.dart';

class _StubEhSettingService extends GetxService implements EhSettingService {
  final RxBool _pureDark = false.obs;
  final RxBool _liquidGlass = false.obs;

  @override
  bool get isPureDarkTheme => _pureDark.value;

  @override
  bool get liquidGlass => _liquidGlass.value;

  @override
  final RxBool isSiteEx = false.obs;

  final RxBool _linkRedirect = false.obs;
  final RxBool _redirectThumbLink = false.obs;
  final RxBool _autoSelectProfile = false.obs;

  @override
  bool get linkRedirect => _linkRedirect.value;

  @override
  set linkRedirect(bool value) => _linkRedirect.value = value;

  @override
  bool get redirectThumbLink => _redirectThumbLink.value;

  @override
  set redirectThumbLink(bool value) => _redirectThumbLink.value = value;

  @override
  bool get autoSelectProfile => _autoSelectProfile.value;

  @override
  set autoSelectProfile(bool value) => _autoSelectProfile.value = value;

  @override
  final RxBool isClipboardLink = false.obs;

  @override
  RxBool isFavLongTap = false.obs;

  @override
  bool get enablePHashCheck => false;

  @override
  bool get enableQRCodeCheck => false;

  final RxBool _autoClaimDawn = true.obs;

  @override
  bool get autoClaimDawn => _autoClaimDawn.value;

  @override
  set autoClaimDawn(bool value) => _autoClaimDawn.value = value;

  @override
  RxBool get autoClaimDawnObs => _autoClaimDawn;

  final RxBool _showCommentAvatar = true.obs;
  final Rx<AvatarBorderRadiusType> _avatarBorderRadiusType =
      AvatarBorderRadiusType.circle.obs;
  final Rx<AvatarType> _avatarType = AvatarType.textAvatar.obs;
  final Rx<TextAvatarsType> _textAvatarsType = TextAvatarsType.firstText.obs;

  @override
  bool get showCommentAvatar => _showCommentAvatar.value;

  @override
  AvatarBorderRadiusType get avatarBorderRadiusType =>
      _avatarBorderRadiusType.value;

  @override
  AvatarType get avatarType => _avatarType.value;

  @override
  TextAvatarsType get textAvatarsType => _textAvatarsType.value;

  @override
  final RxBool commentTrans = false.obs;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected EhSettingService call: $invocation');
}

class _TestAvatarController extends AvatarController {
  _TestAvatarController({super.fetchUserInfo});

  // Skip Hive hydration in unit tests while exercising real cache-sync methods.
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _StubThemeService extends GetxService implements ThemeService {
  @override
  ThemesModeEnum get themeModel => ThemesModeEnum.darkMode;

  @override
  Rx<Brightness?> platformBrightness = Brightness.dark.obs;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected ThemeService call: $invocation');
}

class _StubCommentController extends GetxController implements CommentController {
  @override
  GalleryComment? parserCommentRepty(GalleryComment comment) => null;

  @override
  List<GalleryComment> parserAllCommentRepty(GalleryComment comment) =>
      const <GalleryComment>[];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected CommentController call: $invocation');
}

class _StubFavRuleService extends GetxService implements FavRuleService {
  final Rx<FavRuleConfig> _config = const FavRuleConfig().obs;

  @override
  FavRuleConfig get config => _config.value;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected FavRuleService call: $invocation');
}

class _StubImageBlockController extends GetxController
    implements ImageBlockController {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected ImageBlockController call: $invocation');
}

class _StubLayoutServices extends GetxService implements LayoutServices {
  @override
  bool get isLayoutLarge => true;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected LayoutServices call: $invocation');
}

class _StubTagTransController extends GetxController
    implements TagTransController {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected TagTransController call: $invocation');
}

class _MemoryQuotaStorage implements ImageLimitStorage {
  ImageLimitCacheEntry? _entry;

  @override
  ImageLimitCacheEntry? read() => _entry;

  @override
  Future<void> write(ImageLimitCacheEntry next) async => _entry = next;

  @override
  Future<void> clear() async => _entry = null;
}

class _MemoryAssetsStorage implements AccountAssetsStorage {
  AccountAssetsCacheEntry? _entry;

  @override
  AccountAssetsCacheEntry? read() => _entry;

  @override
  Future<void> write(AccountAssetsCacheEntry next) async => _entry = next;

  @override
  Future<void> clear() async => _entry = null;
}

class _MemoryDawnStorage implements DawnRewardStorage {
  Map<String, DawnAccountRecord> _data = <String, DawnAccountRecord>{};

  @override
  Map<String, DawnAccountRecord> readAll() =>
      Map<String, DawnAccountRecord>.from(_data);

  @override
  Future<void> writeAll(Map<String, DawnAccountRecord> records) async {
    _data = Map<String, DawnAccountRecord>.from(records);
  }
}

class _TestUserController extends UserController {
  _TestUserController({
    super.loadAvatarProfile,
    super.evictAvatarCache,
  });

  @override
  Worker everProfile<T>(RxInterface<T> listener, ValueChanged<T> onChange) =>
      ever(listener, onChange);
}

Widget _wrapApp(
  Widget home, {
  Locale locale = const Locale('zh', 'CN'),
  Brightness brightness = Brightness.dark,
}) {
  return GetCupertinoApp(
    locale: locale,
    theme: EhPalette.graphite.themeData(brightness, const CupertinoTextThemeData()),
    supportedLocales: L10n.delegate.supportedLocales,
    localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
      L10n.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
    ],
    home: home,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final originalProfile = Global.profile;
  const forumAvatarA = 'https://forums.e-hentai.org/uploads/av-10001.jpg';
  const forumAvatarB = 'https://forums.e-hentai.org/uploads/av-10001-new.png';
  const localAvatarPath = '/tmp/avatars/avatar_10001/avatar.png';

  const baseUser = User(
    memberId: '10001',
    passHash: 'hash-10001',
    username: 'miyuu_eh',
    nickName: 'miyuu_eh',
    avatarUrl: forumAvatarA,
  );

  setUp(() {
    Get.testMode = true;
    PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
    Get.put<EhSettingService>(_StubEhSettingService(), permanent: true);
    Get.put<ImageBlockController>(_StubImageBlockController(), permanent: true);
    Global.profile = kDefProfile.copyWith(user: baseUser);
  });

  tearDown(() {
    AvatarImagePinCache.resetForTest();
    PlatformCapabilities.debugHostPlatformOverride = null;
    Get.reset();
    Global.profile = originalProfile;
  });

  group('AvatarStore source detection', () {
    test('distinguishes remote forum URLs, local custom paths, and empty values',
        () {
      expect(AvatarStore.isRemoteAvatarUrl(forumAvatarA), isTrue);
      expect(AvatarStore.isRemoteAvatarUrl('http://example.test/a.png'), isTrue);
      expect(AvatarStore.isRemoteAvatarUrl(localAvatarPath), isFalse);
      expect(AvatarStore.isRemoteAvatarUrl(''), isFalse);
      expect(AvatarStore.isRemoteAvatarUrl(null), isFalse);

      expect(AvatarStore.isLocalAvatarPath(localAvatarPath), isTrue);
      expect(AvatarStore.isLocalAvatarPath(forumAvatarA), isFalse);
      expect(AvatarStore.isLocalAvatarPath(''), isFalse);
      expect(AvatarStore.isLocalAvatarPath('   '), isFalse);
      expect(AvatarStore.isLocalAvatarPath(null), isFalse);
    });
  });

  group('UserController.reloadForumAvatar cache eviction & state machine', () {
    test('same-URL reload evicts caches, increments avatarVersion, and resets reloading flag',
        () async {
      final evicted = <(String, String?)>[];
      final load = Completer<User?>();
      final ctrl = Get.put<UserController>(
        _TestUserController(
          loadAvatarProfile: (_) => load.future,
          evictAvatarCache: (url, {cacheKey}) async {
            evicted.add((url, cacheKey));
          },
        ),
      );

      expect(ctrl.avatarVersion.value, 0);
      expect(ctrl.avatarReloading.value, isFalse);

      final future = ctrl.reloadForumAvatar();
      expect(ctrl.avatarReloading.value, isTrue);

      load.complete(const User(nickName: 'miyuu_updated', avatarUrl: forumAvatarA));
      final result = await future;

      expect(result.status, AvatarReloadStatus.updated);
      expect(ctrl.avatarReloading.value, isFalse);
      expect(ctrl.avatarVersion.value, 1);
      final v1Key = ctrl.avatarCacheKeyFor(forumAvatarA);
      expect(v1Key, isNotNull);
      expect(v1Key, startsWith('${forumAvatarA.handleUrl}#v1-'));
      expect(ctrl.user.value.nickName, 'miyuu_updated');
      expect(ctrl.user.value.avatarUrl, forumAvatarA);
      expect(evicted, <(String, String?)>[(forumAvatarA, null)]);

      // A second reload evicts both raw URL and previous #v1 cacheKey.
      final ctrl2Result = await ctrl.reloadForumAvatar();
      expect(ctrl2Result.status, AvatarReloadStatus.updated);
      expect(ctrl.avatarVersion.value, 2);
      expect(evicted.last, (forumAvatarA, v1Key));
      expect(ctrl.avatarCacheKeyFor(forumAvatarA), isNot(v1Key));
    });

    test('local custom avatar switches back to forum avatar when forum has one',
        () async {
      Global.profile = kDefProfile.copyWith(
        user: baseUser.copyWith(avatarUrl: localAvatarPath.oN),
      );
      final evicted = <String>[];
      final ctrl = Get.put<UserController>(
        _TestUserController(
          loadAvatarProfile: (_) async =>
              const User(nickName: 'miyuu_eh', avatarUrl: forumAvatarB),
          evictAvatarCache: (url, {cacheKey}) async => evicted.add(url),
        ),
      );

      expect(ctrl.isLocalAvatar, isTrue);
      final result = await ctrl.reloadForumAvatar();
      expect(result.status, AvatarReloadStatus.updated);
      expect(ctrl.isLocalAvatar, isFalse);
      expect(ctrl.user.value.avatarUrl, forumAvatarB);
      expect(ctrl.avatarVersion.value, 1);
      expect(evicted, <String>[forumAvatarB]);
    });

    test(
        'local custom avatar is preserved when forum currently has no avatar, while stale forum comment cache is cleared',
        () async {
      Global.profile = kDefProfile.copyWith(
        user: baseUser.copyWith(avatarUrl: localAvatarPath.oN),
      );
      final evicted = <String>[];
      final avatarCtrl = Get.put<AvatarController>(
        _TestAvatarController(fetchUserInfo: (_) async => null),
      );
      avatarCtrl.updateCachedUserAvatar(
        memberId: '10001',
        avatarUrl: forumAvatarA,
        nickName: 'miyuu_eh',
      );
      final ctrl = Get.put<UserController>(
        _TestUserController(
          loadAvatarProfile: (_) async =>
              const User(nickName: 'miyuu_renamed', avatarUrl: ''),
          evictAvatarCache: (url, {cacheKey}) async => evicted.add(url),
        ),
      );

      final result = await ctrl.reloadForumAvatar();
      expect(result.status, AvatarReloadStatus.forumEmptyKeptLocal);
      expect(ctrl.user.value.avatarUrl, localAvatarPath);
      expect(ctrl.user.value.nickName, 'miyuu_renamed');
      expect(ctrl.avatarReloading.value, isFalse);
      expect(ctrl.avatarVersion.value, 1);
      expect(evicted, <String>[forumAvatarA]);
      expect(avatarCtrl.getAvatarUrl('10001'), '');
    });

    test(
        'stale in-flight AvatarController.getUser response cannot overwrite fresher updateCachedUserAvatar or cleared entry',
        () async {
      final fetch10001 = Completer<User?>();
      final fetch30003 = Completer<User?>();
      final avatarCtrl = Get.put<AvatarController>(
        _TestAvatarController(
          fetchUserInfo: (userId) =>
              userId == '10001' ? fetch10001.future : fetch30003.future,
        ),
      );

      // Race 1: reload syncs a fresher URL while an older getUser() is in flight.
      final pendingUpdate = avatarCtrl.getUser('10001');
      avatarCtrl.updateCachedUserAvatar(
        memberId: '10001',
        avatarUrl: forumAvatarB,
        nickName: 'fresh_nick',
      );
      fetch10001.complete(
        const User(memberId: '10001', nickName: 'old', avatarUrl: forumAvatarA),
      );
      final returned10001 = await pendingUpdate;
      expect(avatarCtrl.getAvatarUrl('10001'), forumAvatarB);
      expect(returned10001?.avatarUrl, forumAvatarB);

      // Race 2: reload clears a forum avatar while an older getUser() is in flight.
      final pendingClear = avatarCtrl.getUser('30003');
      avatarCtrl.updateCachedUserAvatar(
        memberId: '30003',
        avatarUrl: '',
        nickName: 'cleared_nick',
      );
      fetch30003.complete(
        const User(memberId: '30003', nickName: 'old', avatarUrl: forumAvatarA),
      );
      final returned30003 = await pendingClear;
      expect(avatarCtrl.getAvatarUrl('30003'), '');
      expect(returned30003?.avatarUrl, '');
    });

    test('remote forum avatar clears to empty when removed on forum', () async {
      final evicted = <String>[];
      final ctrl = Get.put<UserController>(
        _TestUserController(
          loadAvatarProfile: (_) async =>
              const User(nickName: 'miyuu_eh', avatarUrl: ''),
          evictAvatarCache: (url, {cacheKey}) async => evicted.add(url),
        ),
      );

      final result = await ctrl.reloadForumAvatar();
      expect(result.status, AvatarReloadStatus.forumEmptyCleared);
      expect(ctrl.user.value.avatarUrl, '');
      expect(ctrl.avatarVersion.value, 1);
      expect(evicted, <String>[forumAvatarA]);
    });

    test('superseded reload still clears avatarReloading cleanly', () async {
      final load = Completer<User?>();
      final ctrl = Get.put<UserController>(
        _TestUserController(
          loadAvatarProfile: (_) => load.future,
          evictAvatarCache: (_, {cacheKey}) async {},
        ),
      );

      final pending = ctrl.reloadForumAvatar();
      expect(ctrl.avatarReloading.value, isTrue);
      ctrl.setLocalAvatarPath(localAvatarPath);
      load.complete(const User(avatarUrl: forumAvatarB));

      final result = await pending;
      expect(result.status, AvatarReloadStatus.superseded);
      expect(ctrl.user.value.avatarUrl, localAvatarPath);
      expect(ctrl.avatarReloading.value, isFalse);
    });

    test('runAvatarActionWithCfVerification retries once after valid verification',
        () async {
      var attempts = 0;
      var synced = 0;
      final proof = CfVerification(
        <Cookie>[Cookie('cf_clearance', 'ok-token')],
        'test-ua',
      );
      final result = await runAvatarActionWithCfVerification<String>(
        action: () async {
          attempts++;
          if (attempts == 1) {
            throw EhError(type: EhErrorType.cfBlocked);
          }
          return 'reloaded';
        },
        verify: () async => proof,
        synchronize: (_) async => synced++,
        checkAccount: () {},
      );
      expect(result, 'reloaded');
      expect(attempts, 2);
      expect(synced, 1);
    });
  });

  group('UserAvatarImage & InteractiveUserAvatar', () {
    testWidgets('UserAvatarImage updates cacheKey & no-cache headers for own avatar only',
        (tester) async {
      const otherAvatar = 'https://forums.e-hentai.org/uploads/av-99999.jpg';
      final ctrl = Get.put<UserController>(
        _TestUserController(
          loadAvatarProfile: (_) async =>
              const User(nickName: 'miyuu_eh', avatarUrl: forumAvatarA),
          evictAvatarCache: (_, {cacheKey}) async {},
        ),
      );

      await tester.pumpWidget(
        _wrapApp(
          const Column(
            children: <Widget>[
              UserAvatarImage(url: forumAvatarA, size: 48),
              UserAvatarImage(url: otherAvatar, size: 48),
            ],
          ),
        ),
      );

      final beforeImages =
          tester.widgetList<EhNetworkImage>(find.byType(EhNetworkImage)).toList();
      expect(beforeImages[0].cacheKey, isNull);
      expect(beforeImages[1].cacheKey, isNull);

      await ctrl.reloadForumAvatar();
      await tester.pump();

      final afterImages =
          tester.widgetList<EhNetworkImage>(find.byType(EhNetworkImage)).toList();
      final expectedKey = ctrl.avatarCacheKeyFor(forumAvatarA);
      expect(expectedKey, startsWith('${forumAvatarA.handleUrl}#v1-'));
      expect(afterImages[0].cacheKey, expectedKey);
      expect(afterImages[0].httpHeaders?['Cache-Control'], 'no-cache');
      expect(afterImages[1].cacheKey, isNull);
      expect(afterImages[1].httpHeaders, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'UserAvatarImage renders pinned avatar synchronously on frame 0 without flashing default FaIcon even after global ImageCache clear',
        (tester) async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 8, 8),
        Paint()..color = const Color(0xFF3388FF),
      );
      final picture = recorder.endRecording();
      final ui.Image bitmap = await tester.runAsync(() => picture.toImage(8, 8)) ??
          (throw StateError('failed to create test image'));
      picture.dispose();
      final seedInfo = ImageInfo(image: bitmap);
      try {
        AvatarImagePinCache.remember(forumAvatarA.handleUrl, seedInfo);
      } finally {
        seedInfo.dispose();
      }

      // Wipe Flutter's global ImageCache & live images (simulating gallery
      // browsing / reader clearMemoryImageCache()).
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();

      Get.put<UserController>(_TestUserController());
      await tester.pumpWidget(
        _wrapApp(
          const Center(
            child: UserAvatarImage(url: forumAvatarA, size: 56),
          ),
        ),
      );

      // Frame 0: EhNetworkImage uses zero-duration fade and holds placeholder,
      // and the placeholder draws the pinned RawImage directly with zero
      // default FaIcon flash.
      final ehImg = tester.widget<EhNetworkImage>(find.byType(EhNetworkImage));
      expect(ehImg.fadeInDuration, Duration.zero);
      expect(ehImg.fadeOutDuration, Duration.zero);
      expect(ehImg.placeholderWhileDecoding, isTrue);
      expect(ehImg.useOldImageOnUrlChange, isTrue);
      expect(find.byType(RawImage), findsOneWidget);
      expect(find.byType(FaIcon), findsNothing);

      // Clean unmount disposes widget-held clone safely.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'UserAvatarImage cold remote load uses calm neutral placeholder instead of default FaIcon',
        (tester) async {
      Get.put<UserController>(_TestUserController());
      await tester.pumpWidget(
        _wrapApp(
          const Center(
            child: UserAvatarImage(url: forumAvatarA, size: 56),
          ),
        ),
      );

      // Before any image has decoded, loading does NOT flash the default person icon.
      expect(find.byType(FaIcon), findsNothing);
      expect(tester.takeException(), isNull);
    });

    test('AvatarImagePinCache clears on account switch and imageCacheManager(ser: null) reuses singleton',
        () async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawRect(
        const Rect.fromLTWH(0, 0, 4, 4),
        Paint()..color = const Color(0xFF00AA88),
      );
      final pic = recorder.endRecording();
      final ui.Image bmp = await pic.toImage(4, 4);
      pic.dispose();
      final info = ImageInfo(image: bmp);
      try {
        AvatarImagePinCache.remember(forumAvatarA.handleUrl, info);
      } finally {
        info.dispose();
      }
      expect(AvatarImagePinCache.contains(forumAvatarA.handleUrl), isTrue);

      final ctrl = Get.put<UserController>(
        _TestUserController(
          loadAvatarProfile: (_) async =>
              const User(nickName: 'miyuu_eh', avatarUrl: forumAvatarA),
          evictAvatarCache: (_, {cacheKey}) async {},
        ),
      );
      await ctrl.reloadForumAvatar();
      expect(ctrl.avatarVersion.value, 1);
      final v1KeySession1 = ctrl.avatarCacheKeyFor(forumAvatarA);
      expect(v1KeySession1, isNotNull);
      expect(v1KeySession1, startsWith('${forumAvatarA.handleUrl}#v1-'));

      // Switching to another account clears pinned cache, resets avatarVersion,
      // rotates the session epoch, and tombstones the prior session's versioned key.
      ctrl.user(
        const User(
          memberId: '20002',
          passHash: 'hash-20002',
          username: 'other_user',
          avatarUrl: forumAvatarB,
        ),
      );
      expect(ctrl.avatarVersion.value, 0);
      expect(ctrl.avatarCacheKeyFor(forumAvatarB), isNull);
      expect(AvatarImagePinCache.contains(forumAvatarA.handleUrl), isFalse);

      // Signing back into the original account and reloading again must mint a
      // fresh versioned key instead of reusing the prior session's #v1 entry.
      ctrl.user(baseUser);
      expect(ctrl.avatarVersion.value, 0);
      expect(ctrl.avatarCacheKeyFor(forumAvatarA), isNull);
      await ctrl.reloadForumAvatar();
      expect(ctrl.avatarVersion.value, 1);
      final v1KeySession2 = ctrl.avatarCacheKeyFor(forumAvatarA);
      expect(v1KeySession2, isNotNull);
      expect(v1KeySession2, startsWith('${forumAvatarA.handleUrl}#v1-'));
      expect(v1KeySession2, isNot(v1KeySession1));

      // Tombstone for v1KeySession1 survives AvatarImagePinCache.clear(), so a
      // belated mirror for the old session key is still rejected while the new
      // session key mirrors normally.
      final diskStore = <String, (Uint8List, String)>{
        v1KeySession1!: (Uint8List.fromList(neutralAvatarPng), 'png'),
        v1KeySession2!: (Uint8List.fromList(neutralAvatarPng), 'png'),
      };
      var staleWriteCalled = false;
      await AvatarImagePinCache.mirrorVersionedDiskEntry(
        resolvedUrl: forumAvatarA,
        versionedCacheKey: v1KeySession1,
        readEntry: (key) async => diskStore[key],
        writeEntry: (key, bytes, ext) async {
          staleWriteCalled = true;
          diskStore[key] = (bytes, ext);
        },
        removeEntry: (key) async => diskStore.remove(key),
      );
      expect(staleWriteCalled, isFalse);
      expect(diskStore.containsKey(forumAvatarA.handleUrl), isFalse);

      await AvatarImagePinCache.mirrorVersionedDiskEntry(
        resolvedUrl: forumAvatarA,
        versionedCacheKey: v1KeySession2,
        readEntry: (key) async => diskStore[key],
        writeEntry: (key, bytes, ext) async {
          diskStore[key] = (bytes, ext);
        },
        removeEntry: (key) async => diskStore.remove(key),
      );
      expect(diskStore.containsKey(forumAvatarA.handleUrl), isTrue);

      // Re-instantiating UserController (simulated restart) also mints a fresh key.
      Get.delete<UserController>(force: true);
      final restartedCtrl = Get.put<UserController>(
        _TestUserController(
          loadAvatarProfile: (_) async =>
              const User(nickName: 'miyuu_eh', avatarUrl: forumAvatarA),
          evictAvatarCache: (_, {cacheKey}) async {},
        ),
      );
      await restartedCtrl.reloadForumAvatar();
      final v1KeyRestarted = restartedCtrl.avatarCacheKeyFor(forumAvatarA);
      expect(v1KeyRestarted, isNotNull);
      expect(v1KeyRestarted, isNot(v1KeySession1));
      expect(v1KeyRestarted, isNot(v1KeySession2));

      // Default CacheManager is a singleton instead of re-opening SQLite on each build.
      final m1 = imageCacheManager();
      final m2 = imageCacheManager();
      expect(identical(m1, m2), isTrue);
    });

    test(
        'mirrorVersionedDiskEntry keeps reloaded avatar reachable by prewarmFromDisk after restart/account switch and respects forget guard',
        () async {
      final diskStore = <String, (Uint8List, String)>{};
      final versionedKey = '${forumAvatarA.handleUrl}#v1';
      diskStore[versionedKey] = (Uint8List.fromList(neutralAvatarPng), 'png');

      // Mirror versioned entry onto stable unversioned disk key.
      await AvatarImagePinCache.mirrorVersionedDiskEntry(
        resolvedUrl: forumAvatarA,
        versionedCacheKey: versionedKey,
        readEntry: (key) async => diskStore[key],
        writeEntry: (key, bytes, ext) async {
          diskStore[key] = (bytes, ext);
        },
      );
      expect(diskStore.containsKey(forumAvatarA.handleUrl), isTrue);
      expect(diskStore[forumAvatarA.handleUrl]!.$2, 'png');

      // After simulated restart (empty AvatarImagePinCache, avatarVersion == 0),
      // prewarmFromDisk warms from the mirrored stable disk key.
      AvatarImagePinCache.clear();
      await AvatarImagePinCache.prewarmFromDisk(
        forumAvatarA,
        readCachedBytes: (key) async => diskStore[key]?.$1,
      );
      expect(AvatarImagePinCache.contains(forumAvatarA.handleUrl), isTrue);

      // Race guard 1: forgetting the stable key while a mirror read is in flight
      // prevents overwriting the stable key with stale bytes.
      final readGate = Completer<void>();
      diskStore.remove(forumAvatarA.handleUrl);
      AvatarImagePinCache.forget(versionedKey);
      final pendingReadMirror = AvatarImagePinCache.mirrorVersionedDiskEntry(
        resolvedUrl: forumAvatarA,
        versionedCacheKey: versionedKey,
        readEntry: (key) async {
          await readGate.future;
          return diskStore[key];
        },
        writeEntry: (key, bytes, ext) async {
          diskStore[key] = (bytes, ext);
        },
        removeEntry: (key) async {
          diskStore.remove(key);
        },
      );
      AvatarImagePinCache.forget(forumAvatarA.handleUrl);
      readGate.complete();
      await pendingReadMirror;
      expect(diskStore.containsKey(forumAvatarA.handleUrl), isFalse);

      // Race guard 2: forgetting the stable key while a mirror WRITE is already
      // in flight rolls back the stale stable entry once the write settles.
      final writeStarted = Completer<void>();
      final writeGate = Completer<void>();
      AvatarImagePinCache.forget(versionedKey);
      final pendingWriteMirror = AvatarImagePinCache.mirrorVersionedDiskEntry(
        resolvedUrl: forumAvatarA,
        versionedCacheKey: versionedKey,
        readEntry: (key) async => diskStore[key],
        writeEntry: (key, bytes, ext) async {
          writeStarted.complete();
          await writeGate.future;
          diskStore[key] = (bytes, ext);
        },
        removeEntry: (key) async {
          diskStore.remove(key);
        },
      );
      await writeStarted.future;
      AvatarImagePinCache.forget(forumAvatarA.handleUrl);
      writeGate.complete();
      await pendingWriteMirror;
      expect(diskStore.containsKey(forumAvatarA.handleUrl), isFalse);

      // Race guard 3: a mirror scheduled AFTER forget() while runDiskEviction
      // is deleting entries is immediately rejected and never writes stale data.
      final evictStarted = Completer<void>();
      final evictGate = Completer<void>();
      var lateWriteCalled = false;
      final pendingEvict = AvatarImagePinCache.runDiskEviction(
        stableKey: forumAvatarA.handleUrl,
        keys: <String>{forumAvatarA.handleUrl, versionedKey},
        deleteFromDisk: () async {
          evictStarted.complete();
          await evictGate.future;
          diskStore.remove(forumAvatarA.handleUrl);
          diskStore.remove(versionedKey);
        },
      );
      await evictStarted.future;
      await AvatarImagePinCache.mirrorVersionedDiskEntry(
        resolvedUrl: forumAvatarA,
        versionedCacheKey: versionedKey,
        readEntry: (key) async => diskStore[key],
        writeEntry: (key, bytes, ext) async {
          lateWriteCalled = true;
          diskStore[key] = (bytes, ext);
        },
        removeEntry: (key) async => diskStore.remove(key),
      );
      evictGate.complete();
      await pendingEvict;
      expect(lateWriteCalled, isFalse);
      expect(diskStore.containsKey(forumAvatarA.handleUrl), isFalse);

      // Even after eviction settles, a belated callback for the evicted #v1
      // key is still rejected, while a newer #v2 version mirrors normally.
      diskStore[versionedKey] = (Uint8List.fromList(neutralAvatarPng), 'png');
      await AvatarImagePinCache.mirrorVersionedDiskEntry(
        resolvedUrl: forumAvatarA,
        versionedCacheKey: versionedKey,
        readEntry: (key) async => diskStore[key],
        writeEntry: (key, bytes, ext) async {
          lateWriteCalled = true;
          diskStore[key] = (bytes, ext);
        },
        removeEntry: (key) async => diskStore.remove(key),
      );
      expect(lateWriteCalled, isFalse);
      expect(diskStore.containsKey(forumAvatarA.handleUrl), isFalse);

      final v2Key = '${forumAvatarA.handleUrl}#v2';
      diskStore[v2Key] = (Uint8List.fromList(neutralAvatarPng), 'png');
      await AvatarImagePinCache.mirrorVersionedDiskEntry(
        resolvedUrl: forumAvatarA,
        versionedCacheKey: v2Key,
        readEntry: (key) async => diskStore[key],
        writeEntry: (key, bytes, ext) async {
          diskStore[key] = (bytes, ext);
        },
        removeEntry: (key) async => diskStore.remove(key),
      );
      expect(diskStore.containsKey(forumAvatarA.handleUrl), isTrue);
    });

    testWidgets('InteractiveUserAvatar keeps resting avatar clean and exposes hover overlay on desktop',
        (tester) async {
      var tapped = 0;
      await tester.pumpWidget(
        _wrapApp(
          Center(
            child: InteractiveUserAvatar(
              url: '',
              size: 54,
              enableHoverOverlay: true,
              semanticLabel: '管理头像',
              onPressed: () => tapped++,
            ),
          ),
        ),
      );

      // At rest, hover overlay opacity is 0 (clean avatar, no persistent badge).
      const overlayKey = ValueKey<String>('interactive-avatar-hover-overlay');
      final restOpacity = tester.widget<AnimatedOpacity>(find.byKey(overlayKey));
      expect(restOpacity.opacity, 0);

      // Hover reveals overlay.
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(tester.getCenter(find.byType(InteractiveUserAvatar)));
      await tester.pumpAndSettle();

      final hoverOpacity =
          tester.widget<AnimatedOpacity>(find.byKey(overlayKey));
      expect(hoverOpacity.opacity, 1);

      // Direct tap fires callback.
      await tester.tap(find.byType(InteractiveUserAvatar));
      await tester.pump();
      expect(tapped, 1);
      expect(tester.takeException(), isNull);
    });
  });

  group('AvatarManageSheet full flow (reload, empty, error, CF verify)', () {
    testWidgets('shows grouped sheet, handles loading -> success reload',
        (tester) async {
      final completer = Completer<User?>();
      final ctrl = Get.put<UserController>(
        _TestUserController(
          loadAvatarProfile: (_) => completer.future,
          evictAvatarCache: (_, {cacheKey}) async {},
        ),
      );

      await tester.pumpWidget(
        _wrapApp(
          Builder(
            builder: (context) => CupertinoPageScaffold(
              child: Center(
                child: CupertinoButton(
                  onPressed: () => showAvatarManageFlow(context),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey<String>('avatar-manage-sheet')),
          findsOneWidget);
      expect(find.text('同步论坛头像'), findsOneWidget);
      expect(find.text('更换新头像'), findsOneWidget);
      expect(find.text('从论坛重新加载头像'), findsOneWidget);
      expect(find.text('相册'), findsOneWidget);
      expect(find.text('文件'), findsOneWidget);
      expect(find.text('图片 URL'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('avatar-reload-forum-row')));
      await tester.pump();

      // Loading state is reflected inline.
      expect(find.text('正在从论坛同步头像…'), findsAtLeastNWidgets(1));

      completer.complete(const User(nickName: 'miyuu_eh', avatarUrl: forumAvatarB));
      await tester.pumpAndSettle();

      // Sheet closed and user updated with bumped version.
      expect(find.byKey(const ValueKey<String>('avatar-manage-sheet')),
          findsNothing);
      expect(ctrl.user.value.avatarUrl, forumAvatarB);
      expect(ctrl.avatarVersion.value, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('forum empty preserves local custom avatar with inline notice',
        (tester) async {
      Global.profile = kDefProfile.copyWith(
        user: baseUser.copyWith(avatarUrl: localAvatarPath.oN),
      );
      final ctrl = Get.put<UserController>(
        _TestUserController(
          loadAvatarProfile: (_) async =>
              const User(nickName: 'miyuu_eh', avatarUrl: ''),
          evictAvatarCache: (_, {cacheKey}) async {},
        ),
      );

      await tester.pumpWidget(
        _wrapApp(
          Builder(
            builder: (context) => CupertinoPageScaffold(
              child: Center(
                child: CupertinoButton(
                  onPressed: () => showAvatarManageFlow(context),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('仅本机头像'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('avatar-reload-forum-row')));
      await tester.pumpAndSettle();

      // Sheet stays open with clear warning; local avatar is untouched.
      expect(find.byKey(const ValueKey<String>('avatar-manage-status-banner')),
          findsOneWidget);
      expect(find.text('论坛当前未设置头像，已保留你的本机自定义头像'), findsOneWidget);
      expect(ctrl.user.value.avatarUrl, localAvatarPath);
      expect(tester.takeException(), isNull);
    });

    testWidgets('network failure shows inline retry and recovers on retry tap',
        (tester) async {
      var calls = 0;
      final ctrl = Get.put<UserController>(
        _TestUserController(
          loadAvatarProfile: (_) async {
            calls++;
            if (calls == 1) {
              throw const SocketException('Network down');
            }
            return const User(nickName: 'miyuu_eh', avatarUrl: forumAvatarB);
          },
          evictAvatarCache: (_, {cacheKey}) async {},
        ),
      );

      await tester.pumpWidget(
        _wrapApp(
          Builder(
            builder: (context) => CupertinoPageScaffold(
              child: Center(
                child: CupertinoButton(
                  onPressed: () => showAvatarManageFlow(context),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('avatar-reload-forum-row')));
      await tester.pumpAndSettle();

      expect(find.text('加载论坛头像失败，请检查网络或代理后重试'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('avatar-manage-retry-button')),
          findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('avatar-manage-retry-button')));
      await tester.pumpAndSettle();

      expect(calls, 2);
      expect(ctrl.user.value.avatarUrl, forumAvatarB);
      expect(find.byKey(const ValueKey<String>('avatar-manage-sheet')),
          findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Cloudflare block guides verification and auto-retries once',
        (tester) async {
      var calls = 0;
      var verified = 0;
      var synced = 0;
      final proof = CfVerification(
        <Cookie>[Cookie('cf_clearance', 'verified-token')],
        'test-ua',
      );
      final ctrl = Get.put<UserController>(
        _TestUserController(
          loadAvatarProfile: (_) async {
            calls++;
            if (calls == 1) {
              throw EhError(type: EhErrorType.cfBlocked);
            }
            return const User(nickName: 'miyuu_eh', avatarUrl: forumAvatarB);
          },
          evictAvatarCache: (_, {cacheKey}) async {},
        ),
      );

      await tester.pumpWidget(
        _wrapApp(
          Builder(
            builder: (context) => CupertinoPageScaffold(
              child: Center(
                child: CupertinoButton(
                  onPressed: () => showAvatarManageFlow(
                    context,
                    verifyCf: () async {
                      verified++;
                      return proof;
                    },
                    syncCf: (_) async => synced++,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('avatar-reload-forum-row')));
      await tester.pumpAndSettle();

      expect(find.text('需要 Cloudflare 验证'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('avatar-manage-cf-verify-button')),
          findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('avatar-manage-cf-verify-button')),
      );
      await tester.pumpAndSettle();

      expect(verified, 1);
      expect(synced, 1);
      expect(calls, 2);
      expect(ctrl.user.value.avatarUrl, forumAvatarB);
      expect(find.byKey(const ValueKey<String>('avatar-manage-sheet')),
          findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'account switch during pending reload immediately unlocks and closes sheet',
        (tester) async {
      final hungLoad = Completer<User?>();
      final ctrl = Get.put<UserController>(
        _TestUserController(
          loadAvatarProfile: (_) => hungLoad.future,
          evictAvatarCache: (_, {cacheKey}) async {},
        ),
      );

      await tester.pumpWidget(
        _wrapApp(
          Builder(
            builder: (context) => CupertinoPageScaffold(
              child: Center(
                child: CupertinoButton(
                  onPressed: () => showAvatarManageFlow(context),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('avatar-reload-forum-row')));
      await tester.pump();
      expect(ctrl.avatarReloading.value, isTrue);

      // Account switches while network request is still pending.
      ctrl.user(
        const User(
          memberId: '20002',
          passHash: 'hash-20002',
          username: 'other_user',
          avatarUrl: forumAvatarB,
        ),
      );
      await tester.pumpAndSettle();

      // Sheet closed cleanly instead of remaining locked until hungLoad settles.
      expect(find.byKey(const ValueKey<String>('avatar-manage-sheet')),
          findsNothing);
      expect(ctrl.avatarReloading.value, isFalse);

      // Late completion does not overwrite new account or throw.
      hungLoad.complete(const User(nickName: 'stale', avatarUrl: forumAvatarA));
      await tester.pump();
      expect(ctrl.user.value.memberId, '20002');
      expect(ctrl.user.value.avatarUrl, forumAvatarB);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'CF verification guards overlapping taps and catches verify errors inline',
        (tester) async {
      final verifyCompleter = Completer<CfVerification?>();
      var verifyCalls = 0;
      var syncCalls = 0;

      Get.put<UserController>(
        _TestUserController(
          loadAvatarProfile: (_) async =>
              throw EhError(type: EhErrorType.cfBlocked),
          evictAvatarCache: (_, {cacheKey}) async {},
        ),
      );

      await tester.pumpWidget(
        _wrapApp(
          Builder(
            builder: (context) => CupertinoPageScaffold(
              child: Center(
                child: CupertinoButton(
                  onPressed: () => showAvatarManageFlow(
                    context,
                    verifyCf: () {
                      verifyCalls++;
                      return verifyCompleter.future;
                    },
                    syncCf: (_) async => syncCalls++,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('avatar-reload-forum-row')));
      await tester.pumpAndSettle();

      final verifyBtn =
          find.byKey(const ValueKey<String>('avatar-manage-cf-verify-button'));
      await tester.tap(verifyBtn);
      await tester.pump();
      // Second tap while verification is already in flight must be ignored.
      await tester.tap(verifyBtn, warnIfMissed: false);
      await tester.pump();
      expect(verifyCalls, 1);

      // Error thrown by verifyCf is caught and surfaced inline.
      verifyCompleter.completeError(StateError('webview failed'));
      await tester.pumpAndSettle();

      expect(syncCalls, 0);
      expect(find.text('加载论坛头像失败，请检查网络或代理后重试'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('avatar-manage-retry-button')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'second CF block after verification shows still-blocked error without looping',
        (tester) async {
      var loadCalls = 0;
      var verifyCalls = 0;
      final proof = CfVerification(
        <Cookie>[Cookie('cf_clearance', 'verified-token')],
        'test-ua',
      );

      Get.put<UserController>(
        _TestUserController(
          loadAvatarProfile: (_) async {
            loadCalls++;
            throw EhError(type: EhErrorType.cfBlocked);
          },
          evictAvatarCache: (_, {cacheKey}) async {},
        ),
      );

      await tester.pumpWidget(
        _wrapApp(
          Builder(
            builder: (context) => CupertinoPageScaffold(
              child: Center(
                child: CupertinoButton(
                  onPressed: () => showAvatarManageFlow(
                    context,
                    verifyCf: () async {
                      verifyCalls++;
                      return proof;
                    },
                    syncCf: (_) async {},
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('avatar-reload-forum-row')));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey<String>('avatar-manage-cf-verify-button')),
      );
      await tester.pumpAndSettle();

      expect(verifyCalls, 1);
      expect(loadCalls, 2);
      expect(
        find.text('验证已保存，但论坛仍被拦截，请稍后或切换网络后再试'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'mounted CommentItem for current user updates cacheKey on same-URL reload, clears when empty, and isolates other users',
        (tester) async {
      var returnEmpty = false;
      final ctrl = Get.put<UserController>(
        _TestUserController(
          loadAvatarProfile: (_) async => User(
            nickName: 'miyuu_eh',
            avatarUrl: returnEmpty ? '' : forumAvatarA,
          ),
          evictAvatarCache: (_, {cacheKey}) async {},
        ),
      );
      Get.put<ThemeService>(_StubThemeService(), permanent: true);
      Get.put<CommentController>(
        _StubCommentController(),
        tag: 'avatar-test',
      );
      final avatarCtrl = Get.put<AvatarController>(
        _TestAvatarController(fetchUserInfo: (_) async => null),
      );
      avatarCtrl.updateCachedUserAvatar(
        memberId: '10001',
        avatarUrl: forumAvatarA,
        nickName: 'miyuu_eh',
      );
      avatarCtrl.updateCachedUserAvatar(
        memberId: '20002',
        avatarUrl: forumAvatarB,
        nickName: 'other_user',
      );

      const ownComment = GalleryComment(
        id: 'c1',
        name: 'miyuu_eh',
        memberId: '10001',
        time: '2026-11-30 12:00 UTC',
        score: '+10',
        textList: <String>['hello comment'],
      );
      const otherComment = GalleryComment(
        id: 'c2',
        name: 'other_user',
        memberId: '20002',
        time: '2026-11-30 12:01 UTC',
        score: '+5',
        textList: <String>['other comment'],
      );

      await tester.pumpWidget(
        _wrapApp(
          const ControllerTagScope(
            snapshot: ControllerTagSnapshot(galleryTag: 'avatar-test'),
            child: CupertinoPageScaffold(
              child: SingleChildScrollView(
                child: Column(
                  children: <Widget>[
                    CommentItem(
                      key: ValueKey<String>('own-comment'),
                      galleryComment: ownComment,
                      simple: true,
                      grouped: true,
                    ),
                    CommentItem(
                      key: ValueKey<String>('other-comment'),
                      galleryComment: otherComment,
                      simple: true,
                      grouped: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final ownImgFinder = find.descendant(
        of: find.byKey(const ValueKey<String>('own-comment')),
        matching: find.byType(EhNetworkImage),
      );
      final otherImgFinder = find.descendant(
        of: find.byKey(const ValueKey<String>('other-comment')),
        matching: find.byType(EhNetworkImage),
      );

      expect(tester.widget<EhNetworkImage>(ownImgFinder).cacheKey, isNull);
      expect(tester.widget<EhNetworkImage>(otherImgFinder).cacheKey, isNull);

      await ctrl.reloadForumAvatar();
      await tester.pump();

      final afterOwnImg = tester.widget<EhNetworkImage>(ownImgFinder);
      final afterOtherImg = tester.widget<EhNetworkImage>(otherImgFinder);
      final expectedOwnKey = ctrl.avatarCacheKeyFor(forumAvatarA);
      expect(expectedOwnKey, startsWith('${forumAvatarA.handleUrl}#v1-'));
      expect(afterOwnImg.cacheKey, expectedOwnKey);
      expect(afterOwnImg.httpHeaders?['Cache-Control'], 'no-cache');
      expect(afterOtherImg.cacheKey, isNull);
      expect(afterOtherImg.httpHeaders, isNull);
      expect(avatarCtrl.getAvatarUrl('10001'), forumAvatarA);

      // Clearing forum avatar removes the mounted CommentItem network image.
      returnEmpty = true;
      final clearResult = await ctrl.reloadForumAvatar();
      await tester.pump();
      expect(clearResult.status, AvatarReloadStatus.forumEmptyCleared);
      expect(ownImgFinder, findsNothing);
      expect(otherImgFinder, findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'account switch while nested CF verification route is open removes stale sheet instead of leaving it inert',
        (tester) async {
      final ctrl = Get.put<UserController>(
        _TestUserController(
          loadAvatarProfile: (_) async =>
              throw EhError(type: EhErrorType.cfBlocked),
          evictAvatarCache: (_, {cacheKey}) async {},
        ),
      );
      BuildContext? rootCtx;

      await tester.pumpWidget(
        _wrapApp(
          Builder(
            builder: (context) {
              rootCtx = context;
              return CupertinoPageScaffold(
                child: Center(
                  child: CupertinoButton(
                    onPressed: () => showAvatarManageFlow(
                      context,
                      verifyCf: () async {
                        return Navigator.of(rootCtx!).push<CfVerification>(
                          CupertinoPageRoute<CfVerification>(
                            builder: (routeCtx) => CupertinoPageScaffold(
                              key: const ValueKey<String>('cf-verify-route'),
                              child: Center(
                                child: CupertinoButton(
                                  key: const ValueKey<String>(
                                      'cf-verify-route-close'),
                                  onPressed: () =>
                                      Navigator.of(routeCtx).pop(null),
                                  child: const Text('Done CF'),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                      syncCf: (_) async {},
                    ),
                    child: const Text('Open'),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester
          .tap(find.byKey(const ValueKey<String>('avatar-reload-forum-row')));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey<String>('avatar-manage-cf-verify-button')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('cf-verify-route')),
          findsOneWidget);

      // Account changes while the nested CF verification route is on top.
      ctrl.user(
        const User(
          memberId: '20002',
          passHash: 'hash-20002',
          username: 'other_user',
          avatarUrl: forumAvatarB,
        ),
      );
      await tester.pumpAndSettle();

      // The nested CF route is still intact (not hijacked by maybePop).
      expect(find.byKey(const ValueKey<String>('cf-verify-route')),
          findsOneWidget);

      // Closing the CF route returns directly to the root page with NO stale sheet underneath.
      await tester.tap(
        find.byKey(const ValueKey<String>('cf-verify-route-close')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey<String>('cf-verify-route')),
          findsNothing);
      expect(find.byKey(const ValueKey<String>('avatar-manage-sheet')),
          findsNothing);
      expect(find.text('Open'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'system back is blocked while reloading and forced pop while busy does not touch disposed notifier',
        (tester) async {
      final hungLoad = Completer<User?>();
      final ctrl = Get.put<UserController>(
        _TestUserController(
          loadAvatarProfile: (_) => hungLoad.future,
          evictAvatarCache: (_, {cacheKey}) async {},
        ),
      );

      await tester.pumpWidget(
        _wrapApp(
          Builder(
            builder: (context) => CupertinoPageScaffold(
              child: Center(
                child: CupertinoButton(
                  onPressed: () => showAvatarManageFlow(context),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester
          .tap(find.byKey(const ValueKey<String>('avatar-reload-forum-row')));
      await tester.pump();
      expect(ctrl.avatarReloading.value, isTrue);

      // System Back / Escape (maybePop) is intercepted by PopScope while busy;
      // maybePop returns true ("handled"), while the sheet stays active/open.
      final sheetElement = tester.element(
        find.byKey(const ValueKey<String>('avatar-manage-sheet')),
      );
      final sheetRoute = ModalRoute.of(sheetElement);
      expect(sheetRoute?.isCurrent, isTrue);
      await Navigator.of(sheetElement).maybePop();
      await tester.pump(const Duration(milliseconds: 500));
      expect(sheetRoute?.isCurrent, isTrue);
      expect(sheetRoute?.isActive, isTrue);
      expect(find.byKey(const ValueKey<String>('avatar-manage-sheet')),
          findsOneWidget);

      // Even a forced programmatic pop while busy must dispose cleanly without
      // writing to a disposed ValueNotifier.
      Navigator.of(sheetElement).pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('avatar-manage-sheet')),
          findsNothing);

      hungLoad.complete(const User(nickName: 'miyuu_eh', avatarUrl: forumAvatarA));
      await tester.pumpAndSettle();
      expect(ctrl.avatarReloading.value, isFalse);
      expect(tester.takeException(), isNull);
    });
  });

  group('Entry points: AccountSessionPage (mobile + desktop) & EhSettingPage', () {
    AccountSessionPage buildAccountPage() {
      final now = DateTime.utc(2026, 11, 30, 10, 0);
      final limitSvc = ImageLimitService(
        fetcher: ({bool refresh = false}) async => const EhHome(
          ipBasedLimits: true,
          hdRestricted: false,
          highResolutionLimited: false,
        ),
        storage: _MemoryQuotaStorage(),
        clock: () => now,
        memberIdProvider: () => '10001',
      )..onInit();
      final assetsSvc = AccountAssetsService(
        exchangeFetcher: () async => '',
        hathFetcher: () async => '',
        storage: _MemoryAssetsStorage(),
        clock: () => now,
        memberIdProvider: () => '10001',
        imageLimitService: limitSvc,
      )..onInit();
      final dawnSvc = DawnRewardService(
        newsFetcher: () async => '',
        sessionVerifier: () async => true,
        storage: _MemoryDawnStorage(),
        clock: () => now,
        memberIdProvider: () => '10001',
        enabledProvider: () => true,
      )..onInit();
      return AccountSessionPage(
        imageLimitService: limitSvc,
        accountAssetsService: assetsSvc,
        dawnRewardService: dawnSvc,
        autoFetch: false,
      );
    }

    testWidgets('mobile AccountSessionPage avatar & manage button both have >=44pt hit targets and open unified sheet',
        (tester) async {
      PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.iOS;
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(382, 844);
      addTearDown(tester.view.reset);

      Global.profile = kDefProfile.copyWith(
        user: baseUser.copyWith(avatarUrl: ''.oN),
      );
      Get.put<UserController>(_TestUserController());
      Get.put<AuthSessionService>(AuthSessionService()..onInit());

      await tester.pumpWidget(_wrapApp(buildAccountPage()));
      await tester.pumpAndSettle();

      final avatarFinder =
          find.byKey(const ValueKey<String>('account-mobile-avatar-button'));
      final btnFinder =
          find.byKey(const ValueKey<String>('account-manage-avatar-button'));
      expect(avatarFinder, findsOneWidget);
      expect(btnFinder, findsOneWidget);

      final avatarSize = tester.getSize(avatarFinder);
      final btnSize = tester.getSize(btnFinder);
      expect(avatarSize.width, greaterThanOrEqualTo(44));
      expect(avatarSize.height, greaterThanOrEqualTo(44));
      expect(btnSize.width, greaterThanOrEqualTo(44));
      expect(btnSize.height, greaterThanOrEqualTo(44));

      // Tapping avatar directly opens the unified AvatarManageSheet.
      await tester.tap(avatarFinder);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('avatar-manage-sheet')),
          findsOneWidget);
      expect(find.text('从论坛重新加载头像'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('desktop AccountSessionPage avatar directly opens unified sheet',
        (tester) async {
      PlatformCapabilities.debugHostPlatformOverride = TargetPlatform.macOS;
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(1100, 800);
      addTearDown(tester.view.reset);

      Get.put<LayoutServices>(_StubLayoutServices());
      Global.profile = kDefProfile.copyWith(
        user: baseUser.copyWith(avatarUrl: ''.oN),
      );
      Get.put<UserController>(_TestUserController());
      Get.put<AuthSessionService>(AuthSessionService()..onInit());

      await tester.pumpWidget(_wrapApp(buildAccountPage()));
      await tester.pumpAndSettle();

      final desktopAvatar =
          find.byKey(const ValueKey<String>('account-desktop-avatar-button'));
      expect(desktopAvatar, findsOneWidget);

      await tester.tap(desktopAvatar);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('avatar-manage-sheet')),
          findsOneWidget);
      expect(find.text('从论坛重新加载头像'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('EhSettingPage avatar row shows source subtitle and opens unified sheet',
        (tester) async {
      Global.profile = kDefProfile.copyWith(
        user: baseUser.copyWith(avatarUrl: localAvatarPath.oN),
      );
      Get.put<UserController>(_TestUserController());
      Get.put<FavRuleService>(_StubFavRuleService(), permanent: true);
      Get.put<TagTransController>(_StubTagTransController(), permanent: true);
      Get.put<LocaleService>(LocaleService(), permanent: true);
      final limitSvc = Get.put<ImageLimitService>(
        ImageLimitService(
          fetcher: ({bool refresh = false}) async => const EhHome(
            ipBasedLimits: true,
            hdRestricted: false,
            highResolutionLimited: false,
          ),
          storage: _MemoryQuotaStorage(),
          memberIdProvider: () => '10001',
        )..onInit(),
        permanent: true,
      );
      addTearDown(limitSvc.onClose);

      await tester.pumpWidget(_wrapApp(const EhSettingPage()));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();

      final avatarRow = find.byKey(const ValueKey<String>('eh-setting-avatar-row'));
      expect(avatarRow, findsOneWidget);
      expect(find.text('管理头像'), findsOneWidget);
      expect(find.text('仅本机头像'), findsOneWidget);

      await tester.tap(avatarRow);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('avatar-manage-sheet')),
          findsOneWidget);
      expect(find.text('从论坛重新加载头像'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
