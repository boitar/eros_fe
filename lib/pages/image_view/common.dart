import 'dart:async';

import 'package:dio/dio.dart' show CancelToken, DioException;
import 'package:eros_fe/extension.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

enum ViewColumnMode {
  // 双页 奇数页位于左边
  oddLeft,

  // 双页 偶数页位于左边
  evenLeft,

  // 单页
  single,
}

/// User intent for paged reading. Automatic is resolved from the current
/// usable width; all other values are explicit and survive a resize.
enum ReaderColumnPreference {
  automatic,
  single,
  oddLeft,
  evenLeft,
}

enum ReaderSurfacePreference {
  automatic,
  tabletop,
  standard,
}

enum LoadFrom {
  gallery,
  download,
  archiver,
}

Map<String, bool> _throttles = {};

class _SharedMetadataFetch {
  _SharedMetadataFetch({required this.future, required this.cancelToken});

  final Future<GalleryImage?> future;
  final CancelToken cancelToken;
  int activeWaiters = 0;
}

class GalleryPara {
  /// 内部构造方法，可避免外部暴露构造函数，进行实例化
  GalleryPara._internal();

  /// 工厂构造方法，这里使用命名构造函数方式进行声明
  factory GalleryPara.getInstance() => _getInstance();

  static GalleryPara get instance => _getInstance();

  /// 获取单例内部方法
  static GalleryPara _getInstance() {
    // 只能有一个实例
    _instance ??= GalleryPara._internal();
    return _instance!;
  }

  /// 单例对象
  static GalleryPara? _instance;

  final Map<String, _SharedMetadataFetch> _inFlightMetadataByKey =
      <String, _SharedMetadataFetch>{};

  final Map<String, Future<bool>> _inFlightPrecacheByKey =
      <String, Future<bool>>{};

  Future<T?> _awaitWithCancel<T>(
    Future<T?> future,
    CancelToken? cancelToken, {
    VoidCallback? onCallerCancelled,
  }) async {
    if (cancelToken == null) {
      return future;
    }
    if (cancelToken.isCancelled) {
      onCallerCancelled?.call();
      return null;
    }
    final Completer<T?> completer = Completer<T?>();
    bool settled = false;
    bool callerCancelled = false;

    unawaited(
      cancelToken.whenCancel.then((_) {
        if (settled) {
          return;
        }
        settled = true;
        callerCancelled = true;
        onCallerCancelled?.call();
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      }),
    );

    unawaited(
      future.then(
        (T? value) {
          if (settled) {
            return;
          }
          settled = true;
          if (!completer.isCompleted) {
            completer.complete(value);
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          if (settled) {
            return;
          }
          settled = true;
          if (!completer.isCompleted) {
            completer.completeError(error, stackTrace);
          }
        },
      ),
    );

    final T? result = await completer.future;
    if (callerCancelled || cancelToken.isCancelled) {
      return null;
    }
    return result;
  }

  Future<GalleryImage?> _fetchSharedMetadata({
    required String processingKey,
    required String href,
    required CancelToken? cancelToken,
    required Future<GalleryImage?> Function(
      String href, {
      CancelToken? cancelToken,
    })
    fetcher,
  }) async {
    final _SharedMetadataFetch entry = _inFlightMetadataByKey.putIfAbsent(
      processingKey,
      () {
        final CancelToken sharedCancelToken = CancelToken();
        final Future<GalleryImage?> fetchFuture = fetcher(
          href,
          cancelToken: sharedCancelToken,
        );
        final _SharedMetadataFetch created = _SharedMetadataFetch(
          future: fetchFuture,
          cancelToken: sharedCancelToken,
        );
        unawaited(
          fetchFuture
              .whenComplete(() {
                if (identical(
                  _inFlightMetadataByKey[processingKey],
                  created,
                )) {
                  _inFlightMetadataByKey.remove(processingKey);
                }
              })
              .catchError((_) => null),
        );
        return created;
      },
    );

    entry.activeWaiters++;
    bool detached = false;
    void detach({required bool cancelled}) {
      if (detached) {
        return;
      }
      detached = true;
      entry.activeWaiters--;
      if (cancelled && entry.activeWaiters <= 0) {
        if (identical(_inFlightMetadataByKey[processingKey], entry)) {
          _inFlightMetadataByKey.remove(processingKey);
        }
        if (!entry.cancelToken.isCancelled) {
          entry.cancelToken.cancel('all precache waiters cancelled');
        }
      }
    }

    try {
      return await _awaitWithCancel<GalleryImage>(
        entry.future,
        cancelToken,
        onCallerCancelled: () => detach(cancelled: true),
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e) || (cancelToken?.isCancelled ?? false)) {
        return null;
      }
      rethrow;
    } finally {
      detach(cancelled: cancelToken?.isCancelled ?? false);
    }
  }

