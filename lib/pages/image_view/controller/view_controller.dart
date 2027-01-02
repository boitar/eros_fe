import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:archive_async/archive_async.dart';
import 'package:collection/collection.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:eros_fe/adaptive/native_navigation.dart';
import 'package:eros_fe/common/controller/archiver_download_controller.dart';
import 'package:eros_fe/common/controller/download_controller.dart';
import 'package:eros_fe/common/controller/gallerycache_controller.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_state.dart';
import 'package:eros_fe/pages/image_view/common.dart';
import 'package:eros_fe/pages/image_view/translate/reader_translate_bridge.dart';
import 'package:eros_fe/pages/image_view/translate/view_ext_reader_image_source.dart';
import 'package:eros_fe/pages/image_view/view/view_widget.dart';
import 'package:eros_fe/store/archive_async.dart';
import 'package:eros_fe/store/db/entity/gallery_image_task.dart';
import 'package:eros_fe/translate/translate.dart' hide CancelToken;
import 'package:eros_fe/utils/orientation_helper.dart';
import 'package:eros_fe/utils/saf_helper.dart';
import 'package:eros_fe/widget/liquid_glass_popup.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_android_volume_keydown/flutter_android_volume_keydown.dart';
import 'package:flutter_downloader/flutter_downloader.dart';
import 'package:flutter_list_view/flutter_list_view.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as path;
import 'package:photo_view/photo_view.dart';
import 'package:preload_page_view/preload_page_view.dart';
import 'package:saf/saf.dart';
import 'package:scroll_to_index/scroll_to_index.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:synchronized/synchronized.dart';
import 'package:throttling/throttling.dart';
// import 'package:wakelock/wakelock.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../view/view_page.dart';
import 'view_state.dart';

// 底栏控制栏按钮高度
const double kBottomBarButtonHeight = 54.0;

// 底栏控制栏高度
const double kBottomBarHeight = 64.0;

// 底栏滑动栏高度
const double kSliderBarHeight = 64.0;

// 顶栏高度
const double kTopBarHeight = 56.0;

// 顶栏按钮高度
const double kTopBarButtonHeight = 44.0;

// 缩略图栏高度
const double kThumbListViewHeight = 140.0;
const double kThumbImageWidth = kThumbListViewHeight / 2 - 10;

/// Space on each side of a filmstrip thumbnail.
const double kThumbItemMargin = 4.0;

const String idViewTopBar = 'ViewTopBar';
const String idViewBottomBar = 'ViewBottomBar';
const String idViewBar = 'ViewBar';
const String idViewPageSlider = 'ViewPageSlider';
const String idSlidePage = 'ViewImageSlidePage';
const String idImagePageView = 'ImagePageView';
const String idImageListView = 'ImageListView';
const String idViewColumnModeIcon = 'ViewColumnModeIcon';
const String idThumbnailListView = 'ThumbnailListView';
const String idShowThumbListIcon = 'ShowThumbListIcon';
const String idAutoReadIcon = 'AutoReadIcon';
const String idIconBar = 'IconBar';
const String idProcess = 'Process';

const int _speedMaxCount = 50;
const int _speedInv = 10;

typedef PrecacheStreamFactory =
    Stream<GalleryImage?> Function({
      required Map<int, GalleryImage>? imageMap,
      required int itemSer,
      required int max,
      String? showKey,
      String? gid,
      CancelToken? cancelToken,
    });

class _InFlightImageRequest {
  _InFlightImageRequest({
    required this.future,
    required this.reloadGeneration,
  });

  final Future<GalleryImage?> future;
  final int reloadGeneration;
}

/// 支持在线以及本地（已下载）阅读的组件
class ViewExtController extends GetxController with WidgetsBindingObserver {
  ViewExtController({
    ViewExtState? state,
    ViewRepository? repository,
    @visibleForTesting Duration? priorityGateTimeout,
    @visibleForTesting this.precacheStreamFactory,
    @visibleForTesting this.taskDirPathResolver,
    @visibleForTesting this.imageTasksLoader,
  }) : vState = state ?? ViewExtState(repository: repository),
       _priorityGateTimeout =
           priorityGateTimeout ?? defaultPriorityGateTimeout;

  /// Fallback timeout before releasing the current-page priority gate so a
  /// stalled image host or headless fetch can never block subsequent pages.
  static const Duration defaultPriorityGateTimeout = Duration(seconds: 6);

  final Duration _priorityGateTimeout;
  @visibleForTesting
  final PrecacheStreamFactory? precacheStreamFactory;
  @visibleForTesting
  final Future<String?> Function(int gid)? taskDirPathResolver;
  @visibleForTesting
  final Future<List<GalleryImageTask>> Function(int gid)? imageTasksLoader;

  bool _priorityDisposed = false;
  bool _galleryPriorityInitialized = false;
  int _priorityGateGeneration = 0;
  List<int> _prioritySers = const <int>[];
  final Set<int> _settledPrioritySers = <int>{};
  final Set<int> _completedLoadSers = <int>{};
  bool _priorityGateReleased = true;
  bool _pendingPrecacheOnRelease = false;
  bool _precacheStartedForGeneration = false;
  Timer? _priorityGateTimer;

  final Map<int, List<Completer<void>>> _waitingFetchCompleters =
      <int, List<Completer<void>>>{};
  final Map<int, Completer<void>> _inFlightMetadataCompleters =
      <int, Completer<void>>{};
  final Map<int, _InFlightImageRequest> _inFlightImageRequests =
      <int, _InFlightImageRequest>{};
  final Expando<int> _futureReloadGenerations = Expando<int>(
    'imageFutureReloadGen',
  );

  StreamSubscription<GalleryImage?>? _precacheSubscription;
  CancelToken? _precacheCancelToken;

  bool get _isPriorityDisposed => isClosed || _priorityDisposed;

  /// Current per-page reload generation (monotonically incremented by
  /// [reloadImage]). Used to reject stale callbacks from superseded widgets.
  int reloadGenerationFor(int itemSer) => _reloadGeneration[itemSer] ?? 0;

  /// Active priority gate generation (incremented whenever visible target
  /// changes).
  int get priorityGateGeneration => _priorityGateGeneration;

  /// Returns the reload generation bound to [future] when registered via
  /// [initFuture] or [reloadImage], if known.
  int? reloadGenerationForFuture(Future<GalleryImage?> future) =>
      _futureReloadGenerations[future];

  /// Returns `true` when optional generation tokens match the controller's
  /// active state for [ser].
  bool isCallbackGenerationCurrent(
    int ser, {
    int? reloadGeneration,
    int? paginationGeneration,
    int? gateGeneration,
  }) {
    if (_isPriorityDisposed) {
      return false;
    }
    if (reloadGeneration != null &&
        reloadGeneration != (_reloadGeneration[ser] ?? 0)) {
      return false;
    }
    if (paginationGeneration != null &&
        paginationGeneration != _paginationGeneration) {
      return false;
    }
    if (gateGeneration != null && gateGeneration != _priorityGateGeneration) {
      return false;
    }
    return true;
  }

  bool _lifecycleObserverAttached = false;

  /// 状态
  final ViewExtState vState;

  final Set<Object> _keyboardShortcutBlockers = {};
  bool get keyboardShortcutsSuspended => _keyboardShortcutBlockers.isNotEmpty;

  /// Overlay menus stay in the reader's focus ancestry. Keep their key events
  /// out of the reader until their closing animation has finished.
  void setKeyboardShortcutsSuspended(Object owner, bool suspended) {
    if (suspended) {
      _keyboardShortcutBlockers.add(owner);
    } else {
      _keyboardShortcutBlockers.remove(owner);
    }
  }

  /// Image translation UI coordinator, initialized only when
  /// [ImageTranslateHost] is registered in GetX.
  ReaderTranslateBridge? translateBridge;
  ViewExtReaderImageSource? _translateImageSource;

  /// Effective preload count (R1): combines user setting with translation
  /// controller's demand without ever writing back to `EhSettingService.preloadImage`.
  @visibleForTesting
  int resolveEffectivePreloadCount() => math.max(
        _ehSettingService.preloadImage.value,
        translateBridge?.controller.requiredPreloadCount ?? 0,
      );

  /// Attaches [translateBridge] from the registered [ImageTranslateHost], if any.
  @visibleForTesting
  void initImageTranslate() {
    if (translateBridge != null || !Get.isRegistered<ImageTranslateHost>()) {
      return;
    }
    final host = Get.find<ImageTranslateHost>();
    final source = ViewExtReaderImageSource(this);
    _translateImageSource = source;
    final gid = vState.gid ?? vState.pageState?.gid ?? '';
    final language = normalizeGalleryLanguageTag(
      vState.pageState?.galleryProvider?.language,
    );
    final controller = host.createReaderController(
      ReaderTranslateSession(
        gid: gid,
        galleryLanguage: language,
        images: source,
      ),
    );
    translateBridge = ReaderTranslateBridge(host: host, controller: controller);
    notifyTranslateVisibleGroup(jump: true);
  }

  /// Notifies the translation controller of the currently visible page group.
  void notifyTranslateVisibleGroup({required bool jump}) {
    final bridge = translateBridge;
    final source = _translateImageSource;
    if (bridge == null || source == null || vState.fileCount <= 0) {
      return;
    }
    final sers = source.groupOf(vState.currentItemIndex + 1);
    if (sers.isNotEmpty) {
      bridge.controller.onVisibleGroupChanged(sers, jump: jump);
    }
  }

  final _absorbing = false.obs;
  bool get absorbing => _absorbing.value;
  set absorbing(bool val) => _absorbing.value = val;

  late PageController pageController;
  late ExtendedPageController extendedPageController;

  late PreloadPageController preloadPageController;
  ViewColumnMode? _renderedColumnMode;
  int _paginationGeneration = 0;
  int get paginationGeneration => _paginationGeneration;
  bool _renderedBookSpread = false;
  Timer? _continuousPositionTimer;
  VoidCallback? _itemPositionsChanged;
  VoidCallback? _thumbPositionsChanged;

  /// Captured by the page-view build, so a disposed layout cannot update the
  /// original image anchor during a rapid resize.
  ValueChanged<int> get pageChangedCallback {
    final generation = _paginationGeneration;
    return (page) {
      if (!isClosed && generation == _paginationGeneration) {
        handOnPageChanged(page);
      }
    };
  }

  GalleryPageController? get _galleryPageController =>
      vState.galleryPageController;

  GalleryPageState? get _galleryPageStat => vState.pageState;

  EhSettingService get _ehSettingService => vState.ehSettingService;

  ArchiverDownloadController? archiverDownloadController;

  // 使用 PhotoView
  // PageViewType get pageViewType => _ehSettingService.readViewCompatibleMode
  //     ? PageViewType.extendedImageGesturePageView
  //     : PageViewType.preloadPageView;
  PageViewType get pageViewType => _ehSettingService.pageViewType;
  set pageViewType(PageViewType val) => _ehSettingService.pageViewType = val;

