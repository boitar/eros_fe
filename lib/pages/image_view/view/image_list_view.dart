import 'dart:math' as math;

import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/route/full_screen_back_gesture.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:photo_view/photo_view.dart';
import 'package:scroll_to_index/scroll_to_index.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../controller/view_controller.dart';
import '../controller/view_state.dart';
import 'reader_continuous_viewport.dart';
import 'reader_image_gesture.dart';
import 'view_image.dart';

class ImageListView extends StatefulWidget {
  const ImageListView({super.key});

  static double? _scaleHeightForWidth({
    required double? width,
    required double? height,
    required double contentWidth,
  }) {
    if (width == null ||
        height == null ||
        width <= 0 ||
        height <= 0 ||
        !width.isFinite ||
        !height.isFinite) {
      return null;
    }
    final double scaled = height * (contentWidth / width);
    if (!scaled.isFinite || scaled <= 0) {
      return null;
    }
    return scaled;
  }

  /// 根据已缓存图片尺寸、大图元数据或缩略图尺寸估算竖屏容器高度。
  @visibleForTesting
  static double? estimateItemHeight(
    int itemSer,
    ViewExtState vState,
    double contentWidth,
  ) {
    if (contentWidth <= 0 || !contentWidth.isFinite) {
      return null;
    }

    GalleryImage? curImage;
    // 从已下载进入阅读的情况 imageMap 会未初始化
    try {
      curImage = vState.imageMap?[itemSer];
      if (curImage?.hide ?? false) {
        return 150.0;
      }
    } catch (_) {}

    // 如果存在缓存的图片尺寸信息
    final Size? imageSize = vState.imageSizeMap[itemSer];
    final double? cachedHeight = _scaleHeightForWidth(
      width: imageSize?.width,
      height: imageSize?.height,
      contentWidth: contentWidth,
    );
    if (cachedHeight != null) {
      return cachedHeight;
    }

    if (curImage == null) {
      return null;
    }

    // 不存在则根据大图进行计算
    final double? largeHeight = _scaleHeightForWidth(
      width: curImage.imageWidth,
      height: curImage.imageHeight,
      contentWidth: contentWidth,
    );
    if (largeHeight != null) {
      return largeHeight;
    }

    // 根据缩略图进行计算
    return _scaleHeightForWidth(
      width: curImage.thumbWidth,
      height: curImage.thumbHeight,
      contentWidth: contentWidth,
    );
  }

  @override
  State<ImageListView> createState() => _ImageListViewState();
}

