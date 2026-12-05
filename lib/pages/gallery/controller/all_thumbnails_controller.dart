import 'package:dio/dio.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/widget/jump_sheets.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:get/get.dart';

import 'gallery_page_controller.dart';
import 'gallery_page_state.dart';

/// Optional navigation arguments when opening [AllThumbnailsPage].
class AllThumbnailsRouteArgs {
  const AllThumbnailsRouteArgs({this.continueAfterSer = 0});

  /// Last preview thumbnail serial already shown on the gallery detail page
  /// when opening via bottom pull-up. Zero or negative starts from the top.
  final int continueAfterSer;
}

/// Computes the scroll offset that places the row containing the first
/// thumbnail after [continueAfterSer] right at the top of the grid viewport.
///
/// Uses integer floor division so column-count differences between the detail
/// preview grid and the all-thumbnails grid never skip unseen thumbnails.
double computeContinueThumbnailsOffset({
  required List<GalleryImage> images,
  required int continueAfterSer,
  required int crossAxisCount,
  required double mainAxisStride,
  required double maxScrollExtent,
}) {
  if (continueAfterSer <= 0 ||
      images.isEmpty ||
      crossAxisCount <= 0 ||
      !mainAxisStride.isFinite ||
      mainAxisStride <= 0 ||
      !maxScrollExtent.isFinite ||
      maxScrollExtent <= 0) {
    return 0.0;
  }

  final firstUnshownIndex = images.indexWhere(
    (GalleryImage img) => img.ser > continueAfterSer,
  );
  if (firstUnshownIndex <= 0) {
    return 0.0;
  }

  final targetRow = firstUnshownIndex ~/ crossAxisCount;
  final rawOffset = targetRow * mainAxisStride;
  return rawOffset.clamp(0.0, maxScrollExtent).toDouble();
}