  // enableSlideOutPage
  bool get enableSlideOutPage => _ehSettingService.enableSlideOutPage;
  set enableSlideOutPage(bool val) =>
      _ehSettingService.enableSlideOutPage = val;

  Map<String, DownloadArchiverTaskInfo> get archiverTaskMap =>
      archiverDownloadController?.archiverTaskMap ??
      const <String, DownloadArchiverTaskInfo>{};

  Map<int, Future<GalleryImage?>> imageFutureMap = {};

  Map<int, Stream<GalleryImage?>> imageStreamMap = {};

  Map<int, Future<File?>> imageArchiveFutureMap = {};

  final imageArchiveLock = Lock();

  final imageLock = Lock();

  final ItemScrollController itemScrollController = ItemScrollController();
  final ItemPositionsListener itemPositionsListener =
      ItemPositionsListener.create();

  final ItemScrollController thumbScrollController = ItemScrollController();

  /// The desktop reader's thumbnail sidebar. It has its own controller: a
  /// list can only attach to a controller no other list holds, and the
  /// filmstrip and the sidebar briefly coexist when the glass setting flips.
  final ItemScrollController thumbSidebarScrollController =
      ItemScrollController();
  final ItemPositionsListener thumbPositionsListener =
      ItemPositionsListener.create();

  final AutoScrollController autoScrollController = AutoScrollController();
  final photoViewScaleStateController = PhotoViewScaleStateController();

  PhotoViewControllerBase? _verticalPhotoController;

  @visibleForTesting
  PhotoViewControllerBase? get verticalPhotoController =>
      _verticalPhotoController;

  void attachVerticalPhotoController(PhotoViewControllerBase controller) {
    _verticalPhotoController = controller;
  }

  void detachVerticalPhotoController(PhotoViewControllerBase controller) {
    if (identical(_verticalPhotoController, controller)) {
      _verticalPhotoController = null;
    }
  }

  /// Whether the vertical continuous reader ([ImageListView]) is currently
  /// zoomed beyond its resting 1x scale.
  bool get isVerticalReaderZoomed {
    final double? scale = _verticalPhotoController?.scale;
    if (scale != null) {
      return scale > 1.01;
    }
    final PhotoViewScaleState state = photoViewScaleStateController.scaleState;
    return state != PhotoViewScaleState.initial &&
        state != PhotoViewScaleState.zoomedOut;
  }

  final FlutterListViewController flutterListViewController =
      FlutterListViewController();

  final PhotoViewController photoViewController = PhotoViewController();

  final GlobalKey<ExtendedImageSlidePageState> slidePagekey =
      GlobalKey<ExtendedImageSlidePageState>();

  Timer? autoNextTimer;

  StreamSubscription? _volumeKeyDownSubscription;

  String? safCacheDirectory;

  @override
  void onInit() {
    super.onInit();
    try {
      WidgetsBinding.instance.addObserver(this);
      _lifecycleObserverAttached = true;
    } catch (_) {}
    _liveReaders++;
    _renderedColumnMode = vState.columnMode;

    if (Get.isRegistered<ArchiverDownloadController>()) {
      archiverDownloadController = Get.find();
    }

    // 横屏模式 pageView 控制器初始化
    pageController = PageController(
      initialPage: vState.pageIndex,
      keepPage: false,
      viewportFraction: vState.showPageInterval ? 1.1 : 1.0,
      // viewportFraction: 0.999999,
    );

    preloadPageController = PreloadPageController(
      initialPage: vState.pageIndex,
      keepPage: false,
      // viewportFraction: vState.showPageInterval
      //     ? (Get.context!.width + 10) / Get.context!.width
      //     : 1.0,
      // viewportFraction: vState.showPageInterval ? 1.1 : 1.0,
    );

    extendedPageController = ExtendedPageController(
      initialPage: vState.pageIndex,
      keepPage: false,
      shouldIgnorePointerWhenScrolling: true,
    );

    // 竖屏模式初始页码
    if (vState.viewMode == ViewMode.topToBottom) {
      // logger.t('竖屏模式初始页码: ${vState.itemIndex}');
      Future.delayed(const Duration(milliseconds: 50)).then((_) {
        if (!isClosed &&
            vState.viewMode == ViewMode.topToBottom &&
            itemScrollController.isAttached) {
          itemScrollController.jumpTo(index: vState.currentItemIndex);
        }
      });

      vState.speedTimer = Timer.periodic(
        const Duration(milliseconds: _speedInv),
        (timer) {
          // loggerSimple.d('${vState.tempPos}');
          final offset = vState.tempPos;
          vState.speedList.add(offset);
          if (vState.speedList.length > _speedMaxCount) {
            vState.speedList.removeAt(0);
          }
        },
      );
    }

    // list视图滚动监听
    _itemPositionsChanged = () {
      if (isClosed) return;
      final positions = itemPositionsListener.itemPositions.value;
      if (positions.isEmpty) return;
      vState.tempPos = positions.first.itemLeadingEdge;
      handItemPositionsChange(positions);
    };
    itemPositionsListener.itemPositions.addListener(_itemPositionsChanged!);

    Future.delayed(const Duration(milliseconds: 200)).then((value) {
      if (thumbScrollController.isAttached) {
        thumbScrollController.jumpTo(index: vState.currentItemIndex);
      }
    });

    // 缩略图滚动组件监听
    _thumbPositionsChanged = () {
      if (isClosed) return;
      final positions = thumbPositionsListener.itemPositions.value;
      handThumbPositionsChange(positions);
    };
    thumbPositionsListener.itemPositions.addListener(_thumbPositionsChanged!);

    photoViewScaleStateController.outputScaleStateStream.listen((state) {
      final prevScaleState = photoViewScaleStateController.prevScaleState;
      logger.d('prevScaleState $prevScaleState , cur state $state');
    });

    addVolumeKeydownListen();
    initImageTranslate();
  }

