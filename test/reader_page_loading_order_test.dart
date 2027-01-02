import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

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
import 'package:eros_fe/pages/image_view/translate/view_ext_reader_image_source.dart';
import 'package:eros_fe/pages/image_view/view/image_list_view.dart';
import 'package:eros_fe/pages/image_view/view/image_page_view.dart';
import 'package:eros_fe/pages/image_view/view/view_image.dart';
import 'package:eros_fe/pages/image_view/view/view_page.dart';
import 'package:eros_fe/store/db/entity/gallery_image_task.dart';
import 'package:eros_fe/translate/providers/cancel_token_impl.dart';
import 'package:eros_fe/translate/translate.dart' as translate;
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:logger/logger.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

final Uint8List _onePixelPng = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

@immutable
class _ImmediateImageProvider extends ImageProvider<_ImmediateImageProvider> {
  const _ImmediateImageProvider(this.id, this.image);

  final String id;
  final ui.Image image;

  @override
  Future<_ImmediateImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_ImmediateImageProvider>(this);

  @override
  ImageStreamCompleter loadImage(
    _ImmediateImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      SynchronousFuture<ImageInfo>(ImageInfo(image: image.clone())),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _ImmediateImageProvider && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

@immutable
class _FailingImageProvider extends ImageProvider<_FailingImageProvider> {
  const _FailingImageProvider(this.id);

  final String id;

  @override
  Future<_FailingImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_FailingImageProvider>(this);

  @override
  ImageStreamCompleter loadImage(
    _FailingImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      Future<ImageInfo>.error(StateError('simulated network image failure $id')),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _FailingImageProvider && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

class _SimpleTranslateCancelToken implements translate.CancelToken {
  bool _cancelled = false;

  @override
  bool get isCancelled => _cancelled;

  @override
  void cancel() {
    _cancelled = true;
  }
}

class _ControlledAsyncFile extends Fake implements File {
  _ControlledAsyncFile(this.readCompleter);

  final Completer<Uint8List> readCompleter;

  @override
  Future<bool> exists() async => true;

  @override
  Future<Uint8List> readAsBytes() => readCompleter.future;
}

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
  final Map<int, List<Completer<GalleryImage?>>> allInfoCompleters =
      <int, List<Completer<GalleryImage?>>>{};
  final Map<int, int> _fetchGenerations = <int, int>{};
  final List<int> appliedPrecacheSers = <int>[];
  final List<int> rejectedPrecacheSers = <int>[];

  @override
  Map<int, int> snapshotImageInfoFetchGenerations() =>
      Map<int, int>.from(_fetchGenerations);

  @override
  Future<void> loadImagesForSer(int ser, {CancelToken? cancelToken}) async {}

  @override
  GalleryImage? uptImageBySer({
    required int ser,
    required ImageCallback imageCallback,
  }) {
    final GalleryImage? current = gState.imageMap[ser];
    if (current == null) {
      return null;
    }
    final GalleryImage next = imageCallback(current);
    gState.imageMap[ser] = next;
    return next;
  }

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
    _fetchGenerations[itemSer] = (_fetchGenerations[itemSer] ?? 0) + 1;
    final completer = Completer<GalleryImage?>();
    pendingInfoCompleters[itemSer] = completer;
    allInfoCompleters
        .putIfAbsent(itemSer, () => <Completer<GalleryImage?>>[])
        .add(completer);
    return completer.future;
  }

  @override
  GalleryImage? applyPrecachedImage(
    GalleryImage precached, {
    required int expectedGeneration,
  }) {
    final int currentGen = _fetchGenerations[precached.ser] ?? 0;
    if (currentGen != expectedGeneration) {
      rejectedPrecacheSers.add(precached.ser);
      return gState.imageMap[precached.ser];
    }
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

    test(
      'shares in-flight metadata fetch for duplicate href across pages without silently skipping the second page',
      () async {
        const sharedHref = 'https://e-hentai.org/s/dup1234567/9100-dup';
        final map = <int, GalleryImage>{
          1: const GalleryImage(
            ser: 1,
            gid: '9100',
            href: 'https://e-hentai.org/s/dup0000001/9100-1',
          ),
          2: const GalleryImage(ser: 2, gid: '9100', href: sharedHref),
          3: const GalleryImage(ser: 3, gid: '9100', href: sharedHref),
        };
        int fetchCalls = 0;
        final sharedGate = Completer<GalleryImage?>();
        final cancelRunA = CancelToken();

        // Run A starts fetching ser 2 (sharedHref); Run B starts concurrently on ser 3 (same sharedHref).
        final Future<List<GalleryImage?>> runA = GalleryPara.instance
            .ehPrecacheImages(
              imageMap: map,
              itemSer: 1,
              max: 1, // targets ser 2
              showKey: 'sk-dup',
              gid: '9100',
              cancelToken: cancelRunA,
              imageInfoFetcher: (String href, {CancelToken? cancelToken}) {
                fetchCalls++;
                return sharedGate.future;
              },
              imagePrecacher: (String url, GalleryImage image) async => image,
            )
            .toList();

        final Future<List<GalleryImage?>> runB = GalleryPara.instance
            .ehPrecacheImages(
              imageMap: map,
              itemSer: 2,
              max: 1, // targets ser 3 (same sharedHref!)
              showKey: 'sk-dup',
              gid: '9100',
              imageInfoFetcher: (String href, {CancelToken? cancelToken}) {
                fetchCalls++;
                return sharedGate.future;
              },
              imagePrecacher: (String url, GalleryImage image) async => image,
            )
            .toList();

        await pumpEventQueue();
        expect(fetchCalls, 1);

        // Even if Run A cancels, Run B must keep the shared request alive and still receive ser 3!
        cancelRunA.cancel('caller A left');
        await pumpEventQueue();
        expect(await runA, isEmpty);

        sharedGate.complete(
          const GalleryImage(
            ser: 2,
            gid: '9100',
            href: sharedHref,
            imageUrl: 'https://hath.example/9100/shared.jpg',
            imageWidth: 900,
            imageHeight: 1200,
          ),
        );

        final List<GalleryImage?> resultsB = await runB;
        expect(resultsB, hasLength(1));
        expect(resultsB.single?.ser, 3);
        expect(resultsB.single?.gid, '9100');
        expect(resultsB.single?.imageUrl, 'https://hath.example/9100/shared.jpg');
        expect(resultsB.single?.completeCache, isTrue);
      },
    );

    test(
      'precache deduplication never leaks one gallery or page GalleryImage into another sharing the same imageUrl',
      () async {
        const sharedUrl = 'https://hath.example/shared/identical.jpg';
        const sharedHref = 'https://e-hentai.org/s/samekey123/9200-same';
        final mapA = <int, GalleryImage>{
          2: const GalleryImage(
            ser: 2,
            gid: '9201',
            href: 'https://e-hentai.org/s/aaaa111111/9201-2',
            imageUrl: sharedUrl,
          ),
          3: const GalleryImage(
            ser: 3,
            gid: '9201',
            href: sharedHref,
            imageUrl: sharedUrl,
          ),
        };
        final mapB = <int, GalleryImage>{
          5: const GalleryImage(
            ser: 5,
            gid: '9202',
            href: 'https://e-hentai.org/s/bbbb222222/9202-5',
            imageUrl: sharedUrl,
          ),
          6: const GalleryImage(
            ser: 6,
            gid: '9202',
            href: sharedHref,
            imageUrl: sharedUrl,
          ),
        };

        final gateA = Completer<GalleryImage?>();
        final gateB = Completer<GalleryImage?>();
        final gateSharedKey = Completer<GalleryImage?>();
        final precachedCacheKeys = <String>[];

        Future<GalleryImage?> fakePrecacher(String url, GalleryImage image) {
          final key = image.getCacheKey(url);
          precachedCacheKeys.add(key);
          if (image.gid == '9201' && image.ser == 2) {
            return gateA.future;
          }
          if (image.gid == '9202' && image.ser == 5) {
            return gateB.future;
          }
          return gateSharedKey.future;
        }

        // Different cacheKeys sharing the same raw URL: both must precache & yield their own ser/gid.
        final futA = GalleryPara.instance
            .ehPrecacheImages(
              imageMap: mapA,
              itemSer: 1,
              max: 1, // ser 2
              showKey: 'sk-1',
              gid: '9201',
              imagePrecacher: fakePrecacher,
            )
            .toList();
        final futB = GalleryPara.instance
            .ehPrecacheImages(
              imageMap: mapB,
              itemSer: 4,
              max: 1, // ser 5
              showKey: 'sk-2',
              gid: '9202',
              imagePrecacher: fakePrecacher,
            )
            .toList();

        // Identical (url, cacheKey) across ser 3 (gid 9201) and ser 6 (gid 9202):
        // underlying precache deduplicates to 1 call, yet each yields its OWN ser & gid!
        final futShared1 = GalleryPara.instance
            .ehPrecacheImages(
              imageMap: mapA,
              itemSer: 2,
              max: 1, // ser 3
              showKey: 'sk-1',
              gid: '9201',
              imagePrecacher: fakePrecacher,
            )
            .toList();
        final futShared2 = GalleryPara.instance
            .ehPrecacheImages(
              imageMap: mapB,
              itemSer: 5,
              max: 1, // ser 6
              showKey: 'sk-2',
              gid: '9202',
              imagePrecacher: fakePrecacher,
            )
            .toList();

        await pumpEventQueue();
        expect(precachedCacheKeys, hasLength(3));

        gateA.complete(mapA[2]);
        gateB.complete(mapB[5]);
        gateSharedKey.complete(mapA[3]);

        final resA = await futA;
        final resB = await futB;
        final resShared1 = await futShared1;
        final resShared2 = await futShared2;

        expect(resA.single?.ser, 2);
        expect(resA.single?.gid, '9201');
        expect(resB.single?.ser, 5);
        expect(resB.single?.gid, '9202');
        expect(resShared1.single?.ser, 3);
        expect(resShared1.single?.gid, '9201');
        expect(resShared2.single?.ser, 6);
        expect(resShared2.single?.gid, '9202');
      },
    );
  });

  group('Review regression guards (P1-1, P1-2, P1-3, P2-2)', () {
    test(
      'stale reload & pagination callbacks cannot pollute completed state or release a newer priority gate',
      () async {
        final precache = _PrecacheRecorder();
        addTearDown(precache.dispose);
        final gallery = _ControlledGalleryController(
          gid: '9501',
          imageMap: _buildImageMap(5, gid: '9501'),
          provider: const GalleryProvider(
            gid: '9501',
            filecount: '5',
            showKey: 'sk-gen',
          ),
        );
        final controller = createController(
          gallery: gallery,
          precache: precache,
          initialIndex: 0,
          tag: 'stale-callback-guard',
        );
        addTearDown(controller.onClose);

        // Start initial fetch on page 1 (reloadGen = 0, paginationGen = 0).
        final f1 = controller.fetchImage(1);
        final f2 = controller.fetchImage(2);
        await pumpEventQueue();
        expect(gallery.requestedMetadataSers, <int>[1]);

        final int oldReloadGen = controller.reloadGenerationFor(1);
        final int oldPaginationGen = controller.paginationGeneration;

        // Reload page 1 -> bumps reloadGeneration[1] to 1.
        await controller.reloadImage(1, changeSource: false);
        expect(controller.reloadGenerationFor(1), oldReloadGen + 1);
        await pumpEventQueue();

        // Late callbacks from old reloadGeneration (0) MUST be ignored!
        await controller.onLoadCompletedForGeneration(
          1,
          reloadGeneration: oldReloadGen,
          paginationGeneration: oldPaginationGen,
        );
        controller.onLoadFailed(
          1,
          reloadGeneration: oldReloadGen,
          paginationGeneration: oldPaginationGen,
        );
        controller.markImage509(
          1,
          reloadGeneration: oldReloadGen,
          paginationGeneration: oldPaginationGen,
        );
        controller.markPriorityPageSettled(
          1,
          reloadGeneration: oldReloadGen,
          paginationGeneration: oldPaginationGen,
        );
        await pumpEventQueue();

        // Gate MUST still be closed (page 2 still waiting, no precache, not marked 509).
        expect(gallery.requestedMetadataSers, <int>[1, 1]);
        expect(precache.calls, isEmpty);
        expect(controller.isImage509(1), isFalse);

        // Switch layout (single -> oddLeft) -> bumps paginationGeneration.
        settings.manualColumnMode = ViewColumnMode.oddLeft;
        controller.refreshPagination();
        final int newPaginationGen = controller.paginationGeneration;
        expect(newPaginationGen, greaterThan(oldPaginationGen));

        // Callback carrying old paginationGeneration MUST also be rejected!
        await controller.onLoadCompletedForGeneration(
          1,
          reloadGeneration: controller.reloadGenerationFor(1),
          paginationGeneration: oldPaginationGen,
        );
        await pumpEventQueue();
        expect(precache.calls, isEmpty);

        // Complete current-generation callbacks for spread [1, 2] -> releases gate!
        for (final c in gallery.allInfoCompleters[1]!) {
          if (!c.isCompleted) {
            c.complete(_resolvedImage(1, gid: '9501'));
          }
        }
        await f1;
        await controller.imageFutureMap[1];
        await controller.onLoadCompletedForGeneration(
          1,
          reloadGeneration: controller.reloadGenerationFor(1),
          paginationGeneration: newPaginationGen,
        );
        await pumpEventQueue();
        // Page 2 is in spread [1, 2], so page 2 starts immediately; precache waits for page 2.
        expect(gallery.requestedMetadataSers, <int>[1, 1, 2]);
        expect(precache.calls, isEmpty);

        gallery.pendingInfoCompleters[2]!.complete(_resolvedImage(2, gid: '9501'));
        await f2;
        await controller.onLoadCompletedForGeneration(
          2,
          reloadGeneration: controller.reloadGenerationFor(2),
          paginationGeneration: newPaginationGen,
        );
        await pumpEventQueue();
        expect(precache.calls, hasLength(1));
        expect(precache.calls.single.itemSer, 2);

        // Verify fake gallery controller strictly rejects stale precache generations.
        final staleCall = precache.calls.single;
        final f3 = controller.fetchImage(3);
        await pumpEventQueue();
        gallery.pendingInfoCompleters[3]!.complete(_resolvedImage(3, gid: '9501'));
        await f3;
        staleCall.controller.add(_resolvedImage(3, gid: '9501'));
        await pumpEventQueue();
        expect(gallery.rejectedPrecacheSers, contains(3));
      },
    );

    test(
      'reloadImage registers into the same in-flight slot as initFuture from cache-clear through completion',
      () async {
        final precache = _PrecacheRecorder();
        addTearDown(precache.dispose);
        final gallery = _ControlledGalleryController(
          gid: '9502',
          imageMap: _buildImageMap(4, gid: '9502'),
          provider: const GalleryProvider(
            gid: '9502',
            filecount: '4',
            showKey: 'sk-slot',
          ),
        );
        final controller = createController(
          gallery: gallery,
          precache: precache,
          initialIndex: 0,
          tag: 'unified-in-flight-slot',
        );
        addTearDown(controller.onClose);

        // Start reloadImage(1) WITHOUT awaiting first (simulating widget rebuild
        // during the async clearDiskCachedImage window).
        final Future<void> reloadCall1 = controller.reloadImage(1);
        final Future<GalleryImage?>? reloadFuture1 =
            controller.imageFutureMap[1];
        expect(reloadFuture1, isNotNull);
        expect(
          controller.reloadGenerationForFuture(reloadFuture1!),
          1,
        );

        // initFuture(1) during cache-clear window MUST reuse reloadFuture1 (no duplicate fetch).
        await controller.initFuture(1);
        expect(identical(controller.imageFutureMap[1], reloadFuture1), isTrue);

        await reloadCall1;
        await pumpEventQueue();
        expect(gallery.requestedMetadataSers, <int>[1]);

        // initFuture(1) while network metadata fetch is pending MUST STILL reuse reloadFuture1.
        await controller.initFuture(1);
        expect(identical(controller.imageFutureMap[1], reloadFuture1), isTrue);
        expect(gallery.requestedMetadataSers, <int>[1]);

        // Overlapping reloadImage(1) (gen 2) atomically replaces the slot;
        // gen 1 finishing later MUST NOT clear gen 2's slot or overwrite imageFutureMap[1].
        await controller.reloadImage(1);
        final Future<GalleryImage?>? reloadFuture2 =
            controller.imageFutureMap[1];
        expect(reloadFuture2, isNotNull);
        expect(identical(reloadFuture2, reloadFuture1), isFalse);
        expect(controller.reloadGenerationForFuture(reloadFuture2!), 2);
        await pumpEventQueue();
        expect(gallery.requestedMetadataSers, <int>[1, 1]);

        // Complete gen 1 while gen 2 is still in-flight.
        gallery.allInfoCompleters[1]![0].complete(
          _resolvedImage(1, gid: '9502'),
        );
        await reloadFuture1;
        await pumpEventQueue();

        // initFuture(1) MUST still point to gen 2's in-flight future!
        await controller.initFuture(1);
        expect(identical(controller.imageFutureMap[1], reloadFuture2), isTrue);
        expect(gallery.requestedMetadataSers, <int>[1, 1]);

        // Complete gen 2 -> cleans up cleanly.
        gallery.allInfoCompleters[1]![1].complete(
          _resolvedImage(1, gid: '9502'),
        );
        expect((await reloadFuture2)?.ser, 1);
      },
    );

    test(
      'ViewExtReaderImageSource honors reader priority gate even when imageUrl is already populated, while keeping local fast path',
      () async {
        final precache = _PrecacheRecorder();
        addTearDown(precache.dispose);
        final tempDir = Directory.systemTemp.createTempSync(
          'eros_translate_gate_',
        );
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });
        final localFile = File('${tempDir.path}/page_3.png')
          ..writeAsBytesSync(_onePixelPng);

        final hotMap = <int, GalleryImage>{
          1: _resolvedImage(1, gid: '9503', showKey: 'sk-tr'),
          2: _resolvedImage(2, gid: '9503', showKey: 'sk-tr'),
          3: GalleryImage(
            ser: 3,
            gid: '9503',
            href: 'https://e-hentai.org/s/abcdef0123/9503-3',
            filePath: localFile.path,
          ),
          4: _resolvedImage(4, gid: '9503', showKey: 'sk-tr'),
        };
        final gallery = _ControlledGalleryController(
          gid: '9503',
          imageMap: hotMap,
          provider: const GalleryProvider(
            gid: '9503',
            filecount: '4',
            showKey: 'sk-tr',
          ),
        );
        final controller = createController(
          gallery: gallery,
          precache: precache,
          initialIndex: 0,
          tag: 'translate-priority-gate',
        );
        addTearDown(controller.onClose);
        controller.onReady();

        final downloadedUrls = <String>[];
        final source = ViewExtReaderImageSource(
          controller,
          cachedFileResolver: (String url, {String? cacheKey}) async => null,
          networkBytesLoader: (String url, {String? cacheKey}) async {
            downloadedUrls.add(url);
            return _onePixelPng;
          },
        );

        // Offscreen page 2 ALREADY has imageUrl -> resolve(2) MUST wait behind page 1!
        bool page2Resolved = false;
        final Future<translate.TranslateImageRef?> page2Future = source
            .resolve(2)
            .then((ref) {
              page2Resolved = true;
              return ref;
            });

        // Current priority page 1 proceeds immediately!
        final translate.TranslateImageRef? page1Ref = await source.resolve(1);
        expect(page1Ref, isNotNull);
        expect(await page1Ref!.loadBytes(), _onePixelPng);
        expect(downloadedUrls, <String>['https://hath.example/9503/1.jpg']);

        // Local file page 3 takes the local fast path without waiting for page 1!
        final translate.TranslateImageRef? page3Ref = await source.resolve(3);
        expect(page3Ref, isNotNull);
        expect(await page3Ref!.loadBytes(), _onePixelPng);

        await pumpEventQueue();
        // Page 2 MUST still be blocked while page 1 hasn't completed display!
        expect(page2Resolved, isFalse);
        expect(downloadedUrls, <String>['https://hath.example/9503/1.jpg']);

        // Page 1 completes -> page 2 unblocks and can download bytes!
        unawaited(controller.onLoadCompleted(1));
        final translate.TranslateImageRef? page2Ref = await page2Future;
        expect(page2Resolved, isTrue);
        expect(page2Ref, isNotNull);
        expect(await page2Ref!.loadBytes(), _onePixelPng);
        expect(downloadedUrls, <String>[
          'https://hath.example/9503/1.jpg',
          'https://hath.example/9503/2.jpg',
        ]);

        // Lazy loadBytes() also re-checks priority gate if page changes after resolve()!
        final translate.TranslateImageRef? page4Ref = await source.resolve(4);
        expect(page4Ref, isNotNull);
        // Turn to page 2 (which isn't completed yet -> arms new priority gate for [2]).
        controller.handOnPageChanged(1);
        final cancelToken = _SimpleTranslateCancelToken();
        bool page4Loaded = false;
        final Future<Uint8List> page4BytesFuture = page4Ref!.loadBytes().then((
          bytes,
        ) {
          page4Loaded = true;
          return bytes;
        });
        await pumpEventQueue();
        expect(page4Loaded, isFalse);
        expect(downloadedUrls, hasLength(2));

        // Completing page 2 releases page 4's lazy network download.
        unawaited(controller.onLoadCompleted(2));
        expect(await page4BytesFuture, _onePixelPng);
        expect(page4Loaded, isTrue);
        expect(downloadedUrls.last, 'https://hath.example/9503/4.jpg');

        // Cancelled token while gated returns null cleanly.
        controller.handOnPageChanged(2); // page 3 not marked completed -> gated
        final Future<translate.TranslateImageRef?> cancelledResolve = source
            .resolve(4, cancel: cancelToken);
        await pumpEventQueue();
        cancelToken.cancel();
        unawaited(controller.onLoadCompleted(3));
        expect(await cancelledResolve, isNull);
      },
    );

    test(
      'cancelling SimpleCancelToken wakes gated waitForPriorityNetworkSlot and source.resolve immediately without waiting for gate release or timeout',
      () async {
        final precache = _PrecacheRecorder();
        addTearDown(precache.dispose);
        final hotMap = <int, GalleryImage>{
          1: _resolvedImage(1, gid: '9506', showKey: 'sk-imm'),
          2: _resolvedImage(2, gid: '9506', showKey: 'sk-imm'),
          3: _resolvedImage(3, gid: '9506', showKey: 'sk-imm'),
        };
        final gallery = _ControlledGalleryController(
          gid: '9506',
          imageMap: hotMap,
          provider: const GalleryProvider(
            gid: '9506',
            filecount: '3',
            showKey: 'sk-imm',
          ),
        );
        final controller = createController(
          gallery: gallery,
          precache: precache,
          initialIndex: 0,
          tag: 'immediate-cancel-wakeup',
          priorityGateTimeout: const Duration(hours: 1),
        );
        addTearDown(controller.onClose);
        controller.onReady();

        final source = ViewExtReaderImageSource(
          controller,
          cachedFileResolver: (String url, {String? cacheKey}) async => null,
          networkBytesLoader: (String url, {String? cacheKey}) async =>
              _onePixelPng,
        );

        // 1) Gated offscreen source.resolve(2) wakes immediately upon SimpleCancelToken.cancel()
        //    while page 1 gate is STILL closed (never calling onLoadCompleted(1) or waiting 1h).
        final token1 = SimpleCancelToken();
        bool resolveFinished = false;
        final Future<translate.TranslateImageRef?> gatedResolve = source
            .resolve(2, cancel: token1)
            .then((ref) {
              resolveFinished = true;
              return ref;
            });
        await pumpEventQueue();
        expect(resolveFinished, isFalse);

        token1.cancel();
        expect(await gatedResolve, isNull);
        expect(resolveFinished, isTrue);

        // 2) Direct waitForPriorityNetworkSlot also wakes immediately on cancelFuture
        //    while page 1 remains unsettled.
        final token2 = SimpleCancelToken();
        bool slotFinished = false;
        final Future<bool> slotFuture = controller
            .waitForPriorityNetworkSlot(
              3,
              isCancelled: () => token2.isCancelled,
              cancelFuture: token2.whenCancelled,
            )
            .then((allowed) {
              slotFinished = true;
              return allowed;
            });
        await pumpEventQueue();
        expect(slotFinished, isFalse);

        token2.cancel();
        expect(await slotFuture, isFalse);
        expect(slotFinished, isTrue);
        // Gate itself is still closed -> precache has NOT fired.
        expect(precache.calls, isEmpty);
      },
    );

    test(
      'cancelling CancelToken during cached file lookup or async readAsBytes throws TranslateCancelled without returning bytes',
      () async {
        final precache = _PrecacheRecorder();
        addTearDown(precache.dispose);
        final hotMap = <int, GalleryImage>{
          1: _resolvedImage(1, gid: '9507', showKey: 'sk-cache-cancel'),
        };
        final gallery = _ControlledGalleryController(
          gid: '9507',
          imageMap: hotMap,
          provider: const GalleryProvider(
            gid: '9507',
            filecount: '1',
            showKey: 'sk-cache-cancel',
          ),
        );
        final controller = createController(
          gallery: gallery,
          precache: precache,
          initialIndex: 0,
          tag: 'cache-read-cancel',
        );
        addTearDown(controller.onClose);
        controller.onReady();

        // Case A: cancelled while cachedFileResolver is suspended.
        final lookupCompleter = Completer<File?>();
        final readCompleterA = Completer<Uint8List>();
        final sourceA = ViewExtReaderImageSource(
          controller,
          cachedFileResolver: (String url, {String? cacheKey}) =>
              lookupCompleter.future,
          networkBytesLoader: (String url, {String? cacheKey}) async =>
              _onePixelPng,
        );
        final tokenA = SimpleCancelToken();
        final refA = await sourceA.resolve(1, cancel: tokenA);
        expect(refA, isNotNull);

        final Future<Uint8List> loadA = refA!.loadBytes();
        await pumpEventQueue();
        tokenA.cancel();
        lookupCompleter.complete(_ControlledAsyncFile(readCompleterA));
        await expectLater(loadA, throwsA(isA<translate.TranslateCancelled>()));

        // Case B: cancelled while cached File.readAsBytes() is suspended.
        final readCompleterB = Completer<Uint8List>();
        final sourceB = ViewExtReaderImageSource(
          controller,
          cachedFileResolver: (String url, {String? cacheKey}) async =>
              _ControlledAsyncFile(readCompleterB),
          networkBytesLoader: (String url, {String? cacheKey}) async =>
              _onePixelPng,
        );
        final tokenB = SimpleCancelToken();
        final refB = await sourceB.resolve(1, cancel: tokenB);
        expect(refB, isNotNull);

        final Future<Uint8List> loadB = refB!.loadBytes();
        await pumpEventQueue();
        tokenB.cancel();
        readCompleterB.complete(_onePixelPng);
        await expectLater(loadB, throwsA(isA<translate.TranslateCancelled>()));
      },
    );

    testWidgets(
      'real ViewImage -> FutureBuilder -> ImageExtProvider completion and failure callbacks drive priority gate release',
      (WidgetTester tester) async {
        final ui.Image testImage = (await tester.runAsync(
          () => createTestImage(width: 4, height: 4),
        ))!;
        addTearDown(testImage.dispose);

        settings.preloadImage.value = 2;
        final precache = _PrecacheRecorder();
        final gallery = _ControlledGalleryController(
          gid: '9504',
          imageMap: _buildImageMap(4, gid: '9504'),
          provider: const GalleryProvider(
            gid: '9504',
            filecount: '4',
            showKey: 'sk-real-widget',
          ),
        );
        final controller = createController(
          gallery: gallery,
          precache: precache,
          initialIndex: 0,
          tag: 'real-view-image-complete',
        );
        Get.put<ViewExtController>(controller);
        controller.onReady();

        await tester.pumpWidget(
          CupertinoApp(
            home: Row(
              children: <Widget>[
                SizedBox(
                  width: 200,
                  height: 400,
                  child: ViewImage(
                    imageSer: 1,
                    enableSlideOutPage: false,
                    networkImageProviderBuilder: (_) =>
                        _ImmediateImageProvider('page-1', testImage),
                  ),
                ),
                SizedBox(
                  width: 200,
                  height: 400,
                  child: ViewImage(
                    imageSer: 2,
                    enableSlideOutPage: false,
                    networkImageProviderBuilder: (_) =>
                        _ImmediateImageProvider('page-2', testImage),
                  ),
                ),
              ],
            ),
          ),
        );
        await tester.pump();

        // Both ViewImage(1) and ViewImage(2) mounted on frame 1; only page 1 fetches metadata.
        expect(gallery.requestedMetadataSers, <int>[1]);
        expect(precache.calls, isEmpty);

        // Resolve page 1 metadata -> FutureBuilder builds ImageExtProvider ->
        // ExtendedImage completes synchronously -> real onLoadCompletedForGeneration releases gate!
        gallery.pendingInfoCompleters[1]!.complete(
          _resolvedImage(1, gid: '9504'),
        );
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));

        // Real ExtendedImage completion callback released the priority gate!
        expect(gallery.requestedMetadataSers, <int>[1, 2]);
        expect(precache.calls, hasLength(1));
        expect(precache.calls.single.itemSer, 1);

        gallery.pendingInfoCompleters[2]!.complete(
          _resolvedImage(2, gid: '9504'),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pumpWidget(const SizedBox.shrink());
        controller.onClose();
        await precache.dispose();
        await tester.pump(const Duration(seconds: 1));
      },
    );

