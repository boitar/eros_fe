import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/debug/offline_acceptance.dart';
import 'package:eros_fe/models/base/eh_models.dart';
import 'package:eros_fe/network/app_dio/pdio.dart';
import 'package:eros_fe/pages/image_view/controller/view_state.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:eros_fe/utils/utility.dart';
import 'package:eros_fe/utils/vibrate.dart';
import 'package:eros_fe/widget/image/extended_saf_image_privider.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../common.dart';
import '../controller/view_controller.dart';
import '../translate/reader_bubble_menu.dart';
import '../translate/translate_layer_painter.dart';
import 'reader_image_gesture.dart';
import 'view_widget.dart';

typedef DoubleClickAnimationListener = void Function();

class ViewImage extends StatefulWidget {
  const ViewImage({
    super.key,
    required this.imageSer,
    this.initialScale = 1.0,
    this.enableDoubleTap = true,
    this.mode = ExtendedImageMode.gesture,
    this.enableSlideOutPage = true,
    this.imageSizeChanged,
    @visibleForTesting this.networkImageProviderBuilder,
  });

  final int imageSer;
  final double initialScale;
  final bool enableDoubleTap;
  final ExtendedImageMode mode;
  final bool enableSlideOutPage;
  final ValueChanged<Size>? imageSizeChanged;
  @visibleForTesting
  final ImageProvider Function(GalleryImage image)? networkImageProviderBuilder;

  @override
  State<ViewImage> createState() => _ViewImageState();
}

class _ViewImageState extends State<ViewImage> with TickerProviderStateMixin {
  final ViewExtController controller = Get.find();
  final EhSettingService ehSettingService = Get.find();

  late AnimationController _doubleClickAnimationController;
  Animation<double>? _doubleClickAnimation;
  late DoubleClickAnimationListener _doubleClickAnimationListener;

  late AnimationController _fadeAnimationController;

  final ValueNotifier<double>? _acceptanceScale =
      offlineAcceptanceEnabled &&
          const bool.fromEnvironment('EROS_DUO_ACCEPTANCE')
      ? ValueNotifier(1)
      : null;
  double _acceptanceInitialScale = 1;
  double _gestureFittedScale = 1;
  GestureDetails? _latestGestureDetails;
  Size? _latestImagePixelSize;
  final GlobalKey _imageSurfaceKey = GlobalKey();
  final int _acceptanceInstance =
      offlineAcceptanceEnabled &&
          const bool.fromEnvironment('EROS_DUO_ACCEPTANCE')
      ? DateTime.now().microsecondsSinceEpoch
      : 0;
  double? _pendingAcceptanceScale;
  bool _acceptanceScaleScheduled = false;

  ViewExtState get vState => controller.vState;

  bool get checkPHashHide => ehSettingService.enablePHashCheck;

  bool get checkQRCodeHide => ehSettingService.enableQRCodeCheck;