  @override
  void onReady() {
    super.onReady();
    if (_isPriorityDisposed) {
      return;
    }

    logger.t('Read onReady');

    /// 初始优先页门控：等待首屏当前可见页就绪后再放行后台预载，
    /// 避免首帧预载抢占限频队列。
    if (vState.loadFrom == LoadFrom.gallery) {
      logger.t('初始化优先页门控与延迟预载');
      _activatePriorityWindow(schedulePrecache: true);
    }

    logger.t('旋转设置');
    final ReadOrientation? orientation = _ehSettingService.orientation.value;
    // logger.d(' $_orientation');
    if (orientation != ReadOrientation.system &&
        orientation != ReadOrientation.auto) {
      OrientationHelper.setPreferredOrientations([
        orientationMap[orientation] ?? DeviceOrientation.portraitUp,
      ]);
    }

    // vState.sliderValue = vState.currentItemIndex / 1.0;
    _setPageSliderValue(updateSlider: true);

    // setFullscreen();
    400.milliseconds.delay(syncFullscreen);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      vState.flushReadingSession();
    }
  }

  @override
  void onClose() {
    _priorityDisposed = true;
    _cancelActivePrecache();
    _priorityGateTimer?.cancel();
    _priorityGateTimer = null;
    _priorityGateReleased = true;
    _pendingPrecacheOnRelease = false;
    _completeAllPriorityWaiters();
    _inFlightImageRequests.clear();

    if (_lifecycleObserverAttached) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {}
      _lifecycleObserverAttached = false;
    }
    vState.flushReadingSession(finalize: true);
    _continuousPositionTimer?.cancel();
    if (_itemPositionsChanged != null) {
      itemPositionsListener.itemPositions.removeListener(
        _itemPositionsChanged!,
      );
    }
    if (_thumbPositionsChanged != null) {
      thumbPositionsListener.itemPositions.removeListener(
        _thumbPositionsChanged!,
      );
    }
    cancelAutoRead();
    autoNextTimer?.cancel();
    autoNextTimer = null;
    for (final timer in _pendingRetryTimers.values) {
      timer.cancel();
    }
    _pendingRetryTimers.clear();

    vState.speedTimer?.cancel();
    translateBridge?.dispose();
    translateBridge = null;
    _translateImageSource = null;
    Get.find<GalleryCacheController>().saveAll();
    vState.saveLastIndex(saveToStore: true);
    vState.dispose();
    flutterListViewController.dispose();
    autoScrollController.dispose();
    photoViewController.dispose();
    photoViewScaleStateController.dispose();
    pageController.dispose();
    preloadPageController.dispose();
    extendedPageController.dispose();
    vState.getMoreCancelToken.cancel();

    cancelVolumeKeydownListen();

    // unsetFullscreen();
    _liveReaders--;
    // A reader opened right after this one owns the system bars by now.
    400.milliseconds.delay(() {
      if (_liveReaders == 0) {
        unsetFullscreen();
      }
    });

    // 恢复系统旋转设置
    logger.t('恢复系统旋转设置');
    OrientationHelper.setPreferredOrientations(DeviceOrientation.values);

    vState.asyncInputStreamMap.values.map((e) => e.close());

    if (safCacheDirectory != null) {
      Saf.clearCacheFor(safCacheDirectory);
      safCacheDirectory = null;
    }

    super.onClose();
  }

  void addVolumeKeydownListen() {
    if (_ehSettingService.volumnTurnPage) {
      _volumeKeyDownSubscription = FlutterAndroidVolumeKeydown.stream.listen((
        event,
      ) {
        if (event == HardwareButton.volume_down) {
          // logger.d('Volume down received');
          toNext();
        } else if (event == HardwareButton.volume_up) {
          // logger.d('Volume up received');
          toPrev();
        }
      });
    }
  }

  void cancelVolumeKeydownListen() {
    _volumeKeyDownSubscription?.cancel();
  }

  Future<void> initArchiveFuture(int ser, {AsyncArchiveFile? asyncFile}) async {
    final file = asyncFile ?? vState.asyncArchiveFiles[ser - 1];
    logger.t('load ${file.name}');
    imageArchiveFutureMap[ser] = getArchiveFile(vState.gid, file);
  }

  void _registerInFlightImageRequest(
    int ser,
    Future<GalleryImage?> future, {
    required int reloadGeneration,
  }) {
    _futureReloadGenerations[future] = reloadGeneration;
    final _InFlightImageRequest request = _InFlightImageRequest(
      future: future,
      reloadGeneration: reloadGeneration,
    );
    _inFlightImageRequests[ser] = request;
    imageFutureMap[ser] = future;
    unawaited(
      future
          .whenComplete(() {
            if (identical(_inFlightImageRequests[ser], request)) {
              _inFlightImageRequests.remove(ser);
            }
          })
          .catchError((_) => null),
    );
  }

  Future<void> initFuture(int ser) async {
    final int currentReloadGen = _reloadGeneration[ser] ?? 0;
    final _InFlightImageRequest? inFlight = _inFlightImageRequests[ser];
    if (inFlight != null && inFlight.reloadGeneration == currentReloadGen) {
      imageFutureMap[ser] = inFlight.future;
      return;
    }
    final Future<GalleryImage?> future = fetchImage(ser);
    _registerInFlightImageRequest(
      ser,
      future,
      reloadGeneration: currentReloadGen,
    );
  }

  Future<File> getArchiveFile(String? gid, AsyncArchiveFile file) async {
    // 同步锁 保证同时只有一个读取操作
    return await imageArchiveLock.synchronized(() => _getFile(gid, file));
  }

  Future<File> _getFile(String? gid, AsyncArchiveFile file) async {
    final outFile = File(path.join(Global.tempPath, 'archive_$gid', file.name));
    if (outFile.existsSync()) {
      return outFile;
    }
    final fileData = await file.getContent();
    await outFile.create(recursive: true);
    await outFile.writeAsBytes(fileData as Uint8List);
    return outFile;
  }

  void resetPageController() {
    final oldPage = pageController;
    final oldPreload = preloadPageController;
    final oldExtended = extendedPageController;
    _paginationGeneration++;
    photoViewController.reset();
    photoViewScaleStateController.scaleState = PhotoViewScaleState.initial;
    pageController = PageController(
      initialPage: vState.pageIndex,
      keepPage: false,
      viewportFraction: vState.showPageInterval ? 1.1 : 1.0,
    );
    preloadPageController = PreloadPageController(
      initialPage: vState.pageIndex,
      keepPage: false,
    );
    extendedPageController = ExtendedPageController(
      initialPage: vState.pageIndex,
      keepPage: false,
      shouldIgnorePointerWhenScrolling: true,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      oldPage.dispose();
      oldPreload.dispose();
      oldExtended.dispose();
    });
  }

  /// Re-evaluate only automatic reader layout after a live window resize.
  /// Explicit single/paired choices are untouched.
  void updateViewport(
    Size size, {
    bool? canUseDoublePage,
    bool bookFolded = false,
  }) {
    if (isClosed || size.isEmpty || !size.isFinite) {
      return;
    }
    vState.viewportSize = size;
    vState.viewportAllowsDoublePage = canUseDoublePage;
    vState.bookFolded = bookFolded;
    refreshPagination();
  }

  void refreshPagination() {
    if (isClosed) return;
    final next = vState.columnMode;
    final bookSpread = vState.bookFolded && next != ViewColumnMode.single;
    if (_renderedColumnMode == next && _renderedBookSpread == bookSpread) {
      if (translateBridge != null &&
          vState.fileCount > 0 &&
          translateBridge!.controller.snapshot.value.currentSers.isEmpty) {
        notifyTranslateVisibleGroup(jump: false);
      }
      return;
    }
    _renderedColumnMode = next;
    _renderedBookSpread = bookSpread;
    resetPageController();
    update([
      idImagePageView,
      idSlidePage,
      idViewColumnModeIcon,
      idViewBottomBar,
      idViewTopBar,
    ]);
    _setPageSliderValue(updateSlider: true);
    notifyTranslateVisibleGroup(jump: false);
    if (_galleryPriorityInitialized && vState.loadFrom == LoadFrom.gallery) {
      _activatePriorityWindow(schedulePrecache: true);
    }
  }

  void setColumnPreference(ReaderColumnPreference preference) {
    _ehSettingService.setReaderColumnPreference(preference);
    refreshPagination();
    update([idViewBar, idViewColumnModeIcon, idViewTopBar]);
  }

  void cycleSurfacePreference() {
    final values = ReaderSurfacePreference.values;
    vState.surfacePreference =
        values[(vState.surfacePreference.index + 1) % values.length];
    update([idViewBar]);
  }

  // 横向页码切换时的回调
  void handOnPageChanged(int pageIndex) {
    vState.currentItemIndex = vState.pagination.imageAfterPageChange(
      pageIndex,
      currentImage: vState.currentItemIndex,
    );

    if (vState.loadFrom == LoadFrom.gallery) {
      // 翻页立即移交当前可见页优先级，并在新可见页就绪后再触发后续预载
      _activatePriorityWindow(schedulePrecache: true);
    }

    // if (vState.currentItemIndex >= vState.fileCount - 1) {
    //   vState.sliderValue = (vState.fileCount - 1).toDouble();
    // } else if (vState.currentItemIndex < 0) {
    //   vState.sliderValue = 1.0;
    // } else {
    //   vState.sliderValue = vState.currentItemIndex.toDouble();
    // }
    _setPageSliderValue();

    update([idViewTopBar, idViewPageSlider]);
    notifyTranslateVisibleGroup(jump: false);
    if (vState.syncThumbList) {
      thumbScrollTo();
    }
  }

  void _setPageSliderValue({bool updateSlider = false}) {
    logger.t(
      '>>> _setPageSliderValue currentItemIndex ${vState.currentItemIndex}',
    );
    if (vState.currentItemIndex >= vState.fileCount - 1) {
      vState.sliderValue = (vState.fileCount - 1).toDouble();
    } else if (vState.currentItemIndex < 0) {
      vState.sliderValue = 1.0;
    } else {
      vState.sliderValue = vState.currentItemIndex.toDouble();
    }
    logger.t('>>> _setPageSliderValue ${vState.sliderValue}');
    if (updateSlider) {
      update([idViewTopBar, idViewPageSlider]);
    }
  }

  /// 切换单页双页模式
  Future<void> switchColumnMode() async {
    vibrateUtil.light();
    final next = switch (vState.columnMode) {
      ViewColumnMode.single => ReaderColumnPreference.oddLeft,
      ViewColumnMode.oddLeft => ReaderColumnPreference.evenLeft,
      ViewColumnMode.evenLeft => ReaderColumnPreference.single,
    };
    setColumnPreference(next);
  }

  Future<void> switchShowThumbList() async {
    if (vState.showThumbList) {
      vState.showThumbList = false;
    } else {
      vState.showThumbList = true;
    }

    // The bar layout reserves the filmstrip's height, so it must rebuild too.
    update([
      idViewBar,
      idShowThumbListIcon,
      idViewBottomBar,
      idThumbnailListView,
    ]);
  }

  final Map<int, Future<void>?> _mapFetchGalleryPriviewPage = {};

  /// 拉取图片信息
  Future<GalleryImage?> fetchThumb(
    int itemSer, {
    bool refresh = false,
    bool changeSource = false,
  }) async {
    final GalleryImage? tImage = _galleryPageStat?.imageMap[itemSer];
    if (tImage == null) {
      logger.d('fetchThumb ser:$itemSer 所在页尚未获取， 开始获取');
      _mapFetchGalleryPriviewPage.putIfAbsent(
        itemSer,
        () => _galleryPageController?.loadImagesForSer(itemSer),
      );

      // 直接获取需要的ser所在页
      await _mapFetchGalleryPriviewPage[itemSer];
    }

    final GalleryImage? image = _galleryPageStat?.imageMap[itemSer];

    return image;
  }

  Future<GalleryImage?> _getImageFromImageTasks(
    int itemSer,
    String? dir, {
    bool reloadDB = false,
  }) async {
    if (dir == null || dir.isEmpty) {
      return null;
    }

    if (reloadDB) {
      final int gid = int.tryParse(_galleryPageStat?.gid ?? '') ?? 0;
      final loader = imageTasksLoader;
      vState.imageTasks = loader != null
          ? await loader(gid)
          : await isarHelper.findImageTaskAllByGidIsolate(gid);
    }

    final imageTask = vState.imageTasks.firstWhereOrNull(
      (imageTask) => imageTask.ser == itemSer,
    );

    if (imageTask != null &&
        imageTask.filePath != null &&
        imageTask.filePath!.isNotEmpty &&
        imageTask.status == TaskStatus.complete.value) {
      final filePath = dir.isContentUri
          ? '$dir%2F${imageTask.filePath}'
          : path.join(dir, imageTask.filePath!);

      return GalleryImage(
        ser: itemSer,
        completeDownload: true,
        filePath: filePath,
      );
    }
    return null;
  }

  Future<String?> _getTaskDirPath(int gid) async {
    logger.t('vState.realDirPath ${vState.realDirPath} gid:${vState.gid} $gid');
    if (vState.gid == gid.toString() &&
        vState.realDirPath != null &&
        vState.realDirPath!.isNotEmpty) {
      return vState.realDirPath;
    }

    final gTask = await isarHelper.findGalleryTaskByGid(gid);

    final realDirPath = gTask?.realDirPath;
    if (realDirPath != null && realDirPath.isNotEmpty) {
      vState.realDirPath = realDirPath;
    }

    return gTask?.realDirPath;
  }

  /// 记录本会话中触发过 509 限额错误的页码，避免重载时误带 `nl` 换源。
  final Set<int> _hit509Sers = <int>{};
  final Map<int, int> _reloadGeneration = <int, int>{};
  final Map<int, Timer> _pendingRetryTimers = <int, Timer>{};

  Set<int> get hit509Sers => Set<int>.unmodifiable(_hit509Sers);

  bool isImage509(int itemSer) => _hit509Sers.contains(itemSer);

  void markImage509(
    int itemSer, {
    int? reloadGeneration,
    int? paginationGeneration,
    int? gateGeneration,
  }) {
    if (!isCallbackGenerationCurrent(
      itemSer,
      reloadGeneration: reloadGeneration,
      paginationGeneration: paginationGeneration,
      gateGeneration: gateGeneration,
    )) {
      return;
    }
    _pendingRetryTimers.remove(itemSer)?.cancel();
    _hit509Sers.add(itemSer);
    markPriorityPageSettled(
      itemSer,
      reloadGeneration: reloadGeneration,
      paginationGeneration: paginationGeneration,
      gateGeneration: gateGeneration,
    );
  }

  void clearImage509(int itemSer) {
    _hit509Sers.remove(itemSer);
  }

  /// 统一调度网络/解码失败后的有限次自动重试，沿用同一 `errCountMap` 预算并
  /// 在页面销毁或人工重载时取消待执行计时器。
  bool scheduleAutoRetry(
    int itemSer, {
    int? maxRetries,
    bool changeSource = true,
  }) {
    if (isClosed || _hit509Sers.contains(itemSer)) {
      return false;
    }
    final limit = maxRetries ?? vState.retryCount;
    final currentCount = vState.errCountMap[itemSer] ?? 0;
    if (currentCount >= limit) {
      return false;
    }
    if (_pendingRetryTimers[itemSer]?.isActive ?? false) {
      return true;
    }
    final nextCount = currentCount + 1;
    vState.errCountMap[itemSer] = nextCount;
    logger.d('$itemSer 重试 第 $nextCount 次');
    _pendingRetryTimers[itemSer] = Timer(
      const Duration(milliseconds: 100),
      () {
        _pendingRetryTimers.remove(itemSer);
        if (isClosed) {
          return;
        }
        unawaited(
          reloadImage(
            itemSer,
            changeSource: changeSource,
            resetRetryCount: false,
          ),
        );
      },
    );
    return true;
  }

  /// Returns the 1-based page serials visible for [anchorIndex] (defaults to
  /// [ViewExtState.currentItemIndex]), ordered in reading order so
  /// `first` is the primary reading page and `last` is the precache anchor.
  @visibleForTesting
  List<int> currentPrioritySers({int? anchorIndex}) {
    final int total = vState.fileCount;
    if (total <= 0) {
      return const <int>[];
    }
    final int rawIndex = anchorIndex ?? vState.currentItemIndex;
    final int clampedIndex = rawIndex.clamp(0, total - 1).toInt();
    if (vState.viewMode == ViewMode.topToBottom) {
      return <int>[clampedIndex + 1];
    }
    final pagination = vState.pagination;
    final int pageIdx = pagination.pageForImage(clampedIndex);
    final List<int> images = pagination.imagesForPage(pageIdx);
    if (images.isEmpty) {
      return <int>[clampedIndex + 1];
    }
    return images.map((int index) => index + 1).toList(growable: false);
  }

  bool _isPrioritySerAlreadySettled(int ser) {
    if (_completedLoadSers.contains(ser) || _hit509Sers.contains(ser)) {
      return true;
    }
    final GalleryImage? image = _galleryPageStat?.imageMap[ser];
    if (image?.hide ?? false) {
      return true;
    }
    return false;
  }

  void _activatePriorityWindow({
    int? anchorIndex,
    required bool schedulePrecache,
    bool forceReset = false,
  }) {
    if (_isPriorityDisposed) {
      return;
    }
    _galleryPriorityInitialized = true;
    final List<int> nextPrioritySers = currentPrioritySers(
      anchorIndex: anchorIndex,
    );
    final bool sameTarget =
        !forceReset && const ListEquality<int>().equals(
          _prioritySers,
          nextPrioritySers,
        );
    if (sameTarget) {
      if (schedulePrecache) {
        if (_priorityGateReleased) {
          if (!_precacheStartedForGeneration) {
            _precacheStartedForGeneration = true;
            _triggerPrecacheForCurrentPriority();
          }
        } else {
          _pendingPrecacheOnRelease = true;
        }
      }
      return;
    }

    _cancelActivePrecache();
    _priorityGateTimer?.cancel();
    _priorityGateTimer = null;
    _priorityGateGeneration++;
    _prioritySers = nextPrioritySers;
    _settledPrioritySers.clear();
    _precacheStartedForGeneration = false;
    _pendingPrecacheOnRelease = schedulePrecache;

    for (final int ser in _prioritySers) {
      if (_isPrioritySerAlreadySettled(ser)) {
        _settledPrioritySers.add(ser);
      }
    }

    if (_prioritySers.isEmpty ||
        _settledPrioritySers.length >= _prioritySers.length) {
      _priorityGateReleased = true;
      _wakeEligibleFetchWaiters();
      if (_pendingPrecacheOnRelease) {
        _pendingPrecacheOnRelease = false;
        _precacheStartedForGeneration = true;
        _triggerPrecacheForCurrentPriority();
      }
      return;
    }

    _priorityGateReleased = false;
    final int gateGen = _priorityGateGeneration;
    _priorityGateTimer = Timer(_priorityGateTimeout, () {
      _releasePriorityGate(generation: gateGen);
    });
    _wakeEligibleFetchWaiters();
  }

  /// Marks [ser] as settled for the active priority gate (loaded, failed,
  /// local/archive hit, ad-hidden, or 509). Once every page in the active
  /// priority set settles, offscreen fetches and background precache are
  /// released.
  void markPriorityPageSettled(
    int ser, {
    int? reloadGeneration,
    int? paginationGeneration,
    int? gateGeneration,
  }) {
    if (!isCallbackGenerationCurrent(
          ser,
          reloadGeneration: reloadGeneration,
          paginationGeneration: paginationGeneration,
          gateGeneration: gateGeneration,
        ) ||
        _priorityGateReleased) {
      return;
    }
    if (!_prioritySers.contains(ser)) {
      return;
    }
    _settledPrioritySers.add(ser);
    if (_settledPrioritySers.length >= _prioritySers.length) {
      _releasePriorityGate(generation: _priorityGateGeneration);
    }
  }

  /// Called when an image widget transitions to `LoadState.failed` so a broken
  /// or failing image host releases the priority gate immediately instead of
  /// stalling subsequent pages.
  void onLoadFailed(
    int ser, {
    int? reloadGeneration,
    int? paginationGeneration,
    int? gateGeneration,
  }) {
    markPriorityPageSettled(
      ser,
      reloadGeneration: reloadGeneration,
      paginationGeneration: paginationGeneration,
      gateGeneration: gateGeneration,
    );
  }

  /// Generation-guarded wrapper around [onLoadCompleted] used by image widgets
  /// so late callbacks from superseded reloads or disposed layouts cannot
  /// pollute `_completedLoadSers` or release a newer priority gate.
  Future<void> onLoadCompletedForGeneration(
    int ser, {
    int? reloadGeneration,
    int? paginationGeneration,
    int? gateGeneration,
  }) async {
    if (!isCallbackGenerationCurrent(
      ser,
      reloadGeneration: reloadGeneration,
      paginationGeneration: paginationGeneration,
      gateGeneration: gateGeneration,
    )) {
      return;
    }
    await onLoadCompleted(ser);
  }

  /// Waits until [itemSer] is cleared by the reader's current-page priority
  /// gate before initiating a network image download (e.g. from translation
  /// prefetch when `imageUrl` is already populated).
  ///
  /// When [cancelFuture] completes, any active waiter is woken and removed
  /// immediately without waiting for the priority gate or fallback timeout.
  Future<bool> waitForPriorityNetworkSlot(
    int itemSer, {
    bool Function()? isCancelled,
    Future<void>? cancelFuture,
  }) async {
    if (_isPriorityDisposed || (isCancelled?.call() ?? false)) {
      return false;
    }
    if (vState.loadFrom != LoadFrom.gallery) {
      return true;
    }
    if (!_galleryPriorityInitialized) {
      _activatePriorityWindow(schedulePrecache: false);
    }
    if (!_shouldWaitBeforeFetch(itemSer)) {
      return !_isPriorityDisposed && !(isCancelled?.call() ?? false);
    }
    final bool proceed = await _waitForPriorityTurn(
      itemSer,
      isCancelled: isCancelled,
      cancelFuture: cancelFuture,
    );
    return proceed && !_isPriorityDisposed && !(isCancelled?.call() ?? false);
  }

  void _releasePriorityGate({required int generation}) {
    if (_isPriorityDisposed ||
        generation != _priorityGateGeneration ||
        _priorityGateReleased) {
      return;
    }
    _priorityGateReleased = true;
    _priorityGateTimer?.cancel();
    _priorityGateTimer = null;
    _wakeEligibleFetchWaiters();
    if (_pendingPrecacheOnRelease && !_precacheStartedForGeneration) {
      _pendingPrecacheOnRelease = false;
      _precacheStartedForGeneration = true;
      _triggerPrecacheForCurrentPriority();
    }
  }

  void _triggerPrecacheForCurrentPriority() {
    if (_isPriorityDisposed || _prioritySers.isEmpty) {
      return;
    }
    _startPrecacheImages(
      imageMap: _galleryPageStat?.imageMap,
      itemSer: _prioritySers.last,
    );
  }

  int _fetchWakePriorityCompare(int a, int b) {
    final int idxA = _prioritySers.indexOf(a);
    final int idxB = _prioritySers.indexOf(b);
    if (idxA != -1 || idxB != -1) {
      if (idxA == -1) {
        return 1;
      }
      if (idxB == -1) {
        return -1;
      }
      return idxA.compareTo(idxB);
    }
    final int anchorMax = _prioritySers.isNotEmpty
        ? _prioritySers.last
        : vState.currentItemIndex + 1;
    final int anchorMin = _prioritySers.isNotEmpty
        ? _prioritySers.first
        : anchorMax;
    final bool aForward = a > anchorMax;
    final bool bForward = b > anchorMax;
    if (aForward && bForward) {
      return a.compareTo(b);
    }
    if (aForward != bForward) {
      return aForward ? -1 : 1;
    }
    final int distA = (anchorMin - a).abs();
    final int distB = (anchorMin - b).abs();
    final int cmp = distA.compareTo(distB);
    return cmp != 0 ? cmp : a.compareTo(b);
  }

  void _wakeEligibleFetchWaiters() {
    if (_waitingFetchCompleters.isEmpty) {
      return;
    }
    final bool releaseAll = _isPriorityDisposed || _priorityGateReleased;
    final List<int> eligibleSers = _waitingFetchCompleters.keys
        .where((int ser) => releaseAll || _prioritySers.contains(ser))
        .toList()
      ..sort(_fetchWakePriorityCompare);

    for (final int ser in eligibleSers) {
      final List<Completer<void>>? waiters = _waitingFetchCompleters.remove(
        ser,
      );
      if (waiters == null) {
        continue;
      }
      for (final Completer<void> completer in waiters) {
        if (!completer.isCompleted) {
          completer.complete();
        }
      }
    }
  }

  void _completeAllPriorityWaiters() {
    if (_waitingFetchCompleters.isNotEmpty) {
      final List<Completer<void>> all = _waitingFetchCompleters.values
          .expand((List<Completer<void>> list) => list)
          .toList();
      _waitingFetchCompleters.clear();
      for (final Completer<void> completer in all) {
        if (!completer.isCompleted) {
          completer.complete();
        }
      }
    }
    if (_inFlightMetadataCompleters.isNotEmpty) {
      final List<Completer<void>> all =
          _inFlightMetadataCompleters.values.toList();
      _inFlightMetadataCompleters.clear();
      for (final Completer<void> completer in all) {
        if (!completer.isCompleted) {
          completer.complete();
        }
      }
    }
  }

  bool _shouldWaitBeforeFetch(int itemSer) {
    if (_isPriorityDisposed || _priorityGateReleased) {
      return false;
    }
    if (!_prioritySers.contains(itemSer)) {
      return true;
    }
    if (_prioritySers.length > 1 && itemSer != _prioritySers.first) {
      final int primarySer = _prioritySers.first;
      return !_settledPrioritySers.contains(primarySer) &&
          !_isPrioritySerAlreadySettled(primarySer);
    }
    return false;
  }

  Future<bool> _waitForPriorityTurn(
    int itemSer, {
    bool Function()? isCancelled,
    Future<void>? cancelFuture,
  }) async {
    bool cancelledBySignal = false;
    Completer<void>? activeGateWaiter;
    Completer<void>? activeMetadataRace;

    void wakeOnCancel() {
      cancelledBySignal = true;
      final Completer<void>? waiter = activeGateWaiter;
      if (waiter != null) {
        final List<Completer<void>>? list = _waitingFetchCompleters[itemSer];
        list?.remove(waiter);
        if (list != null && list.isEmpty) {
          _waitingFetchCompleters.remove(itemSer);
        }
        if (!waiter.isCompleted) {
          waiter.complete();
        }
      }
      final Completer<void>? metaRace = activeMetadataRace;
      if (metaRace != null && !metaRace.isCompleted) {
        metaRace.complete();
      }
    }

    if (cancelFuture != null) {
      unawaited(
        cancelFuture.whenComplete(wakeOnCancel).catchError((_) {}),
      );
    }

    bool shouldAbort() =>
        _isPriorityDisposed ||
        cancelledBySignal ||
        (isCancelled?.call() ?? false);

    while (!shouldAbort()) {
      if (!_priorityGateReleased && !_prioritySers.contains(itemSer)) {
        final Completer<void> completer = Completer<void>();
        activeGateWaiter = completer;
        _waitingFetchCompleters
            .putIfAbsent(itemSer, () => <Completer<void>>[])
            .add(completer);
        if (shouldAbort()) {
          wakeOnCancel();
        }
        await completer.future;
        activeGateWaiter = null;
        continue;
      }

      if (!_priorityGateReleased &&
          _prioritySers.length > 1 &&
          _prioritySers.contains(itemSer) &&
          itemSer != _prioritySers.first) {
        final int primarySer = _prioritySers.first;
        if (!_settledPrioritySers.contains(primarySer) &&
            !_isPrioritySerAlreadySettled(primarySer)) {
          Completer<void>? primaryMetadata =
              _inFlightMetadataCompleters[primarySer];
          if (primaryMetadata == null) {
            // Allow a sibling primary page mounted in the same synchronous
            // frame to register its metadata fetch before proceeding.
            await Future<void>.microtask(() {});
            if (shouldAbort()) {
              return false;
            }
            if (!_priorityGateReleased && !_prioritySers.contains(itemSer)) {
              continue;
            }
            primaryMetadata = _inFlightMetadataCompleters[primarySer];
          }
          if (primaryMetadata != null && !primaryMetadata.isCompleted) {
            if (cancelFuture == null) {
              await primaryMetadata.future;
            } else {
              final Completer<void> race = Completer<void>();
              activeMetadataRace = race;
              unawaited(
                primaryMetadata.future.whenComplete(() {
                  if (!race.isCompleted) {
                    race.complete();
                  }
                }),
              );
              if (shouldAbort() && !race.isCompleted) {
                race.complete();
              }
              await race.future;
              activeMetadataRace = null;
            }
            if (shouldAbort()) {
              return false;
            }
            if (!_priorityGateReleased && !_prioritySers.contains(itemSer)) {
              continue;
            }
          }
        }
      }

      return !shouldAbort();
    }
    return false;
  }

  Completer<void>? _beginMetadataFetch(int itemSer) {
    if (_inFlightMetadataCompleters.containsKey(itemSer)) {
      return null;
    }
    final Completer<void> completer = Completer<void>();
    _inFlightMetadataCompleters[itemSer] = completer;
    return completer;
  }

  void _finishMetadataFetch(int itemSer, Completer<void>? completer) {
    if (completer == null) {
      return;
    }
    if (identical(_inFlightMetadataCompleters[itemSer], completer)) {
      _inFlightMetadataCompleters.remove(itemSer);
    }
    if (!completer.isCompleted) {
      completer.complete();
    }
  }

  void _cancelActivePrecache() {
    final CancelToken? token = _precacheCancelToken;
    _precacheCancelToken = null;
    if (token != null && !token.isCancelled) {
      token.cancel('precache cancelled');
    }
    final StreamSubscription<GalleryImage?>? sub = _precacheSubscription;
    _precacheSubscription = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
  }

  Future<String?> _resolveTaskDirPath(int gid) {
    final resolver = taskDirPathResolver;
    if (resolver != null) {
      return resolver(gid);
    }
    return _getTaskDirPath(gid);
  }

  /// 拉取图片信息
  Future<GalleryImage?> fetchImage(
    int itemSer, {
    bool changeSource = false,
    bool refresh = false,
  }) async {
    if (_isPriorityDisposed) {
      return null;
    }
    logger.t('fetchImage ser:$itemSer');

    if (vState.loadFrom == LoadFrom.gallery) {
      if (!_galleryPriorityInitialized) {
        _activatePriorityWindow(schedulePrecache: true);
      }
      if (_shouldWaitBeforeFetch(itemSer)) {
        final bool proceed = await _waitForPriorityTurn(itemSer);
        if (!proceed || _isPriorityDisposed) {
          return null;
        }
      }
    }

    final int requestReloadGen = _reloadGeneration[itemSer] ?? 0;
    final Completer<void>? metadataGate = _beginMetadataFetch(itemSer);
    try {
      final GalleryImage? existing = _galleryPageStat?.imageMap[itemSer];
      if (!refresh && !changeSource && (existing?.hide ?? false)) {
        markPriorityPageSettled(itemSer, reloadGeneration: requestReloadGen);
        return existing;
      }

      // 首先检查下载记录中是否有记录
      vState.dirPath ??= await _resolveTaskDirPath(
        int.tryParse(_galleryPageStat?.gid ?? '') ?? 0,
      );
      if (_isPriorityDisposed) {
        return null;
      }

      GalleryImage? image;

      // 检查是否已下载
      image = await _getImageFromImageTasks(itemSer, vState.dirPath);
      image ??= await _getImageFromImageTasks(
        itemSer,
        vState.dirPath,
        reloadDB: true,
      );
      if (image != null) {
        logger.d('fetchImage ser:$itemSer 从下载记录中获取');
        markPriorityPageSettled(itemSer, reloadGeneration: requestReloadGen);
        return image;
      }

      // 检查是否已下载archive
      if (GetPlatform.isMobile && archiverDownloadController != null) {
        image ??= await getFromArchiverTask(itemSer);
      }
      if (image != null) {
        markPriorityPageSettled(itemSer, reloadGeneration: requestReloadGen);
        return image;
      }

      // 请求页面 解析为 [GalleryImage]
      final tImage = _galleryPageStat?.imageMap[itemSer];
      if (tImage == null) {
        logger.d('ser:$itemSer 所在页尚未获取， 开始获取');

        // 直接获取所在页数据
        await _galleryPageController?.loadImagesForSer(itemSer);
        if (_isPriorityDisposed) {
          return null;
        }
      }

      // 无论 showKey 是否已存在，始终先解析当前页元数据，
      // 后台预载由当前可见页就绪/终态后通过优先门控统一触发。
      image = await _galleryPageController?.fetchAndParserImageInfo(
        itemSer,
        cancelToken: vState.getMoreCancelToken,
        changeSource: changeSource,
        refresh: refresh,
      );

      final bool hasLocalFile =
          (image?.filePath?.isNotEmpty ?? false) ||
          (image?.tempPath?.isNotEmpty ?? false);
      final bool hasNetworkUrl = image?.imageUrl?.isNotEmpty ?? false;
      if (image == null ||
          (image.hide ?? false) ||
          hasLocalFile ||
          !hasNetworkUrl) {
        markPriorityPageSettled(itemSer, reloadGeneration: requestReloadGen);
      }

      return image;
    } catch (_) {
      markPriorityPageSettled(itemSer, reloadGeneration: requestReloadGen);
      rethrow;
    } finally {
      _finishMetadataFetch(itemSer, metadataGate);
    }
  }

  void _startPrecacheImages({
    required Map<int, GalleryImage>? imageMap,
    required int itemSer,
  }) {
    if (_isPriorityDisposed || imageMap == null) {
      return;
    }
    final int max = resolveEffectivePreloadCount();
    if (max <= 0) {
      return;
    }
    _cancelActivePrecache();
    final CancelToken cancelToken = CancelToken();
    _precacheCancelToken = cancelToken;
    final fetchGens =
        _galleryPageController?.snapshotImageInfoFetchGenerations() ??
            const <int, int>{};
    final reloadGens = Map<int, int>.from(_reloadGeneration);
    final PrecacheStreamFactory streamFactory =
        precacheStreamFactory ?? GalleryPara.instance.ehPrecacheImages;
    final Stream<GalleryImage?> stream = streamFactory(
      imageMap: imageMap,
      itemSer: itemSer,
      max: max,
      showKey: vState.pageState?.galleryProvider?.showKey,
      gid: vState.gid ?? vState.pageState?.gid,
      cancelToken: cancelToken,
    );
    StreamSubscription<GalleryImage?>? subscription;
    bool done = false;
    subscription = stream.listen(
      (GalleryImage? event) {
        if (_isPriorityDisposed || cancelToken.isCancelled) {
          return;
        }
        if (event != null) {
          applyPrecachedImage(
            event,
            fetchGenerationsAtStart: fetchGens,
            reloadGenerationsAtStart: reloadGens,
          );
        }
      },
      onError: (Object error, StackTrace stack) {
        if (_isPriorityDisposed || cancelToken.isCancelled) {
          return;
        }
        logger.d('ehPrecacheImages error: $error');
      },
      onDone: () {
        done = true;
        if (identical(_precacheSubscription, subscription)) {
          _precacheSubscription = null;
        }
        if (identical(_precacheCancelToken, cancelToken)) {
          _precacheCancelToken = null;
        }
      },
    );
    if (!done && identical(_precacheCancelToken, cancelToken)) {
      _precacheSubscription = subscription;
    } else if (done && identical(_precacheCancelToken, cancelToken)) {
      _precacheCancelToken = null;
    }
  }

  /// Applies a precache completion event only if neither a reload nor a direct
  /// image-info fetch/changeSource has started for `event.ser` since precache
  /// began, preventing stale preload responses from clobbering newer URLs,
  /// `sourceId`, or `showKey`.
  @visibleForTesting
  GalleryImage? applyPrecachedImage(
    GalleryImage event, {
    required Map<int, int> fetchGenerationsAtStart,
    required Map<int, int> reloadGenerationsAtStart,
  }) {
    final int ser = event.ser;
    if ((_reloadGeneration[ser] ?? 0) != (reloadGenerationsAtStart[ser] ?? 0)) {
      return _galleryPageStat?.imageMap[ser];
    }
    return _galleryPageController?.applyPrecachedImage(
      event,
      expectedGeneration: fetchGenerationsAtStart[ser] ?? 0,
    );
  }

  Future<GalleryImage?> getFromArchiverTask(int itemSer) async {
    final gid = vState.gid;
    // 读取缓存
    AsyncArchive? asyncArchive = vState.asyncArchiveMap[gid];

    if (asyncArchive == null && gid != null) {
      // archiver任务
      final task = archiverTaskMap.values
          .sorted((t1, t2) => (t1.type ?? '').compareTo(t2.type ?? ''))
          .where(
            (element) =>
                element.gid == _galleryPageStat?.gid &&
                element.status ==
                    downloadStatusToInt(DownloadTaskStatus.complete),
          )
          .toList()
          .firstOrNull;

      if (task == null) {
        return null;
      }

      late final String? filePath;
      if (task.savedDir?.isContentUri ?? false) {
        final uri =
            task.safUri ??
            '${task.savedDir}%2F${Uri.encodeComponent(task.fileName ?? '')}';
        final result = await safCacheSingle(Uri.parse(uri));
        filePath = result.cachePath;
        safCacheDirectory = result.parentPath;
      } else {
        filePath = path.join(task.savedDir ?? '', task.fileName);
      }
      logger.d('filePath $filePath');
      if (filePath == null) {
        throw Exception('filePath is null');
      }

      // 异步读取zip
      final result = await readAsyncArchive(filePath.realArchiverPath);
      final asyncArchive = result.asyncArchive;
      final asyncInputStream = result.asyncInputStream;
      vState.asyncArchiveMap[gid] = asyncArchive;
      vState.asyncInputStreamMap[gid] = asyncInputStream;
    }

    if (asyncArchive == null) {
      return null;
    }

    final file = await getArchiveFile(
      vState.gid,
      asyncArchive.files[itemSer - 1],
    );

    return GalleryImage(
      ser: itemSer,
      gid: _galleryPageStat?.gid,
      tempPath: file.path,
    );
  }

  /// 重载图片数据，重构部件
  ///
  /// 默认 `changeSource = false`，避免对非网络错误（尤其是 509 限额）误传 `nl` 换源；
  /// 仅当明确为网络或加载失败时由调用方传 `changeSource: true`。
  /// 仅人工重载重置 `errCountMap`；自动重试须传 `resetRetryCount: false` 以共享重试预算。
  Future<void> reloadImage(
    int itemSer, {
    bool changeSource = false,
    bool resetRetryCount = true,
  }) async {
    if (_isPriorityDisposed) {
      return;
    }
    _pendingRetryTimers.remove(itemSer)?.cancel();
    _completedLoadSers.remove(itemSer);
    if (resetRetryCount) {
      vState.errCountMap.remove(itemSer);
    }
    // 509 标记在本次尝试真正产出结果之前保持有效，防止并发/重叠重载误带 nl。
    final bool effectiveChangeSource =
        _hit509Sers.contains(itemSer) ? false : changeSource;
    final int generation = (_reloadGeneration[itemSer] ?? 0) + 1;
    _reloadGeneration[itemSer] = generation;

    // 原子替换统一在途槽位（覆盖清缓存异步阶段至网络返回全周期），避免重建
    // ViewImage 时 initFuture(ser) 并发再起一个普通 fetchImage(ser)。
    final Completer<GalleryImage?> attemptCompleter =
        Completer<GalleryImage?>();
    _registerInFlightImageRequest(
      itemSer,
      attemptCompleter.future,
      reloadGeneration: generation,
    );

    final GalleryImage? currentImage = _galleryPageStat?.imageMap[itemSer];
    // 清除 extended_image 磁盘与内存缓存（即使 509 页 imageUrl 为空也按 cacheKey 清理）
    try {
      final imageUrl = currentImage?.imageUrl ?? '';
      final cacheKey = currentImage?.cacheKey ?? '';
      if (cacheKey.isNotEmpty) {
        await clearDiskCachedImage(imageUrl, cacheKey: cacheKey);
      }
      if (imageUrl.isNotEmpty) {
        await clearDiskCachedImage(imageUrl);
      }
      clearMemoryImageCache();
    } catch (_) {}

    if (_isPriorityDisposed || _reloadGeneration[itemSer] != generation) {
      if (!attemptCompleter.isCompleted) {
        attemptCompleter.complete(null);
      }
      return;
    }
    if (currentImage == null) {
      if (!attemptCompleter.isCompleted) {
        attemptCompleter.complete(null);
      }
      return;
    }
    _galleryPageController?.uptImageBySer(
      ser: itemSer,
      imageCallback: (image) => image.copyWith(
        imageUrl: ''.oN,
        changeSource: effectiveChangeSource.oN,
        completeCache: false.oN,
      ),
    );

    unawaited(
      fetchImage(
        itemSer,
        changeSource: effectiveChangeSource,
        refresh: true,
      ).then(
        (GalleryImage? result) {
          if (!_isPriorityDisposed && _reloadGeneration[itemSer] == generation) {
            if (result != null) {
              _hit509Sers.remove(itemSer);
            }
          }
          if (!attemptCompleter.isCompleted) {
            attemptCompleter.complete(result);
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!_isPriorityDisposed && _reloadGeneration[itemSer] == generation) {
            if (error is EhError && error.type == EhErrorType.image509) {
              _hit509Sers.add(itemSer);
            } else {
              _hit509Sers.remove(itemSer);
            }
          }
          if (!attemptCompleter.isCompleted) {
            attemptCompleter.completeError(error, stackTrace);
          }
        },
      ),
    );

    // update();
    update(['$idImageListView$itemSer', idImagePageView]);
  }

  /// 额度重置完成后，统一以不换源方式重载所有曾命中 509 的页面。
  Future<void> reloadAll509Pages({int? prioritySer}) async {
    final targets = <int>[
      if (prioritySer != null) prioritySer,
      ..._hit509Sers.where((ser) => ser != prioritySer),
    ];
    for (final ser in targets) {
      await reloadImage(ser, changeSource: false);
    }
  }

  void setScale100(ImageInfo imageInfo, Size size) {
    final sizeImage = Size(
      imageInfo.image.width.toDouble(),
      imageInfo.image.height.toDouble(),
    );

    final double _scalesS100 = scale100(size: size, imageSize: sizeImage);

    if (vState.doubleTapScales.length < 3) {
      vState.doubleTapScales.add(_scalesS100);
    } else {
      vState.doubleTapScales[2] = _scalesS100;
    }
  }

  double readerZoomRatioFor(int imageSer) {
    final ratio = vState.readerZoomRatios[imageSer] ?? 1.0;
    if (!ratio.isFinite) return 1.0;
    return ratio.clamp(1.0, 10.0);
  }

  void recordReaderZoom({
    required int imageSer,
    required double totalScale,
    required double fittedScale,
  }) {
    if (isClosed ||
        !totalScale.isFinite ||
        !fittedScale.isFinite ||
        fittedScale <= 0) {
      return;
    }
    final ratio = (totalScale / fittedScale).clamp(1.0, 10.0);
    if (ratio <= 1.0005) {
      vState.readerZoomRatios.remove(imageSer);
    } else {
      vState.readerZoomRatios[imageSer] = ratio;
    }
  }

  // 点击中间
  Future<void> handOnTapCent() async {
    if (vState.viewMode == ViewMode.topToBottom && vState.isScrolling) {
      return;
    }
    // 工具栏显隐是最频繁的阅读器交互，用 selection 轻点而非 impact。
    await vibrateUtil.selection();

    // android会有抖动
    if (GetPlatform.isIOS) {
      if (!vState.showBar) {
        unsetFullscreen();
        vState.showBar = !vState.showBar;
      } else {
        // hide
        vState.showBar = !vState.showBar;
        // Native bars animate out with the status bar; the Flutter bars
        // finish their own transition first.
        if (NativeNavigationBridge.enabled.value) {
          syncFullscreen();
        } else {
          400.milliseconds.delay(syncFullscreen);
        }
      }
    } else {
      vState.showBar = !vState.showBar;
    }

    update([idViewBar]);
  }

  static int _liveReaders = 0;

  bool get _wantsFullscreen {
    final size =
        WidgetsBinding.instance.platformDispatcher.implicitView?.physicalSize ??
        Size.zero;
    return _ehSettingService.viewFullscreen ||
        _ehSettingService.readerFillsScreen(size);
  }

  void setFullscreen() {
    if (isClosed) {
      return;
    }
    if (_wantsFullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      unsetFullscreen();
    }
  }

  /// iOS shows the system bars together with the reader bars.
  void syncFullscreen() {
    if (GetPlatform.isIOS && vState.showBar) {
      return;
    }
    setFullscreen();
  }

  Future<void> unsetFullscreen() async {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  void changePage(
    int page, {
    Duration duration = const Duration(milliseconds: 200),
    bool? animate,
  }) {
    if (isClosed || vState.pageCount == 0) {
      return;
    }
    final target = page.clamp(0, vState.pageCount - 1).toInt();
    final animated = animate ?? _ehSettingService.turnPageAnimations;
    if (vState.viewMode == ViewMode.topToBottom) {
      if (!itemScrollController.isAttached) {
        return;
      }
      if (animated) {
        itemScrollController.scrollTo(
          index: target,
          duration: duration,
          curve: Curves.ease,
        );
      } else {
        itemScrollController.jumpTo(index: target);
      }
      return;
    }

    final paired = vState.columnMode != ViewColumnMode.single;
    final usesPreload =
        paired && vState.bookFolded ||
        (paired
            ? pageViewType == PageViewType.preloadPageView ||
                  pageViewType == PageViewType.extendedImageGesturePageView
            : pageViewType == PageViewType.preloadPageView ||
                  pageViewType == PageViewType.preloadPhotoView);
    if (usesPreload) {
      if (!preloadPageController.hasClients) return;
      if (animated) {
        preloadPageController.animateToPage(
          target,
          duration: duration,
          curve: Curves.ease,
        );
      } else {
        preloadPageController.jumpToPage(target);
      }
    } else if (!paired &&
        pageViewType == PageViewType.extendedImageGesturePageView) {
      if (!extendedPageController.hasClients) return;
      if (animated) {
        extendedPageController.animateToPage(
          target,
          duration: duration,
          curve: Curves.ease,
        );
      } else {
        extendedPageController.jumpToPage(target);
      }
    } else {
      if (!pageController.hasClients) return;
      if (animated) {
        pageController.animateToPage(
          target,
          duration: duration,
          curve: Curves.ease,
        );
      } else {
        pageController.jumpToPage(target);
      }
    }
  }

  Future<void> tapLeft() async {
    logger.t('${vState.viewMode} tap left');
    final enableAnimate = _ehSettingService.turnPageAnimations;
    vState.fade = false;

    // if (vState.viewMode == ViewMode.LeftToRight && vState.pageIndex > 0) {
    //   final toPage = vState.pageIndex - 1;
    //   changePage(toPage);
    // } else if (vState.viewMode == ViewMode.rightToLeft &&
    //     vState.pageIndex < vState.filecount) {
    //   final toPage = vState.pageIndex + 1;
    //   changePage(toPage);
    // } else if (vState.viewMode == ViewMode.topToBottom &&
    //     itemScrollController.isAttached &&
    //     !vState.isScrolling &&
    //     vState.pageIndex > 0) {
    //   logger.t('${vState.minImageIndex}');
    //   itemScrollController.scrollTo(
    //     index: vState.minImageIndex - 1,
    //     duration: const Duration(milliseconds: 200),
    //     curve: Curves.ease,
    //   );
    // }

    if (vState.viewMode == ViewMode.leftToRight) {
      toPrev();
    } else if (vState.viewMode == ViewMode.rightToLeft) {
      toNext();
    } else if (vState.viewMode == ViewMode.topToBottom) {
      if (itemScrollController.isAttached && !vState.isScrolling) {
        toPrev();
      }
    }
  }

  Future<void> tapRight() async {
    logger.t('${vState.viewMode} tap right');
    vState.fade = false;
    // if (vState.viewMode == ViewMode.LeftToRight &&
    //     vState.pageIndex < vState.filecount) {
    //   final toPage = vState.pageIndex + 1;
    //   changePage(toPage);
    // } else if (vState.viewMode == ViewMode.rightToLeft &&
    //     vState.pageIndex > 0) {
    //   final toPage = vState.pageIndex - 1;
    //   changePage(toPage);
    // } else if (vState.viewMode == ViewMode.topToBottom &&
    //     itemScrollController.isAttached &&
    //     !vState.isScrolling &&
    //     vState.pageIndex < vState.filecount) {
    //   itemScrollController.scrollTo(
    //     index: vState.minImageIndex + 1,
    //     duration: const Duration(milliseconds: 200),
    //     curve: Curves.ease,
    //   );
    // }

    if (vState.viewMode == ViewMode.leftToRight) {
      toNext();
    } else if (vState.viewMode == ViewMode.rightToLeft) {
      toPrev();
    } else if (vState.viewMode == ViewMode.topToBottom &&
        itemScrollController.isAttached &&
        !vState.isScrolling) {
      toNext();
    }
  }

  void toNext() {
    if (vState.viewMode == ViewMode.topToBottom &&
        itemScrollController.isAttached &&
        !vState.isScrolling &&
        vState.pageIndex < vState.fileCount - 1) {
      itemScrollController.scrollTo(
        index: vState.minImageIndex + 1,
        duration: const Duration(milliseconds: 200),
        curve: Curves.ease,
      );
    } else if (vState.pageIndex < vState.pageCount - 1) {
      final toPage = vState.pageIndex + 1;
      changePage(toPage);
    }
  }

  void toPrev() {
    if (vState.viewMode == ViewMode.topToBottom &&
        itemScrollController.isAttached &&
        !vState.isScrolling &&
        vState.pageIndex > 0) {
      itemScrollController.scrollTo(
        index: vState.minImageIndex - 1,
        duration: const Duration(milliseconds: 200),
        curve: Curves.ease,
      );
    } else if (vState.pageIndex > 0) {
      final toPage = vState.pageIndex - 1;
      changePage(toPage);
    }
  }

  void handOnSliderChangedEnd(double value) {
    final curIndex = vState.currentItemIndex;
    jumpToPage(value.round());
    if ((value.round() - curIndex).abs() > 20) {
      Future.delayed(const Duration(milliseconds: 200))
          .then((value) => thumbScrollTo());
    }
  }

  void jumpToPage(int index) {
    vState.currentItemIndex = vState.pagination.clampImage(index);
    if (vState.loadFrom == LoadFrom.gallery) {
      _activatePriorityWindow(schedulePrecache: true);
    }
    if (vState.viewMode != ViewMode.topToBottom) {
      // pageControllerCallBack(() => pageController.jumpToPage(vState.pageIndex),
      //     () => extendedPageController.jumpToPage(vState.pageIndex));
      changePage(vState.pageIndex, animate: false);
    } else {
      if (itemScrollController.isAttached) {
        itemScrollController.jumpTo(index: vState.currentItemIndex);
      }
      update([idViewTopBar]);
    }
    // Picking the other image in the same spread does not emit onPageChanged.
    _setPageSliderValue(updateSlider: true);
    notifyTranslateVisibleGroup(jump: true);
  }

  void handOnSliderChanged(double value) {
    vState.sliderValue = value;
    update([idViewPageSlider]);

    if (vState.syncThumbList) {
      thumbScrollTo(index: value.round());
    }
  }

  void tapShare(BuildContext context) {
    final ser = vState.currentItemIndex + 1;
    if (vState.loadFrom == LoadFrom.gallery) {
      logger.d('share networkFile $ser');
      final GalleryImage? p = vState.imageMap?[ser];
      logger.d('p:\n${p?.toJson()}');
      showShareActionSheet(
        context,
        imageUrl: p?.imageUrl,
        origImageUrl: p?.originImageUrl,
        filePath: p?.filePath,
        gid: vState.gid,
        ser: ser,
        filename: p?.filename,
      );
    } else {
      logger.d('share localFile');
      showShareActionSheet(
        context,
        isLocal: true,
        filePath: vState.imagePathList[vState.currentItemIndex],
        gid: vState.gid,
        ser: ser,
      );
    }
  }

  void tapSave(BuildContext context) {
    final ser = vState.currentItemIndex + 1;
    if (vState.loadFrom == LoadFrom.gallery) {
      logger.d('save networkFile ser');
      final GalleryImage? p = vState.imageMap?[ser];
      logger.d('p:\n${p?.toJson()}');
      showSaveActionSheet(
        context,
        imageUrl: p?.imageUrl,
        origImageUrl: p?.originImageUrl,
        filePath: p?.filePath,
        tempPath: p?.tempPath,
        cacheKey: p?.cacheKey,
        originalCacheKey: p?.getCacheKey(p.originImageUrl ?? ''),
        gid: vState.gid,
        ser: ser,
        filename: p?.filename,
      );
    } else {
      logger.d('save localFile');
      showSaveActionSheet(
        context,
        isLocal: true,
        filePath: vState.imagePathList[vState.currentItemIndex],
        gid: vState.gid,
        ser: ser,
      );
    }
  }

  Future tapAutoRead(BuildContext context, {bool setInv = true}) async {
    // logger.d('tap autoRead');

    if (!vState.autoRead) {
      await _setAutoReadInv(context, setInv: setInv);
      update([idAutoReadIcon]);
      _startAutoRead();
    } else {
      cancelAutoRead();
    }
  }

  Future<void> longTapAutoRead(BuildContext context) async {
    await _setAutoReadInv(context);
    _startAutoRead();
  }

  Future<void> _setAutoReadInv(
    BuildContext context, {
    bool setInv = true,
  }) async {
    final initIndex = EHConst.invList.indexWhere(
      (int element) => element == _ehSettingService.turnPageInv,
    );
    final int? inv = setInv
        ? await _showAutoReadInvPicker(
            context,
            EHConst.invList,
            initIndex: initIndex,
          )
        : _ehSettingService.turnPageInv;

    if (inv != null) {
      _ehSettingService.turnPageInv = inv;
      vState.autoRead = !vState.autoRead;
    }
  }

  /// Starts auto reading every [interval] milliseconds, restarting a running
  /// timer so the new interval applies at once.
  void startAutoReadWithInterval(int interval) {
    _ehSettingService.turnPageInv = interval;
    autoNextTimer?.cancel();
    vState.autoRead = true;
    update([idAutoReadIcon]);
    _startAutoRead();
  }

  Future<void> pickAutoReadInterval(BuildContext context) async {
    final initIndex = EHConst.invList.indexWhere(
      (int element) => element == _ehSettingService.turnPageInv,
    );
    final inv = await _showAutoReadInvPicker(
      context,
      EHConst.invList,
      initIndex: initIndex < 0 ? null : initIndex,
    );
    if (inv != null) {
      startAutoReadWithInterval(inv);
    }
  }

  Future<int?> _showAutoReadInvPicker(
    BuildContext context,
    List<int> invList, {
    int? initIndex,
  }) async {
    int selIndex = initIndex ?? 0;

    final scrollController = FixedExtentScrollController(initialItem: selIndex);

    final List<Widget> favPickerList = List<Widget>.from(
      invList.map(
        (int e) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [Text('${e / 1000}')],
        ),
      ),
    ).toList();

    return showCupertinoDialog<int>(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext context) {
        return EhAlertDialog(
          title: const Text('Auto page interval'),
          content: Container(
            child: Column(
              children: <Widget>[
                SizedBox(
                  height: 150,
                  child: CupertinoPicker(
                    scrollController: scrollController,
                    itemExtent: 30,
                    onSelectedItemChanged: (int index) {
                      selIndex = index;
                    },
                    children: favPickerList,
                  ),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            CupertinoDialogAction(
              child: Text(L10n.of(context).cancel),
              onPressed: () {
                Get.back();
              },
            ),
            CupertinoDialogAction(
              child: Text(L10n.of(context).ok),
              onPressed: () {
                // 返回数据
                Get.back(result: invList[selIndex]);
              },
            ),
          ],
        );
      },
    );
  }

  void cancelAutoRead() {
    WakelockPlus.disable();
    vState.autoRead = false;
    vState.lastAutoNextSer = null;
    autoNextTimer?.cancel();
    update([idAutoReadIcon]);
  }

  final debNextPage = Debouncing(duration: const Duration(seconds: 1));

  void _startAutoRead() {
    WakelockPlus.enable();
    final duration = Duration(milliseconds: _ehSettingService.turnPageInv);
    autoNextTimer = Timer.periodic(duration, (timer) {
      _autoTunToPage();
    });
  }

  Future<void> onLoadCompleted(int ser) async {
    _hit509Sers.remove(ser);
    _completedLoadSers.add(ser);
    vState.loadCompleMap[ser] = true;
    markPriorityPageSettled(ser);
    vState.recordPresentedPage();
    await Future.delayed(const Duration(milliseconds: 100));

    if (!_isPriorityDisposed &&
        vState.autoRead &&
        !(autoNextTimer?.isActive ?? false)) {
      _startAutoRead();
    }
  }

  /// 竖屏阅读下页码变化的监听
  void handItemPositionsChange(Iterable<ItemPosition> positions) {
    _continuousPositionTimer?.cancel();
    if (isClosed || vState.viewMode != ViewMode.topToBottom) return;
    final visible = positions
        .where((item) => item.itemLeadingEdge < 1 && item.itemTrailingEdge > 0)
        .toList();
    int min;
    int max;
    if (visible.isNotEmpty) {
      // Determine the first visible item by finding the item with the
      // smallest trailing edge that is greater than 0.  i.e. the first
      // item whose trailing edge in visible in the viewport.
      min = visible
          .where((ItemPosition position) => position.itemTrailingEdge > 0)
          .reduce(
            (ItemPosition min, ItemPosition position) =>
                position.itemTrailingEdge < min.itemTrailingEdge
                ? position
                : min,
          )
          .index;
      // Determine the last visible item by finding the item with the
      // greatest leading edge that is less than 1.  i.e. the last
      // item whose leading edge in visible in the viewport.
      max = visible
          .where((ItemPosition position) => position.itemLeadingEdge < 1)
          .reduce(
            (ItemPosition max, ItemPosition position) =>
                position.itemLeadingEdge > max.itemLeadingEdge ? position : max,
          )
          .index;

      vState.tempIndex = (min + max) ~/ 2;
      // logger.d('max $max  min $min tempIndex ${vState.tempIndex}');

      vState.minImageIndex = min;
      vState.maxImageIndex = max;

      if (_galleryPriorityInitialized &&
          !_priorityGateReleased &&
          _prioritySers.isNotEmpty) {
        final bool anyPriorityVisible = _prioritySers.any((int ser) {
          final int idx = ser - 1;
          return idx >= min && idx <= max;
        });
        if (!anyPriorityVisible) {
          _activatePriorityWindow(
            anchorIndex: vState.tempIndex,
            schedulePrecache: false,
          );
        }
      }

      // logger.d('${positions.elementAt(index).itemLeadingEdge} ');
      if (vState.tempIndex != vState.currentItemIndex &&
          vState.conditionItemIndex) {
        // logger.d('${vState.tempIndex} ${vState.currentItemIndex}');
        _continuousPositionTimer = Timer(const Duration(milliseconds: 200), () {
          if (isClosed ||
              vState.viewMode != ViewMode.topToBottom ||
              !vState.conditionItemIndex) {
            return;
          }
          vState.currentItemIndex = vState.tempIndex;
          vState.sliderValue = vState.currentItemIndex / 1.0;
          update([idViewTopBar, idViewPageSlider]);
          notifyTranslateVisibleGroup(jump: false);
          if (_galleryPriorityInitialized) {
            _activatePriorityWindow(schedulePrecache: true);
          }
          if (vState.syncThumbList) {
            thumbScrollTo();
          }
        });
      }
    }
    // logger.i('First Item: ${min ?? ''}\nLast Item: ${max ?? ''}');
  }

  void handThumbPositionsChange(Iterable<ItemPosition> positions) {
    if (isClosed) return;
    final visible = positions
        .where((item) => item.itemLeadingEdge < 1 && item.itemTrailingEdge > 0)
        .toList();
    int? min;
    int? max;
    if (visible.isNotEmpty) {
      min = visible
          .where((ItemPosition position) => position.itemTrailingEdge > 0)
          .reduce(
            (ItemPosition min, ItemPosition position) =>
                position.itemTrailingEdge < min.itemTrailingEdge
                ? position
                : min,
          )
          .index;
      max = visible
          .where((ItemPosition position) => position.itemLeadingEdge < 1)
          .reduce(
            (ItemPosition max, ItemPosition position) =>
                position.itemLeadingEdge > max.itemLeadingEdge ? position : max,
          )
          .index;

      final centIndex = (min + max) ~/ 2;
      if (vState.centThumbIndex != centIndex) {
        vState.minThumbIndex = min;
        vState.maxThumbIndex = max;
        vState.centThumbIndex = centIndex;
      }
    }
  }

  final thrThumbScrollTo = Throttling(
    duration: const Duration(milliseconds: 200),
  );

  void thumbScrollTo({int? index}) {
    if (!isClosed && thumbSidebarScrollController.isAttached) {
      // Keep the page one row below the top, so the previous one shows.
      final target = math.max(0, (index ?? vState.currentItemIndex) - 1);
      thrThumbScrollTo.throttle(() {
        if (isClosed || !thumbSidebarScrollController.isAttached) return;
        thumbSidebarScrollController.scrollTo(
          index: target,
          duration: const Duration(milliseconds: 300),
          curve: Curves.ease,
        );
      });
    }
    if (isClosed || !thumbScrollController.isAttached) return;
    final indexRange = vState.maxThumbIndex - vState.minThumbIndex;
    final toIndex = index ?? vState.currentItemIndex;
    if (toIndex < vState.fileCount - indexRange - 1) {
      thrThumbScrollTo.throttle(() {
        if (isClosed || !thumbScrollController.isAttached) return;
        thumbScrollController.scrollTo(
          index: toIndex,
          duration: const Duration(milliseconds: 300),
          curve: Curves.ease,
        );
      });
    }
  }

  Future<void> _autoTunToPage() async {
    if (vState.pageIndex >= vState.pageCount - 1) {
      return;
    }

    if (vState.autoRead) {
      if (vState.viewMode == ViewMode.topToBottom &&
          itemScrollController.isAttached) {
        logger.d('t2d minImageIndex:${vState.minImageIndex + 1}');
        final minIndex = vState.minImageIndex;
        final minImageSer = minIndex + 1;
        if (!(vState.loadCompleMap[minImageSer] ?? false)) {
          autoNextTimer?.cancel();
        }

        vState.lastAutoNextSer = minImageSer + 1;
        if (!(vState.loadCompleMap[vState.lastAutoNextSer] ?? false)) {
          autoNextTimer?.cancel();
        }

        if (vState.loadCompleMap[minImageSer] ?? false) {
          changePage(minIndex + 1);
        }
      } else {
        changePage(vState.pageIndex + 1);
      }
    }
  }

  Future<void> _autoTunToPage_Old() async {
    if (vState.pageIndex >= vState.pageCount - 1) {
      return;
    }

    if (vState.autoRead) {
      if (vState.viewMode == ViewMode.topToBottom &&
          itemScrollController.isAttached) {
        logger.d('trd minImageIndex:${vState.minImageIndex + 1}');
        final _minIndex = vState.minImageIndex;
        final _minImageSer = _minIndex + 1;
        if (!(vState.loadCompleMap[_minImageSer] ?? false)) {
          autoNextTimer?.cancel();
        }

        vState.lastAutoNextSer = _minImageSer + 1;
        if (!(vState.loadCompleMap[vState.lastAutoNextSer] ?? false)) {
          autoNextTimer?.cancel();
        }

        if (vState.loadCompleMap[_minImageSer] ?? false) {
          // itemScrollController.scrollTo(
          //   index: _minIndex + 1,
          //   duration: const Duration(milliseconds: 200),
          //   curve: Curves.ease,
          // );
          changePage(_minIndex + 1);
        }
      } else {
        logger.d('horizontal next page ${vState.pageIndex + 1}');

        if (vState.columnMode == ViewColumnMode.single) {
          // 下一张图片的加载完成标志 如果没有完成 取消翻页定时器
          vState.lastAutoNextSer = vState.currentItemIndex + 2;

          logger.d(
            'cur ${vState.loadCompleMap[vState.currentItemIndex]}  '
            'nex ${vState.loadCompleMap[vState.currentItemIndex + 1]}',
          );

          if (!(vState.loadCompleMap[vState.lastAutoNextSer] ?? false)) {
            autoNextTimer?.cancel();
          }
          // 翻页
          pageControllerCallBack(
            () {
              if (pageController.positions.isNotEmpty) {
                pageController.nextPage(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOut,
                );
              }
            },
            () {
              if (extendedPageController.positions.isNotEmpty) {
                extendedPageController.nextPage(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOut,
                );
              }
            },
            onPreviewPageController: () {
              if (preloadPageController.positions.isNotEmpty) {
                preloadPageController.nextPage(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOut,
                );
              }
            },
          );
        } else {
          // 双页阅读
          logger.d('双页阅读 自动翻页');
          final int serLeftNext = vState.serFirst + 2;
          if (vState.fileCount > serLeftNext) {
            if (serLeftNext > 0 &&
                !(vState.loadCompleMap[serLeftNext] ?? false)) {
              autoNextTimer?.cancel();
            }
            final rigthNextComple =
                vState.loadCompleMap[serLeftNext + 1] ?? false;
            if (!rigthNextComple) {
              autoNextTimer?.cancel();
            }
          }

          final int serLeftCur = vState.serFirst;
          if ((vState.loadCompleMap[serLeftCur] ?? false) &&
              (vState.loadCompleMap[serLeftCur + 1] ?? false)) {
            // 翻页
            pageControllerCallBack(
              () {
                if (pageController.positions.isNotEmpty) {
                  pageController.nextPage(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOut,
                  );
                }
              },
              () {
                if (extendedPageController.positions.isNotEmpty) {
                  extendedPageController.nextPage(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOut,
                  );
                }
              },
              onPreviewPageController: () {
                if (preloadPageController.positions.isNotEmpty) {
                  preloadPageController.nextPage(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOut,
                  );
                }
              },
            );
          }
        }
      }

      // if (vState.columnMode != ViewColumnMode.single) {
      //   vState.lastAutoNextSer = vState.serStart;
      // }
    }
  }

  static Timer? debounceTimer;

  // 防抖函数
  void vvDebounce(
    Function? doSomething, {
    required String id,
    Duration durationTime = const Duration(milliseconds: 200),
  }) {
    if (debounceTimer?.isActive ?? false) {
      logger.t('timer.cancel');
      debounceTimer?.cancel();
    }

    debounceTimer = Timer(durationTime, () {
      loggerTime.v('func.call');
      doSomething?.call();
      debounceTimer = null;
    });
  }

  Future<void> handOnViewModeChanged(ViewMode val) async {
    _continuousPositionTimer?.cancel();
    final itemIndex = vState.currentItemIndex;
    _renderedColumnMode = vState.columnMode;
    resetPageController();
    final generation = _paginationGeneration;
    // The const page widget can survive its parent's rebuild. Rebind its
    // controller and refresh the thumbnail direction even on a re-selection.
    update([
      idImagePageView,
      idSlidePage,
      idThumbnailListView,
      idViewBottomBar,
      idIconBar,
      idViewTopBar,
    ]);
    notifyTranslateVisibleGroup(jump: false);
    if (_galleryPriorityInitialized && vState.loadFrom == LoadFrom.gallery) {
      _activatePriorityWindow(schedulePrecache: true);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isClosed || generation != _paginationGeneration) return;
      vState.currentItemIndex = itemIndex;
      changePage(vState.pageIndex, animate: false);
      notifyTranslateVisibleGroup(jump: false);
    });
  }

  void switchSyncThumb() {
    vState.syncThumbList = !vState.syncThumbList;
    if (vState.syncThumbList) {
      thumbScrollTo();
    }
    update([idThumbnailListView]);
  }

  final Map<String, bool> _loadExtendedImageRectComplets = {};

  void handOnLoadCompletExtendedImageRect({required String url}) {
    Future.delayed(const Duration(milliseconds: 50)).then((_) {
      if (!(_loadExtendedImageRectComplets[url] ?? false)) {
        logger.d('onLoadComplet $url');

        _loadExtendedImageRectComplets[url] = true;
        update([idThumbnailListView]);
      }
    });
  }

  void pageControllerCallBack(
    Function onPageController,
    Function onExtendedPageController, {
    Function? onPreviewPageController,
  }) {
    switch (pageViewType) {
      case PageViewType.photoView:
        onPageController.call();
        break;
      case PageViewType.preloadPageView:
        onPreviewPageController?.call();
        break;
      default:
        onExtendedPageController.call();
    }
  }

  void scaleUp() {}

  void scaleDown() {}

  void scaleReset() {}

  Future<void> downloadImage({
    required int ser,
    required String url,
    bool reset = false,
    onError(e)?,
  }) async {
    logger.d('downloadImage $url');
    final savePath = path.join(Global.tempPath, 'ViewTemp', vState.gid, '$ser');

    try {
      await ehDownload(
        savePath: savePath,
        url: url,
        progressCallback: (int count, int total) {
          final process = count / total;
          // loggerSimple.d('ViewTemp download file, $ser $process');
          // _galleryPageController.uptImageProcess(ser, process);
          _galleryPageController?.uptImageBySer(
            ser: ser,
            imageCallback: (image) {
              return image.copyWith(downloadProcess: process.oN);
            },
          );
          update(['${idProcess}_$ser']);
        },
        onDownloadComplete: () {
          _galleryPageController?.uptImageBySer(
            ser: ser,
            imageCallback: (image) => image.copyWith(
              tempPath: savePath.oN,
              completeCache: true.oN,
              changeSource: false.oN,
            ),
          );
        },
      );
    } catch (e) {
      onError?.call(e);
      // logger.e('$e');
      // logger.e('${e.runtimeType}');
      // _galleryPageController.uptImageBySer(
      //     ser: ser, imageCallback: (image) => image.copyWith(errorInfo: '$e'));
      // update(['${idProcess}_$ser']);
    }
  }
}