class _ImageListViewState extends State<ImageListView>
    with SingleTickerProviderStateMixin {
  static const double _kDoubleTapZoomScale = 2.0;

  final ViewExtController controller = Get.find();
  final PhotoViewController _photoController = PhotoViewController();
  final Set<int> _downPointers = <int>{};
  late final AnimationController _doubleTapAnimController;
  CurvedAnimation? _doubleTapCurve;
  Animation<double>? _doubleTapScaleAnimation;
  Animation<Offset>? _doubleTapPositionAnimation;
  double _doubleTapTargetScale = 1.0;
  Offset _doubleTapLocalPosition = Offset.zero;
  Size _viewportSize = Size.zero;

  late Offset downPosition;

  @override
  void initState() {
    super.initState();
    controller.attachVerticalPhotoController(_photoController);
    _doubleTapAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )
      ..addListener(_handleDoubleTapAnimationTick)
      ..addStatusListener(_handleDoubleTapAnimationStatus);
  }

  void _cancelDoubleTapAnimation() {
    if (_doubleTapAnimController.isAnimating) {
      _doubleTapAnimController.stop();
    }
    _doubleTapCurve?.dispose();
    _doubleTapCurve = null;
    _doubleTapScaleAnimation = null;
    _doubleTapPositionAnimation = null;
  }

  @override
  void dispose() {
    _cancelDoubleTapAnimation();
    _downPointers.clear();
    _doubleTapAnimController
      ..removeListener(_handleDoubleTapAnimationTick)
      ..removeStatusListener(_handleDoubleTapAnimationStatus)
      ..dispose();
    controller.detachVerticalPhotoController(_photoController);
    _photoController.dispose();
    super.dispose();
  }

  void _handleDoubleTapAnimationTick() {
    if (!mounted) {
      return;
    }
    final Animation<double>? scaleAnim = _doubleTapScaleAnimation;
    final Animation<Offset>? posAnim = _doubleTapPositionAnimation;
    if (scaleAnim == null || posAnim == null) {
      return;
    }
    _photoController.updateMultiple(
      scale: scaleAnim.value,
      position: posAnim.value,
    );
  }

  void _handleDoubleTapAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _doubleTapTargetScale <= 1.01) {
      controller.photoViewScaleStateController.setInvisibly(
        PhotoViewScaleState.initial,
      );
    }
  }

  void _handlePointerDown(PointerDownEvent event) {
    _cancelDoubleTapAnimation();
    _downPointers.add(event.pointer);
    if (_downPointers.length == 1) {
      _doubleTapLocalPosition = event.localPosition;
    }
  }

  void _handlePointerEnd(PointerEvent event) {
    _downPointers.remove(event.pointer);
  }

  PhotoViewScaleState _handleDoubleTapScaleStateCycle(
    PhotoViewScaleState actual,
  ) {
    _handleDoubleTap();
    return actual;
  }

  void _handleDoubleTap() {
    _cancelDoubleTapAnimation();
    final double currentScale = _photoController.scale ?? 1.0;
    final Offset currentPosition = _photoController.position;
    final bool zoomOut = currentScale > 1.01;
    final double targetScale = zoomOut ? 1.0 : _kDoubleTapZoomScale;

    Offset targetPosition = Offset.zero;
    if (!zoomOut && _viewportSize.width > 0 && _viewportSize.height > 0) {
      final double factor = targetScale - 1.0;
      final double maxDx = _viewportSize.width * factor / 2.0;
      final double maxDy = _viewportSize.height * factor / 2.0;
      final double rawDx =
          (_viewportSize.width / 2.0 - _doubleTapLocalPosition.dx) * factor;
      final double rawDy =
          (_viewportSize.height / 2.0 - _doubleTapLocalPosition.dy) * factor;
      targetPosition = Offset(
        rawDx.clamp(-maxDx, maxDx),
        rawDy.clamp(-maxDy, maxDy),
      );
    }

    _doubleTapTargetScale = targetScale;
    final CurvedAnimation curved = CurvedAnimation(
      parent: _doubleTapAnimController,
      curve: Curves.easeOutCubic,
    );
    _doubleTapCurve = curved;
    _doubleTapScaleAnimation = Tween<double>(
      begin: currentScale,
      end: targetScale,
    ).animate(curved);
    _doubleTapPositionAnimation = Tween<Offset>(
      begin: currentPosition,
      end: targetPosition,
    ).animate(curved);
    _doubleTapAnimController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final vState = controller.vState;
    return LayoutBuilder(
      builder: (context, constraints) {
        final padding = MediaQuery.paddingOf(context);
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final height = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : MediaQuery.sizeOf(context).height;
        _viewportSize = Size(width, height);
        final contentWidth = math.max(1.0, width - padding.horizontal);

        final listView = ReaderContinuousViewport(
          positions: controller.itemPositionsListener,
          itemScrollController: controller.itemScrollController,
          trailingSpacing: vState.showPageInterval ? 8 : 0,
          reflowKey: (contentWidth, padding),
          builder: (context, offsetController) =>
              ScrollablePositionedList.builder(
            physics: const ReaderPhotoViewScrollPhysics(),
            initialScrollIndex: vState.currentItemIndex,
            minCacheExtent: 0.0,
            padding: EdgeInsets.fromLTRB(
              padding.left,
              padding.top,
              padding.right,
              padding.bottom,
            ),
            itemScrollController: controller.itemScrollController,
            scrollOffsetController: offsetController,
            itemPositionsListener: controller.itemPositionsListener,
            itemCount: vState.fileCount,
            itemBuilder: itemBuilder(contentWidth),
          ),
        );
        final imageListView = Container(
          color: CupertinoTheme.of(context).scaffoldBackgroundColor,
          child: listView,
        );

        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _handlePointerDown,
          onPointerUp: _handlePointerEnd,
          onPointerCancel: _handlePointerEnd,
          onPointerPanZoomStart: (_) => _cancelDoubleTapAnimation(),
          onPointerSignal: (PointerSignalEvent event) {
            if (event is PointerScrollEvent &&
                HardwareKeyboard.instance.isControlPressed) {
              _cancelDoubleTapAnimation();
            }
          },
          child: ReaderPhotoViewScroll(
            controller: _photoController,
            minScale: 1,
            maxScale: 3,
            child: PhotoViewGestureDetectorScope(
              axis: Axis.horizontal,
              child: ClipRect(
                child: PhotoView.customChild(
                  controller: _photoController,
                  scaleStateController:
                      controller.photoViewScaleStateController,
                  initialScale: PhotoViewComputedScale.contained * 1.0,
                  minScale: PhotoViewComputedScale.contained * 1.0,
                  maxScale: PhotoViewComputedScale.contained * 3.0,
                  scaleStateCycle: _handleDoubleTapScaleStateCycle,
                  child: FullScreenBackGestureParticipant(
                    enabled: () =>
                        controller.enableSlideOutPage &&
                        controller.vState.viewMode == ViewMode.topToBottom &&
                        !controller.isVerticalReaderZoomed,
                    child: imageListView,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // 计算图片容器高度
  double? calcHeight(
    int itemSer,
    ViewExtState vState,
    double contentWidth,
  ) =>
      ImageListView.estimateItemHeight(itemSer, vState, contentWidth);

  Widget Function(BuildContext context, int index) itemBuilder(
    double contentWidth,
  ) {
    return (BuildContext context, int index) {
      final int itemSer = index + 1;

      // return Padding(
      //   padding: const EdgeInsets.symmetric(vertical: 100),
      //   child: Text(
      //     '$itemSer',
      //     style: TextStyle(color: Colors.white),
      //   ),
      // );

      return ConstrainedBox(
        key: ValueKey(itemSer),
        constraints: BoxConstraints(
          minWidth: contentWidth,
        ),
        child: GetBuilder<ViewExtController>(
            id: '$idImageListView$itemSer',
            builder: (logic) {
              loggerSimple.t('builder itemBuilder $itemSer');

              final vState = logic.vState;

              // 计算容器高度
              double? height = calcHeight(itemSer, vState, contentWidth);

              if (height != null) {
                height += vState.showPageInterval ? 8 : 0;
              }

              loggerSimple.t('builder itemBuilder $itemSer $height');

              final viewImage = ViewImage(
                imageSer: itemSer,
                enableDoubleTap: false,
                mode: ExtendedImageMode.none,
              );

              return ReaderPhotoViewScroll(
                controller: _photoController,
                minScale: 1,
                maxScale: 3,
                child: Container(
                  padding:
                      EdgeInsets.only(bottom: vState.showPageInterval ? 8 : 0),
                  height: height ?? context.mediaQueryShortestSide,
                  child: viewImage,
                ),
              );
            }),
      );
    };
  }

  double? calcHeight2(int itemSer, ViewExtState vState) =>
      ImageListView.estimateItemHeight(itemSer, vState, context.width);

  Widget Function(BuildContext context, int index) itemBuilder2() {
    return (BuildContext context, int index) {
      final int itemSer = index + 1;

      return AutoScrollTag(
        key: ValueKey(index),
        controller: controller.autoScrollController,
        index: index,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: context.width,
          ),
          child: GetBuilder<ViewExtController>(
              id: '$idImageListView$itemSer',
              builder: (logic) {
                final vState = logic.vState;
                double? height = calcHeight2(itemSer, vState);

                if (height != null) {
                  height += vState.showPageInterval ? 8 : 0;
                }

                return Container(
                  padding:
                      EdgeInsets.only(bottom: vState.showPageInterval ? 8 : 0),
                  height: height,
                  child: ViewImage(
                    imageSer: itemSer,
                    enableDoubleTap: false,
                    mode: ExtendedImageMode.none,
                  ),
                );
              }),
        ),
      );
    };
  }
}
