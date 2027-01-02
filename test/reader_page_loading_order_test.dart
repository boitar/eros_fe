import 'dart:async';

import 'package:dio/dio.dart' show CancelToken, DioException, RequestOptions;
import 'package:eros_fe/common/controller/download_controller.dart';
import 'package:eros_fe/common/controller/gallerycache_controller.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_state.dart';
import 'package:eros_fe/pages/image_view/common.dart';
import 'package:eros_fe/pages/image_view/controller/view_controller.dart';
import 'package:eros_fe/pages/image_view/controller/view_state.dart';
import 'package:eros_fe/pages/image_view/view/image_list_view.dart';
import 'package:eros_fe/pages/image_view/view/image_page_view.dart';
import 'package:eros_fe/pages/image_view/view/view_page.dart';
import 'package:eros_fe/store/db/entity/gallery_image_task.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:logger/logger.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

mixin _InertLifecycle {
  final onStart = InternalFinalCallback<void>(callback: () {});
  final onDelete = InternalFinalCallback<void>(callback: () {});

  void onInit() {}
  void onReady() {}
  void onClose() {}
}

class _FakeGalleryCacheController extends Fake
    with _InertLifecycle
    implements GalleryCacheController {
  @override
  void saveAll() {}

  @override
  Future<void> setIndex(
    String gid,
    int index, {
    bool saveToStore = false,
    bool onlyIfUnset = false,
  }) async {}

  @override
  GalleryProvider? getGalleryProviderCache(String? gid) => null;
}

class _FakeEhSettings extends Fake
    with _InertLifecycle
    implements EhSettingService {
  @override
  RxInt preloadImage = 3.obs;

  @override
  Rx<ViewMode> viewMode = ViewMode.leftToRight.obs;

  @override
  Rx<ReadOrientation> orientation = ReadOrientation.system.obs;

  @override
  RxBool showPageInterval = false.obs;

  @override
  bool get volumnTurnPage => false;

  @override
  bool get turnPageAnimations => false;

  @override
  bool get viewFullscreen => false;

  @override
  bool get enableSlideOutPage => false;

  @override
  bool readerFillsScreen(Size size) => false;

  @override
  PageViewType pageViewType = PageViewType.preloadPageView;

  ViewColumnMode manualColumnMode = ViewColumnMode.single;

  @override
  ViewColumnMode resolveReaderColumnMode({required bool canUseDoublePage}) =>
      manualColumnMode;
}

class _FakeGalleryState extends Fake implements GalleryPageState {
  _FakeGalleryState({
    required this.gid,
    required this.imageMap,
    this.galleryProvider,
  });

  @override
  final String gid;

  @override
  final Map<int, GalleryImage> imageMap;

  @override
  GalleryProvider? galleryProvider;

  @override
  int lastIndex = 0;
}

class _ControlledGalleryController extends Fake
    with _InertLifecycle
    implements GalleryPageController {
  _ControlledGalleryController({
    required String gid,
    required Map<int, GalleryImage> imageMap,
    required GalleryProvider provider,
  }) : gState = _FakeGalleryState(
         gid: gid,
         imageMap: imageMap,
         galleryProvider: provider,
       );

  @override
  final _FakeGalleryState gState;

  final List<int> requestedMetadataSers = <int>[];
  final Map<int, Completer<GalleryImage?>> pendingInfoCompleters =
      <int, Completer<GalleryImage?>>{};
  final List<int> appliedPrecacheSers = <int>[];

  @override
  Map<int, int> snapshotImageInfoFetchGenerations() => const <int, int>{};

  @override
  Future<void> loadImagesForSer(int ser, {CancelToken? cancelToken}) async {}

  @override
  Future<GalleryImage?> fetchAndParserImageInfo(
    int itemSer, {
    CancelToken? cancelToken,
    bool changeSource = false,
    bool refresh = false,
    Future<GalleryImage?> Function(
      String href, {
      String? showKey,
      bool refresh,
      String? sourceId,
      CancelToken? cancelToken,
    })?
    imageInfoFetcher,
  }) {
    requestedMetadataSers.add(itemSer);
    final completer = Completer<GalleryImage?>();
    pendingInfoCompleters[itemSer] = completer;
    return completer.future;
  }

  @override
  GalleryImage? applyPrecachedImage(
    GalleryImage precached, {
    required int expectedGeneration,
  }) {
    appliedPrecacheSers.add(precached.ser);
    gState.imageMap[precached.ser] = precached;
    return precached;
  }
}

class _PrecacheCall {
  _PrecacheCall({
    required this.itemSer,
    required this.max,
    required this.showKey,
    required this.gid,
    required this.cancelToken,
    required this.controller,
  });

  final int itemSer;
  final int max;
  final String? showKey;
  final String? gid;
  final CancelToken? cancelToken;
  final StreamController<GalleryImage?> controller;
}

class _PrecacheRecorder {
  final List<_PrecacheCall> calls = <_PrecacheCall>[];

