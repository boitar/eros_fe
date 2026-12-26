import 'dart:async';
import 'dart:ui';

import 'package:eros_fe/annual_report/data/reading_session_tracker.dart';
import 'package:eros_fe/common/controller/recent_reading_store.dart';
import 'package:path/path.dart' as path;

import 'package:archive_async/archive_async.dart';
import 'package:collection/collection.dart';
import 'package:eros_fe/adaptive/adaptive_environment.dart';
import 'package:dio/dio.dart';
import 'package:eros_fe/common/controller/gallerycache_controller.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_controller.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_state.dart';
import 'package:eros_fe/store/db/entity/gallery_image_task.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '../common.dart';
import '../reader_pagination.dart';
import '../view/view_page.dart';
import 'view_controller.dart';

class ViewExtState {
  /// 初始化操作
  ViewExtState({
    ViewRepository? repository,
    RecentReadingStore? readingStore,
    ReadingSessionTracker? sessionTracker,
  })  : _recentReadingStore = readingStore ?? RecentReadingStore.instance,
        _injectedSessionTracker = sessionTracker {
    // 设置加载类型
    // 优先使用显式注入的仓库；退出动画期间全局 Get.arguments 会被清空，
    // 依赖它会让复活的控制器拿到空状态。
    final ViewRepository? vr =
        repository ??
        (Get.arguments is ViewRepository
            ? Get.arguments as ViewRepository
            : null);
    if (vr != null) {
      logger.t('vr.loadType ${vr.loadType}, index: ${vr.index}');
      loadFrom = vr.loadType;
      readingSourcePath = vr.sourcePath;

      switch (loadFrom) {
        case LoadFrom.download:
          if (vr.files != null) {
            imagePathList = vr.files!;
            gid = vr.gid;
          }
          break;
        case LoadFrom.gallery:
          galleryPageController = Get.find<GalleryPageController>(
            tag: vr.galleryControllerTag ?? pageCtrlTag,
          );
          gid = galleryPageController?.gState.gid;
          break;
        case LoadFrom.archiver:
          logger.d('LoadFrom.archiver');
          gid = vr.gid;
          asyncArchiveFiles.addAll(vr.asyncArchives!);
      }

      currentItemIndex = vr.index;
    }

    _positionWorkers.add(ever(_currentItemIndex, (val) => saveLastIndex()));
    _positionWorkers.add(
      debounce(
        _currentItemIndex,
        (callback) => saveLastIndex(saveToStore: true),
        time: 3.seconds,
      ),
    );
  }

  final List<Worker> _positionWorkers = [];
  final RecentReadingStore _recentReadingStore;
  final ReadingSessionTracker? _injectedSessionTracker;
  ReadingSessionTracker? _sessionTracker;

  ReadingSessionTracker? get sessionTracker => _sessionTracker;

  void _ensureSessionTracker(String currentGid) {
    if (_sessionTracker != null) {
      return;
    }
    if (_injectedSessionTracker != null) {
      _sessionTracker = _injectedSessionTracker;
      return;
    }
    if (currentGid.isEmpty) {
      return;
    }
    _sessionTracker = ReadingSessionTracker(
      gid: currentGid,
      initialTotalPages: fileCount,
    );
  }

  /// 结算并异步提交当前阅读会话段（切后台暂停或退出阅读器时调用）。
  void flushReadingSession({bool finalize = false}) {
    _sessionTracker?.flush(finalize: finalize);
  }

  void dispose() {
    _readingDisposed = true;
    flushReadingSession(finalize: true);
    for (final worker in _positionWorkers) {
      worker.dispose();
    }
  }

  GalleryPageController? galleryPageController;

  GalleryPageState? get pageState => galleryPageController?.gState;

  final EhSettingService ehSettingService = Get.find();
  final GalleryCacheController _galleryCacheController = Get.find();

  final CancelToken getMoreCancelToken = CancelToken();

  Map<int, GalleryImage>? get imageMap => pageState?.imageMap;
  RxList<GalleryImage>? get images => pageState?.images;

  LoadFrom loadFrom = LoadFrom.gallery;

  String? gid;