  @override
  void initState() {
    if (_acceptanceScale != null) {
      logger.d(
        'OFFLINE_READER_IMAGE_INIT ser=${widget.imageSer};'
        'instance=$_acceptanceInstance',
      );
    }
    _doubleClickAnimationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _fadeAnimationController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: vState.fade ? 200 : 0),
    );
    vState.fade = true;

    if (vState.loadFrom == LoadFrom.gallery) {
      controller.initFuture(widget.imageSer);
    }

    if (vState.loadFrom == LoadFrom.archiver) {
      controller.initArchiveFuture(widget.imageSer);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      controller.vState.fade = true;
      controller.vState.needRebuild = false;
    });

    vState.doubleTapScales[0] = widget.initialScale;

    super.initState();
  }

  @override
  void dispose() {
    final acceptanceScale = _acceptanceScale;
    if (acceptanceScale != null) {
      logger.d(
        'OFFLINE_READER_IMAGE_DISPOSE ser=${widget.imageSer};'
        'instance=$_acceptanceInstance;scale=${acceptanceScale.value}',
      );
    }
    _doubleClickAnimationController.dispose();
    _fadeAnimationController.dispose();
    _acceptanceScale?.dispose();
    super.dispose();
  }

  void _recordAcceptanceScale(GestureDetails? details) {
    _pendingAcceptanceScale = details?.totalScale ?? 1;
    if (_acceptanceScaleScheduled) return;
    _acceptanceScaleScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _acceptanceScaleScheduled = false;
      if (mounted) {
        final scale = _pendingAcceptanceScale ?? 1;
        final acceptanceScale = _acceptanceScale;
        if (acceptanceScale != null && acceptanceScale.value != scale) {
          logger.d(
            'OFFLINE_READER_IMAGE_SCALE ser=${widget.imageSer};'
            'instance=$_acceptanceInstance;scale=$scale',
          );
          acceptanceScale.value = scale;
        }
      }
    });
  }

  void _recordReaderScale(GestureDetails? details) {
    _latestGestureDetails = details;
    final totalScale = details?.totalScale;
    if (totalScale != null) {
      controller.recordReaderZoom(
        imageSer: widget.imageSer,
        totalScale: totalScale,
        fittedScale: _gestureFittedScale,
      );
    }
    if (_acceptanceScale != null) {
      _recordAcceptanceScale(details);
    }
  }

  Offset? _normalizedPointFor(Offset globalPosition) {
    final box =
        _imageSurfaceKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || box.size.isEmpty) {
      return null;
    }
    final local = box.globalToLocal(globalPosition);
    final layoutRect = Offset.zero & box.size;
    final pixelSize = _latestImagePixelSize ?? vState.imageSizeMap[widget.imageSer];
    Rect destRect;
    if (pixelSize != null && !pixelSize.isEmpty) {
      destRect = getDestinationRect(
        rect: layoutRect,
        inputSize: pixelSize,
        fit: BoxFit.contain,
      );
      final gd = _latestGestureDetails;
      if (gd != null && gd.totalScale != null && gd.offset != null) {
        destRect = gd.calculateFinalDestinationRect(layoutRect, destRect);
        if (gd.slidePageOffset != null) {
          destRect = destRect.shift(gd.slidePageOffset!);
        }
      }
    } else {
      destRect = layoutRect;
    }
    if (destRect.isEmpty || !destRect.contains(local)) {
      return null;
    }
    return Offset(
      ((local.dx - destRect.left) / destRect.width).clamp(0.0, 1.0),
      ((local.dy - destRect.top) / destRect.height).clamp(0.0, 1.0),
    );
  }

  Future<void> _handleLongPressStart(
    LongPressStartDetails details, {
    required bool allowImageSheetFallback,
  }) async {
    final bridge = controller.translateBridge;
    if (bridge != null &&
        bridge.snapshot.enabled &&
        !bridge.peekOriginal.value) {
      final normalized = _normalizedPointFor(details.globalPosition);
      if (normalized != null) {
        final hit = bridge.controller.hitTest(widget.imageSer, normalized);
        if (hit != null) {
          vibrateUtil.medium();
          await showReaderBubbleMenu(
            context: context,
            bridge: bridge,
            hit: hit,
          );
          return;
        }
      }
    }

    if (!allowImageSheetFallback) {
      return;
    }
    logger.t('long press');
    vibrateUtil.medium();
    final GalleryImage? currentImage =
        vState.pageState?.imageMap[widget.imageSer];

    logger.d('_currentImage ${currentImage?.toJson()}');

    await showImageSheet(
      context,
      () => controller.reloadImage(
        widget.imageSer,
        changeSource: !controller.isImage509(widget.imageSer),
      ),
      imageUrl: currentImage?.imageUrl ?? '',
      filePath: currentImage?.filePath,
      tempPath: currentImage?.tempPath,
      cacheKey: currentImage?.cacheKey,
      originalCacheKey: currentImage?.getCacheKey(
        currentImage.originImageUrl ?? '',
      ),
      origImageUrl: currentImage?.originImageUrl,
      title: '${vState.pageState?.mainTitle} [${widget.imageSer}]',
      ser: widget.imageSer,
      gid: vState.pageState?.gid,
      filename: currentImage?.filename,
      isLocal:
          vState.loadFrom == LoadFrom.download ||
          vState.loadFrom == LoadFrom.archiver,
    );
  }

  InitGestureConfigHandler get _initGestureConfigHandler =>
      (ExtendedImageState state) {
        final Size size = MediaQuery.of(context).size;
        double fittedScale = widget.initialScale;

        final imageInfo = state.extendedImageInfo;
        final imageSize = imageInfo != null
            ? Size(
                imageInfo.image.width.toDouble(),
                imageInfo.image.height.toDouble(),
              )
            : vState.imageSizeMap[widget.imageSer];
        if (imageSize != null) {
          fittedScale =
              initScale(
                size: size,
                initialScale: widget.initialScale,
                imageSize: imageSize,
              ) ??
              fittedScale;
        }
        _gestureFittedScale = fittedScale;
        vState.doubleTapScales[0] = fittedScale;
        vState.doubleTapScales[1] = fittedScale * 2;
        final initialScale =
            (fittedScale * controller.readerZoomRatioFor(widget.imageSer))
                .clamp(fittedScale, 10.0)
                .toDouble();
        _acceptanceInitialScale = fittedScale;
        final acceptanceScale = _acceptanceScale;
        if (acceptanceScale != null && acceptanceScale.value != initialScale) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || acceptanceScale.value == initialScale) return;
            acceptanceScale.value = initialScale;
            logger.d(
              'OFFLINE_READER_IMAGE_CONFIGURED_SCALE ser=${widget.imageSer};'
              'instance=$_acceptanceInstance;scale=$initialScale',
            );
          });
        }
        return GestureConfig(
          inPageView: true,
          minScale: fittedScale,
          initialScale: initialScale,
          maxScale: 10.0,
          // animationMaxScale: max(initialScale, 5.0),
          animationMaxScale: 10.0,
          initialAlignment: InitialAlignment.center,
          cacheGesture: false,
          hitTestBehavior: HitTestBehavior.opaque,
          gestureDetailsIsChanged: _recordReaderScale,
        );
      };

  /// 双击事件
  DoubleTap get _onDoubleTap => (ExtendedImageGestureState state) {
    ///you can use define pointerDownPosition as you can,
    ///default value is double tap pointer down position.
    final Offset? pointerDownPosition = state.pointerDownPosition;
    final double begin = state.gestureDetails?.totalScale ?? 0.0;
    double end;

    //remove old
    _doubleClickAnimation?.removeListener(_doubleClickAnimationListener);

    //stop pre
    _doubleClickAnimationController.stop();

    //reset to use
    _doubleClickAnimationController.reset();

    // logger.d('begin[$begin]  doubleTapScales[1]${doubleTapScales[1]}');

    if ((begin - vState.doubleTapScales[0]).abs() < 0.0005) {
      end = vState.doubleTapScales[1];
    } else if ((begin - vState.doubleTapScales[1]).abs() < 0.0005 &&
        vState.doubleTapScales.length > 2) {
      end = vState.doubleTapScales[2];
    } else {
      end = vState.doubleTapScales[0];
    }

    // logger.d('to Scales $end');

    _doubleClickAnimationListener = () {
      state.handleDoubleTap(
        scale: _doubleClickAnimation?.value ?? 1.0,
        doubleTapPosition: pointerDownPosition,
      );
    };
    _doubleClickAnimation = _doubleClickAnimationController.drive(
      Tween<double>(
        begin: begin,
        end: end,
      ).chain(CurveTween(curve: Curves.easeInOutCubic)),
    );

    _doubleClickAnimation?.addListener(_doubleClickAnimationListener);

    _doubleClickAnimationController.forward();
  };

  @override
  Widget build(BuildContext context) {
    Widget image = () {
      logger.t('build image ${widget.imageSer}, loadFrom: ${vState.loadFrom}');
      switch (vState.loadFrom) {
        case LoadFrom.download:
          // 从已下载查看
          final path = vState.imagePathList[widget.imageSer - 1];
          final child = fileImage(path);
          return controller.translateBridge == null
              ? child
              : GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onLongPressStart: (details) => unawaited(
                    _handleLongPressStart(
                      details,
                      allowImageSheetFallback: false,
                    ),
                  ),
                  child: child,
                );
        case LoadFrom.gallery:
          // 从画廊页查看
          return getViewImage();
        case LoadFrom.archiver:
          final child = archiverImage();
          return controller.translateBridge == null
              ? child
              : GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onLongPressStart: (details) => unawaited(
                    _handleLongPressStart(
                      details,
                      allowImageSheetFallback: false,
                    ),
                  ),
                  child: child,
                );
      }
    }();

    image = KeyedSubtree(key: _imageSurfaceKey, child: image);

    final acceptanceScale = _acceptanceScale;
    if (acceptanceScale != null) {
      image = ValueListenableBuilder<double>(
        valueListenable: acceptanceScale,
        child: image,
        builder: (_, scale, child) => Semantics(
          container: true,
          explicitChildNodes: true,
          identifier: 'offline-duo-image-${widget.imageSer}',
          label:
              'ser=${widget.imageSer};scale=$scale;'
              'initial=$_acceptanceInitialScale;'
              'ratio=${controller.readerZoomRatioFor(widget.imageSer)};'
              'generation=${controller.paginationGeneration};'
              'instance=$_acceptanceInstance',
          image: true,
          child: child,
        ),
      );
    }

    // return _image();

    return Obx(() {
      return HeroMode(
        enabled: widget.imageSer == controller.vState.currentItemIndex + 1,
        child: image,
      );
    });
  }

  /// 本地图片文件 构建Widget
  Widget fileImage(
    String path, {
    int? reloadGeneration,
    int? paginationGeneration,
  }) {
    final Size size = MediaQuery.of(context).size;
    final int boundPaginationGen =
        paginationGeneration ?? controller.paginationGeneration;

    Widget? loadStateChanged(ExtendedImageState state) {
      final ImageInfo? imageInfo = state.extendedImageInfo;
      widget.imageSizeChanged?.call(
        Size(
          imageInfo?.image.width.toDouble() ?? 0.0,
          imageInfo?.image.height.toDouble() ?? 0.0,
        ),
      );
      if (state.extendedImageLoadState == LoadState.completed ||
          imageInfo != null) {
        // 加载完成 显示图片
        _latestImagePixelSize = Size(
          imageInfo!.image.width.toDouble(),
          imageInfo.image.height.toDouble(),
        );
        controller.setScale100(imageInfo, size);

        // 重新设置图片容器大小
        if (vState.imageSizeMap[widget.imageSer] == null) {
          vState.imageSizeMap[widget.imageSer] = Size(
            imageInfo.image.width.toDouble(),
            imageInfo.image.height.toDouble(),
          );
          Future.delayed(const Duration(milliseconds: 100)).then(
            (value) =>
                controller.update(['$idImageListView${widget.imageSer}']),
          );
        }

        controller.onLoadCompletedForGeneration(
          widget.imageSer,
          reloadGeneration: reloadGeneration,
          paginationGeneration: boundPaginationGen,
        );

        return controller.vState.viewMode != ViewMode.topToBottom
            ? Hero(
                tag: '${widget.imageSer}',
                child: readerCompletedImage(state),
                createRectTween: (Rect? begin, Rect? end) =>
                    MaterialRectCenterArcTween(begin: begin, end: end),
              )
            : readerCompletedImage(state);
      } else if (state.extendedImageLoadState == LoadState.loading) {
        // 显示加载中
        final ImageChunkEvent? loadingProgress = state.loadingProgress;
        final double? progress = loadingProgress?.expectedTotalBytes != null
            ? (loadingProgress?.cumulativeBytesLoaded ?? 0) /
                  (loadingProgress?.expectedTotalBytes ?? 1)
            : null;

        return ViewLoading(
          ser: widget.imageSer,
          // progress: progress,
          duration: vState.viewMode != ViewMode.topToBottom
              ? const Duration(milliseconds: 100)
              : null,
          debugLabel: '### Widget fileImage 加载图片文件',
          label: 'Loading image file ...',
        );
      }
      return null;
    }

    return ReaderTranslatePaintHost(
      ser: widget.imageSer,
      bridge: controller.translateBridge,
      builder: (context, afterPaintImage) => path.isContentUri
          ? ExtendedImage(
              image: ExtendedSafImageProvider(Uri.parse(path)),
              fit: BoxFit.contain,
              clearMemoryCacheWhenDispose: true,
              filterQuality: FilterQuality.medium,
              enableSlideOutPage: widget.enableSlideOutPage,
              mode: widget.mode,
              initGestureConfigHandler: _initGestureConfigHandler,
              onDoubleTap: widget.enableDoubleTap ? _onDoubleTap : null,
              loadStateChanged: loadStateChanged,
              afterPaintImage: afterPaintImage,
            )
          : ExtendedImage(
              image: ExtendedFileImageProvider(File(path)),
              fit: BoxFit.contain,
              clearMemoryCacheWhenDispose: true,
              filterQuality: FilterQuality.medium,
              enableSlideOutPage: widget.enableSlideOutPage,
              mode: widget.mode,
              initGestureConfigHandler: _initGestureConfigHandler,
              onDoubleTap: widget.enableDoubleTap ? _onDoubleTap : null,
              loadStateChanged: loadStateChanged,
              afterPaintImage: afterPaintImage,
            ),
    );
  }

  /// 归档页查看
  Widget archiverImage() {
    return FutureBuilder<File?>(
      future: controller.imageArchiveFutureMap[widget.imageSer],
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done) {
          if (snapshot.hasError || snapshot.data == null) {
            String errInfo = '';
            logger.e('${snapshot.error.runtimeType}');
            if (snapshot.error is EhError) {
              final EhError ehErr = snapshot.error as EhError;
              logger.e('$ehErr');
              errInfo = ehErr.type.toString();
              if (ehErr.type == EhErrorType.image509) {
                controller.markImage509(widget.imageSer);
                return ViewErr509(
                  ser: widget.imageSer,
                  onReload: () => controller.initArchiveFuture(widget.imageSer),
                );
              }
            } else if (snapshot.error is HttpException) {
              final HttpException e = snapshot.error as HttpException;
              if (e is BadRequestException && e.code == 429) {
                return ViewErr429(ser: widget.imageSer);
              } else {
                errInfo = e.message;
              }
            } else {
              logger.e(
                'other error: ${snapshot.error}\n${snapshot.stackTrace}',
              );
              errInfo = snapshot.error.toString();
            }

            if ((vState.errCountMap[widget.imageSer] ?? 0) <
                vState.retryCount) {
              Future.delayed(const Duration(milliseconds: 100))
                  .then((_) => controller.initArchiveFuture(widget.imageSer));
              vState.errCountMap.update(
                widget.imageSer,
                (int value) => value + 1,
                ifAbsent: () => 1,
              );

              logger.t('${vState.errCountMap}');
              logger.d(
                '${widget.imageSer} 重试 第 ${vState.errCountMap[widget.imageSer]} 次',
              );
            }
            if ((vState.errCountMap[widget.imageSer] ?? 0) >=
                vState.retryCount) {
              return ViewError(ser: widget.imageSer, errInfo: errInfo);
            } else {
              return ViewLoading(
                debugLabel: 'archiverImage 重试',
                ser: widget.imageSer,
                duration: vState.viewMode != ViewMode.topToBottom
                    ? const Duration(milliseconds: 50)
                    : null,
              );
            }
          }
          final File file = snapshot.data!;

          Widget image = fileImage(file.path);

          return image;
        } else {
          return ViewLoading(
            ser: widget.imageSer,
            duration: vState.viewMode != ViewMode.topToBottom
                ? const Duration(milliseconds: 50)
                : null,
          );
        }
      },
    );
  }

  /// 网络图片 （从画廊页查看）
  Widget getViewImage() {
    // 长按菜单（命中已译气泡走气泡菜单，其余走原图菜单）
    return GetBuilder<ViewExtController>(
      id: '$idImageListView${widget.imageSer}',
      builder: (logic) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPressStart: (details) => unawaited(
            _handleLongPressStart(details, allowImageSheetFallback: true),
          ),
          child: _buildViewImageWidgetProvider(),
        );
      },
    );
  }

  Widget _buildViewImageWidget() {
    final GalleryImage? imageFromState =
        vState.pageState?.imageMap[widget.imageSer];
    logger.t('imageFromState ${imageFromState?.toJson()}');

    if (imageFromState?.hide ?? false) {
      return ViewAD(ser: widget.imageSer);
    }

    if ((imageFromState?.completeCache ?? false) &&
        !(imageFromState?.changeSource ?? false)) {
      // 图片文件已下载 加载显示本地图片文件
      if (imageFromState?.tempPath?.isNotEmpty ?? false) {
        logger.t('${widget.imageSer} filePath 不为空，加载图片文件');
        return fileImage(imageFromState!.tempPath!);
      }

      if (imageFromState?.imageUrl != null &&
          (imageFromState?.downloadProcess == null)) {
        controller.downloadImage(
          ser: widget.imageSer,
          url: imageFromState!.imageUrl!,
          onError: (e) {
            _buildErr(e);
          },
        );

        return _buildDownloadImage(debugLable: 'FutureBuilder 外');
      }
    }

    logger.d('return FutureBuilder ser:${widget.imageSer}');
    return FutureBuilder<GalleryImage?>(
      future: controller.imageFutureMap[widget.imageSer],
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done) {
          if (snapshot.hasError || snapshot.data == null) {
            return _buildErr(snapshot.error);
          }
          final GalleryImage? imageData = snapshot.data;

          // 图片文件已下载 加载显示本地图片文件
          if (imageData?.filePath?.isNotEmpty ?? false) {
            logger.d('file... ${imageData?.filePath}');
            return fileImage(imageData!.filePath!);
          }

          if (imageData?.tempPath?.isNotEmpty ?? false) {
            logger.d('file... ${imageData?.tempPath}');
            return fileImage(imageData!.tempPath!);
          }

          if (imageData?.imageUrl != null) {
            logger.d('downloadImage...');

            controller.downloadImage(
              ser: widget.imageSer,
              url: imageData!.imageUrl!,
              reset: true,
            );
          }

          Widget image = _buildDownloadImage(debugLable: 'FutureBuilder内');

          return image;
        } else {
          return ViewLoading(
            debugLabel: 'FutureBuilder 加载画廊页数据',
            ser: widget.imageSer,
            duration: vState.viewMode != ViewMode.topToBottom
                ? const Duration(milliseconds: 200)
                : null,
          );
        }
      },
    );
  }

  Widget _buildViewImageWidgetProvider() {
    final GalleryImage? imageFromState =
        vState.pageState?.imageMap[widget.imageSer];
    logger.d(
      'ser: ${widget.imageSer}, imageFromState ${imageFromState?.toJson()}',
    );

    if (imageFromState?.hide ?? false) {
      return ViewAD(ser: widget.imageSer);
    }

    logger.t('return FutureBuilder ser:${widget.imageSer}');
    final Future<GalleryImage?>? currentFuture =
        controller.imageFutureMap[widget.imageSer];
    final int boundReloadGen =
        (currentFuture != null
            ? controller.reloadGenerationForFuture(currentFuture)
            : null) ??
        controller.reloadGenerationFor(widget.imageSer);
    final int boundPaginationGen = controller.paginationGeneration;

    return FutureBuilder<GalleryImage?>(
      future: currentFuture,
      builder: (context, snapshot) {
        logger.d(
          'FutureBuilder ser:${widget.imageSer}, snapshot.connectionState: ${snapshot.connectionState}',
        );
        switch (snapshot.connectionState) {
          case ConnectionState.none:
          case ConnectionState.active:
          case ConnectionState.waiting:
            logger.d(
              'FutureBuilder 加载画廊页数据 ser:${widget.imageSer}, snapshot.connectionState: ${snapshot.connectionState}',
            );
            return ViewLoading(
              debugLabel: 'FutureBuilder 加载画廊页数据',
              ser: widget.imageSer,
              duration: vState.viewMode != ViewMode.topToBottom
                  ? const Duration(milliseconds: 200)
                  : null,
            );
          case ConnectionState.done:
            if (snapshot.hasError || snapshot.data == null) {
              logger.e('${snapshot.error}\n${snapshot.stackTrace}');
              return _buildErr(
                snapshot.error,
                reloadGeneration: boundReloadGen,
                paginationGeneration: boundPaginationGen,
              );
            }
            final GalleryImage? imageData = snapshot.data;

            final GalleryImage? currentImageData =
                vState.pageState?.imageMap[widget.imageSer];

            logger.t(
              'currentImageData ${currentImageData?.toJson()}\n'
              'imageData        ${imageData?.toJson()}',
            );

            // 图片文件已下载 加载显示本地图片文件
            if (imageData?.filePath?.isNotEmpty ?? false) {
              logger.d('图片文件已下载 file... ${imageData?.filePath}');
              controller.vState.galleryPageController?.uptImageBySer(
                ser: widget.imageSer,
                imageCallback: (image) =>
                    image.copyWith(filePath: imageData?.filePath.oN),
              );
              return fileImage(
                imageData!.filePath!,
                reloadGeneration: boundReloadGen,
                paginationGeneration: boundPaginationGen,
              );
            }

            if (imageData?.tempPath?.isNotEmpty ?? false) {
              logger.t('tempPath file... ${imageData?.tempPath}');
              controller.vState.galleryPageController?.uptImageBySer(
                ser: widget.imageSer,
                imageCallback: (image) =>
                    image.copyWith(tempPath: imageData?.tempPath.oN),
              );
              return fileImage(
                imageData!.tempPath!,
                reloadGeneration: boundReloadGen,
                paginationGeneration: boundPaginationGen,
              );
            }

            // 常规情况 加载网络图片
            // 图片加载完成
            void onLoadCompleted(ExtendedImageState state) {
              if (!controller.isCallbackGenerationCurrent(
                widget.imageSer,
                reloadGeneration: boundReloadGen,
                paginationGeneration: boundPaginationGen,
              )) {
                return;
              }
              final ImageInfo? imageInfo = state.extendedImageInfo;
              _latestImagePixelSize = Size(
                imageInfo!.image.width.toDouble(),
                imageInfo.image.height.toDouble(),
              );
              controller.setScale100(imageInfo, context.mediaQuerySize);

              widget.imageSizeChanged?.call(
                Size(
                  imageInfo.image.width.toDouble(),
                  imageInfo.image.height.toDouble(),
                ),
              );

              if (imageData != null) {
                final GalleryImage? tmpImage = vState.imageMap?[imageData.ser];
                if (tmpImage != null && !(tmpImage.completeHeight ?? false)) {
                  vState.galleryPageController?.uptImageBySer(
                    ser: imageData.ser,
                    imageCallback: (image) =>
                        image.copyWith(completeHeight: true.oN),
                  );

                  logger.t('upt _tmpImage ${tmpImage.ser}');
                  Future.delayed(const Duration(milliseconds: 100)).then(
                    (value) => controller.update([
                      idSlidePage,
                      '$idImageListView${imageData.ser}',
                    ]),
                  );
                }
              }

              controller.onLoadCompletedForGeneration(
                widget.imageSer,
                reloadGeneration: boundReloadGen,
                paginationGeneration: boundPaginationGen,
              );
            }

            logger.t('ImageExtProvider, imageUrl: ${imageData?.imageUrl}');
            final ImageProvider resolvedProvider =
                (widget.networkImageProviderBuilder != null &&
                    imageData != null)
                ? widget.networkImageProviderBuilder!(imageData)
                : ExtendedResizeImage.resizeIfNeeded(
                    provider: ExtendedNetworkImageProvider(
                      imageData?.imageUrl ?? '',
                      timeLimit: const Duration(seconds: 5),
                      cache: true,
                      retries: 2,
                      timeRetry: const Duration(seconds: 2),
                      printError: true,
                      cacheKey: imageData?.cacheKey,
                    ),
                  );
            Widget image = ImageExtProvider(
              image: resolvedProvider,
              onDoubleTap: widget.enableDoubleTap ? _onDoubleTap : null,
              ser: widget.imageSer,
              mode: widget.mode,
              enableSlideOutPage: widget.enableSlideOutPage,
              reloadImage: () =>
                  controller.reloadImage(widget.imageSer, changeSource: true),
              fadeAnimationController: _fadeAnimationController,
              initGestureConfigHandler: _initGestureConfigHandler,
              onLoadCompleted: onLoadCompleted,
              reloadGeneration: boundReloadGen,
              paginationGeneration: boundPaginationGen,
            );

            return image;
        }
      },
    );
  }

  Widget _buildErr(
    Object? e, {
    int? reloadGeneration,
    int? paginationGeneration,
  }) {
    String errInfo = '';
    logger.e('${e.runtimeType}');
    if (e is DioException) {
      final DioException dioErr = e;
      logger.e('${dioErr.error}');
      errInfo = dioErr.type.toString();
    } else if (e is EhError) {
      final EhError ehErr = e;
      logger.e('$ehErr');
      errInfo = ehErr.type.toString();
      if (ehErr.type == EhErrorType.image509) {
        controller.markImage509(
          widget.imageSer,
          reloadGeneration: reloadGeneration,
          paginationGeneration: paginationGeneration,
        );
        return ViewErr509(
          ser: widget.imageSer,
          onReload: () => controller.reloadImage(
            widget.imageSer,
            changeSource: false,
          ),
        );
      }
    } else if (e is HttpException) {
      if (e is BadRequestException && e.code == 429) {
        return ViewErr429(ser: widget.imageSer);
      } else {
        errInfo = e.message;
      }
    } else {
      errInfo = e.toString();
    }

    if (!controller.isCallbackGenerationCurrent(
      widget.imageSer,
      reloadGeneration: reloadGeneration,
      paginationGeneration: paginationGeneration,
    )) {
      return ViewLoading(
        debugLabel: '陈旧错误等待新重载',
        ser: widget.imageSer,
        duration: vState.viewMode != ViewMode.topToBottom
            ? const Duration(milliseconds: 100)
            : null,
      );
    }

    final bool scheduled = controller.scheduleAutoRetry(
      widget.imageSer,
      changeSource: true,
    );
    if (!scheduled) {
      return ViewError(ser: widget.imageSer, errInfo: errInfo);
    } else {
      return ViewLoading(
        debugLabel: '重试',
        ser: widget.imageSer,
        duration: vState.viewMode != ViewMode.topToBottom
            ? const Duration(milliseconds: 100)
            : null,
      );
    }
  }

  Widget _buildDownloadImage({String? debugLable}) {
    if (kDebugMode && debugLable != null) {
      logger.d('_buildDownloadImage $debugLable');
    }
    return GetBuilder<ViewExtController>(
      id: '${idProcess}_${widget.imageSer}',
      builder: (controller) {
        final image = controller.vState.imageMap?[widget.imageSer];
        if (image == null) {
          return const SizedBox.shrink();
        }

        if (image.errorInfo?.isNotEmpty ?? false) {
          return ViewError(ser: widget.imageSer, errInfo: image.errorInfo);
        }

        final process = image.downloadProcess ?? 0.0;
        if (process < 1.0) {
          return ViewLoading(ser: widget.imageSer, progress: process);
        } else {
          return fileImage(image.tempPath!);
        }
      },
    );
  }
}
