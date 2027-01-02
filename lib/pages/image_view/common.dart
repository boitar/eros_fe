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

  final Set<String> _processingKeySet = <String>{};

  final Map<String, Future<GalleryImage?>> _map =
      <String, Future<GalleryImage?>>{};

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

      if (_processingKeySet.contains(processingKey)) {
        continue;
      }

      String url = '';
      if (image.imageUrl?.isEmpty ?? true) {
        if (showKey == null || showKey.isEmpty) {
          logger.d('ser $ser, showKey is empty, skip precache');
          continue;
        }
        if (href.isEmpty) {
          continue;
        }

        _processingKeySet.add(processingKey);

        GalleryImage? imageFetch;
        try {
          // paraImageLageInfoFromHtml
          final fetcher = imageInfoFetcher ?? fetchImageInfoByHtml;
          imageFetch = await fetcher(href, cancelToken: cancelToken);
        } on DioException catch (e) {
          if (CancelToken.isCancel(e) || (cancelToken?.isCancelled ?? false)) {
            return;
          }
          rethrow;
        } finally {
          _processingKeySet.remove(processingKey);
        }
        // final GalleryImage? imageFetch =
        //     await fetchImageInfoByApi(href, showKey: showKey);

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

      final precacher = imagePrecacher ?? _precacheSingleImage;
      _map.putIfAbsent(url, () {
        logger.d('ser $ser, 开始预载图片 $url');
        return precacher(url, image);
      });

      final Future<GalleryImage?>? futureImage = _map[url];

      if (futureImage != null) {
        try {
          final GalleryImage? value = await futureImage;
          if (cancelToken?.isCancelled ?? false) {
            return;
          }
          if (value != null) {
            // logger.d('yield rult ser ${value.ser}  ${value.toJson()}');
            yield value.copyWith(completeCache: true.oN);
          }
        } finally {
          if (identical(_map[url], futureImage)) {
            _map.remove(url);
          }
        }
        continue;
      }
    }
  }

  Future<GalleryImage?> _precacheSingleImage(
    String url,
    GalleryImage image,
  ) async {
    final BuildContext? context = Get.context;
    if (context == null || !context.mounted) {
      return null;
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
      return image.copyWith(completeCache: true.oN);
    } catch (e, stack) {
      logger.e('$e /n $stack');
      return null;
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