  Stream<GalleryImage?> call({
    required Map<int, GalleryImage>? imageMap,
    required int itemSer,
    required int max,
    String? showKey,
    String? gid,
    CancelToken? cancelToken,
  }) {
    final controller = StreamController<GalleryImage?>.broadcast();
    calls.add(
      _PrecacheCall(
        itemSer: itemSer,
        max: max,
        showKey: showKey,
        gid: gid,
        cancelToken: cancelToken,
        controller: controller,
      ),
    );
    return controller.stream;
  }

  Future<void> dispose() async {
    for (final call in calls) {
      if (!call.controller.isClosed) {
        await call.controller.close();
      }
    }
  }
}

Map<int, GalleryImage> _buildImageMap(int count, {String gid = '1001'}) {
  return <int, GalleryImage>{
    for (int ser = 1; ser <= count; ser++)
      ser: GalleryImage(
        ser: ser,
        gid: gid,
        href: 'https://e-hentai.org/s/abcdef0123/$gid-$ser',
      ),
  };
}

GalleryImage _resolvedImage(int ser, {String gid = '1001', String? showKey}) {
  return GalleryImage(
    ser: ser,
    gid: gid,
    href: 'https://e-hentai.org/s/abcdef0123/$gid-$ser',
    imageUrl: 'https://hath.example/$gid/$ser.jpg',
    imageWidth: 1000,
    imageHeight: 1500,
    showKey: showKey,
  );
}

