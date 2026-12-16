import 'dart:math';

import 'package:eros_fe/index.dart';
import 'package:eros_fe/pages/image_view/view/view_page.dart';
import 'package:eros_fe/widget/preload_photo_view_gallery.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';
import 'package:preload_page_view/preload_page_view.dart';

import '../common.dart';
import '../controller/view_controller.dart';
import 'reader_gesture_page_view.dart';
import 'reader_image_gesture.dart';
import 'reader_slide_out.dart';
import 'view_image.dart';

class ImagePageView extends StatefulWidget {
  const ImagePageView({super.key, this.reverse = false});
  final bool reverse;

  @override
  State<ImagePageView> createState() => _ImagePageViewState();
}

class _ImagePageViewState extends State<ImagePageView>
    implements ReaderSlideHost {
  final GlobalKey<ExtendedImageSlidePageState> _slidePageKey =
      GlobalKey<ExtendedImageSlidePageState>();
  final ReaderSlideTracker _slideTracker = ReaderSlideTracker();
  final Set<int> _downPointers = <int>{};
  final Set<VoidCallback> _bridgeAbortCallbacks = <VoidCallback>{};
  bool _globalPointerRouteAttached = false;
  bool _multiTouchCancelledLatch = false;
  int? _lastPaginationGeneration;
  ViewColumnMode? _lastColumnMode;
  bool? _lastBookFolded;

  ViewExtController get controller => Get.find();
  bool get reverse => widget.reverse;

  @override
  ReaderSlideTracker get tracker => _slideTracker;

  @override
  int get activePointerCount => _downPointers.length;

  @override
  bool get isSlideAnimatingOrActive {
    final ExtendedImageSlidePageState? state = _slidePageKey.currentState;
    return state != null &&
        (state.isSliding || state.backAnimationController.isAnimating);
  }

  @override
  bool get isSlideSequenceCancelled => _multiTouchCancelledLatch;

  @override
  void registerAbortCallback(VoidCallback onAbort) {
    _bridgeAbortCallbacks.add(onAbort);
  }

  @override
  void unregisterAbortCallback(VoidCallback onAbort) {
    _bridgeAbortCallbacks.remove(onAbort);
  }

  void _attachGlobalPointerRoute() {
    if (_globalPointerRouteAttached) {
      return;
    }
    _globalPointerRouteAttached = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(
      _handleGlobalPointerEvent,
    );
  }

  void _detachGlobalPointerRoute() {
    if (!_globalPointerRouteAttached) {
      return;
    }
    _globalPointerRouteAttached = false;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(
      _handleGlobalPointerEvent,
    );
  }

  void _maybeDetachGlobalPointerRoute() {
    final ExtendedImageSlidePageState? state = _slidePageKey.currentState;
    final bool sliding = state != null && state.isSliding;
    if (_downPointers.isEmpty && !_multiTouchCancelledLatch && !sliding) {
      _detachGlobalPointerRoute();
    }
  }

  void _abortBridges() {
    for (final VoidCallback onAbort
        in List<VoidCallback>.of(_bridgeAbortCallbacks)) {
      onAbort();
    }
  }

  @override
  void cancelActiveSlide({bool fromDispose = false}) {
    _abortBridges();
    final ExtendedImageSlidePageState? slideState = _slidePageKey.currentState;
    if (slideState == null ||
        !slideState.mounted ||
        !slideState.isSliding ||
        slideState.backAnimationController.isAnimating) {
      _slideTracker.reset();
      return;
    }
    _slideTracker.markCancelled();
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        final ExtendedImageSlidePageState? current =
            _slidePageKey.currentState;
        if (current != null &&
            current.mounted &&
            current.isSliding &&
            !current.backAnimationController.isAnimating) {
          _slideTracker.markCancelled();
          current.endSlide(ScaleEndDetails());
        }
      });
      return;
    }
    slideState.endSlide(ScaleEndDetails());
  }

  void _handleLocalPointerDown(PointerDownEvent event) {
    _attachGlobalPointerRoute();
    _downPointers.add(event.pointer);
    if (_downPointers.length > 1) {
      _multiTouchCancelledLatch = true;
      final ExtendedImageSlidePageState? slideState =
          _slidePageKey.currentState;
      if (slideState != null &&
          slideState.isSliding &&
          !slideState.backAnimationController.isAnimating) {
        _slideTracker.markCancelled();
      }
      _abortBridges();
    }
  }

  void _handleLocalPointerCancel(PointerCancelEvent event) {
    final ExtendedImageSlidePageState? slideState = _slidePageKey.currentState;
    if (slideState != null &&
        slideState.isSliding &&
        !slideState.backAnimationController.isAnimating) {
      _slideTracker.markCancelled();
    }
    _abortBridges();
  }

  void _handleGlobalPointerEvent(PointerEvent event) {
    if (event is PointerDownEvent) {
      _downPointers.add(event.pointer);
      if (_downPointers.length > 1) {
        _multiTouchCancelledLatch = true;
        _abortBridges();
        final ExtendedImageSlidePageState? slideState =
            _slidePageKey.currentState;
        if (slideState != null &&
            slideState.isSliding &&
            !slideState.backAnimationController.isAnimating) {
          _slideTracker.markCancelled();
          slideState.endSlide(ScaleEndDetails());
        }
      }
    } else if (event is PointerCancelEvent) {
      _downPointers.remove(event.pointer);
      if (_downPointers.isEmpty) {
        _multiTouchCancelledLatch = false;
      }
      _abortBridges();
      final ExtendedImageSlidePageState? slideState =
          _slidePageKey.currentState;
      if (slideState != null &&
          slideState.isSliding &&
          !slideState.backAnimationController.isAnimating) {
        _slideTracker.markCancelled();
        slideState.endSlide(ScaleEndDetails());
      }
      _maybeDetachGlobalPointerRoute();
    } else if (event is PointerUpEvent) {
      _downPointers.remove(event.pointer);
      if (_downPointers.isEmpty) {
        _multiTouchCancelledLatch = false;
      }
      _maybeDetachGlobalPointerRoute();
    }
  }

  @override
  void dispose() {
    _detachGlobalPointerRoute();
    _bridgeAbortCallbacks.clear();
    _downPointers.clear();
    _multiTouchCancelledLatch = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final imageView = GetBuilder<ViewExtController>(
      id: idSlidePage,
      builder: (logic) {
        logger.d('logic.pageViewType ${logic.pageViewType}');
        final int generation = logic.paginationGeneration;
        final ViewColumnMode columnMode = logic.vState.columnMode;
        final bool bookFolded = logic.vState.bookFolded;
        if (_lastPaginationGeneration != null &&
            (_lastPaginationGeneration != generation ||
                _lastColumnMode != columnMode ||
                _lastBookFolded != bookFolded)) {
          cancelActiveSlide(fromDispose: true);
        }
        _lastPaginationGeneration = generation;
        _lastColumnMode = columnMode;
        _lastBookFolded = bookFolded;

        return KeyedSubtree(
          key: ValueKey(generation),
          child: columnMode != ViewColumnMode.single
              ? _buildDoubleView(logic, context)
              : _buildSingleView(logic, context),
        );
      },
    );

    // return imageView;

    // 上下滑动手势 返回
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handleLocalPointerDown,
      onPointerCancel: _handleLocalPointerCancel,
      child: ExtendedImageSlidePage(
        key: _slidePageKey,
        slideAxis: SlideAxis.vertical,
        slideType: SlideType.wholePage,
        resetPageDuration: const Duration(milliseconds: 300),
        slideEndHandler: (
          Offset offset, {
          ExtendedImageSlidePageState? state,
          ScaleEndDetails? details,
        }) {
          if (state != null && state.backAnimationController.isAnimating) {
            return false;
          }
          if (!controller.enableSlideOutPage) {
            _slideTracker.reset();
            return false;
          }
          if (_multiTouchCancelledLatch ||
              _downPointers.length > 1 ||
              (details != null && details.pointerCount > 0)) {
            _slideTracker.markCancelled();
          }
          return readerSlideEndHandler(
            offset,
            state: state,
            details: details,
            tracker: _slideTracker,
          );
        },
        slidePageBackgroundHandler: (Offset offset, Size pageSize) {
          double opacity = 0.0;
          opacity = offset.distance /
              (Offset(pageSize.width, pageSize.height).distance / 2.0);
          return CupertinoColors.systemBackground.darkColor
              .withOpacity(min(1.0, max(1.0 - opacity, 0.0)));
        },
        onSlidingPage: (ExtendedImageSlidePageState state) {
          if (!state.isSliding || state.backAnimationController.isAnimating) {
            _slideTracker.reset();
          } else {
            _attachGlobalPointerRoute();
            _slideTracker.record(
              state.offset,
              state.widget.slideAxis,
              isSliding: true,
            );
          }
          if (controller.vState.showBar) {
            controller.vState.showBar = !state.isSliding;
            controller.update([idViewBar]);
          }
          if (!state.isSliding) {
            _maybeDetachGlobalPointerRoute();
          }
        },
        child: ReaderSlideTrackerScope(
          tracker: _slideTracker,
          host: this,
          child: imageView,
        ),
      ),
    );
  }

  /// 单页模式
  Widget _buildSingleView(ViewExtController logic, BuildContext context) {
    logger.d('单页模式 ${logic.pageViewType}');

    /// 单页模式
    switch (logic.pageViewType) {
      case PageViewType.photoView:

        /// PhotoView 的看图组件
        /// 存在的问题 子组件和 PhotoViewGallery 没有直接关联
        /// 双击放大图片（子组件的功能）后，PhotoViewGallery 左右滑动时会直接翻页
        /// 需要双指放大图片（PhotoViewGallery），左右滑动才会滑动图片本身
        return PhotoViewGallery.builder(
            backgroundDecoration:
                const BoxDecoration(color: Colors.transparent),
            pageController: logic.pageController,
            itemCount: logic.vState.pageCount,
            onPageChanged: logic.pageChangedCallback,
            scrollDirection: Axis.horizontal,
            customSize: context.mediaQuery.size,
            scrollPhysics: const CustomScrollPhysics(),
            reverse: reverse,
            builder: (BuildContext context, int pageIndex) {
              return PhotoViewGalleryPageOptions.customChild(
                initialScale: PhotoViewComputedScale.contained,
                minScale: PhotoViewComputedScale.contained,
                maxScale: PhotoViewComputedScale.covered * 5,
                controller: logic.photoViewController,
                child: ReaderPhotoViewScroll(
                  controller: logic.photoViewController,
                  minScale: 1,
                  maxScale: 5,
                  child: ViewImage(imageSer: pageIndex + 1),
                ),
              );
            });
      case PageViewType.preloadPhotoView:

        /// PreloadPhotoView 的看图组件 有预加载功能
        return PreloadPhotoViewGallery.builder(
            backgroundDecoration:
                const BoxDecoration(color: Colors.transparent),
            pageController: logic.preloadPageController,
            itemCount: logic.vState.pageCount,
            onPageChanged: logic.pageChangedCallback,
            scrollDirection: Axis.horizontal,
            customSize: context.mediaQuery.size,
            scrollPhysics: const CustomScrollPhysics(),
            reverse: reverse,
            preloadPagesCount:
                max(0, logic.vState.ehSettingService.preloadImage.value),
            builder: (BuildContext context, int pageIndex) {
              return PhotoViewGalleryPageOptions.customChild(
                initialScale: PhotoViewComputedScale.contained,
                minScale: PhotoViewComputedScale.contained,
                maxScale: PhotoViewComputedScale.covered * 5,
                controller: logic.photoViewController,
                childSize: context.mediaQuery.size * 2,
                child: ReaderPhotoViewScroll(
                  controller: logic.photoViewController,
                  minScale: .5,
                  maxScale: 2.5,
                  child: ViewImage(
                    imageSer: pageIndex + 1,
                    mode: ExtendedImageMode.none,
                    // enableSlideOutPage: !GetPlatform.isAndroid,
                    enableSlideOutPage: logic.enableSlideOutPage,
                  ),
                ),
              );
            });
      case PageViewType.preloadPageView:

        /// 预渲染的PageView
        /// 可以无缝的进行翻页，可设置预载页范围
        /// 但是不能把图片缩得比原来小
        return PreloadPageView.builder(
          controller: logic.preloadPageController,
          physics: const CustomScrollPhysics(),
          reverse: reverse,
          itemCount: logic.vState.pageCount,
          scrollDirection: Axis.horizontal,
          preloadPagesCount:
              max(0, logic.vState.ehSettingService.preloadImage.value),
          onPageChanged: logic.pageChangedCallback,
          itemBuilder: (BuildContext context, int index) {
            logger.t('pageIndex $index ser ${index + 1}');

            return Obx(() {
              logic.vState.showPageInterval;
              return AnimatedContainer(
                duration: 200.milliseconds,
                padding: logic.vState.showPageInterval
                    ? const EdgeInsets.symmetric(horizontal: 2)
                    : null,
                child: ViewImage(
                  imageSer: index + 1,
                  mode: ExtendedImageMode.gesture,
                  // enableSlideOutPage: !GetPlatform.isAndroid,
                  enableSlideOutPage: logic.enableSlideOutPage,
                ),
              );
            });
          },
        );
      case PageViewType.extendedImageGesturePageView:

        /// ExtendedImageGesturePageView 的看图功能
        /// 20241031 测试
        return ReaderGesturePageView(
          controller: logic.extendedPageController,
          pageSpacing: logic.vState.showPageInterval ? 20 : 0,
          itemCount: logic.vState.pageCount,
          onPageChanged: logic.pageChangedCallback,
          physics: const CustomScrollPhysics(),
          reverse: reverse,
          itemBuilder: (BuildContext context, int index) {
            logger.t('pageIndex $index ser ${index + 1}');

            /// 单页
            return Obx(
              () => ViewImage(
                imageSer: index + 1,
                // enableDoubleTap: false,
                // initialScale:
                //     logic.vState.showPageInterval ? 1.000001 : 1.000001,
                // initialScale: GetPlatform.isAndroid ? 1.000001 : 1.0,
                mode: ExtendedImageMode.gesture,
                // enableSlideOutPage: !GetPlatform.isAndroid,
                enableSlideOutPage: logic.enableSlideOutPage,
              ),
            );
          },
        );
    }
  }

  /// 双页模式
  Widget _buildDoubleView(ViewExtController logic, BuildContext context) {
    if (logic.vState.bookFolded) {
      return PreloadPageView.builder(
        controller: logic.preloadPageController,
        physics: const CustomScrollPhysics(),
        reverse: reverse,
        itemCount: logic.vState.pageCount,
        onPageChanged: logic.pageChangedCallback,
        preloadPagesCount:
            max(0, logic.vState.ehSettingService.preloadImage.value ~/ 2),
        itemBuilder: (context, index) => DoublePageView(
          pageIndex: index,
          key: ValueKey('${logic.vState.columnMode}-$index'),
        ),
      );
    }
    switch (logic.pageViewType) {
      /// ExtendedImageGesturePageView 目前实现的双页模式问题较多，手势功能难搞
      /// 所以不使用 ExtendedImageGesturePageView
      /// 在 PageViewType.extendedImageGesturePageView 时
      /// 依然使用 PageViewType.preloadPageView 的方式
      /// 但是需要在控制器上增加判断 避免使用 extendedPageController 进行页码操作
      case PageViewType.extendedImageGesturePageView: // 兼容模式

      // return ExtendedImageGesturePageView.builder(
      //   controller: logic.extendedPageController,
      //   itemCount: logic.vState.pageCount,
      //   onPageChanged: logic.pageChangedCallback,
      //   scrollDirection: Axis.horizontal,
      //   physics: const CustomScrollPhysics(),
      //   reverse: reverse,
      //   itemBuilder: (BuildContext context, int pageIndex) {
      //     // 双页
      //     return DoublePageView(
      //       pageIndex: pageIndex,
      //       key: ValueKey(controller.vState.columnMode),
      //     );
      //   },
      // );

      case PageViewType.preloadPageView: // 非兼容模式
        logger.d('preloadPageView');
        Widget doubleView(int pageIndex) {
          return _DoublePhotoView(pageIndex: pageIndex);
        }

        //
        return PreloadPageView.builder(
          controller: logic.preloadPageController,
          physics: const CustomScrollPhysics(),
          reverse: reverse,
          itemCount: logic.vState.pageCount,
          scrollDirection: Axis.horizontal,
          preloadPagesCount:
              max(0, logic.vState.ehSettingService.preloadImage.value ~/ 2),
          onPageChanged: logic.pageChangedCallback,
          itemBuilder: (BuildContext context, int pageIndex) {
            return Obx(() {
              logic.vState.showPageInterval;
              return AnimatedContainer(
                duration: 200.milliseconds,
                padding: logic.vState.showPageInterval
                    ? const EdgeInsets.symmetric(horizontal: 2)
                    : null,
                child: doubleView(pageIndex),
              );
            });
          },
        );

      case PageViewType.preloadPhotoView: // 没有使用
        return PhotoViewGallery.builder(
          backgroundDecoration: const BoxDecoration(color: Colors.transparent),
          pageController: logic.pageController,
          itemCount: logic.vState.pageCount,
          onPageChanged: logic.pageChangedCallback,
          scrollDirection: Axis.horizontal,
          customSize: context.mediaQuery.size,
          scrollPhysics: const CustomScrollPhysics(),
          reverse: reverse,
          builder: (BuildContext context, int pageIndex) {
            // 双页
            return PhotoViewGalleryPageOptions.customChild(
              initialScale: PhotoViewComputedScale.contained,
              minScale: PhotoViewComputedScale.contained,
              maxScale: PhotoViewComputedScale.covered * 5,
              controller: logic.photoViewController,
              // scaleStateController: logic.photoViewScaleStateController,
              // disableGestures: true,
              child: ReaderVerticalSlideOutBridge(
                enabled: () =>
                    logic.enableSlideOutPage &&
                    (logic.photoViewController.scale ?? 1.0) <= 1.01,
                child: ReaderPhotoViewScroll(
                  controller: logic.photoViewController,
                  minScale: 1,
                  maxScale: 5,
                  child: DoublePageView(
                    pageIndex: pageIndex,
                    key: ValueKey(controller.vState.columnMode),
                  ),
                ),
              ),
            );
          },
        );

      case PageViewType.photoView: // 没有使用
        return PhotoViewGallery.builder(
          backgroundDecoration: const BoxDecoration(color: Colors.transparent),
          pageController: logic.pageController,
          itemCount: logic.vState.pageCount,
          onPageChanged: logic.pageChangedCallback,
          scrollDirection: Axis.horizontal,
          customSize: context.mediaQuery.size,
          scrollPhysics: const CustomScrollPhysics(),
          reverse: reverse,
          builder: (BuildContext context, int pageIndex) {
            // 双页
            return PhotoViewGalleryPageOptions.customChild(
              initialScale: PhotoViewComputedScale.contained,
              minScale: PhotoViewComputedScale.contained,
              maxScale: PhotoViewComputedScale.covered * 5,
              controller: logic.photoViewController,
              child: ReaderVerticalSlideOutBridge(
                enabled: () =>
                    logic.enableSlideOutPage &&
                    (logic.photoViewController.scale ?? 1.0) <= 1.01,
                child: ReaderPhotoViewScroll(
                  controller: logic.photoViewController,
                  minScale: 1,
                  maxScale: 5,
                  child: DoublePageView(
                    pageIndex: pageIndex,
                    key: ValueKey(controller.vState.columnMode),
                  ),
                ),
              ),
            );
          },
        );
    }
  }
}

