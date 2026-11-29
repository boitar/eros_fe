import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:eros_fe/common/controller/cache_controller.dart';
import 'package:eros_fe/common/controller/gallerycache_controller.dart';
import 'package:eros_fe/common/controller/history_controller.dart';
import 'package:eros_fe/common/parser/mpv_image_dispatch_parser.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/models/base/eh_models.dart';
import 'package:eros_fe/network/app_dio/pdio.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_state.dart';
import 'package:eros_fe/pages/image_view/common.dart';
import 'package:eros_fe/pages/image_view/controller/view_controller.dart';
import 'package:eros_fe/pages/image_view/view/view_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;

mixin _InertLifecycle {
  final onStart = InternalFinalCallback<void>(callback: () {});
  final onDelete = InternalFinalCallback<void>(callback: () {});

  void onInit() {}
  void onReady() {}
  void onClose() {}
}

class _FakeGalleryCacheController extends Fake
    with _InertLifecycle
    implements GalleryCacheController {}

class _FakeHistoryController extends Fake
    with _InertLifecycle
    implements HistoryController {}

class _FakeCacheController extends Fake
    with _InertLifecycle
    implements CacheController {
  final List<String> clearedPaths = <String>[];

  @override
  Future<void> clearDioCache({required String path}) async {
    clearedPaths.add(path);
  }
}

class _FakeEhSettings extends Fake
    with _InertLifecycle
    implements EhSettingService {
  @override
  RxInt preloadImage = 0.obs;
}

class _RecordingGalleryState extends Fake implements GalleryPageState {
  _RecordingGalleryState(this.gid, this.imageMap);

  @override
  final String gid;

  @override
  final Map<int, GalleryImage> imageMap;

  @override
  GalleryProvider? get galleryProvider => null;
}

class _RecordingGalleryController extends Fake
    with _InertLifecycle
    implements GalleryPageController {
  _RecordingGalleryController(String gid, Map<int, GalleryImage> map)
      : gState = _RecordingGalleryState(gid, map);

  @override
  final _RecordingGalleryState gState;

  @override
  GalleryImage? uptImageBySer({
    required int ser,
    required ImageCallback imageCallback,
  }) {
    final current = gState.imageMap[ser];
    if (current == null) {
      return null;
    }
    final next = imageCallback(current);
    gState.imageMap[ser] = next;
    return next;
  }
}

class _TestableViewExtController extends ViewExtController {
  _TestableViewExtController({super.repository, this.fetchHandler});

  final Future<GalleryImage?> Function(
    int ser,
    bool changeSource,
    bool refresh,
  )?
  fetchHandler;

  final List<({int ser, bool changeSource, bool refresh})> fetchImageCalls =
      <({int ser, bool changeSource, bool refresh})>[];

  @override
  Future<GalleryImage?> fetchImage(
    int itemSer, {
    bool changeSource = false,
    bool refresh = false,
  }) async {
    fetchImageCalls.add((
      ser: itemSer,
      changeSource: changeSource,
      refresh: refresh,
    ));
    if (fetchHandler != null) {
      return fetchHandler!(itemSer, changeSource, refresh);
    }
    return vState.pageState?.imageMap[itemSer];
  }
}

class _CapturingPostClient extends Fake implements DioHttpClient {
  _CapturingPostClient(this.responseJson);

  final String responseJson;
  String? capturedUrl;
  dynamic capturedData;

  @override
  Future<DioHttpResponse> post(
    String uri, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    HttpTransformer? httpTransformer,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    capturedUrl = uri;
    capturedData = data;
    if (httpTransformer != null) {
      return httpTransformer.parse(
        Response<dynamic>(
          requestOptions: RequestOptions(path: uri),
          statusCode: 200,
          data: responseJson,
        ),
      );
    }
    return DioHttpResponse<String>.success(responseJson);
  }
}