void main() {
  const String wakelockChannel =
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle';

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    Logger.level = Level.off;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(wakelockChannel, (ByteData? _) async {
      return const StandardMessageCodec().encodeMessage(<Object?>[null]);
    });
  });

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(wakelockChannel, null);
  });

  late _FakeEhSettings settings;

  setUp(() {
    Get.testMode = true;
    Get.reset();
    settings = _FakeEhSettings();
    Get.put<EhSettingService>(settings, permanent: true);
    Get.put<GalleryCacheController>(
      _FakeGalleryCacheController(),
      permanent: true,
    );
  });

  tearDown(Get.reset);

  ViewExtController createController({
    required _ControlledGalleryController gallery,
    required _PrecacheRecorder precache,
    int initialIndex = 0,
    String tag = 'gallery-order-test',
    Duration priorityGateTimeout = const Duration(seconds: 6),
    Future<String?> Function(int gid)? taskDirPathResolver,
    Future<List<GalleryImageTask>> Function(int gid)? imageTasksLoader,
  }) {
    Get.put<GalleryPageController>(gallery, tag: tag);
    final controller = ViewExtController(
      repository: ViewRepository(
        index: initialIndex,
        loadType: LoadFrom.gallery,
        gid: gallery.gState.gid,
        galleryControllerTag: tag,
      ),
      priorityGateTimeout: priorityGateTimeout,
      precacheStreamFactory: precache.call,
      taskDirPathResolver: taskDirPathResolver ?? (_) async => null,
      imageTasksLoader: imageTasksLoader,
    );
    controller.onInit();
    return controller;
  }

  group('Priority loading order on entry', () {
    test(
      'cold entry (empty showKey) prioritizes page 1 metadata & image load before offscreen pages and precache',
      () async {
        final precache = _PrecacheRecorder();
        addTearDown(precache.dispose);
        final gallery = _ControlledGalleryController(
          gid: '1001',
          imageMap: _buildImageMap(8),
          provider: const GalleryProvider(
            gid: '1001',
            filecount: '8',
            showKey: '',
          ),
        );
        final controller = createController(
          gallery: gallery,
          precache: precache,
          initialIndex: 0,
        );
        addTearDown(controller.onClose);

        controller.onReady();
        await pumpEventQueue();
        expect(precache.calls, isEmpty);

        // Simulate offscreen ViewImages mounting BEFORE page 1 on first frame.
        final Future<GalleryImage?> f2 = controller.fetchImage(2);
        final Future<GalleryImage?> f3 = controller.fetchImage(3);
        final Future<GalleryImage?> f1 = controller.fetchImage(1);
        await pumpEventQueue();

        expect(gallery.requestedMetadataSers, <int>[1]);
        expect(precache.calls, isEmpty);

        // Page 1 metadata resolves and populates showKey, but image 1 is still downloading.
        gallery.gState.galleryProvider = gallery.gState.galleryProvider
            ?.copyWith(showKey: 'sk-fresh'.oN);
        gallery.pendingInfoCompleters[1]!.complete(
          _resolvedImage(1, showKey: 'sk-fresh'),
        );
        final GalleryImage? resolved1 = await f1;
        await pumpEventQueue();

        expect(resolved1?.imageUrl, 'https://hath.example/1001/1.jpg');
        // Offscreen pages and precache MUST still wait while page 1 downloads.
        expect(gallery.requestedMetadataSers, <int>[1]);
        expect(precache.calls, isEmpty);

        // Page 1 finishes displaying -> releases offscreen fetches in order & starts 1-based precache.
        unawaited(controller.onLoadCompleted(1));
        await pumpEventQueue();

        expect(gallery.requestedMetadataSers, <int>[1, 2, 3]);
        expect(precache.calls, hasLength(1));
        expect(precache.calls.single.itemSer, 1);
        expect(precache.calls.single.max, 3);
        expect(precache.calls.single.showKey, 'sk-fresh');
        expect(precache.calls.single.gid, '1001');

        gallery.pendingInfoCompleters[2]!.complete(_resolvedImage(2));
        gallery.pendingInfoCompleters[3]!.complete(_resolvedImage(3));
        expect((await f2)?.ser, 2);
        expect((await f3)?.ser, 3);
      },
    );

    test(
      'hot entry (existing showKey) from thumbnail N prioritizes page N and wakes forward pages before backward pages',
      () async {
        final precache = _PrecacheRecorder();
        addTearDown(precache.dispose);
        final gallery = _ControlledGalleryController(
          gid: '2002',
          imageMap: _buildImageMap(10, gid: '2002'),
          provider: const GalleryProvider(
            gid: '2002',
            filecount: '10',
            showKey: 'sk-hot',
          ),
        );
        final controller = createController(
          gallery: gallery,
          precache: precache,
          initialIndex: 4, // 1-based ser 5
          tag: 'hot-entry',
        );
        addTearDown(controller.onClose);

        controller.onReady();
        await pumpEventQueue();
        expect(precache.calls, isEmpty);

        // Mount neighbors around ser 5 in arbitrary order.
        final f3 = controller.fetchImage(3);
        final f4 = controller.fetchImage(4);
        final f7 = controller.fetchImage(7);
        final f6 = controller.fetchImage(6);
        final f5 = controller.fetchImage(5);
        await pumpEventQueue();

        expect(gallery.requestedMetadataSers, <int>[5]);
        expect(precache.calls, isEmpty);

        gallery.pendingInfoCompleters[5]!.complete(_resolvedImage(5, gid: '2002'));
        await f5;
        await pumpEventQueue();
        expect(gallery.requestedMetadataSers, <int>[5]);
        expect(precache.calls, isEmpty);

        unawaited(controller.onLoadCompleted(5));
        await pumpEventQueue();

        // Forward pages (6, 7) wake before backward pages (4, 3).
        expect(gallery.requestedMetadataSers, <int>[5, 6, 7, 4, 3]);
        expect(precache.calls, hasLength(1));
        expect(precache.calls.single.itemSer, 5);
        expect(precache.calls.single.showKey, 'sk-hot');

        for (final ser in <int>[3, 4, 6, 7]) {
          gallery.pendingInfoCompleters[ser]!.complete(
            _resolvedImage(ser, gid: '2002'),
          );
        }
        await Future.wait(<Future<GalleryImage?>>[f3, f4, f6, f7]);
      },
    );

    test(
      'double-page oddLeft prioritizes primary spread page metadata, waits for full spread, and precaches from spread end',
      () async {
        settings.manualColumnMode = ViewColumnMode.oddLeft;
        final precache = _PrecacheRecorder();
        addTearDown(precache.dispose);
        final gallery = _ControlledGalleryController(
          gid: '3003',
          imageMap: _buildImageMap(8, gid: '3003'),
          provider: const GalleryProvider(
            gid: '3003',
            filecount: '8',
            showKey: '',
          ),
        );
        final controller = createController(
          gallery: gallery,
          precache: precache,
          initialIndex: 0,
          tag: 'double-odd-left',
        );
        addTearDown(controller.onClose);

        expect(controller.currentPrioritySers(), <int>[1, 2]);

        // Even if secondary page 2 and offscreen pages 3, 4 call fetchImage before primary page 1:
        final f3 = controller.fetchImage(3);
        final f4 = controller.fetchImage(4);
        final f2 = controller.fetchImage(2);
        final f1 = controller.fetchImage(1);
        await pumpEventQueue();

        // Primary spread page 1 fetches metadata first.
        expect(gallery.requestedMetadataSers, <int>[1]);
        expect(precache.calls, isEmpty);

        // Once page 1 metadata resolves (populating showKey), sibling page 2 starts immediately,
        // while offscreen 3 & 4 remain gated.
        gallery.gState.galleryProvider = gallery.gState.galleryProvider
            ?.copyWith(showKey: 'sk-spread'.oN);
        gallery.pendingInfoCompleters[1]!.complete(
          _resolvedImage(1, gid: '3003', showKey: 'sk-spread'),
        );
        await f1;
        await pumpEventQueue();

        expect(gallery.requestedMetadataSers, <int>[1, 2]);
        expect(precache.calls, isEmpty);

        gallery.pendingInfoCompleters[2]!.complete(_resolvedImage(2, gid: '3003'));
        await f2;
        await pumpEventQueue();

        // Page 1 completes, but page 2 hasn't finished yet -> gate stays closed.
        unawaited(controller.onLoadCompleted(1));
        await pumpEventQueue();
        expect(gallery.requestedMetadataSers, <int>[1, 2]);
        expect(precache.calls, isEmpty);

        // Page 2 completes -> spread settled -> offscreen 3, 4 & precache from ser 2 (3..) release!
        unawaited(controller.onLoadCompleted(2));
        await pumpEventQueue();

        expect(gallery.requestedMetadataSers, <int>[1, 2, 3, 4]);
        expect(precache.calls, hasLength(1));
        expect(precache.calls.single.itemSer, 2);

        gallery.pendingInfoCompleters[3]!.complete(_resolvedImage(3, gid: '3003'));
        gallery.pendingInfoCompleters[4]!.complete(_resolvedImage(4, gid: '3003'));
        await Future.wait(<Future<GalleryImage?>>[f3, f4]);
      },
    );

    test(
      'double-page evenLeft and bookFolded compute accurate priority sets and precache anchors',
      () async {
        settings.manualColumnMode = ViewColumnMode.evenLeft;
        final precache = _PrecacheRecorder();
        addTearDown(precache.dispose);
        final gallery = _ControlledGalleryController(
          gid: '3004',
          imageMap: _buildImageMap(6, gid: '3004'),
          provider: const GalleryProvider(
            gid: '3004',
            filecount: '6',
            showKey: 'sk-even',
          ),
        );
        final controller = createController(
          gallery: gallery,
          precache: precache,
          initialIndex: 0,
          tag: 'double-even-left',
        );
        addTearDown(controller.onClose);

        // Cover spread [1].
        controller.onReady();
        expect(controller.currentPrioritySers(), <int>[1]);
        unawaited(controller.onLoadCompleted(1));
        await pumpEventQueue();
        expect(precache.calls.last.itemSer, 1);

        // Page 1 in evenLeft is spread [2, 3]; also verify bookFolded flag.
        controller.vState.bookFolded = true;
        controller.handOnPageChanged(1);
        expect(controller.currentPrioritySers(), <int>[2, 3]);
        expect(precache.calls, hasLength(1));

        unawaited(controller.onLoadCompleted(2));
        await pumpEventQueue();
        expect(precache.calls, hasLength(1));

        unawaited(controller.onLoadCompleted(3));
        await pumpEventQueue();
        expect(precache.calls, hasLength(2));
        expect(precache.calls.last.itemSer, 3);
      },
    );
  });

  group('Priority handoff and deadlock prevention', () {
    test(
      'turning page before current page completes immediately promotes new page without waiting for old page',
      () async {
        final precache = _PrecacheRecorder();
        addTearDown(precache.dispose);
        final gallery = _ControlledGalleryController(
          gid: '4001',
          imageMap: _buildImageMap(6, gid: '4001'),
          provider: const GalleryProvider(
            gid: '4001',
            filecount: '6',
            showKey: 'sk-turn',
          ),
        );
        final controller = createController(
          gallery: gallery,
          precache: precache,
          initialIndex: 0,
          tag: 'turn-handoff',
        );
        addTearDown(controller.onClose);

        final f1 = controller.fetchImage(1);
        final f2 = controller.fetchImage(2);
        final f3 = controller.fetchImage(3);
        await pumpEventQueue();
        expect(gallery.requestedMetadataSers, <int>[1]);

        // User turns to page 2 while page 1 metadata hasn't even returned!
        controller.handOnPageChanged(1);
        await pumpEventQueue();

        // Page 2 immediately wakes and starts fetching; page 3 remains gated behind page 2.
        expect(gallery.requestedMetadataSers, <int>[1, 2]);
        expect(precache.calls, isEmpty);

        gallery.pendingInfoCompleters[2]!.complete(_resolvedImage(2, gid: '4001'));
        await f2;
        unawaited(controller.onLoadCompleted(2));
        await pumpEventQueue();

        expect(gallery.requestedMetadataSers, <int>[1, 2, 3]);
        expect(precache.calls, hasLength(1));
        expect(precache.calls.single.itemSer, 2);

        gallery.pendingInfoCompleters[1]!.complete(_resolvedImage(1, gid: '4001'));
        gallery.pendingInfoCompleters[3]!.complete(_resolvedImage(3, gid: '4001'));
        await Future.wait(<Future<GalleryImage?>>[f1, f3]);
      },
    );

    test(
      'jumpToPage cancels stale precache stream and immediately prioritizes jump target',
      () async {
        final precache = _PrecacheRecorder();
        addTearDown(precache.dispose);
        final gallery = _ControlledGalleryController(
          gid: '4002',
          imageMap: _buildImageMap(10, gid: '4002'),
          provider: const GalleryProvider(
            gid: '4002',
            filecount: '10',
            showKey: 'sk-jump',
          ),
        );
        final controller = createController(
          gallery: gallery,
          precache: precache,
          initialIndex: 0,
          tag: 'jump-handoff',
        );
        addTearDown(controller.onClose);

        // Settle page 1 so precache starts.
        final f1 = controller.fetchImage(1);
        await pumpEventQueue();
        gallery.pendingInfoCompleters[1]!.complete(_resolvedImage(1, gid: '4002'));
        await f1;
        unawaited(controller.onLoadCompleted(1));
        await pumpEventQueue();
        expect(precache.calls, hasLength(1));
        final firstPrecache = precache.calls.single;
        expect(firstPrecache.cancelToken?.isCancelled, isFalse);

        // Jump to page 6 (index 5) -> old precache MUST be cancelled immediately.
        controller.jumpToPage(5);
        expect(firstPrecache.cancelToken?.isCancelled, isTrue);

        // Post-cancel precache events from the old stream are ignored.
        firstPrecache.controller.add(_resolvedImage(2, gid: '4002'));
        await pumpEventQueue();
        expect(gallery.appliedPrecacheSers, isEmpty);

        final f7 = controller.fetchImage(7);
        final f6 = controller.fetchImage(6);
        await pumpEventQueue();
        expect(gallery.requestedMetadataSers, <int>[1, 6]);

        gallery.pendingInfoCompleters[6]!.complete(_resolvedImage(6, gid: '4002'));
        await f6;
        unawaited(controller.onLoadCompleted(6));
        await pumpEventQueue();

        expect(gallery.requestedMetadataSers, <int>[1, 6, 7]);
        expect(precache.calls, hasLength(2));
        expect(precache.calls.last.itemSer, 6);

        gallery.pendingInfoCompleters[7]!.complete(_resolvedImage(7, gid: '4002'));
        await f7;
      },
    );

    test(
      'metadata 509 error, generic error, image LoadState.failed, ad-hidden, and local download all release gate',
      () async {
        // 1) Metadata 509 error releases gate
        final precache1 = _PrecacheRecorder();
        addTearDown(precache1.dispose);
        final gallery1 = _ControlledGalleryController(
          gid: '5001',
          imageMap: _buildImageMap(5, gid: '5001'),
          provider: const GalleryProvider(
            gid: '5001',
            filecount: '5',
            showKey: 'sk-err',
          ),
        );
        final ctrl1 = createController(
          gallery: gallery1,
          precache: precache1,
          tag: 'err-509',
        );
        addTearDown(ctrl1.onClose);

        final f1 = ctrl1.fetchImage(1);
        final f2 = ctrl1.fetchImage(2);
        await pumpEventQueue();
        expect(gallery1.requestedMetadataSers, <int>[1]);

        gallery1.pendingInfoCompleters[1]!.completeError(
          EhError(type: EhErrorType.image509),
        );
        await expectLater(
          f1,
          throwsA(
            isA<EhError>().having((e) => e.type, 'type', EhErrorType.image509),
          ),
        );
        await pumpEventQueue();
        expect(gallery1.requestedMetadataSers, <int>[1, 2]);
        expect(precache1.calls, hasLength(1));
        gallery1.pendingInfoCompleters[2]!.complete(_resolvedImage(2, gid: '5001'));
        await f2;

        // 2) Image download failure (onLoadFailed) releases gate
        final precache2 = _PrecacheRecorder();
        addTearDown(precache2.dispose);
        final gallery2 = _ControlledGalleryController(
          gid: '5002',
          imageMap: _buildImageMap(5, gid: '5002'),
          provider: const GalleryProvider(
            gid: '5002',
            filecount: '5',
            showKey: 'sk-fail',
          ),
        );
        final ctrl2 = createController(
          gallery: gallery2,
          precache: precache2,
          tag: 'img-fail',
        );
        addTearDown(ctrl2.onClose);

        final f21 = ctrl2.fetchImage(1);
        final f22 = ctrl2.fetchImage(2);
        await pumpEventQueue();
        gallery2.pendingInfoCompleters[1]!.complete(_resolvedImage(1, gid: '5002'));
        await f21;
        await pumpEventQueue();
        expect(gallery2.requestedMetadataSers, <int>[1]);

        ctrl2.onLoadFailed(1);
        await pumpEventQueue();
        expect(gallery2.requestedMetadataSers, <int>[1, 2]);
        expect(precache2.calls, hasLength(1));
        gallery2.pendingInfoCompleters[2]!.complete(_resolvedImage(2, gid: '5002'));
        await f22;

        // 3) Ad-hidden page (hide: true) releases gate immediately without metadata fetch
        final precache3 = _PrecacheRecorder();
        addTearDown(precache3.dispose);
        final adMap = _buildImageMap(5, gid: '5003');
        adMap[1] = adMap[1]!.copyWith(hide: true.oN);
        final gallery3 = _ControlledGalleryController(
          gid: '5003',
          imageMap: adMap,
          provider: const GalleryProvider(
            gid: '5003',
            filecount: '5',
            showKey: 'sk-ad',
          ),
        );
        final ctrl3 = createController(
          gallery: gallery3,
          precache: precache3,
          tag: 'ad-hidden',
        );
        addTearDown(ctrl3.onClose);

        final f32 = ctrl3.fetchImage(2);
        await pumpEventQueue();
        expect(gallery3.requestedMetadataSers, <int>[2]);
        expect(precache3.calls, hasLength(1));
        gallery3.pendingInfoCompleters[2]!.complete(_resolvedImage(2, gid: '5003'));
        await f32;

        // 4) Local downloaded file hit releases gate immediately
        final precache4 = _PrecacheRecorder();
        addTearDown(precache4.dispose);
        final gallery4 = _ControlledGalleryController(
          gid: '5004',
          imageMap: _buildImageMap(5, gid: '5004'),
          provider: const GalleryProvider(
            gid: '5004',
            filecount: '5',
            showKey: 'sk-local',
          ),
        );
        final localTasks = <GalleryImageTask>[
          GalleryImageTask(
            gid: 5004,
            token: 'tok-5004',
            ser: 1,
            filePath: '001.jpg',
            status: TaskStatus.complete.value,
          ),
        ];
        final ctrl4 = createController(
          gallery: gallery4,
          precache: precache4,
          tag: 'local-hit',
          taskDirPathResolver: (_) async => '/tmp/gallery_5004',
          imageTasksLoader: (_) async => localTasks,
        );
        addTearDown(ctrl4.onClose);
        ctrl4.vState.imageTasks = localTasks;

        final f41 = ctrl4.fetchImage(1);
        final f42 = ctrl4.fetchImage(2);
        final local1 = await f41;
        await pumpEventQueue();

        expect(local1?.filePath, '/tmp/gallery_5004/001.jpg');
        expect(gallery4.requestedMetadataSers, <int>[2]);
        expect(precache4.calls, hasLength(1));
        gallery4.pendingInfoCompleters[2]!.complete(_resolvedImage(2, gid: '5004'));
        await f42;
      },
    );

    testWidgets(
      'fallback timeout releases priority gate when current page stalls',
      (WidgetTester tester) async {
        final precache = _PrecacheRecorder();
        final gallery = _ControlledGalleryController(
          gid: '5010',
          imageMap: _buildImageMap(5, gid: '5010'),
          provider: const GalleryProvider(
            gid: '5010',
            filecount: '5',
            showKey: 'sk-timeout',
          ),
        );
        final controller = createController(
          gallery: gallery,
          precache: precache,
          tag: 'timeout-release',
          priorityGateTimeout: const Duration(seconds: 3),
        );

        final f1 = controller.fetchImage(1);
        final f2 = controller.fetchImage(2);
        await tester.pump();

        gallery.pendingInfoCompleters[1]!.complete(
          _resolvedImage(1, gid: '5010'),
        );
        await f1;
        await tester.pump();
        expect(gallery.requestedMetadataSers, <int>[1]);
        expect(precache.calls, isEmpty);

        // Before timeout expires: still waiting.
        await tester.pump(const Duration(seconds: 2));
        expect(gallery.requestedMetadataSers, <int>[1]);
        expect(precache.calls, isEmpty);

        // Timeout fires at 3s -> gate releases automatically.
        await tester.pump(const Duration(seconds: 1));
        expect(gallery.requestedMetadataSers, <int>[1, 2]);
        expect(precache.calls, hasLength(1));
        expect(precache.calls.single.itemSer, 1);

        gallery.pendingInfoCompleters[2]!.complete(
          _resolvedImage(2, gid: '5010'),
        );
        await tester.pump();
        await f2;
        controller.onClose();
        await precache.dispose();
        await tester.pump(const Duration(seconds: 1));
      },
    );

    test(
      'vertical continuous mode prioritizes initial anchor and shifts immediately when scrolled off-screen',
      () async {
        settings.viewMode.value = ViewMode.topToBottom;
        final precache = _PrecacheRecorder();
        addTearDown(precache.dispose);
        final gallery = _ControlledGalleryController(
          gid: '6001',
          imageMap: _buildImageMap(10, gid: '6001'),
          provider: const GalleryProvider(
            gid: '6001',
            filecount: '10',
            showKey: 'sk-vert',
          ),
        );
        final controller = createController(
          gallery: gallery,
          precache: precache,
          initialIndex: 2, // ser 3
          tag: 'vertical-mode',
        );
        addTearDown(controller.onClose);

        final f2 = controller.fetchImage(2);
        final f4 = controller.fetchImage(4);
        final f7 = controller.fetchImage(7);
        final f3 = controller.fetchImage(3);
        await pumpEventQueue();

        expect(gallery.requestedMetadataSers, <int>[3]);
        expect(precache.calls, isEmpty);

        // User scrolls away to indices 6..7 (ser 7..8) before ser 3 finishes -> ser 7 immediately promoted!
        controller.handItemPositionsChange(const <ItemPosition>[
          ItemPosition(index: 6, itemLeadingEdge: 0.0, itemTrailingEdge: 0.8),
          ItemPosition(index: 7, itemLeadingEdge: 0.8, itemTrailingEdge: 1.6),
        ]);
        await pumpEventQueue();

        expect(gallery.requestedMetadataSers, <int>[3, 7]);

        gallery.pendingInfoCompleters[7]!.complete(_resolvedImage(7, gid: '6001'));
        await f7;
        unawaited(controller.onLoadCompleted(7));
        await pumpEventQueue();

        expect(gallery.requestedMetadataSers, containsAll(<int>[2, 3, 4, 7]));
        for (final ser in <int>[2, 3, 4]) {
          gallery.pendingInfoCompleters[ser]!.complete(
            _resolvedImage(ser, gid: '6001'),
          );
        }
        await Future.wait(<Future<GalleryImage?>>[f2, f3, f4]);
      },
    );

    test(
      'onClose cancels active precache, releases waiting fetches as null without extra requests, and deduplicates initFuture',
      () async {
        final precache = _PrecacheRecorder();
        addTearDown(precache.dispose);
        final gallery = _ControlledGalleryController(
          gid: '7001',
          imageMap: _buildImageMap(6, gid: '7001'),
          provider: const GalleryProvider(
            gid: '7001',
            filecount: '6',
            showKey: 'sk-close',
          ),
        );
        final controller = createController(
          gallery: gallery,
          precache: precache,
          initialIndex: 0,
          tag: 'close-cleanup',
        );

        // Concurrent initFuture(1) calls share the same in-flight future.
        await controller.initFuture(1);
        final firstFuture = controller.imageFutureMap[1];
        await controller.initFuture(1);
        expect(identical(controller.imageFutureMap[1], firstFuture), isTrue);
        await pumpEventQueue();
        expect(gallery.requestedMetadataSers, <int>[1]);

        final waiting2 = controller.fetchImage(2);
        await pumpEventQueue();
        expect(gallery.requestedMetadataSers, <int>[1]);

        controller.onClose();
        final result2 = await waiting2;
        expect(result2, isNull);
        expect(gallery.requestedMetadataSers, <int>[1]);
        expect(controller.vState.getMoreCancelToken.isCancelled, isTrue);

        // Complete the earlier in-flight completer after close to ensure no error escapes.
        gallery.pendingInfoCompleters[1]!.complete(_resolvedImage(1, gid: '7001'));
        await firstFuture;
      },
    );
    test(
      'onReady immediately schedules precache if initial page is already settled, and returning to a completed page releases immediately',
      () async {
        final precache = _PrecacheRecorder();
        addTearDown(precache.dispose);
        final gallery = _ControlledGalleryController(
          gid: '7002',
          imageMap: _buildImageMap(6, gid: '7002'),
          provider: const GalleryProvider(
            gid: '7002',
            filecount: '6',
            showKey: 'sk-revisit',
          ),
        );
        final controller = createController(
          gallery: gallery,
          precache: precache,
          initialIndex: 0,
          tag: 'revisit-completed',
        );
        addTearDown(controller.onClose);

        // Complete page 1 first, then move to page 2, then back to page 1.
        controller.onReady();
        unawaited(controller.onLoadCompleted(1));
        await pumpEventQueue();
        expect(precache.calls, hasLength(1));
        expect(precache.calls.last.itemSer, 1);

        controller.handOnPageChanged(1);
        expect(precache.calls, hasLength(1)); // waiting on page 2

        // Returning to already-completed page 1 releases immediately & restarts precache from 1.
        controller.handOnPageChanged(0);
        await pumpEventQueue();
        expect(precache.calls, hasLength(2));
        expect(precache.calls.last.itemSer, 1);
      },
    );

    testWidgets(
      'ImagePageView with PreloadPageView mounts multiple pages on frame 1 but only fetches current page metadata first',
      (WidgetTester tester) async {
        settings.preloadImage.value = 3;
        settings.pageViewType = PageViewType.preloadPageView;
        final precache = _PrecacheRecorder();
        final gallery = _ControlledGalleryController(
          gid: '7003',
          imageMap: _buildImageMap(6, gid: '7003'),
          provider: const GalleryProvider(
            gid: '7003',
            filecount: '6',
            showKey: 'sk-widget',
          ),
        );
        final controller = createController(
          gallery: gallery,
          precache: precache,
          initialIndex: 0,
          tag: 'widget-preload-order',
        );
        Get.put<ViewExtController>(controller);
        controller.onReady();

        await tester.pumpWidget(
          const CupertinoApp(
            home: SizedBox(
              width: 400,
              height: 800,
              child: ImagePageView(),
            ),
          ),
        );
        await tester.pump();

        // PreloadPageView mounts pages 1..4 on frame 1, yet ONLY page 1 enters metadata fetch.
        expect(gallery.requestedMetadataSers, <int>[1]);
        expect(precache.calls, isEmpty);

        // Once page 1 completes, pre-mounted offscreen pages release in forward order (2, 3, 4)
        // and precache starts from 1-based anchor 1.
        unawaited(controller.onLoadCompleted(1));
        await tester.pump();

        expect(gallery.requestedMetadataSers, <int>[1, 2, 3, 4]);
        expect(precache.calls, hasLength(1));
        expect(precache.calls.single.itemSer, 1);

        for (final entry in gallery.pendingInfoCompleters.entries) {
          if (!entry.value.isCompleted) {
            entry.value.complete(_resolvedImage(entry.key, gid: '7003'));
          }
        }
        await tester.pumpWidget(const SizedBox.shrink());
        controller.onClose();
        await precache.dispose();
        await tester.pump(const Duration(milliseconds: 500));
      },
    );
  });

  group('GalleryPara.ehPrecacheImages isolation and cancellation', () {
    test(
      'isolates in-flight processing across galleries and stops immediately on cancelToken',
      () async {
        final mapA = _buildImageMap(5, gid: '9001');
        final mapB = _buildImageMap(5, gid: '9002');
        final gateA2 = Completer<GalleryImage?>();
        final fetchedHrefs = <String>[];
        final cancelA = CancelToken();

        final subA = GalleryPara.instance
            .ehPrecacheImages(
              imageMap: mapA,
              itemSer: 1, // 1-based -> starts at ser 2
              max: 3,
              showKey: 'sk-a',
              gid: '9001',
              cancelToken: cancelA,
              imageInfoFetcher: (String href, {CancelToken? cancelToken}) {
                fetchedHrefs.add(href);
                if (href.endsWith('9001-2')) {
                  return gateA2.future;
                }
                return Future<GalleryImage?>.value(
                  _resolvedImage(3, gid: '9001'),
                );
              },
              imagePrecacher: (String url, GalleryImage image) async => image,
            )
            .listen((_) {});
        addTearDown(subA.cancel);

        await pumpEventQueue();
        expect(fetchedHrefs, <String>['https://e-hentai.org/s/abcdef0123/9001-2']);

        // Gallery B's ser 2 must NOT be blocked by gallery A's in-flight ser 2.
        final List<GalleryImage?> resultsB = await GalleryPara.instance
            .ehPrecacheImages(
              imageMap: mapB,
              itemSer: 1,
              max: 1,
              showKey: 'sk-b',
              gid: '9002',
              imageInfoFetcher: (String href, {CancelToken? cancelToken}) async {
                fetchedHrefs.add(href);
                return _resolvedImage(2, gid: '9002');
              },
              imagePrecacher: (String url, GalleryImage image) async => image,
            )
            .toList();

        expect(resultsB.map((e) => e?.ser), <int>[2]);
        expect(
          fetchedHrefs,
          contains('https://e-hentai.org/s/abcdef0123/9002-2'),
        );

        // Cancel gallery A mid-flight -> ser 3 and ser 4 must never be requested.
        cancelA.cancel('switched page');
        gateA2.completeError(
          DioException.requestCancelled(
            requestOptions: RequestOptions(path: '/s/abcdef0123/9001-2'),
            reason: 'switched page',
          ),
        );
        await pumpEventQueue();
        expect(
          fetchedHrefs.where((h) => h.contains('9001-3') || h.contains('9001-4')),
          isEmpty,
        );
      },
    );
  });

  group('ImageListView.estimateItemHeight', () {
    test(
      'falls back cleanly to thumb aspect ratio when large image dimensions are null',
      () {
        final gallery = _ControlledGalleryController(
          gid: '8001',
          imageMap: <int, GalleryImage>{
            1: const GalleryImage(
              ser: 1,
              thumbWidth: 200,
              thumbHeight: 300,
            ),
            2: const GalleryImage(
              ser: 2,
              imageWidth: 1000,
              imageHeight: 2000,
              thumbWidth: 200,
              thumbHeight: 300,
            ),
            3: const GalleryImage(
              ser: 3,
              hide: true,
              thumbWidth: 200,
              thumbHeight: 300,
            ),
            4: const GalleryImage(ser: 4),
          },
          provider: const GalleryProvider(gid: '8001', filecount: '4'),
        );
        Get.put<GalleryPageController>(gallery, tag: 'height-test');
        final state = ViewExtState(
          repository: ViewRepository(
            index: 0,
            loadType: LoadFrom.gallery,
            gid: '8001',
            galleryControllerTag: 'height-test',
          ),
        );
        addTearDown(state.dispose);

        // Page 1 has only thumbnail dimensions -> must NOT throw TypeError / return null.
        expect(
          ImageListView.estimateItemHeight(1, state, 400),
          closeTo(600.0, 0.001),
        );
        // Page 2 uses large image dimensions.
        expect(
          ImageListView.estimateItemHeight(2, state, 400),
          closeTo(800.0, 0.001),
        );
        // Cached decoded image size overrides metadata.
        state.imageSizeMap[2] = const Size(500, 500);
        expect(
          ImageListView.estimateItemHeight(2, state, 400),
          closeTo(400.0, 0.001),
        );
        // Ad-hidden page keeps 150.0 height.
        expect(ImageListView.estimateItemHeight(3, state, 400), 150.0);
        // Missing dimensions safely return null.
        expect(ImageListView.estimateItemHeight(4, state, 400), isNull);
      },
    );
  });
}