/// Each preloaded spread owns its zoom controller; wheel events must address
/// the visible spread rather than a controller shared by offscreen pages.
class _DoublePhotoView extends StatefulWidget {
  const _DoublePhotoView({required this.pageIndex});

  final int pageIndex;

  @override
  State<_DoublePhotoView> createState() => _DoublePhotoViewState();
}

class _DoublePhotoViewState extends State<_DoublePhotoView> {
  final PhotoViewController _photoController = PhotoViewController();
  final ViewExtController _reader = Get.find();

  @override
  void dispose() {
    _photoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PhotoViewGestureDetectorScope(
        axis: Axis.horizontal,
        child: ClipRect(
          child: PhotoView.customChild(
            backgroundDecoration: const BoxDecoration(color: Colors.transparent),
            controller: _photoController,
            scaleStateController: _reader.photoViewScaleStateController,
            initialScale: PhotoViewComputedScale.contained,
            minScale: PhotoViewComputedScale.contained,
            maxScale: PhotoViewComputedScale.contained * 2,
            scaleStateCycle: listViewScaleStateCycle,
            child: ReaderHorizontalPageTurnBridge(
              enabled: () => (_photoController.scale ?? 1.0) <= 1.01,
              child: ReaderVerticalSlideOutBridge(
                enabled: () =>
                    _reader.enableSlideOutPage &&
                    (_photoController.scale ?? 1.0) <= 1.01,
                child: ReaderPhotoViewScroll(
                  controller: _photoController,
                  minScale: 1,
                  maxScale: 2,
                  child: DoublePageView(
                    pageIndex: widget.pageIndex,
                    key: ValueKey(_reader.vState.columnMode),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
