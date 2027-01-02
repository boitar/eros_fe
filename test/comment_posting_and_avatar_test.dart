import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:eros_fe/common/controller/avatar_controller.dart';
import 'package:eros_fe/common/controller/block_controller.dart';
import 'package:eros_fe/common/controller/cache_controller.dart';
import 'package:eros_fe/common/controller/download_controller.dart';
import 'package:eros_fe/common/controller/gallerycache_controller.dart';
import 'package:eros_fe/common/controller/history_controller.dart';
import 'package:eros_fe/common/controller/localfav_controller.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/parser/gallery_detail_parser.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/const/theme_colors.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/index.dart'
    show AvatarBorderRadiusType, AvatarType, BlockType, TextAvatarsType;
import 'package:eros_fe/models/base/eh_models.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/network/app_dio/pdio.dart';
import 'package:eros_fe/network/dio_interceptor/eh_cookie_interceptor/eh_cookie_interceptor.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/pages/gallery/controller/comment_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_state.dart';
import 'package:eros_fe/pages/gallery/controller/torrent_controller.dart';
import 'package:eros_fe/pages/gallery/gallery_repository.dart';
import 'package:eros_fe/pages/gallery/view/comment_page.dart';
import 'package:eros_fe/pages/item/controller/galleryitem_controller.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:html/parser.dart' show parse;
import 'package:intl/date_symbol_data_local.dart';

class _TestAvatarController extends AvatarController {
  _TestAvatarController({
    super.fetchUserInfo,
    super.failureCooldown,
    super.cfFailureCooldown,
    super.clock,
  });

  @override
  // ignore: must_call_super
  void onInit() {}
}

class _StubSettings extends GetxService implements EhSettingService {
  final RxBool _showCommentAvatar = false.obs;
  final RxBool _liquidGlass = false.obs;

  @override
  bool get showComments => true;

  @override
  bool get showOnlyUploaderComment => false;

  @override
  bool get filterCommentsByScore => false;

  @override
  bool get showCommentAvatar => _showCommentAvatar.value;

  @override
  set showCommentAvatar(bool value) => _showCommentAvatar.value = value;

  final Rx<AvatarBorderRadiusType> _avatarBorderRadiusType =
      AvatarBorderRadiusType.circle.obs;
  final Rx<AvatarType> _avatarType = AvatarType.textAvatar.obs;
  final Rx<TextAvatarsType> _textAvatarsType = TextAvatarsType.firstText.obs;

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
  bool get isPureDarkTheme => false;

  @override
  bool get liquidGlass => _liquidGlass.value;

  @override
  bool get liquidGlassMaterial => true;

  @override
  RxBool isSiteEx = false.obs;

  @override
  bool get nativeHttpClientAdapter => false;

  @override
  bool get jpnTitleInGalleryPage => false;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected setting: ${invocation.memberName}');
}

class _StubThemeService extends GetxService implements ThemeService {
  @override
  ThemesModeEnum get themeModel => ThemesModeEnum.lightMode;

  @override
  Rx<Brightness?> platformBrightness = Brightness.light.obs;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected theme call: ${invocation.memberName}');
}

class _StubBlockController extends GetxController implements BlockController {
  @override
  bool matchRule({String? text, required BlockType blockType}) => false;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected block call: ${invocation.memberName}');
}

class _StubUserController extends GetxController implements UserController {
  @override
  Rx<User> user = const User(memberId: '90001', passHash: 'hash').obs;

  @override
  bool get isLogin => true;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected user call: ${invocation.memberName}');
}