  String? realDirPath;

  /// 当前的index
  final _currentItemIndex = 0.obs;
  int get currentItemIndex => _currentItemIndex.value;
  set currentItemIndex(int val) {
    if (_currentItemIndex.value != val || _readingTicket == null) {
      _readingTicket = null;
      _currentItemIndex.value = val;
      _prepareReadingTicket();
    }
    recordPresentedPage();
  }

  String? readingSourcePath;
  int? _lastPresentedIndex;
  bool _readingDisposed = false;
  ReadingEventTicket? _readingTicket;

  String? get _readingId {
    if (gid?.isNotEmpty == true) return 'gid:$gid';
    final locator = readingSourcePath ?? imagePathList.firstOrNull;
    return locator == null ? null : '${loadFrom.name}:$locator';
  }

  void _prepareReadingTicket() {
    final id = _readingId;
    if (id != null) _readingTicket = _recentReadingStore.ticket(id);
  }

  /// Called only for a decoded current page, not prefetched neighbors. Index
  /// zero is a valid first page, even when the reader never turns a page.
  void recordPresentedPage() {
    if (_readingDisposed ||
        !(loadCompleMap[currentItemIndex + 1] ?? false) ||
        _lastPresentedIndex == currentItemIndex)
      return;
    final currentGid = gid;
    if (currentGid != null && currentGid.isNotEmpty) {
      _ensureSessionTracker(currentGid);
      _sessionTracker?.onPagePresented(
        currentItemIndex,
        totalPages: fileCount,
      );
    }
    final locator = readingSourcePath ?? imagePathList.firstOrNull;
    if ((currentGid == null || currentGid.isEmpty) && locator == null) return;
    final id = currentGid != null && currentGid.isNotEmpty
        ? 'gid:$currentGid'
        : '${loadFrom.name}:$locator';
    final store = _recentReadingStore;
    final ticket = _readingTicket;
    if (ticket == null) return;
    final provider =
        pageState?.galleryProvider ??
        _galleryCacheController.getGalleryProviderCache(currentGid);
    _lastPresentedIndex = currentItemIndex;
    final entry = RecentReadingEntry(
      id: id,
      gid: currentGid,
      index: currentItemIndex,
      time: DateTime.now().millisecondsSinceEpoch,
      source: loadFrom.name,
      sourcePath:
          readingSourcePath ??
          (imagePathList.isEmpty ? null : path.dirname(imagePathList.first)),
      title:
          provider?.japaneseTitle ??
          provider?.englishTitle ??
          (locator == null ? null : path.basename(locator)),
      cover: provider?.imgUrl,
      url: provider?.url,
      token: provider?.token,
      total: fileCount,
    );
    // Image load callbacks can run during build. A microtask defers the store
    // notification without relying on another frame being scheduled.
    scheduleMicrotask(() {
      if (!_readingDisposed) store.record(ticket, entry);
    });
  }

  void saveLastIndex({bool saveToStore = false}) {
    if (loadFrom == LoadFrom.gallery) {
      if (pageState != null &&
          pageState?.galleryProvider?.gid != null &&
          conditionItemIndex) {
        pageState!.lastIndex = currentItemIndex;
        _galleryCacheController.setIndex(
          pageState!.galleryProvider?.gid ?? '0',
          currentItemIndex,
          saveToStore: saveToStore,
        );
      }
    } else {
      if (gid != null) {
        _galleryCacheController.setIndex(
          gid ?? '',
          currentItemIndex,
          saveToStore: saveToStore,
        );
      }
    }
  }

  /// 单页双页模式
  ViewColumnMode get columnMode => viewMode == ViewMode.topToBottom
      ? ViewColumnMode.single
      : ehSettingService.resolveReaderColumnMode(
          canUseDoublePage: canUseDoublePage,
        );

  set columnMode(ViewColumnMode val) {
    ehSettingService.setManualReaderColumnMode(val);
  }

  Size? viewportSize;
  bool? viewportAllowsDoublePage;
  bool bookFolded = false;
  ReaderSurfacePreference surfacePreference = ReaderSurfacePreference.automatic;