class AllThumbnailsPageController extends GetxController
    with StateMixin<(List<GalleryImage>, List<GalleryImage>)> {
  AllThumbnailsPageController({
    String? galleryTag,
    this.continueAfterSer = 0,
  }) : galleryTag = galleryTag ?? pageCtrlTag;

  final String galleryTag;
  final int continueAfterSer;
  late GalleryPageController _pageController;
  GalleryPageState get _pageState => _pageController.gState;

  List<GalleryImage> get _images => _pageState.imagesFromMap;

  String get fileCount => _pageState.galleryProvider?.filecount ?? '0';

  String get gid => _pageState.gid;

  EhSettingService get _ehSettingService => Get.find();

  CancelToken moreGalleryImageCancelToken = CancelToken();

  int get currPage => _pageState.currentImagePage;

  final GlobalKey globalKey = GlobalKey();
  final ScrollController scrollController =
      ScrollController(keepScrollOffset: true);

  bool isLoadingNext = false;
  bool isLoadingPrevious = false;
  bool isLoadFinsh = false;

  @override
  void onClose() {
    super.onClose();
    scrollController.dispose();
    moreGalleryImageCancelToken.cancel();
  }

  @override
  void onInit() {
    super.onInit();

    _pageController = Get.find(tag: galleryTag);

    _pageState.currentImagePage = 0;

    change(([], _images), status: RxStatus.success());

    if (continueAfterSer > 0) {
      WidgetsBinding.instance.addPostFrameCallback((Duration callback) {
        logger.t('addPostFrameCallback be invoke');
        _autoJumpTo();
      });
    }
  }

  Future<void> _autoJumpTo() async {
    if (isClosed ||
        continueAfterSer <= 0 ||
        _ehSettingService.horizontalThumbnails ||
        _ehSettingService.hideGalleryThumbnails) {
      return;
    }

    if (scrollController.positions.length != 1) {
      return;
    }
    final position = scrollController.position;
    if (!position.hasContentDimensions || position.maxScrollExtent <= 0) {
      return;
    }

    if (state?.$1.isNotEmpty ?? false) {
      return;
    }
    final images = state?.$2 ?? _images;

    final itemContext = globalKey.currentContext;
    if (itemContext == null || !itemContext.mounted) {
      return;
    }
    final renderGrid =
        itemContext.findAncestorRenderObjectOfType<RenderSliverGrid>();
    if (renderGrid == null || renderGrid.geometry == null) {
      return;
    }
    final layout = renderGrid.gridDelegate.getLayout(renderGrid.constraints);
    if (layout is! SliverGridRegularTileLayout) {
      return;
    }

    final offset = computeContinueThumbnailsOffset(
      images: images,
      continueAfterSer: continueAfterSer,
      crossAxisCount: layout.crossAxisCount,
      mainAxisStride: layout.mainAxisStride,
      maxScrollExtent: position.maxScrollExtent,
    );
    if (offset > 0) {
      scrollController.jumpTo(offset);
    }

    logger.d(
      'continueAfterSer:$continueAfterSer '
      'crossAxisCount:${layout.crossAxisCount} '
      'stride:${layout.mainAxisStride} offset:$offset',
    );
  }

  void scrollToTop() {
    scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.ease,
    );
  }

  // 获取下一页预览图
  Future<void> fetchThumbnailsNext() async {
    if (isLoadingNext) {
      return;
    }
    //
    logger.t('获取更多预览 ${_pageState.galleryProvider?.url}');
    // 增加延时 避免build期间进行 setState
    await Future<void>.delayed(const Duration(milliseconds: 100));

    isLoadingNext = true;
    // update();

    final List<GalleryImage> _nextGalleryImageList = await getGalleryImageList(
      _pageState.galleryProvider?.url ?? '',
      page: _pageState.currentImagePage + 1,
      cancelToken: moreGalleryImageCancelToken,
      refresh: _pageState.isRefresh,
    );

    _pageController.addAllImages(_nextGalleryImageList);
    isLoadingNext = false;
    _pageState.currentImagePage += 1;
    change(([], _images), status: RxStatus.success());
  }

  // 获取预览图fromPage
  Future<void> fetchThumbnailsFromPage(int fromPage) async {
    if (isLoadingNext) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));

    change(([], _images), status: RxStatus.loading());

    final List<GalleryImage> _galleryImageList = await getGalleryImageList(
      _pageState.galleryProvider?.url ?? '',
      page: fromPage - 1,
      cancelToken: moreGalleryImageCancelToken,
      refresh: _pageState.isRefresh,
    );

    _pageState.images.clear();
    _pageController.addAllImages(_galleryImageList);
    _pageState.currentImagePage = fromPage - 1;

    update(['trailing']);
    change(([], _images), status: RxStatus.success());
  }

  // 获取上一页预览图
  Future<void> fetchPreviewsPrevious() async {
    if (isLoadingPrevious) {
      return;
    }
    //
    logger.t('获取上一页预览 ${_pageState.galleryProvider?.url}');
    // 增加延时 避免build期间进行 setState
    await Future<void>.delayed(const Duration(milliseconds: 100));

    isLoadingPrevious = true;
    // update();

    final List<GalleryImage> _previousGalleryImageList =
        await getGalleryImageList(
      _pageState.galleryProvider?.url ?? '',
      page: _pageState.currentImagePage - 1,
      cancelToken: moreGalleryImageCancelToken,
      refresh: _pageState.isRefresh,
    );

    logger.d('_previousGalleryImageList ${_previousGalleryImageList.length}');

    _pageController.addAllImages(_previousGalleryImageList);

    isLoadingPrevious = false;
    _pageState.currentImagePage -= 1;
    // change(
    //     Tuple2([
    //       ...state?.item1 ?? <GalleryImage>[],
    //       ..._previousGalleryImageList,
    //     ], _images),
    //     status: RxStatus.success());

    change(([], _images), status: RxStatus.success());
  }

  // 没有更多预览
  Future<void> fetchFinish() async {
    if (isLoadFinsh) {
      return;
    }
    // 增加延时 避免build期间进行 setState
    await Future<void>.delayed(const Duration(milliseconds: 100));
    isLoadFinsh = true;
    change(([], _images), status: RxStatus.success());
  }

  // 判断是否显示跳页按钮
  bool get canShowJumpDialog =>
      _pageState.filecount > _pageState.firstPageImage.length;

  // 显示跳页面板
  Future<int?> showJumpDialog(BuildContext context) async {
    final perPage = _pageState.firstPageImage.length;
    final maxPage = perPage <= 0
        ? 1
        : ((_pageState.filecount + perPage - 1) ~/ perPage).clamp(1, 1 << 20);
    final current = currPage.clamp(1, maxPage);
    final l10n = L10n.of(context);
    final result = await showPageJumpSheet(
      context,
      title: l10n.sp_thumbs_jump,
      subtitle: l10n.sp_thumbs_per_page(maxPage, perPage),
      current: current,
      max: maxPage,
      // Dragging the slider is the main gesture here; tap the number to type.
      autofocus: false,
    );
    return switch (result) {
      null => null,
      PageJumpTarget(:final page) => page,
      PageJumpNav(:final action) => switch (action) {
          JumpNavAction.first => 1,
          JumpNavAction.prev => (current - 1).clamp(1, maxPage),
          JumpNavAction.next => (current + 1).clamp(1, maxPage),
          JumpNavAction.last => maxPage,
        },
    };
  }
}