    testWidgets(
      'real ViewImage -> ImageExtProvider LoadState.failed callback releases priority gate without deadlock',
      (WidgetTester tester) async {
        final ui.Image testImage = (await tester.runAsync(
          () => createTestImage(width: 4, height: 4),
        ))!;
        addTearDown(testImage.dispose);

        settings.preloadImage.value = 2;
        final precache = _PrecacheRecorder();
        final gallery = _ControlledGalleryController(
          gid: '9505',
          imageMap: _buildImageMap(4, gid: '9505'),
          provider: const GalleryProvider(
            gid: '9505',
            filecount: '4',
            showKey: 'sk-real-fail',
          ),
        );
        final controller = createController(
          gallery: gallery,
          precache: precache,
          initialIndex: 0,
          tag: 'real-view-image-fail',
        );
        // Disable auto-retry so LoadState.failed doesn't schedule retry timers in this test.
        controller.vState.retryCount = 0;
        Get.put<ViewExtController>(controller);
        controller.onReady();

        await tester.pumpWidget(
          CupertinoApp(
            home: Row(
              children: <Widget>[
                SizedBox(
                  width: 200,
                  height: 400,
                  child: ViewImage(
                    imageSer: 1,
                    enableSlideOutPage: false,
                    networkImageProviderBuilder: (_) =>
                        const _FailingImageProvider('page-1-fail'),
                  ),
                ),
                SizedBox(
                  width: 200,
                  height: 400,
                  child: ViewImage(
                    imageSer: 2,
                    enableSlideOutPage: false,
                    networkImageProviderBuilder: (_) =>
                        _ImmediateImageProvider('page-2', testImage),
                  ),
                ),
              ],
            ),
          ),
        );
        await tester.pump();
        expect(gallery.requestedMetadataSers, <int>[1]);
        expect(precache.calls, isEmpty);

        // Resolve page 1 metadata -> FutureBuilder builds ImageExtProvider ->
        // ExtendedImage transitions to LoadState.failed -> real onLoadFailed releases gate!
        gallery.pendingInfoCompleters[1]!.complete(
          _resolvedImage(1, gid: '9505'),
        );
        await tester.pump();
        await tester.pump();
        await tester.pump();

        expect(gallery.requestedMetadataSers, <int>[1, 2]);
        expect(precache.calls, hasLength(1));
        expect(precache.calls.single.itemSer, 1);

        gallery.pendingInfoCompleters[2]!.complete(
          _resolvedImage(2, gid: '9505'),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pumpWidget(const SizedBox.shrink());
        controller.onClose();
        await precache.dispose();
        await tester.pump(const Duration(seconds: 1));
      },
    );
  });

  group('ImageListView.estimateItemHeight', () {
    test(
      'falls back cleanly to thumb aspect ratio and guards non-finite or overflowing products',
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
            5: const GalleryImage(
              ser: 5,
              imageWidth: 1e-308,
              imageHeight: 1e200,
              thumbWidth: 200,
              thumbHeight: 300,
            ),
            6: const GalleryImage(
              ser: 6,
              imageWidth: 0,
              imageHeight: -10,
              thumbWidth: 1e-308,
              thumbHeight: 1e200,
            ),
            7: const GalleryImage(
              ser: 7,
              imageWidth: double.nan,
              imageHeight: double.infinity,
              thumbWidth: -50,
              thumbHeight: 100,
            ),
          },
          provider: const GalleryProvider(gid: '8001', filecount: '7'),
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
        // Multiplication overflow on large dimensions falls back cleanly to thumb aspect ratio.
        expect(
          ImageListView.estimateItemHeight(5, state, 400),
          closeTo(600.0, 0.001),
        );
        // Overflow on thumb or invalid/non-finite dimensions/contentWidth return null.
        expect(ImageListView.estimateItemHeight(6, state, 400), isNull);
        expect(ImageListView.estimateItemHeight(7, state, 400), isNull);
        expect(ImageListView.estimateItemHeight(1, state, 0), isNull);
        expect(ImageListView.estimateItemHeight(1, state, -100), isNull);
        expect(ImageListView.estimateItemHeight(1, state, double.nan), isNull);
        expect(
          ImageListView.estimateItemHeight(1, state, double.infinity),
          isNull,
        );
      },
    );
  });
}