void main() {
  setUp(() {
    Get.testMode = true;
    Get.reset();
    Get.put<EhSettingService>(_FakeEhSettings(), permanent: true);
    Get.put<GalleryCacheController>(
      _FakeGalleryCacheController(),
      permanent: true,
    );
  });

  tearDown(Get.reset);

  test('reloadImage defaults to changeSource: false with refresh: true', () async {
    final gallery = _RecordingGalleryController('999', <int, GalleryImage>{
      1: const GalleryImage(
        ser: 1,
        imageUrl: 'https://example.com/1.jpg',
        sourceId: 'nl123',
      ),
    });
    Get.put<GalleryPageController>(gallery, tag: 'reader-test');

    final controller = _TestableViewExtController(
      repository: ViewRepository(
        index: 0,
        loadType: LoadFrom.gallery,
        gid: '999',
        galleryControllerTag: 'reader-test',
      ),
    );

    await controller.reloadImage(1);
    await controller.imageFutureMap[1];

    expect(controller.fetchImageCalls, hasLength(1));
    expect(controller.fetchImageCalls.single.ser, 1);
    expect(controller.fetchImageCalls.single.changeSource, isFalse);
    expect(controller.fetchImageCalls.single.refresh, isTrue);
    expect(gallery.gState.imageMap[1]?.changeSource, isFalse);
  });

  test('overlapping 509 reloads keep changeSource: false until attempt succeeds',
      () async {
    final gallery = _RecordingGalleryController('999', <int, GalleryImage>{
      2: const GalleryImage(
        ser: 2,
        imageUrl: 'https://ehgt.org/g/509.gif',
        sourceId: 'nl999',
      ),
      3: const GalleryImage(
        ser: 3,
        imageUrl: 'https://example.com/3.jpg',
        sourceId: 'nl333',
      ),
    });
    Get.put<GalleryPageController>(gallery, tag: 'reader-test-509');

    final firstCompleter = Completer<GalleryImage?>();
    final secondCompleter = Completer<GalleryImage?>();
    int calls = 0;

    final controller = _TestableViewExtController(
      repository: ViewRepository(
        index: 1,
        loadType: LoadFrom.gallery,
        gid: '999',
        galleryControllerTag: 'reader-test-509',
      ),
      fetchHandler: (ser, changeSource, refresh) {
        if (ser == 2) {
          calls++;
          return calls == 1 ? firstCompleter.future : secondCompleter.future;
        }
        return Future<GalleryImage?>.value(gallery.gState.imageMap[ser]);
      },
    );

    controller.markImage509(2);
    // Start two overlapping reloads for a 509 page -> BOTH must omit nl.
    await controller.reloadImage(2, changeSource: true);
    await controller.reloadImage(2, changeSource: true);

    expect(controller.fetchImageCalls.where((c) => c.ser == 2), hasLength(2));
    expect(
      controller.fetchImageCalls
          .where((c) => c.ser == 2)
          .every((c) => !c.changeSource && c.refresh),
      isTrue,
    );
    // Still marked 509 while attempt is unresolved.
    expect(controller.isImage509(2), isTrue);

    // Older attempt finishes -> ignored because generation moved on.
    firstCompleter.complete(const GalleryImage(ser: 2, imageUrl: 'old'));
    await Future<void>.delayed(Duration.zero);
    expect(controller.isImage509(2), isTrue);

    // Latest attempt succeeds -> clears 509 mark.
    secondCompleter.complete(const GalleryImage(ser: 2, imageUrl: 'new'));
    await controller.imageFutureMap[2];
    expect(controller.isImage509(2), isFalse);

    // Page 3 hit network error (NOT 509) -> preserves changeSource: true.
    await controller.reloadImage(3, changeSource: true);
    expect(controller.fetchImageCalls.last.ser, 3);
    expect(controller.fetchImageCalls.last.changeSource, isTrue);
    expect(controller.fetchImageCalls.last.refresh, isTrue);
  });

  test('scheduleAutoRetry enforces retryCount budget and does not loop infinitely',
      () async {
    final gallery = _RecordingGalleryController('999', <int, GalleryImage>{
      1: const GalleryImage(ser: 1, imageUrl: 'https://example.com/1.jpg'),
    });
    Get.put<GalleryPageController>(gallery, tag: 'reader-test-retry');

    final controller = _TestableViewExtController(
      repository: ViewRepository(
        index: 0,
        loadType: LoadFrom.gallery,
        gid: '999',
        galleryControllerTag: 'reader-test-retry',
      ),
    );

    // Exhaust budget of 2 retries.
    expect(controller.scheduleAutoRetry(1, maxRetries: 2), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 140));
    expect(controller.vState.errCountMap[1], 1);

    expect(controller.scheduleAutoRetry(1, maxRetries: 2), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 140));
    expect(controller.vState.errCountMap[1], 2);

    // Third auto-retry is rejected — no infinite retry loop!
    expect(controller.scheduleAutoRetry(1, maxRetries: 2), isFalse);
    expect(controller.fetchImageCalls, hasLength(2));
  });

  test('reloadAll509Pages reloads prioritySer and all recorded 509 pages without switching source',
      () async {
    final gallery = _RecordingGalleryController('999', <int, GalleryImage>{
      1: const GalleryImage(ser: 1, sourceId: 'nl1'),
      4: const GalleryImage(ser: 4, sourceId: 'nl4'),
      5: const GalleryImage(ser: 5, sourceId: 'nl5'),
    });
    Get.put<GalleryPageController>(gallery, tag: 'reader-test-all');

    final controller = _TestableViewExtController(
      repository: ViewRepository(
        index: 0,
        loadType: LoadFrom.gallery,
        gid: '999',
        galleryControllerTag: 'reader-test-all',
      ),
    );

    controller.markImage509(4);
    controller.markImage509(5);
    await controller.reloadAll509Pages(prioritySer: 1);
    await Future.wait(<Future<GalleryImage?>>[
      controller.imageFutureMap[1]!,
      controller.imageFutureMap[4]!,
      controller.imageFutureMap[5]!,
    ]);

    expect(
      controller.fetchImageCalls.map((c) => c.ser).toList(),
      <int>[1, 4, 5],
    );
    expect(
      controller.fetchImageCalls.every((c) => !c.changeSource && c.refresh),
      isTrue,
    );
    expect(controller.hit509Sers, isEmpty);
  });

  group('MPV imagedispatch 509 & nl contract', () {
    test('omits nl when sourceId is null or blank and includes it when non-empty',
        () async {
      const okJson =
          '{"i":"https://example.com/img.jpg","xres":"1280","yres":"1800","s":"nl-next"}';

      final clientBlank = _CapturingPostClient(okJson);
      await mpvLoadImageDispatch(
        gid: 100,
        mpvkey: 'mpvk',
        page: 1,
        imgkey: 'imgk',
        sourceId: '   ',
        refresh: true,
        httpClient: clientBlank,
        options: Options(),
      );
      final reqBlank =
          jsonDecode(clientBlank.capturedData as String)
              as Map<String, dynamic>;
      expect(reqBlank.containsKey('nl'), isFalse);

      final clientWithNl = _CapturingPostClient(okJson);
      await mpvLoadImageDispatch(
        gid: 100,
        mpvkey: 'mpvk',
        page: 1,
        imgkey: 'imgk',
        sourceId: '12345-67890',
        refresh: true,
        httpClient: clientWithNl,
        options: Options(),
      );
      final reqWithNl =
          jsonDecode(clientWithNl.capturedData as String)
              as Map<String, dynamic>;
      expect(reqWithNl['nl'], '12345-67890');
    });

    test('propagates EhErrorType.image509 even when MPV 509 JSON lacks valid numeric xres/yres',
        () {
      const brokenDim509Json =
          '{"i":"https://ehgt.org/g/509.gif","xres":null,"yres":"auto","s":"nl-509"}';
      expect(
        () => parserMpvImageDispatch(brokenDim509Json),
        throwsA(
          isA<EhError>().having((e) => e.type, 'type', EhErrorType.image509),
        ),
      );
    });

    test('propagates EhErrorType.image509 when MPV returns a 509.gif URL',
        () async {
      const gif509Json =
          '{"i":"https://ehgt.org/g/509.gif","xres":"600","yres":"400","s":"nl-509"}';
      final client = _CapturingPostClient(gif509Json);

      await expectLater(
        mpvLoadImageDispatch(
          gid: 100,
          mpvkey: 'mpvk',
          page: 1,
          imgkey: 'imgk',
          httpClient: client,
          options: Options(),
        ),
        throwsA(
          isA<EhError>().having((e) => e.type, 'type', EhErrorType.image509),
        ),
      );
    });
  });

  group('GalleryPageController.fetchAndParserImageInfo concurrency & refresh',
      () {
    test('stale overlapping request cannot overwrite newer imageMap/showKey and refresh bypasses early return',
        () async {
      final cacheCtrl = _FakeCacheController();
      Get.put<CacheController>(cacheCtrl, permanent: true);
      Get.put<HistoryController>(_FakeHistoryController(), permanent: true);

      final galleryCtrl = GalleryPageController(controllerTag: 'concurrency-tag')
        ..gState = GalleryPageState();
      galleryCtrl.gState.galleryProvider = const GalleryProvider(
        gid: '777',
        showKey: 'sk-initial',
      );
      galleryCtrl.gState.images.add(
        const GalleryImage(
          ser: 1,
          href: 'https://e-hentai.org/s/abc/777-1',
          imageUrl: 'https://example.com/existing.jpg',
          imageWidth: 800,
          imageHeight: 1200,
          sourceId: 'nl-old',
        ),
      );

      final completerA = Completer<GalleryImage?>();
      final completerB = Completer<GalleryImage?>();
      final aEntered = Completer<void>();
      final bEntered = Completer<void>();
      int callCount = 0;

      Future<GalleryImage?> fakeFetcher(
        String href, {
        String? showKey,
        bool refresh = false,
        String? sourceId,
        CancelToken? cancelToken,
      }) {
        callCount++;
        if (callCount == 1) {
          aEntered.complete();
          return completerA.future;
        }
        bEntered.complete();
        return completerB.future;
      }

      // First refresh starts (request A) even though imageUrl/dimensions already exist.
      final futureA = galleryCtrl.fetchAndParserImageInfo(
        1,
        refresh: true,
        changeSource: false,
        imageInfoFetcher: fakeFetcher,
      );
      await aEntered.future;

      // Second refresh starts (request B) while A is already in-flight.
      final futureB = galleryCtrl.fetchAndParserImageInfo(
        1,
        refresh: true,
        changeSource: false,
        imageInfoFetcher: fakeFetcher,
      );
      await bEntered.future;
      expect(callCount, 2);

      // B completes first -> updates imageMap & showKey.
      completerB.complete(
        const GalleryImage(
          ser: 1,
          imageUrl: 'https://example.com/fresh-B.jpg',
          imageWidth: 1000,
          imageHeight: 1500,
          sourceId: 'nl-B',
          showKey: 'sk-B',
        ),
      );
      await futureB;
      expect(
        galleryCtrl.gState.imageMap[1]?.imageUrl,
        'https://example.com/fresh-B.jpg',
      );
      expect(galleryCtrl.gState.imageMap[1]?.sourceId, 'nl-B');
      expect(galleryCtrl.gState.galleryProvider?.showKey, 'sk-B');

      // Stale A completes later -> MUST NOT overwrite B's imageMap or showKey!
      completerA.complete(
        const GalleryImage(
          ser: 1,
          imageUrl: 'https://example.com/stale-A.jpg',
          imageWidth: 600,
          imageHeight: 900,
          sourceId: 'nl-A',
          showKey: 'sk-A',
        ),
      );
      await futureA;
      expect(
        galleryCtrl.gState.imageMap[1]?.imageUrl,
        'https://example.com/fresh-B.jpg',
      );
      expect(galleryCtrl.gState.imageMap[1]?.sourceId, 'nl-B');
      expect(galleryCtrl.gState.galleryProvider?.showKey, 'sk-B');
    });

    test('stale background precache write-back cannot overwrite newer changeSource URL, sourceId, or showKey',
        () async {
      final cacheCtrl = _FakeCacheController();
      Get.put<CacheController>(cacheCtrl, permanent: true);
      Get.put<HistoryController>(_FakeHistoryController(), permanent: true);

      final galleryCtrl = GalleryPageController(controllerTag: 'precache-race-tag')
        ..gState = GalleryPageState();
      galleryCtrl.gState.galleryProvider = const GalleryProvider(
        gid: '888',
        showKey: 'sk-old',
      );
      galleryCtrl.gState.images.add(
        const GalleryImage(
          ser: 2,
          href: 'https://e-hentai.org/s/abc/888-2',
          imageUrl: 'https://example.com/old-precache.jpg',
          imageWidth: 800,
          imageHeight: 1200,
          sourceId: 'nl-old',
          showKey: 'sk-old',
        ),
      );

      // Snapshot generations BEFORE a reload/changeSource begins.
      final gensBefore = galleryCtrl.snapshotImageInfoFetchGenerations();

      // User performs changeSource reload -> bumps generation & writes new metadata.
      await galleryCtrl.fetchAndParserImageInfo(
        2,
        refresh: true,
        changeSource: true,
        imageInfoFetcher: (
          String href, {
          String? showKey,
          bool refresh = false,
          String? sourceId,
          CancelToken? cancelToken,
        }) async {
          return const GalleryImage(
            ser: 2,
            imageUrl: 'https://example.com/new-source.jpg',
            imageWidth: 1200,
            imageHeight: 1800,
            sourceId: 'nl-new',
            showKey: 'sk-new',
          );
        },
      );
      expect(
        galleryCtrl.gState.imageMap[2]?.imageUrl,
        'https://example.com/new-source.jpg',
      );
      expect(galleryCtrl.gState.imageMap[2]?.sourceId, 'nl-new');
      expect(galleryCtrl.gState.galleryProvider?.showKey, 'sk-new');

      // Stale precache completes later with the old URL/sourceId/showKey -> MUST be dropped!
      galleryCtrl.applyPrecachedImage(
        const GalleryImage(
          ser: 2,
          href: 'https://e-hentai.org/s/abc/888-2',
          imageUrl: 'https://example.com/old-precache.jpg',
          imageWidth: 800,
          imageHeight: 1200,
          sourceId: 'nl-old',
          showKey: 'sk-old',
          completeCache: true,
        ),
        expectedGeneration: gensBefore[2] ?? 0,
      );

      expect(
        galleryCtrl.gState.imageMap[2]?.imageUrl,
        'https://example.com/new-source.jpg',
      );
      expect(galleryCtrl.gState.imageMap[2]?.sourceId, 'nl-new');
      expect(galleryCtrl.gState.galleryProvider?.showKey, 'sk-new');
      expect(galleryCtrl.gState.imageMap[2]?.completeCache, isFalse);

      // Same-generation precache matching the current URL marks completeCache without touching showKey/sourceId.
      final gensAfter = galleryCtrl.snapshotImageInfoFetchGenerations();
      galleryCtrl.applyPrecachedImage(
        const GalleryImage(
          ser: 2,
          href: 'https://e-hentai.org/s/abc/888-2',
          imageUrl: 'https://example.com/new-source.jpg',
          sourceId: 'nl-stale-ignored',
          showKey: 'sk-stale-ignored',
          completeCache: true,
        ),
        expectedGeneration: gensAfter[2] ?? 0,
      );
      expect(galleryCtrl.gState.imageMap[2]?.completeCache, isTrue);
      expect(galleryCtrl.gState.imageMap[2]?.sourceId, 'nl-new');
      expect(galleryCtrl.gState.galleryProvider?.showKey, 'sk-new');
    });

    test('same-URL precache on page 1 does NOT revert galleryProvider.showKey updated by page 2',
        () {
      Get.put<CacheController>(_FakeCacheController(), permanent: true);
      Get.put<HistoryController>(_FakeHistoryController(), permanent: true);

      final galleryCtrl = GalleryPageController(controllerTag: 'cross-page-sk-tag')
        ..gState = GalleryPageState();
      galleryCtrl.gState.galleryProvider = const GalleryProvider(
        gid: '999',
        showKey: 'sk-from-page-2',
      );
      // Page 1 still holds its older per-image showKey from before page 2 refreshed gallery showKey.
      galleryCtrl.gState.images.add(
        const GalleryImage(
          ser: 1,
          href: 'https://e-hentai.org/s/abc/999-1',
          imageUrl: 'https://example.com/page-1.jpg',
          imageWidth: 800,
          imageHeight: 1200,
          sourceId: 'nl-1',
          showKey: 'sk-old-page-1',
        ),
      );

      final gens = galleryCtrl.snapshotImageInfoFetchGenerations();
      galleryCtrl.applyPrecachedImage(
        const GalleryImage(
          ser: 1,
          href: 'https://e-hentai.org/s/abc/999-1',
          imageUrl: 'https://example.com/page-1.jpg',
          sourceId: 'nl-1',
          showKey: 'sk-old-page-1',
          completeCache: true,
        ),
        expectedGeneration: gens[1] ?? 0,
      );

      expect(galleryCtrl.gState.imageMap[1]?.completeCache, isTrue);
      expect(galleryCtrl.gState.galleryProvider?.showKey, 'sk-from-page-2');

      // Empty-URL precache on page 3 also preserves existing galleryProvider.showKey
      // and aligns page 3's stored showKey so later uptImageBySer calls cannot revert it.
      galleryCtrl.gState.images.add(
        const GalleryImage(
          ser: 3,
          href: 'https://e-hentai.org/s/abc/999-3',
        ),
      );
      final gensForPage3 = galleryCtrl.snapshotImageInfoFetchGenerations();
      galleryCtrl.applyPrecachedImage(
        const GalleryImage(
          ser: 3,
          href: 'https://e-hentai.org/s/abc/999-3',
          imageUrl: 'https://example.com/page-3.jpg',
          sourceId: 'nl-3',
          showKey: 'sk-stale-precache-3',
          completeCache: true,
        ),
        expectedGeneration: gensForPage3[3] ?? 0,
      );
      expect(
        galleryCtrl.gState.imageMap[3]?.imageUrl,
        'https://example.com/page-3.jpg',
      );
      expect(galleryCtrl.gState.galleryProvider?.showKey, 'sk-from-page-2');
      expect(galleryCtrl.gState.imageMap[3]?.showKey, 'sk-from-page-2');
    });
  });
}