  bool get canUseDoublePage {
    if (viewportAllowsDoublePage != null) {
      return viewportAllowsDoublePage!;
    }
    final size = viewportSize;
    if (size != null) {
      return size.width >= AdaptiveEnvironmentSnapshot.minimumPaneWidth * 2 &&
          size.width >= size.height * 0.9;
    }
    final context = Get.context;
    if (context != null) {
      final adaptive = AdaptiveEnvironment.maybeOf(context);
      if (adaptive != null) {
        return adaptive.canUseReaderDoublePage;
      }
      final mediaSize = MediaQuery.sizeOf(context);
      return mediaSize.width >=
              AdaptiveEnvironmentSnapshot.minimumPaneWidth * 2 &&
          mediaSize.width >= mediaSize.height * 0.9;
    }
    return false;
  }

  /// pageView下实际的index
  ReaderPagination get pagination =>
      ReaderPagination(mode: columnMode, imageCount: fileCount);

  int get pageIndex => pagination.pageForImage(currentItemIndex);

  /// pageView下实际能翻页的总数
  int get pageCount => pagination.pageCount;

  double sliderValue = 0.0;

  /// imagePathList
  List<String> imagePathList = <String>[];

  int get fileCount {
    if (loadFrom == LoadFrom.download) {
      return imagePathList.length;
    } else if (loadFrom == LoadFrom.gallery) {
      return int.parse(pageState?.galleryProvider?.filecount ?? '0');
    } else {
      return asyncArchiveFiles.length;
    }
  }

  final List<AsyncArchiveFile> asyncArchiveFiles = [];

  final Map<int, int> errCountMap = {};

  int retryCount = 3;

  List<double> doubleTapScales = <double>[1.0, 2.0, 3.0];

  /// Per-image zoom relative to the fitted scale. The map belongs to this
  /// reader session, so pagination remaps can recreate image widgets without
  /// losing the user's zoom choice.
  final Map<int, double> readerZoomRatios = <int, double>{};

  /// 显示页面间隔
  RxBool get _showPageInterval => ehSettingService.showPageInterval;

  bool get showPageInterval => _showPageInterval.value;

  set showPageInterval(bool val) => _showPageInterval.value = val;

  /// 显示Bar
  bool showBar = false;

  /// 底栏高度
  double bottomBarHeight = -1;

  /// 底栏偏移
  double get bottomBarOffset {
    if (showBar) {
      return 0;
    } else {
      return -bottomBarHeight;
    }
  }

  /// 顶栏偏移
  double get topBarOffset {
    final paddingTop = Get.context!.mediaQueryPadding.top;

    final double offsetTopHide = kTopBarHeight + paddingTop;
    if (showBar) {
      return 0;
    } else {
      return -offsetTopHide - 10;
    }
  }

  bool autoRead = false;
  Map<int, bool> loadCompleMap = <int, bool>{};
  int? lastAutoNextSer;
  int serFirst = 0;

  /// 阅读模式
  Rx<ViewMode> get _viewMode => ehSettingService.viewMode;
  ViewMode get viewMode => _viewMode.value;
  set viewMode(ViewMode val) => _viewMode.value = val;

  bool fade = true;
  bool needRebuild = false;

  bool conditionItemIndex = true;
  int tempIndex = 0;

  // 显示底栏缩略图
  bool showThumbList = true;
  int centThumbIndex = 0;
  int minThumbIndex = 0;
  int maxThumbIndex = 0;

  // 同步滚动底栏缩略图
  bool syncThumbList = true;

  List<GalleryImageTask> imageTasks = <GalleryImageTask>[];
  String? dirPath;

  Map<int, Size> imageSizeMap = {};

  Timer? speedTimer;
  double tempPos = 0.0;
  double lastOffset = 0.0;
  final speedList = <double>[];

  int minImageIndex = 0;
  int maxImageIndex = 0;

  bool get isScrolling {
    final first = speedList.firstOrNull ?? 0.00;
    return speedList.any((element) => element != first);
  }

  Map<String, AsyncArchive> asyncArchiveMap = {};
  Map<String, AsyncInputStream> asyncInputStreamMap = {};
}