class _StubHistoryController extends GetxController
    implements HistoryController {
  @override
  Future<void> addHistory(
    GalleryProvider galleryProvider, {
    bool updateTime = true,
    bool sync = true,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected history call: ${invocation.memberName}');
}

class _StubLocalFavController extends GetxController
    implements LocalFavController {
  @override
  RxList<GalleryProvider> loacalFavs = <GalleryProvider>[].obs;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected localfav call: ${invocation.memberName}');
}

class _StubDownloadController extends GetxController
    implements DownloadController {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected download call: ${invocation.memberName}');
}

class _StubCacheController extends GetxController implements CacheController {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected cache call: ${invocation.memberName}');
}

class _MemoryGalleryCacheController extends GetxController
    implements GalleryCacheController {
  final Map<String, GalleryProvider?> cache = <String, GalleryProvider?>{};

  @override
  GalleryProvider? getGalleryProviderCache(String? gid) => cache[gid ?? ''];

  @override
  void setGalleryProviderCache(String? gid, GalleryProvider? galleryProvider) {
    cache[gid ?? ''] = galleryProvider;
  }

  @override
  GalleryPageState? getGalleryPageState(String gid) => null;

  @override
  Stream<GalleryCache?> listenGalleryCache(String gid, {bool sync = true}) =>
      const Stream<GalleryCache?>.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected gallery cache call: ${invocation.memberName}');
}

class _TrackingGalleryPageController extends GetxController
    implements GalleryPageController {
  _TrackingGalleryPageController(this.gState, this.cacheController);

  @override
  final GalleryPageState gState;
  final _MemoryGalleryCacheController cacheController;
  int handOnRefreshCalls = 0;
  int applyCommentsCalls = 0;

  @override
  void applyComments(List<GalleryComment> comments) {
    applyCommentsCalls++;
    gState.comments(comments);
    final current = gState.galleryProvider;
    if (current != null) {
      final updated = current.copyWith(galleryComment: comments.oN);
      gState.galleryProvider = updated;
      cacheController.setGalleryProviderCache(updated.gid, updated);
    }
  }

  @override
  Future<void> handOnRefresh() async {
    handOnRefreshCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected page access: ${invocation.memberName}');
}

class _MockCommentServer implements HttpClientAdapter {
  int postStatus = 200;
  String postBody = '';
  String getBody = '';
  String? postLocation;
  List<RedirectRecord> postRedirects = const <RedirectRecord>[];
  Map<String, dynamic> postExtra = const <String, dynamic>{};
  bool postIsRedirect = false;
  final List<RequestOptions> requests = <RequestOptions>[];
  final List<String> bodies = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final bytes = <int>[];
    if (requestStream != null) {
      await requestStream.forEach(bytes.addAll);
    }
    bodies.add(utf8.decode(bytes));
    final headers = <String, List<String>>{
      Headers.contentTypeHeader: <String>['text/html; charset=utf-8'],
    };
    if (options.method == 'POST') {
      if (postLocation != null) {
        headers['location'] = <String>[postLocation!];
      }
      final body = ResponseBody.fromString(
        postBody,
        postStatus,
        headers: headers,
        isRedirect: postIsRedirect,
      );
      if (postRedirects.isNotEmpty) {
        body.redirects = List<RedirectRecord>.from(postRedirects);
      }
      if (postExtra.isNotEmpty) {
        body.extra = Map<String, dynamic>.from(postExtra);
      }
      return body;
    }
    return ResponseBody.fromString(getBody, 200, headers: headers);
  }

  @override
  void close({bool force = false}) {}
}

class _TrackingGalleryItemController extends GetxController
    implements GalleryItemController {
  final List<List<Object>?> updateCalls = <List<Object>?>[];

  @override
  void update([List<Object>? ids, bool condition = true]) {
    updateCalls.add(ids == null ? null : List<Object>.from(ids));
    super.update(ids, condition);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected item controller call: ${invocation.memberName}');
}

Future<String> _seedGalleryDetailCache(
  MemCacheStore store, {
  String gid = '42',
  String token = 'abcdef1234',
}) async {
  final url = '${EHConst.EH_BASE_URL}/g/$gid/$token/';
  final key = CacheOptions.defaultCacheKeyBuilder(
    RequestOptions(path: url),
  );
  await store.set(
    CacheResponse(
      cacheControl: CacheControl(maxAge: 3600),
      content: utf8.encode('<html>cached gallery detail</html>'),
      date: DateTime.now().toUtc(),
      eTag: null,
      expires: DateTime.now().toUtc().add(const Duration(hours: 1)),
      headers: null,
      key: key,
      lastModified: null,
      maxStale: null,
      priority: CachePriority.normal,
      requestDate: DateTime.now().toUtc(),
      responseDate: DateTime.now().toUtc(),
      url: url,
    ),
  );
  return key;
}

String _galleryCommentsHtml({
  String? inlineError,
  List<String> commentTexts = const <String>['Hello newly posted comment!'],
}) {
  final errHtml = inlineError == null ? '' : '<p class="br">$inlineError</p>';
  final items = <String>[];
  for (var i = 0; i < commentTexts.length; i++) {
    final id = 1000 + i;
    items.add('''
<div class="c1">
  <div class="c2">
    <div class="c3">
      Posted on 02 January 2027, 10:0$i by: &nbsp;
      <a href="https://e-hentai.org/uploader/tester$i">tester$i</a> &nbsp;
      <a href="https://forums.e-hentai.org/index.php?showuser=${5000 + i}">profile</a>
    </div>
    <div class="c5 nosel">Score <span id="comment_score_$id">+1</span></div>
  </div>
  <div class="c6" id="comment_$id">${commentTexts[i]}</div>
  <div class="c7"></div>
</div>
''');
  }
  return '<html><body><div id="cdiv">$errHtml${items.join()}</div></body></html>';
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en_US');
  });

  final originalConfig = globalDioConfig;

  setUp(() {
    Get.testMode = true;
    Api.cacheOption = CacheOptions(store: MemCacheStore());
    globalDioConfig = const DioHttpConfig(
      baseUrl: 'https://e-hentai.org',
      proxy: 'DIRECT',
      domainFronting: false,
    );
  });

  tearDown(() {
    DioHttpClient.resetClients();
    globalDioConfig = originalConfig;
    Get.reset();
  });

  group('AvatarController guards, deduplication & failure backoff', () {
    test('ignores empty, whitespace, and "0" user IDs without fetching',
        () async {
      var calls = 0;
      final ctrl = _TestAvatarController(
        fetchUserInfo: (userId) async {
          calls++;
          return User(memberId: userId, avatarUrl: 'https://example.test/a.png');
        },
      );

      expect(await ctrl.getUser(''), isNull);
      expect(await ctrl.getUser('   '), isNull);
      expect(await ctrl.getUser('0'), isNull);
      expect(await ctrl.getUser(' 0 '), isNull);
      expect(calls, 0);
    });

    test('deduplicates concurrent in-flight requests for the same userId',
        () async {
      var calls = 0;
      final completer = Completer<User?>();
      final ctrl = _TestAvatarController(
        fetchUserInfo: (userId) {
          calls++;
          return completer.future;
        },
      );

      final futures = List<Future<User?>>.generate(
        5,
        (_) => ctrl.getUser('12345'),
      );
      expect(calls, 1);

      completer.complete(
        const User(
          memberId: '12345',
          avatarUrl: 'https://forums.e-hentai.org/uploads/av-12345.jpg',
        ),
      );

      final results = await Future.wait(futures);
      for (final user in results) {
        expect(
          user?.avatarUrl,
          'https://forums.e-hentai.org/uploads/av-12345.jpg',
        );
      }

      // Subsequent call hits cache without fetching again.
      final cached = await ctrl.getUser('12345');
      expect(
        cached?.avatarUrl,
        'https://forums.e-hentai.org/uploads/av-12345.jpg',
      );
      expect(calls, 1);
    });

    test(
        'applies failure cooldown on network/CF 403 errors and resets on expiry, clear(), or updateCachedUserAvatar()',
        () async {
      var now = DateTime.utc(2027, 1, 2, 12, 0, 0);
      var calls = 0;
      var shouldThrowCf = true;
      final ctrl = _TestAvatarController(
        clock: () => now,
        failureCooldown: const Duration(seconds: 60),
        cfFailureCooldown: const Duration(seconds: 300),
        fetchUserInfo: (userId) async {
          calls++;
          if (shouldThrowCf) {
            throw EhError(type: EhErrorType.cfBlocked, error: 'CF 403');
          }
          return User(
            memberId: userId,
            avatarUrl: 'https://forums.e-hentai.org/uploads/av-$userId.jpg',
          );
        },
      );

      // First failure enters 300s CF cooldown.
      expect(await ctrl.getUser('88888'), isNull);
      expect(calls, 1);
      expect(ctrl.isInFailureCooldown('88888'), isTrue);

      // Within cooldown window, repeated calls are suppressed.
      now = now.add(const Duration(seconds: 299));
      expect(await ctrl.getUser('88888'), isNull);
      expect(calls, 1);

      // After cooldown expires, fetches again and caches on success.
      now = now.add(const Duration(seconds: 2));
      shouldThrowCf = false;
      final recovered = await ctrl.getUser('88888');
      expect(
        recovered?.avatarUrl,
        'https://forums.e-hentai.org/uploads/av-88888.jpg',
      );
      expect(calls, 2);
      expect(ctrl.isInFailureCooldown('88888'), isFalse);

      // clear() clears cooldowns as well as cache.
      shouldThrowCf = true;
      expect(await ctrl.getUser('99999'), isNull);
      expect(ctrl.isInFailureCooldown('99999'), isTrue);
      ctrl.clear();
      expect(ctrl.isInFailureCooldown('99999'), isFalse);

      // updateCachedUserAvatar() clears failure cooldown for that member.
      expect(await ctrl.getUser('99999'), isNull);
      expect(ctrl.isInFailureCooldown('99999'), isTrue);
      ctrl.updateCachedUserAvatar(
        memberId: '99999',
        avatarUrl: 'https://forums.e-hentai.org/uploads/av-99999.jpg',
      );
      expect(ctrl.isInFailureCooldown('99999'), isFalse);
      expect(
        ctrl.getAvatarUrl('99999'),
        'https://forums.e-hentai.org/uploads/av-99999.jpg',
      );
    });

    test(
        'isCached() and getAvatarUrl() expire after kMaxStale and trigger a fresh fetch',
        () async {
      var now = DateTime.utc(2027, 1, 2, 12, 0, 0);
      var fetchCount = 0;
      final ctrl = _TestAvatarController(
        clock: () => now,
        fetchUserInfo: (userId) async {
          fetchCount++;
          return User(
            memberId: userId,
            avatarUrl:
                'https://forums.e-hentai.org/uploads/av-$userId-v$fetchCount.jpg',
          );
        },
      );

      final first = await ctrl.getUser('54321');
      expect(
        first?.avatarUrl,
        'https://forums.e-hentai.org/uploads/av-54321-v1.jpg',
      );
      expect(ctrl.isCached('54321'), isTrue);
      expect(
        ctrl.getAvatarUrl('54321'),
        'https://forums.e-hentai.org/uploads/av-54321-v1.jpg',
      );
      expect(fetchCount, 1);

      // Still fresh 1 second before kMaxStale expires.
      now = now.add(kMaxStale - const Duration(seconds: 1));
      expect(ctrl.isCached('54321'), isTrue);
      expect(
        ctrl.getAvatarUrl('54321'),
        'https://forums.e-hentai.org/uploads/av-54321-v1.jpg',
      );
      expect((await ctrl.getUser('54321'))?.avatarUrl,
          'https://forums.e-hentai.org/uploads/av-54321-v1.jpg');
      expect(fetchCount, 1);

      // Exactly at kMaxStale: treated as uncached and refetched.
      now = now.add(const Duration(seconds: 1));
      expect(ctrl.isCached('54321'), isFalse);
      expect(ctrl.getAvatarUrl('54321'), isNull);

      final refreshed = await ctrl.getUser('54321');
      expect(fetchCount, 2);
      expect(
        refreshed?.avatarUrl,
        'https://forums.e-hentai.org/uploads/av-54321-v2.jpg',
      );
      expect(ctrl.isCached('54321'), isTrue);
      expect(
        ctrl.getAvatarUrl('54321'),
        'https://forums.e-hentai.org/uploads/av-54321-v2.jpg',
      );
    });
  });

  group('parseGalleryComment showuser selector & error extraction', () {
    test('extracts memberId for 2-link uploader comments, 3-link comments, and query-param variants',
        () {
      const html = '''
<html><body>
<div id="cdiv">
  <div class="c1">
    <div class="c2">
      <div class="c3">
        Posted on 29 June 2020, 05:41 by: &nbsp;
        <a href="https://e-hentai.org/uploader/UpUser">UpUser</a> &nbsp;
        <a href="https://forums.e-hentai.org/index.php?showuser=11111">profile</a>
      </div>
    </div>
    <div class="c6" id="comment_0">Uploader note here</div>
    <div class="c7"></div>
  </div>
  <div class="c1">
    <div class="c2">
      <div class="c3">
        Posted on 29 June 2020, 06:00 by: &nbsp;
        <a href="https://e-hentai.org/uploader/RegularUser">RegularUser</a> &nbsp;
        <a href="#comment_222">#222</a> &nbsp;
        <a href="https://forums.e-hentai.org/index.php?showuser=22222">profile</a>
      </div>
      <div class="c5 nosel">Score <span>+5</span></div>
    </div>
    <div class="c6" id="comment_222">Regular comment text</div>
    <div class="c7"></div>
  </div>
  <div class="c1">
    <div class="c2">
      <div class="c3">
        Posted on 29 June 2020, 06:15 by: &nbsp;
        <a href="https://e-hentai.org/uploader/AltParam">AltParam</a> &nbsp;
        <a href="https://forums.e-hentai.org/index.php?act=Profile&amp;showuser=33333">profile</a>
      </div>
      <div class="c5 nosel">Score <span>+2</span></div>
    </div>
    <div class="c6" id="comment_333">Alt param comment</div>
    <div class="c7"></div>
  </div>
</div>
</body></html>
''';

      final document = parse(html);
      expect(parseGalleryCommentError(document), isNull);

      final comments = parseGalleryComment(document);
      expect(comments, hasLength(3));
      expect(comments[0].name, 'UpUser');
      expect(comments[0].memberId, '11111');
      expect(comments[1].name, 'RegularUser');
      expect(comments[1].memberId, '22222');
      expect(comments[2].name, 'AltParam');
      expect(comments[2].memberId, '33333');
    });

    test('parseGalleryCommentError extracts #cdiv p.br inline rejection message',
        () {
      final doc = parse(
        _galleryCommentsHtml(
          inlineError: 'You are posting too quickly. Please wait a while.',
        ),
      );
      expect(
        parseGalleryCommentError(doc),
        'You are posting too quickly. Please wait a while.',
      );
    });
  });

  group('CommentPage avatar isolation during keyboard viewInsets animation', () {
    testWidgets(
        'showCommentAvatar == false triggers zero avatar fetches even across keyboard animation frames',
        (tester) async {
      final fetchedIds = <String>[];
      final settings = _StubSettings()..showCommentAvatar = false;
      Get.put<EhSettingService>(settings);
      Get.put<ThemeService>(_StubThemeService());
      Get.put<BlockController>(_StubBlockController());
      Get.put<UserController>(_StubUserController());
      Get.put<AvatarController>(
        _TestAvatarController(
          fetchUserInfo: (userId) async {
            fetchedIds.add(userId);
            return null;
          },
        ),
      );

      final cacheCtrl = _MemoryGalleryCacheController();
      final pageState = GalleryPageState()
        ..galleryProvider = const GalleryProvider(
          gid: '42',
          token: 'abcdef1234',
          uploader: 'author',
        );
      pageState.comments.assignAll(
        List<GalleryComment>.generate(
          6,
          (i) => GalleryComment(
            id: '${i + 1}',
            name: 'User$i',
            memberId: '${10000 + i}',
            time: '2027-01-02 10:0$i',
            score: '+1',
            textList: <String>['Comment body number $i'],
            element: parse('Comment body number $i').body,
          ),
        ),
      );
      Get.put<GalleryPageController>(
        _TrackingGalleryPageController(pageState, cacheCtrl),
        tag: '42',
      );

      final viewInsets = ValueNotifier<EdgeInsets>(EdgeInsets.zero);
      addTearDown(viewInsets.dispose);

      await tester.pumpWidget(
        ValueListenableBuilder<EdgeInsets>(
          valueListenable: viewInsets,
          builder: (context, insets, _) => MediaQuery(
            data: MediaQueryData(
              size: const Size(390, 844),
              padding: const EdgeInsets.only(top: 47, bottom: 34),
              viewInsets: insets,
            ),
            child: GetCupertinoApp(
              useInheritedMediaQuery: true,
              locale: const Locale('en'),
              supportedLocales: L10n.delegate.supportedLocales,
              localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
                L10n.delegate,
                GlobalCupertinoLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
              ],
              home: const ControllerTagScope(
                snapshot: ControllerTagSnapshot(galleryTag: '42'),
                child: CommentPage(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Simulate keyboard opening and closing animation frames.
      for (final bottom in <double>[60, 140, 240, 320, 240, 120, 0]) {
        viewInsets.value = EdgeInsets.only(bottom: bottom);
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(fetchedIds, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
        'showCommentAvatar == true skips invalid/cached IDs and deduplicates valid IDs across keyboard frames',
        (tester) async {
      final fetchedIds = <String>[];
      final settings = _StubSettings()..showCommentAvatar = true;
      Get.put<EhSettingService>(settings);
      Get.put<ThemeService>(_StubThemeService());
      Get.put<BlockController>(_StubBlockController());
      Get.put<UserController>(_StubUserController());

      final avatarCtrl = _TestAvatarController(
        fetchUserInfo: (userId) async {
          fetchedIds.add(userId);
          return null;
        },
      );
      avatarCtrl.updateCachedUserAvatar(
        memberId: '20001',
        avatarUrl: '',
        nickName: 'CachedNoAvatar',
      );
      Get.put<AvatarController>(avatarCtrl);

      final cacheCtrl = _MemoryGalleryCacheController();
      final pageState = GalleryPageState()
        ..galleryProvider = const GalleryProvider(
          gid: '43',
          token: 'abcdef1234',
          uploader: 'author',
        );
      pageState.comments.assignAll(<GalleryComment>[
        GalleryComment(
          id: '1',
          name: 'EmptyIdUser',
          memberId: '',
          time: '2027-01-02 10:00',
          score: '+1',
          textList: const <String>['Empty id comment'],
          element: parse('Empty id comment').body,
        ),
        GalleryComment(
          id: '2',
          name: 'ZeroIdUser',
          memberId: '0',
          time: '2027-01-02 10:01',
          score: '+1',
          textList: const <String>['Zero id comment'],
          element: parse('Zero id comment').body,
        ),
        GalleryComment(
          id: '3',
          name: 'CachedNoAvatar',
          memberId: '20001',
          time: '2027-01-02 10:02',
          score: '+1',
          textList: const <String>['Cached user comment'],
          element: parse('Cached user comment').body,
        ),
        GalleryComment(
          id: '4',
          name: 'UncachedUser',
          memberId: '30001',
          time: '2027-01-02 10:03',
          score: '+1',
          textList: const <String>['Uncached user comment'],
          element: parse('Uncached user comment').body,
        ),
      ]);
      Get.put<GalleryPageController>(
        _TrackingGalleryPageController(pageState, cacheCtrl),
        tag: '43',
      );

      final viewInsets = ValueNotifier<EdgeInsets>(EdgeInsets.zero);
      addTearDown(viewInsets.dispose);

      await tester.pumpWidget(
        ValueListenableBuilder<EdgeInsets>(
          valueListenable: viewInsets,
          builder: (context, insets, _) => MediaQuery(
            data: MediaQueryData(
              size: const Size(390, 844),
              padding: const EdgeInsets.only(top: 47, bottom: 34),
              viewInsets: insets,
            ),
            child: GetCupertinoApp(
              useInheritedMediaQuery: true,
              locale: const Locale('en'),
              supportedLocales: L10n.delegate.supportedLocales,
              localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
                L10n.delegate,
                GlobalCupertinoLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
              ],
              home: const ControllerTagScope(
                snapshot: ControllerTagSnapshot(galleryTag: '43'),
                child: CommentPage(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final bottom in <double>[80, 180, 300, 180, 0]) {
        viewInsets.value = EdgeInsets.only(bottom: bottom);
        await tester.pump();
      }
      await tester.pumpAndSettle();

      // Only the single uncached valid user (30001) was fetched once;
      // failure cooldown suppressed retries across rebuilds.
      expect(fetchedIds, <String>['30001']);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('Comment submission inline parsing, error handling & lazy TorrentController guard',
      () {
    test(
        'pressSend parses #cdiv inline without second GET, skips lazy TorrentController, clears draft, and dismisses loading',
        () async {
      Get.put<EhSettingService>(_StubSettings());
      final cacheCtrl = _MemoryGalleryCacheController();
      Get.put<GalleryCacheController>(cacheCtrl);

      final server = _MockCommentServer()
        ..postBody = _galleryCommentsHtml(
          commentTexts: const <String>[
            'Existing comment one',
            'Brand new submitted comment!',
          ],
        );
      final client = DioHttpClient(dioConfig: globalDioConfig);
      client.dio.interceptors.clear();
      client.dio.httpClientAdapter = server;

      final pageState = GalleryPageState()
        ..galleryProvider = const GalleryProvider(
          gid: '42',
          token: 'abcdef1234',
          url: '/g/42/abcdef1234/',
        );
      final pageCtrl = _TrackingGalleryPageController(pageState, cacheCtrl);
      Get.put<GalleryPageController>(pageCtrl, tag: '42');

      var torrentCreated = false;
      Get.lazyPut<TorrentController>(
        () {
          torrentCreated = true;
          return TorrentController(galleryTag: '42');
        },
        tag: '42',
      );

      var loadingShown = 0;
      var loadingDismissed = 0;
      final errors = <String>[];

      final commentCtrl = CommentController(
        galleryTag: '42',
        showLoading: (_) => loadingShown++,
        dismissLoading: () async => loadingDismissed++,
        notifyError: errors.add,
      );
      commentCtrl.commentTextController.text = 'Brand new submitted comment!';

      await commentCtrl.pressSend();

      // Single POST to /g/42/abcdef1234/ with trailing slash, zero GETs.
      expect(server.requests, hasLength(1));
      expect(server.requests.first.method, 'POST');
      expect(server.requests.first.uri.path, '/g/42/abcdef1234/');
      expect(pageCtrl.applyCommentsCalls, 1);
      expect(pageCtrl.handOnRefreshCalls, 0);

      // Comments and gallery cache updated in place.
      expect(pageState.comments, hasLength(2));
      expect(pageState.comments.last.text, 'Brand new submitted comment!');
      expect(pageState.galleryProvider?.galleryComment, hasLength(2));
      expect(
        cacheCtrl.getGalleryProviderCache('42')?.galleryComment,
        hasLength(2),
      );

      // Lazy TorrentController was never instantiated.
      expect(torrentCreated, isFalse);
      expect(Get.isPrepared<TorrentController>(tag: '42'), isTrue);

      // Draft cleared, loading dismissed, no errors.
      expect(commentCtrl.commentTextController.text, isEmpty);
      expect(commentCtrl.isSending, isFalse);
      expect(loadingShown, 1);
      expect(loadingDismissed, 1);
      expect(errors, isEmpty);
    });

    test(
        'pressSend surfaces #cdiv p.br inline error, preserves draft, and dismisses loading',
        () async {
      Get.put<EhSettingService>(_StubSettings());
      final cacheCtrl = _MemoryGalleryCacheController();
      Get.put<GalleryCacheController>(cacheCtrl);

      final server = _MockCommentServer()
        ..postBody = _galleryCommentsHtml(
          inlineError: 'You are posting too quickly. Please wait.',
        );
      final client = DioHttpClient(dioConfig: globalDioConfig);
      client.dio.interceptors.clear();
      client.dio.httpClientAdapter = server;

      final pageState = GalleryPageState()
        ..galleryProvider = const GalleryProvider(
          gid: '42',
          token: 'abcdef1234',
        );
      final pageCtrl = _TrackingGalleryPageController(pageState, cacheCtrl);
      Get.put<GalleryPageController>(pageCtrl, tag: '42');

      var loadingDismissed = 0;
      final errors = <String>[];
      final commentCtrl = CommentController(
        galleryTag: '42',
        showLoading: (_) {},
        dismissLoading: () async => loadingDismissed++,
        notifyError: errors.add,
      );
      const draft = 'My carefully written comment draft!';
      commentCtrl.commentTextController.text = draft;

      await commentCtrl.pressSend();

      expect(errors, <String>['You are posting too quickly. Please wait.']);
      expect(commentCtrl.commentTextController.text, draft);
      expect(pageCtrl.applyCommentsCalls, 0);
      expect(pageCtrl.handOnRefreshCalls, 0);
      expect(loadingDismissed, 1);
      expect(commentCtrl.isSending, isFalse);
    });

    test(
        'pressSend rejects <10 byte comment without network request, preserves draft, and dismisses loading',
        () async {
      Get.put<EhSettingService>(_StubSettings());
      final cacheCtrl = _MemoryGalleryCacheController();
      Get.put<GalleryCacheController>(cacheCtrl);

      final server = _MockCommentServer();
      final client = DioHttpClient(dioConfig: globalDioConfig);
      client.dio.interceptors.clear();
      client.dio.httpClientAdapter = server;

      final pageState = GalleryPageState()
        ..galleryProvider = const GalleryProvider(
          gid: '42',
          token: 'abcdef1234',
        );
      final pageCtrl = _TrackingGalleryPageController(pageState, cacheCtrl);
      Get.put<GalleryPageController>(pageCtrl, tag: '42');

      var loadingDismissed = 0;
      final errors = <String>[];
      final commentCtrl = CommentController(
        galleryTag: '42',
        showLoading: (_) {},
        dismissLoading: () async => loadingDismissed++,
        notifyError: errors.add,
      );
      commentCtrl.commentTextController.text = 'short';

      await commentCtrl.pressSend();

      expect(server.requests, isEmpty);
      expect(errors, <String>[kCommentTooShortMessage]);
      expect(commentCtrl.commentTextController.text, 'short');
      expect(loadingDismissed, 1);
      expect(commentCtrl.isSending, isFalse);
    });

    test(
        'pressSend guards against re-entrant taps and falls back to handOnRefresh when response lacks #cdiv',
        () async {
      Get.put<EhSettingService>(_StubSettings());
      final cacheCtrl = _MemoryGalleryCacheController();
      Get.put<GalleryCacheController>(cacheCtrl);

      final pageState = GalleryPageState()
        ..galleryProvider = const GalleryProvider(
          gid: '42',
          token: 'abcdef1234',
        );
      final pageCtrl = _TrackingGalleryPageController(pageState, cacheCtrl);
      Get.put<GalleryPageController>(pageCtrl, tag: '42');

      final gate = Completer<PostCommentResult>();
      var postCalls = 0;
      var loadingDismissed = 0;
      final commentCtrl = CommentController(
        galleryTag: '42',
        postCommentInvoker: ({
          required String gid,
          required String token,
          required String comment,
          String? commentId,
          bool isEdit = false,
        }) {
          postCalls++;
          return gate.future;
        },
        showLoading: (_) {},
        dismissLoading: () async => loadingDismissed++,
        notifyError: (_) {},
      );
      commentCtrl.commentTextController.text = 'Long enough fallback comment';

      final first = commentCtrl.pressSend();
      expect(commentCtrl.isSending, isTrue);
      // Second overlapping send attempt must be ignored.
      final second = commentCtrl.pressSend();
      await second;
      expect(postCalls, 1);

      // Server returned 302 without #cdiv -> falls back to handOnRefresh.
      gate.complete(const PostCommentResult(success: true));
      await first;

      expect(pageCtrl.applyCommentsCalls, 0);
      expect(pageCtrl.handOnRefreshCalls, 1);
      expect(commentCtrl.commentTextController.text, isEmpty);
      expect(loadingDismissed, 1);
      expect(commentCtrl.isSending, isFalse);
    });

    test(
        'postCommentWithResult throws EhErrorType.login on 302/200 login redirects and login forms, preserving cache and draft',
        () async {
      Get.put<EhSettingService>(_StubSettings());
      final cacheCtrl = _MemoryGalleryCacheController();
      Get.put<GalleryCacheController>(cacheCtrl);
      final cacheStore = Api.cacheOption.store! as MemCacheStore;

      final cases = <({
        String name,
        int status,
        String body,
        String? location,
        List<RedirectRecord> redirects,
        Map<String, dynamic> extra,
      })>[
        (
          name: '302 Location to forums.e-hentai.org',
          status: 302,
          body: '',
          location: 'https://forums.e-hentai.org/index.php?act=Login',
          redirects: const <RedirectRecord>[],
          extra: const <String, dynamic>{},
        ),
        (
          name: '302 Location to bounce_login.php',
          status: 302,
          body: '',
          location: 'https://e-hentai.org/bounce_login.php?b=d&bt=1-1',
          redirects: const <RedirectRecord>[],
          extra: const <String, dynamic>{},
        ),
        (
          name: 'followed 200 redirect via response.redirects to forums login',
          status: 200,
          body: '<html><body><p>Sign in</p></body></html>',
          location: null,
          redirects: <RedirectRecord>[
            RedirectRecord(
              302,
              'POST',
              Uri.parse('https://forums.e-hentai.org/index.php?act=Login'),
            ),
          ],
          extra: const <String, dynamic>{},
        ),
        (
          name: 'followed 200 redirect via verified final URI to bounce_login.php',
          status: 200,
          body: '<html><body><p>Redirecting</p></body></html>',
          location: null,
          redirects: const <RedirectRecord>[],
          extra: <String, dynamic>{
            kVerifiedFinalResponseUriExtraKey:
                Uri.parse('https://e-hentai.org/bounce_login.php'),
          },
        ),
        (
          name: '200 body with Failed login redirect setup',
          status: 200,
          body: 'Failed login redirect setup',
          location: null,
          redirects: const <RedirectRecord>[],
          extra: const <String, dynamic>{},
        ),
        (
          name: '200 body with login form',
          status: 200,
          body: '<html><body><form id="loginform"></form></body></html>',
          location: null,
          redirects: const <RedirectRecord>[],
          extra: const <String, dynamic>{},
        ),
        (
          name: '200 body with password input',
          status: 200,
          body:
              '<html><body><form><input type="password" name="PassWord"></form></body></html>',
          location: null,
          redirects: const <RedirectRecord>[],
          extra: const <String, dynamic>{},
        ),
      ];

      for (final scenario in cases) {
        final cacheKey = await _seedGalleryDetailCache(cacheStore);
        final server = _MockCommentServer()
          ..postStatus = scenario.status
          ..postBody = scenario.body
          ..postLocation = scenario.location
          ..postRedirects = scenario.redirects
          ..postExtra = scenario.extra;
        final client = DioHttpClient(dioConfig: globalDioConfig);
        client.dio.interceptors.clear();
        client.dio.httpClientAdapter = server;

        await expectLater(
          postCommentWithResult(
            gid: '42',
            token: 'abcdef1234',
            comment: 'Long enough comment text!',
            notifyTooShort: false,
            httpClient: client,
          ),
          throwsA(
            isA<EhError>().having((e) => e.type, 'type', EhErrorType.login),
          ),
          reason: scenario.name,
        );
        expect(
          await cacheStore.exists(cacheKey),
          isTrue,
          reason: 'cache must remain intact on ${scenario.name}',
        );

        // Verify CommentController preserves draft and notifies user cleanly.
        final pageState = GalleryPageState()
          ..galleryProvider = const GalleryProvider(
            gid: '42',
            token: 'abcdef1234',
          );
        final pageCtrl = _TrackingGalleryPageController(pageState, cacheCtrl);
        Get.replace<GalleryPageController>(pageCtrl, tag: '42');
        final errors = <String>[];
        var dismissed = 0;
        final commentCtrl = CommentController(
          galleryTag: '42',
          showLoading: (_) {},
          dismissLoading: () async => dismissed++,
          notifyError: errors.add,
        );
        const draft = 'Keep this comment draft safe!';
        commentCtrl.commentTextController.text = draft;

        await commentCtrl.pressSend();

        expect(errors, hasLength(1), reason: scenario.name);
        expect(commentCtrl.commentTextController.text, draft,
            reason: scenario.name);
        expect(pageCtrl.applyCommentsCalls, 0, reason: scenario.name);
        expect(pageCtrl.handOnRefreshCalls, 0, reason: scenario.name);
        expect(dismissed, 1, reason: scenario.name);
        expect(commentCtrl.isSending, isFalse, reason: scenario.name);
      }
    });

    test(
        'postCommentWithResult rejects administrative refusal, 200 without #cdiv, off-gallery redirects, and unexpected status codes (204/304)',
        () async {
      Get.put<EhSettingService>(_StubSettings());
      final cacheCtrl = _MemoryGalleryCacheController();
      Get.put<GalleryCacheController>(cacheCtrl);
      final cacheStore = Api.cacheOption.store! as MemCacheStore;

      final cases = <({
        String name,
        int status,
        String body,
        String? location,
        Map<String, dynamic> extra,
        Matcher messageMatcher,
      })>[
        (
          name: 'administrative refusal',
          status: 200,
          body: '<html><body>Request forbidden by administrative rules</body></html>',
          location: null,
          extra: const <String, dynamic>{},
          messageMatcher: contains('administrative rules'),
        ),
        (
          name: '200 response without #cdiv',
          status: 200,
          body: '<html><body><p>Unexpected gallery shell</p></body></html>',
          location: null,
          extra: const <String, dynamic>{},
          messageMatcher: isNotEmpty,
        ),
        (
          name: '200 response deviated to another gallery path',
          status: 200,
          body: _galleryCommentsHtml(),
          location: null,
          extra: <String, dynamic>{
            kVerifiedFinalResponseUriExtraKey:
                Uri.parse('https://e-hentai.org/g/999/different/'),
          },
          messageMatcher: isNotEmpty,
        ),
        (
          name: '302 redirect to external host',
          status: 302,
          body: '',
          location: 'https://evil.example/g/42/abcdef1234/',
          extra: const <String, dynamic>{},
          messageMatcher: isNotEmpty,
        ),
        (
          name: '303 redirect to wrong gallery gid',
          status: 303,
          body: '',
          location: 'https://e-hentai.org/g/999/other/',
          extra: const <String, dynamic>{},
          messageMatcher: isNotEmpty,
        ),
        (
          name: 'unexpected 204 status code',
          status: 204,
          body: '',
          location: null,
          extra: const <String, dynamic>{},
          messageMatcher: contains('204'),
        ),
        (
          name: 'unexpected 304 status code',
          status: 304,
          body: '',
          location: null,
          extra: const <String, dynamic>{},
          messageMatcher: contains('304'),
        ),
      ];

      for (final scenario in cases) {
        final cacheKey = await _seedGalleryDetailCache(cacheStore);
        final server = _MockCommentServer()
          ..postStatus = scenario.status
          ..postBody = scenario.body
          ..postLocation = scenario.location
          ..postExtra = scenario.extra;
        final client = DioHttpClient(dioConfig: globalDioConfig);
        client.dio.interceptors.clear();
        client.dio.httpClientAdapter = server;

        await expectLater(
          postCommentWithResult(
            gid: '42',
            token: 'abcdef1234',
            comment: 'Long enough comment text!',
            notifyTooShort: false,
            httpClient: client,
          ),
          throwsA(
            isA<EhError>()
                .having((e) => e.message, 'message', scenario.messageMatcher),
          ),
          reason: scenario.name,
        );
        expect(
          await cacheStore.exists(cacheKey),
          isTrue,
          reason: 'cache must remain intact on ${scenario.name}',
        );

        final pageState = GalleryPageState()
          ..galleryProvider = const GalleryProvider(
            gid: '42',
            token: 'abcdef1234',
          );
        final pageCtrl = _TrackingGalleryPageController(pageState, cacheCtrl);
        Get.replace<GalleryPageController>(pageCtrl, tag: '42');
        final errors = <String>[];
        final commentCtrl = CommentController(
          galleryTag: '42',
          showLoading: (_) {},
          dismissLoading: () async {},
          notifyError: errors.add,
        );
        const draft = 'Draft preserved on server error!';
        commentCtrl.commentTextController.text = draft;

        await commentCtrl.pressSend();

        expect(errors, hasLength(1), reason: scenario.name);
        expect(errors.single, scenario.messageMatcher, reason: scenario.name);
        expect(commentCtrl.commentTextController.text, draft,
            reason: scenario.name);
        expect(pageCtrl.applyCommentsCalls, 0, reason: scenario.name);
        expect(pageCtrl.handOnRefreshCalls, 0, reason: scenario.name);
      }
    });

    test(
        'postCommentWithResult accepts same-site 302/303 to target gallery, invalidates cache, and falls back to handOnRefresh',
        () async {
      Get.put<EhSettingService>(_StubSettings());
      final cacheCtrl = _MemoryGalleryCacheController();
      Get.put<GalleryCacheController>(cacheCtrl);
      final cacheStore = Api.cacheOption.store! as MemCacheStore;
      final cacheKey = await _seedGalleryDetailCache(cacheStore);

      final server = _MockCommentServer()
        ..postStatus = 303
        ..postLocation = 'https://e-hentai.org/g/42/abcdef1234/#c12345';
      final client = DioHttpClient(dioConfig: globalDioConfig);
      client.dio.interceptors.clear();
      client.dio.httpClientAdapter = server;

      final pageState = GalleryPageState()
        ..galleryProvider = const GalleryProvider(
          gid: '42',
          token: 'abcdef1234',
        );
      final pageCtrl = _TrackingGalleryPageController(pageState, cacheCtrl);
      Get.put<GalleryPageController>(pageCtrl, tag: '42');

      final errors = <String>[];
      final commentCtrl = CommentController(
        galleryTag: '42',
        showLoading: (_) {},
        dismissLoading: () async {},
        notifyError: errors.add,
      );
      commentCtrl.commentTextController.text = 'Valid 303 redirect comment!';

      await commentCtrl.pressSend();

      expect(errors, isEmpty);
      expect(await cacheStore.exists(cacheKey), isFalse);
      expect(pageCtrl.applyCommentsCalls, 0);
      expect(pageCtrl.handOnRefreshCalls, 1);
      expect(commentCtrl.commentTextController.text, isEmpty);
    });

    test(
        'pressSend resets _isSending, skips dismissLoading, and preserves draft when showLoading throws synchronously',
        () async {
      Get.put<EhSettingService>(_StubSettings());
      final cacheCtrl = _MemoryGalleryCacheController();
      Get.put<GalleryCacheController>(cacheCtrl);

      final pageState = GalleryPageState()
        ..galleryProvider = const GalleryProvider(
          gid: '42',
          token: 'abcdef1234',
        );
      final pageCtrl = _TrackingGalleryPageController(pageState, cacheCtrl);
      Get.put<GalleryPageController>(pageCtrl, tag: '42');

      var shouldThrowOnLoading = true;
      var postCalls = 0;
      var dismissCalls = 0;
      final errors = <String>[];

      final commentCtrl = CommentController(
        galleryTag: '42',
        postCommentInvoker: ({
          required String gid,
          required String token,
          required String comment,
          String? commentId,
          bool isEdit = false,
        }) async {
          postCalls++;
          return const PostCommentResult(
            success: true,
            comments: <GalleryComment>[],
          );
        },
        showLoading: (_) {
          if (shouldThrowOnLoading) {
            throw StateError('overlay unavailable');
          }
        },
        dismissLoading: () async => dismissCalls++,
        notifyError: errors.add,
      );
      const draft = 'Comment draft when loading fails';
      commentCtrl.commentTextController.text = draft;

      await commentCtrl.pressSend();

      expect(commentCtrl.isSending, isFalse);
      expect(postCalls, 0);
      expect(dismissCalls, 0);
      expect(commentCtrl.commentTextController.text, draft);
      expect(errors, hasLength(1));
      expect(errors.single, contains('overlay unavailable'));

      // Because _isSending was reset in finally, a subsequent retry succeeds.
      shouldThrowOnLoading = false;
      await commentCtrl.pressSend();
      expect(postCalls, 1);
      expect(dismissCalls, 1);
      expect(commentCtrl.isSending, isFalse);
      expect(commentCtrl.commentTextController.text, isEmpty);
    });

    test(
        'GalleryPageController.applyComments updates PAGE_VIEW_HEADER and itemController observers',
        () async {
      Get.put<EhSettingService>(_StubSettings());
      Get.put<HistoryController>(_StubHistoryController());
      Get.put<LocalFavController>(_StubLocalFavController());
      Get.put<DownloadController>(_StubDownloadController());
      Get.put<CacheController>(_StubCacheController());
      final cacheCtrl = _MemoryGalleryCacheController();
      Get.put<GalleryCacheController>(cacheCtrl);

      Get.put<GalleryRepository>(
        GalleryRepository(
          item: const GalleryProvider(
            gid: '42',
            token: 'abcdef1234',
            url: '/g/42/abcdef1234/',
            filecount: '10',
          ),
        ),
        tag: 'apply-obs-tag',
      );

      final itemCtrl = _TrackingGalleryItemController();
      Get.put<GalleryItemController>(itemCtrl, tag: '42');

      final pageCtrl = Get.put<GalleryPageController>(
        GalleryPageController(controllerTag: 'apply-obs-tag'),
        tag: 'apply-obs-tag',
      );
      pageCtrl.gState.galleryProvider = const GalleryProvider(
        gid: '42',
        token: 'abcdef1234',
        url: '/g/42/abcdef1234/',
        filecount: '10',
      );

      var headerUpdates = 0;
      final disposer = pageCtrl.addListenerId(
        GetIds.PAGE_VIEW_HEADER,
        () => headerUpdates++,
      );
      addTearDown(disposer);

      final updatedComments = <GalleryComment>[
        GalleryComment(
          id: '1001',
          name: 'Tester',
          memberId: '5001',
          time: '2027-01-02 10:00',
          score: '+1',
          textList: const <String>['Fresh comment'],
          element: parse('Fresh comment').body,
        ),
      ];

      pageCtrl.applyComments(updatedComments);

      expect(pageCtrl.gState.comments, hasLength(1));
      expect(pageCtrl.gState.galleryProvider?.galleryComment, hasLength(1));
      expect(
        cacheCtrl.getGalleryProviderCache('42')?.galleryComment,
        hasLength(1),
      );
      expect(headerUpdates, 1);
      expect(itemCtrl.updateCalls, <List<Object>?>[
        <Object>['42'],
      ]);
    });

    test(
        'GalleryPageController.handOnRefresh does not instantiate lazy TorrentController, but refreshes an already-instantiated one',
        () async {
      Get.put<EhSettingService>(_StubSettings());
      Get.put<HistoryController>(_StubHistoryController());
      Get.put<LocalFavController>(_StubLocalFavController());
      Get.put<DownloadController>(_StubDownloadController());
      Get.put<CacheController>(_StubCacheController());
      final cacheCtrl = _MemoryGalleryCacheController();
      Get.put<GalleryCacheController>(cacheCtrl);

      final server = _MockCommentServer()
        ..getBody = '<html><body><div id="cdiv"></div></body></html>';
      final client = DioHttpClient(dioConfig: globalDioConfig);
      client.dio.interceptors.clear();
      client.dio.httpClientAdapter = server;

      Get.put<GalleryRepository>(
        GalleryRepository(
          item: const GalleryProvider(
            gid: '42',
            token: 'abcdef1234',
            url: '/g/42/abcdef1234/',
            filecount: '10',
          ),
        ),
        tag: 'lazy-tag',
      );

      var torrentInstantiations = 0;
      Get.lazyPut<TorrentController>(
        () {
          torrentInstantiations++;
          return TorrentController(galleryTag: 'lazy-tag');
        },
        tag: 'lazy-tag',
      );

      final pageCtrl = Get.put<GalleryPageController>(
        GalleryPageController(controllerTag: 'lazy-tag'),
        tag: 'lazy-tag',
      );
      pageCtrl.gState.galleryProvider = const GalleryProvider(
        gid: '42',
        token: 'abcdef1234',
        url: '/g/42/abcdef1234/',
        filecount: '10',
      );

      // Refresh while TorrentController is only lazyPut (uninitialized).
      await pageCtrl.handOnRefresh();
      expect(torrentInstantiations, 0);
      expect(Get.isPrepared<TorrentController>(tag: 'lazy-tag'), isTrue);
      expect(
        server.requests.where((r) => r.uri.path.contains('gallerytorrents')),
        isEmpty,
      );

      // Once user actually instantiates TorrentController, refresh marks it dirty.
      final torrentCtrl = Get.find<TorrentController>(tag: 'lazy-tag');
      expect(torrentInstantiations, 1);
      expect(Get.isPrepared<TorrentController>(tag: 'lazy-tag'), isFalse);
      expect(torrentCtrl.isRefresh, isFalse);

      await pageCtrl.handOnRefresh();
      expect(torrentCtrl.isRefresh, isTrue);
    });
  });
}