  /// 预载当前锚点页之后的若干页元数据与图片缓存（[itemSer] 为 1-based 基准页码）。
  Stream<GalleryImage?> ehPrecacheImages({
    required Map<int, GalleryImage>? imageMap,
    required int itemSer,
    required int max,
    String? showKey,
    String? gid,
    CancelToken? cancelToken,
    @visibleForTesting
    Future<GalleryImage?> Function(String href, {CancelToken? cancelToken})?
    imageInfoFetcher,
    @visibleForTesting
    Future<GalleryImage?> Function(String url, GalleryImage image)?
    imagePrecacher,
  }) async* {
    if (imageMap == null || max <= 0) {
      return;
    }

    for (int add = 1; add < max + 1; add++) {
      if (cancelToken?.isCancelled ?? false) {
        return;
      }

      final int ser = itemSer + add;

      logger.t('开始预载 ser $ser');

      final GalleryImage? imageTemp = imageMap[ser];
      if (imageTemp == null) {
        // yield null;
        continue;
      }

      GalleryImage image = imageTemp;

      if (image.hide ?? false) {
        logger.t('ser $ser 已隐藏 跳过预载');
        continue;
      }

      if (image.completeCache ?? false) {
        logger.t('ser $ser 已预载完成 跳过');
        continue;
      }

      if (image.startPrecache ?? false) {
        logger.t('ser $ser 已开始预载 跳过');
        continue;
      }

      final String href = (image.href ?? '').trim();
      final String processingKey = href.isNotEmpty
          ? href
          : '${gid ?? image.gid ?? ''}:$ser';

      String url = '';
      if (image.imageUrl?.isEmpty ?? true) {
        if (showKey == null || showKey.isEmpty) {
          logger.d('ser $ser, showKey is empty, skip precache');
          continue;
        }
        if (href.isEmpty) {
          continue;
        }

        final fetcher = imageInfoFetcher ?? fetchImageInfoByHtml;
        final GalleryImage? imageFetch = await _fetchSharedMetadata(
          processingKey: processingKey,
          href: href,
          cancelToken: cancelToken,
          fetcher: fetcher,
        );

        if (cancelToken?.isCancelled ?? false) {
          return;
        }

        url = imageFetch?.imageUrl ?? '';

        image = image.copyWith(
          imageUrl: url.oN,
          imageWidth: imageFetch?.imageWidth.oN,
          imageHeight: imageFetch?.imageHeight.oN,
          originImageUrl: imageFetch?.originImageUrl.oN,
          filename: imageFetch?.filename.oN,
          showKey: imageFetch?.showKey.oN,
        );
      }

      url = image.imageUrl ?? '';

      if (url.isEmpty) {
        // yield null;
        continue;
      }

      if (cancelToken?.isCancelled ?? false) {
        return;
      }

      final String cacheKey = image.getCacheKey(url);
      final String precacheKey = '$url\u0000$cacheKey';
      final Future<bool> precacheFuture = _inFlightPrecacheByKey.putIfAbsent(
        precacheKey,
        () {
          logger.d('ser $ser, 开始预载图片 $url');
          final Future<bool> run = imagePrecacher != null
              ? imagePrecacher(
                  url,
                  image,
                ).then((GalleryImage? value) => value != null)
              : _precacheSingleImage(url, image);
          unawaited(
            run
                .whenComplete(() {
                  if (identical(_inFlightPrecacheByKey[precacheKey], run)) {
                    _inFlightPrecacheByKey.remove(precacheKey);
                  }
                })
                .catchError((_) => false),
          );
          return run;
        },
      );

      final bool? cachedOk = await _awaitWithCancel<bool>(
        precacheFuture,
        cancelToken,
      );
      if (cancelToken?.isCancelled ?? false) {
        return;
      }
      if (cachedOk ?? false) {
        // 始终以当前调用方自身的 image（保留本页 ser/gid/href）构造 yield 事件
        yield image.copyWith(completeCache: true.oN);
      }
    }
  }

  Future<bool> _precacheSingleImage(
    String url,
    GalleryImage image,
  ) async {
    final BuildContext? context = Get.context;
    if (context == null || !context.mounted) {
      return false;
    }
    final cacheKey = image.getCacheKey(url);
    logger.d('_precacheSingleImage, 开始预载图片 $url,\ncacheKey: $cacheKey');
    final ImageProvider imageProvider = ExtendedNetworkImageProvider(
      url,
      cache: true,
      cacheKey: cacheKey,
      retries: 5,
      timeLimit: const Duration(seconds: 5),
    );

    /// 预缓存图片
    try {
      await precacheImage(imageProvider, context);
      logger.d('预载图片完成 $url');
      return true;
    } catch (e, stack) {
      logger.e('$e /n $stack');
      return false;
    }
  }
}

class CustomScrollPhysics extends BouncingScrollPhysics {
  const CustomScrollPhysics({ScrollPhysics? parent}) : super(parent: parent);

  @override
  CustomScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return CustomScrollPhysics(parent: buildParent(ancestor));
  }

  @override
  SpringDescription get spring => SpringDescription.withDampingRatio(
        mass: 0.5,
        stiffness: 300.0, // Increase this value as you wish.
        ratio: 1.1,
      );
}
