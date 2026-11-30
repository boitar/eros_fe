import 'dart:async';
import 'dart:convert';
import 'dart:io' hide HttpException;
import 'dart:io' as io show HttpException;

import 'package:dio/dio.dart';
import 'package:eros_fe/common/controller/cache_controller.dart';
import 'package:eros_fe/common/controller/download/download_task_manager.dart';
import 'package:eros_fe/common/controller/download/resumable_file_downloader.dart';
import 'package:eros_fe/common/controller/download/storage_adapter.dart';
import 'package:eros_fe/common/controller/download_state.dart';
import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/network/app_dio/dio_http_cli.dart';
import 'package:eros_fe/network/app_dio/exception.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/store/db/entity/gallery_image_task.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:shared_storage/shared_storage.dart' as ss;
import 'package:sprintf/sprintf.dart' as sp;

const int _kDefNameLen = 4;

/// 单张图片下载错误分类
enum ImageDownloadErrorKind {
  /// 请求取消或已被新下载轮次替代
  cancel,

  /// 509 配额耗尽或 429 限流（维持既有全暂停逻辑，不重试）
  rateLimitOrQuota,

  /// H@H 节点不可达/连接超时/读写超时/TLS 握手失败（短延迟换源重试）
  nodeConnection,

  /// 其他临时性错误（5xx / 流中断 / ResumableDownloadException 等，指数退避重试）
  transient,

  /// 本地致命 I/O 错误或不可恢复错误（目录不可用、SAF 写入失败、CF 拦截等，不重试）
  fatal,
}

/// 用于传递下载信息的数据类
class ImageDownloadInfo {
  ImageDownloadInfo({
    required this.imageUrl,
    required this.updatedImage,
    required this.fileNameWithoutExtension,
  });
  final String imageUrl;
  final GalleryImage updatedImage;
  final String fileNameWithoutExtension;
}

class ImageDownloadProcessor {
  ImageDownloadProcessor(
    this.dState,
    this.cacheController, {
    ResumableFileDownloader? downloader,
    this.downloaderProvider,
    this.onPersistShowKey,
    this.persistGalleryTask,
    this.maxRetries = defaultMaxRetries,
    this.nodeConnectionRetryDelay = defaultNodeConnectionRetryDelay,
    this.transientRetryDelays = defaultTransientRetryDelays,
  }) : _injectedDownloader = downloader;

  /// 每个 CancelToken 仅挂接一次 whenCancel 回调，避免高频重试在画廊生命周期内累积闭包
  static final Expando<Set<VoidCallback>> _cancelListeners =
      Expando<Set<VoidCallback>>('imageDownloadCancelListeners');

  static void _registerCancelListener(
    CancelToken token,
    VoidCallback listener,
  ) {
    var listeners = _cancelListeners[token];
    if (listeners == null) {
      listeners = <VoidCallback>{};
      _cancelListeners[token] = listeners;
      unawaited(token.whenCancel.then((_) {
        final callbacks = listeners!.toList(growable: false);
        listeners.clear();
        for (final callback in callbacks) {
          callback();
        }
      }));
    }
    listeners.add(listener);
  }

  static void _unregisterCancelListener(
    CancelToken token,
    VoidCallback listener,
  ) {
    _cancelListeners[token]?.remove(listener);
  }

  /// 单层最多重试次数（初试 1 次 + 重试 4 次）
  static const int defaultMaxRetries = 4;

  /// 节点连接类错误换源短延迟
  static const Duration defaultNodeConnectionRetryDelay =
      Duration(milliseconds: 300);

  /// 其他临时错误指数退避序列
  static const List<Duration> defaultTransientRetryDelays = <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 16),
  ];

  final DownloadState dState;
  final CacheController cacheController;
  final ResumableFileDownloader? _injectedDownloader;
  final ResumableFileDownloader Function()? downloaderProvider;
  final Future<void> Function(int gid, String showKey)? onPersistShowKey;
  final Future<void> Function(GalleryTask task)? persistGalleryTask;
  final int maxRetries;
  final Duration nodeConnectionRetryDelay;
  final List<Duration> transientRetryDelays;
  final StorageAdapter _storage = StorageAdapter();

  Dio? _cachedDio;
  ResumableFileDownloader? _cachedDownloader;

  /// 动态读取当前 [globalDioConfig] 对应的 [Dio]，同时保留单测注入自定义 downloader 的能力。
  ResumableFileDownloader get _downloader {
    final injected = _injectedDownloader;
    if (injected != null) {
      return injected;
    }
    final provider = downloaderProvider;
    if (provider != null) {
      return provider();
    }
    final currentDio = DioHttpClient(dioConfig: globalDioConfig).dio;
    if (!identical(_cachedDio, currentDio) || _cachedDownloader == null) {
      _cachedDio = currentDio;
      _cachedDownloader = ResumableFileDownloader(currentDio);
    }
    return _cachedDownloader!;
  }

  @visibleForTesting
  Dio get activeDio => _downloader.dio;

  bool _isCurrentAttempt(int gid, CancelToken? token) =>
      token == null ||
      (!token.isCancelled && identical(dState.cancelTokenMap[gid], token));

  void _checkCurrentAttempt(int gid, CancelToken? token) {
    if (!_isCurrentAttempt(gid, token)) {
      throw DioException(
        requestOptions: RequestOptions(path: 'gallery/$gid'),
        type: DioExceptionType.cancel,
        message: 'Ignored cancelled or superseded image worker',
      );
    }
  }

  static ImageDownloadErrorKind classifyImageDownloadError(Object error) {
    if (error is CancelException ||
        (error is DioException && CancelToken.isCancel(error))) {
      return ImageDownloadErrorKind.cancel;
    }

    if ((error is EhError && error.type == EhErrorType.image509) ||
        error is Image509Exception ||
        (error is HttpException && (error.code == 509 || error.code == 429)) ||
        (error is DioException &&
            (error.response?.statusCode == 509 ||
                error.response?.statusCode == 429))) {
      return ImageDownloadErrorKind.rateLimitOrQuota;
    }

    if (error is FileSystemException ||
        (error is DioException && error.error is FileSystemException) ||
        isCfBlockedError(error) ||
        error is UnauthorisedException ||
        (error is EhError &&
            (error.type == EhErrorType.banned ||
                error.type == EhErrorType.login ||
                error.type == EhErrorType.imageHide)) ||
        error is StateError ||
        error is ArgumentError) {
      return ImageDownloadErrorKind.fatal;
    }

    if (error is BadRequestException &&
        error.code != 403 &&
        error.code != 408 &&
        error.code != 429) {
      return ImageDownloadErrorKind.fatal;
    }

    if (error is DioException) {
      final statusCode = error.response?.statusCode;
      if (statusCode != null) {
        if (statusCode >= 500 && statusCode != 509) {
          return ImageDownloadErrorKind.transient;
        }
        if (statusCode == 403 || statusCode == 408) {
          return ImageDownloadErrorKind.transient;
        }
        if (statusCode >= 400 && statusCode < 500) {
          return ImageDownloadErrorKind.fatal;
        }
      }

      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.type == DioExceptionType.badCertificate ||
          error.error is SocketException ||
          error.error is TlsException ||
          error.error is TimeoutException) {
        return ImageDownloadErrorKind.nodeConnection;
      }

      if (error.type == DioExceptionType.unknown) {
        return ImageDownloadErrorKind.transient;
      }
    }

    if (error is SocketException ||
        error is TlsException ||
        error is TimeoutException ||
        error is NetworkException) {
      return ImageDownloadErrorKind.nodeConnection;
    }

    if (error is ResumableDownloadException ||
        error is io.HttpException ||
        error is BadServiceException ||
        error is UnknownException ||
        (error is BadRequestException &&
            (error.code == 403 || error.code == 408)) ||
        (error is EhError &&
            (error.type == EhErrorType.def ||
                error.type == EhErrorType.parse)) ||
        error is FormatException) {
      return ImageDownloadErrorKind.transient;
    }

    return ImageDownloadErrorKind.fatal;
  }

  /// 是否允许单图隔离（节点连接错误 / 临时网络错误重试耗尽后不立刻打断其余页）
  static bool isIsolatableImageDownloadError(Object error) {
    final kind = classifyImageDownloadError(error);
    return kind == ImageDownloadErrorKind.nodeConnection ||
        kind == ImageDownloadErrorKind.transient;
  }

  bool _isExpiredLinkError(Object error) {
    if (error is DioException && error.response?.statusCode == 403) {
      return true;
    }
    if (error is BadRequestException && error.code == 403) {
      return true;
    }
    return false;
  }

  Duration _transientRetryDelayFor(int retryIndex) {
    if (transientRetryDelays.isEmpty) {
      return Duration.zero;
    }
    if (retryIndex < transientRetryDelays.length) {
      return transientRetryDelays[retryIndex];
    }
    return transientRetryDelays.last;
  }

  Future<void> _waitRetryDelay(
    Duration delay,
    int gid,
    CancelToken? cancelToken,
  ) async {
    _checkCurrentAttempt(gid, cancelToken);
    if (delay <= Duration.zero) {
      return;
    }
    if (cancelToken == null) {
      await Future<void>.delayed(delay);
      _checkCurrentAttempt(gid, cancelToken);
      return;
    }

    final completer = Completer<void>();
    final timer = Timer(delay, () {
      if (!completer.isCompleted) {
        completer.complete();
      }
    });
    void onCancel() {
      timer.cancel();
      if (!completer.isCompleted) {
        completer.complete();
      }
    }

    _registerCancelListener(cancelToken, onCancel);
    try {
      await completer.future;
    } finally {
      timer.cancel();
      _unregisterCancelListener(cancelToken, onCancel);
    }
    _checkCurrentAttempt(gid, cancelToken);
  }

  Future<String?> _claimedFileName(int gid, String parentPath,
      {int? ser, String? baseName}) async {
    final claims = dState.claimedImageFiles[gid] ?? const <int, String>{};
    final names = <String?>[
      if (ser != null) claims[ser] else ...claims.values,
    ];
    for (final name in names) {
      if (name != null &&
          (baseName == null ||
              path.basenameWithoutExtension(name) == baseName) &&
          await _storage.downloadFileExists(parentPath, name)) {
        return name;
      }
    }
    return null;
  }

  Future<void> _updateAndPersistShowKey(int gid, String showKey) async {
    if (showKey.isEmpty) {
      return;
    }
    dState.showKeyMap[gid] = showKey;
    final persistShowKey = onPersistShowKey;
    if (persistShowKey != null) {
      await persistShowKey(gid, showKey);
      return;
    }
    final task = dState.galleryTaskMap[gid];
    if (task != null && task.showKey != showKey) {
      final updatedTask = task.copyWith(showKey: showKey);
      dState.galleryTaskMap[gid] = updatedTask;
      final persistTask = persistGalleryTask;
      if (persistTask != null) {
        await persistTask(updatedTask);
      } else {
        try {
          await isarHelper.putGalleryTaskIsolate(updatedTask);
        } on Object catch (e) {
          logger.w('Failed to persist showKey for gid=$gid: $e');
        }
      }
    }
  }

  /// 下载图片流程控制（单层最多 4 次重试）
  Future<void> downloadImageFlow(
    GalleryImage preImage,
    GalleryImageTask? imageTask,
    int gid,
    String downloadParentPath,
    int maxSer, {
    bool downloadOrigImage = false,
    bool reDownload = false,
    CancelToken? cancelToken,
    Future<void> Function(String fileName)? onDownloadCompleteWithFileName,
    String? showKey,
    Future<void> Function(
            int gid, GalleryImage image, String? fileName, int? status)?
        putImageTaskCallback,
  }) async {
    var currentReDownload = reDownload;
    for (var retry = 0;; retry++) {
      try {
        await _downloadImageFlowOnce(
          preImage,
          imageTask,
          gid,
          downloadParentPath,
          maxSer,
          downloadOrigImage: downloadOrigImage,
          reDownload: currentReDownload,
          cancelToken: cancelToken,
          onDownloadCompleteWithFileName: onDownloadCompleteWithFileName,
          showKey: dState.showKeyMap[gid] ?? showKey,
          putImageTaskCallback: putImageTaskCallback,
        );
        return;
      } on Object catch (error) {
        final errorKind = classifyImageDownloadError(error);
        if (errorKind == ImageDownloadErrorKind.cancel) {
          rethrow;
        }
        if (!_isCurrentAttempt(gid, cancelToken)) {
          _checkCurrentAttempt(gid, cancelToken);
        }

        if (errorKind == ImageDownloadErrorKind.rateLimitOrQuota ||
            errorKind == ImageDownloadErrorKind.fatal ||
            retry >= maxRetries) {
          rethrow;
        }

        final bool isNodeConnection =
            errorKind == ImageDownloadErrorKind.nodeConnection;
        if (isNodeConnection || _isExpiredLinkError(error) || retry >= 1) {
          currentReDownload = true;
        }

        final Duration delay = isNodeConnection
            ? nodeConnectionRetryDelay
            : _transientRetryDelayFor(retry);

        logger.w(
          '图片下载失败，${delay.inMilliseconds}ms后重试'
          '(${isNodeConnection ? '换源重连' : '退避重试'}): '
          'gid=$gid, ser=${preImage.ser}, retry=${retry + 1}/$maxRetries, '
          'reDownload=$currentReDownload, error=$error',
        );
        await _waitRetryDelay(delay, gid, cancelToken);
      }
    }
  }

  Future<void> _downloadImageFlowOnce(
    GalleryImage preImage,
    GalleryImageTask? imageTask,
    int gid,
    String downloadParentPath,
    int maxSer, {
    bool downloadOrigImage = false,
    bool reDownload = false,
    CancelToken? cancelToken,
    Future<void> Function(String fileName)? onDownloadCompleteWithFileName,
    String? showKey,
    Future<void> Function(
            int gid, GalleryImage image, String? fileName, int? status)?
        putImageTaskCallback,
  }) async {
    _checkCurrentAttempt(gid, cancelToken);
    final claimed =
        await _claimedFileName(gid, downloadParentPath, ser: preImage.ser);
    _checkCurrentAttempt(gid, cancelToken);
    if (claimed != null) {
      await onDownloadCompleteWithFileName?.call(claimed);
      return;
    }
    loggerSimple.t('${preImage.ser} start');
    if (reDownload) {
      logger.t('${preImage.ser} redownload ');
    }

    // 获取下载URL和更新后的图片信息
    final downloadInfo = await getImageDownloadInfo(
      preImage,
      imageTask,
      gid,
      maxSer,
      downloadOrigImage: downloadOrigImage,
      reDownload: reDownload,
      cancelToken: cancelToken,
      showKey: dState.showKeyMap[gid] ?? showKey,
      updateShowKeyCallback: (int targetGid, String newShowKey,
          {bool? updateDB}) async {
        if (!_isCurrentAttempt(gid, cancelToken)) {
          return;
        }
        await _updateAndPersistShowKey(targetGid, newShowKey);
      },
    );
    _checkCurrentAttempt(gid, cancelToken);

    if (downloadInfo.updatedImage.sourceId?.isEmpty ?? true) {
      logger.d(
          '>>>> downloadInfo.updatedImage.sourceId is empty, gid: $gid, ser: ${preImage.ser}');
    }

    final countKey = _imageKey(gid, preImage.ser);

    // 仅累加实际从网络接收的字节增量，避免断点续传 offset 尖峰与单图重试倒退
    void onNetworkBytesReceived(int deltaBytes) {
      if (deltaBytes > 0 && _isCurrentAttempt(gid, cancelToken)) {
        dState.receivedBytes[gid] =
            (dState.receivedBytes[gid] ?? 0) + deltaBytes;
      }
    }

    // 保留单图在途进度，供 iOS 后台下载进度估算使用，单图结束后在 finally 中清理
    void progressCallback(int count, int total) {
      if (_isCurrentAttempt(gid, cancelToken)) {
        dState.downloadCounts[countKey] = count;
      }
    }

    try {
      // 下载图片
      await downloadToPath(
        downloadInfo.imageUrl,
        downloadParentPath,
        downloadInfo.fileNameWithoutExtension,
        gid: gid,
        fileExtension: _fileExtension(
          downloadInfo.updatedImage,
          downloadInfo.imageUrl,
        ),
        cancelToken: cancelToken,
        onDownloadCompleteWithFileName: (fileName) async {
          _checkCurrentAttempt(gid, cancelToken);
          // 下载成功，重置重试计数与内存 sourceId
          resetReDownloadCount(gid, preImage.ser);
          clearImageSourceId(gid, preImage.ser);

          if (putImageTaskCallback != null) {
            await putImageTaskCallback(
              gid,
              downloadInfo.updatedImage,
              fileName,
              TaskStatus.complete.value,
            );
          }
          _checkCurrentAttempt(gid, cancelToken);
          await onDownloadCompleteWithFileName?.call(fileName);
        },
        progressCallback: progressCallback,
        onNetworkBytesReceived: onNetworkBytesReceived,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 403) {
        await handleExpiredLink(
          preImage,
          gid,
          downloadParentPath,
          downloadInfo.fileNameWithoutExtension,
          downloadOrigImage,
          cancelToken,
          progressCallback,
          onDownloadCompleteWithFileName,
          getImageSourceId(
            gid,
            preImage.ser,
            fallback: downloadInfo.updatedImage.sourceId,
            imageTask: imageTask,
            image: preImage,
          ),
          dState.showKeyMap[gid] ?? showKey,
          fileExtension: _fileExtension(
            downloadInfo.updatedImage,
            downloadInfo.imageUrl,
          ),
          putImageTaskCallback: putImageTaskCallback,
          onNetworkBytesReceived: onNetworkBytesReceived,
        );
      } else {
        rethrow;
      }
    } finally {
      if (_isCurrentAttempt(gid, cancelToken)) {
        dState.downloadCounts.remove(countKey);
      }
    }
  }

  /// 获取下载URL和更新的图片信息
  Future<ImageDownloadInfo> getImageDownloadInfo(
    GalleryImage preImage,
    GalleryImageTask? imageTask,
    int gid,
    int maxSer, {
    bool downloadOrigImage = false,
    bool reDownload = false,
    CancelToken? cancelToken,
    String? showKey,
    Function? updateShowKeyCallback,
    Function? addAllImagesCallback,
    Function? putImageTaskCallback,
  }) async {
    late String imageUrl;
    late GalleryImage updatedImage;
    late String fileNameWithoutExtension;

    // 存在imageTask的 用原url下载
    final bool useOldUrl = imageTask != null &&
        imageTask.imageUrl != null &&
        (imageTask.imageUrl?.isNotEmpty ?? false);
    final String? imageUrlFromTask = imageTask?.imageUrl;

    // 使用原有url下载
    if (useOldUrl && !reDownload && imageUrlFromTask != null) {
      _checkCurrentAttempt(gid, cancelToken);
      logger.t('使用原有url下载 ${preImage.ser} DL $imageUrlFromTask');

      if ((dState.imageSourceIds[_imageKey(gid, preImage.ser)]?.isEmpty ??
              true) &&
          (imageTask.sourceId?.isNotEmpty ?? false)) {
        rememberImageSourceId(gid, preImage.ser, imageTask.sourceId);
      }

      imageUrl = imageUrlFromTask;
      updatedImage = preImage;
      if (imageTask.filePath != null && imageTask.filePath!.isNotEmpty) {
        fileNameWithoutExtension =
            path.basenameWithoutExtension(imageTask.filePath!);
      } else {
        fileNameWithoutExtension =
            genFileNameWithoutExtension(preImage, maxSer);
      }
    } else if (preImage.href != null) {
      logger.t('获取新的图片url');
      if (reDownload) {
        final knownSourceId = getImageSourceId(
          gid,
          preImage.ser,
          imageTask: imageTask,
          image: preImage,
        );
        logger.d(
            '重下载 ${preImage.ser}, 清除缓存 ${preImage.href} , sourceId:$knownSourceId');
        await cacheController.clearDioCache(path: preImage.href ?? '');
        _checkCurrentAttempt(gid, cancelToken);
        logger.d(
            'reDownload >>>>>>>>>>>>>>>> imageTask : ${jsonEncode(imageTask)}, preImage: ${jsonEncode(preImage)}');

        // 增加重试计数
        incrementReDownloadCount(gid, preImage.ser);
      }

      // 根据重试次数决定是否使用最新记忆的 sourceId (nl)
      String? sourceIdToUse;
      if (reDownload && shouldUseSourceId(gid, preImage.ser)) {
        sourceIdToUse = getImageSourceId(
          gid,
          preImage.ser,
          imageTask: imageTask,
          image: preImage,
        );
        logger.d('Reached retry limit, using source change: '
            'gid=$gid, ser=${preImage.ser}, sourceId=$sourceIdToUse');
      } else {
        sourceIdToUse = null;
        if (reDownload) {
          logger.d(
              'Not reached retry threshold, continuing with original source: '
              'gid=$gid, ser=${preImage.ser}, retryCount=${getReDownloadCount(gid, preImage.ser)}');
        }
      }

      // 请求解析新的图片地址
      final GalleryImage imageFetched = await fetchImageInfo(
        preImage.href!,
        itemSer: preImage.ser,
        image: preImage,
        gid: gid,
        cancelToken: cancelToken,
        sourceId: sourceIdToUse,
        showKey: showKey,
      );
      _checkCurrentAttempt(gid, cancelToken);

      if (imageFetched.imageUrl == null) {
        throw EhError(error: 'get imageUrl error');
      }

      // 同步更新内存最新 sourceId，确保连续重试能持续切换不同 H@H 节点
      rememberImageSourceId(gid, preImage.ser, imageFetched.sourceId);

      // 更新并持久化 showKey
      final resShowKey = imageFetched.showKey;
      if (resShowKey != null && resShowKey.isNotEmpty) {
        if (updateShowKeyCallback != null) {
          final dynamic result = Function.apply(
            updateShowKeyCallback,
            <Object?>[gid, resShowKey],
            const <Symbol, Object?>{#updateDB: true},
          );
          if (result is Future) {
            await result;
          }
        } else {
          await _updateAndPersistShowKey(gid, resShowKey);
        }
        _checkCurrentAttempt(gid, cancelToken);
      }

      // 目标下载地址
      imageUrl = downloadOrigImage
          ? imageFetched.originImageUrl ?? imageFetched.imageUrl!
          : imageFetched.imageUrl!;
      updatedImage = imageFetched;

      logger.t(
          'downloadOrigImage:$downloadOrigImage\nDownload imageUrl:$imageUrl');

      fileNameWithoutExtension =
          genFileNameWithoutExtension(imageFetched, maxSer);
      logger.t('fileNameWithoutExtension:$fileNameWithoutExtension');

      if (addAllImagesCallback != null) {
        addAllImagesCallback(gid, [imageFetched]);
      }

      if (putImageTaskCallback != null) {
        await putImageTaskCallback(
            gid, imageFetched, null, TaskStatus.running.value);
      }

      if (reDownload) {
        logger.t('${imageFetched.href}\n${imageFetched.imageUrl} ');
      }
    } else {
      throw EhError(error: 'get image url error');
    }

    return ImageDownloadInfo(
      imageUrl: imageUrl,
      updatedImage: updatedImage,
      fileNameWithoutExtension: fileNameWithoutExtension,
    );
  }

  /// 处理过期链接
  Future<void> handleExpiredLink(
    GalleryImage image,
    int gid,
    String downloadParentPath,
    String fileNameWithoutExtension,
    bool downloadOrigImage,
    CancelToken? cancelToken,
    ProgressCallback progressCallback,
    Future<void> Function(String fileName)? onDownloadCompleteWithFileName,
    String? sourceId,
    String? showKey, {
    String? fileExtension,
    Function? addAllImagesCallback,
    Future<void> Function(
            int gid, GalleryImage image, String? fileName, int? status)?
        putImageTaskCallback,
    void Function(int bytes)? onNetworkBytesReceived,
  }) async {
    _checkCurrentAttempt(gid, cancelToken);
    logger.d('403 $gid.${image.ser}下载链接已经失效 需要更新 ${image.href}');

    if (image.href == null || image.href!.isEmpty) {
      throw EhError(error: 'get image url error');
    }

    // 增加重试计数（403错误视为重试）
    incrementReDownloadCount(gid, image.ser);

    // 根据重试次数决定是否使用最新记忆的 sourceId
    String? sourceIdToUse;
    if (shouldUseSourceId(gid, image.ser)) {
      sourceIdToUse = getImageSourceId(
        gid,
        image.ser,
        fallback: sourceId,
        image: image,
      );
      logger.d('Reached retry limit due to 403 error, using source change: '
          'gid=$gid, ser=${image.ser}, sourceId=$sourceIdToUse');
    } else {
      sourceIdToUse = null;
      logger.d(
          'Not reached retry threshold for 403 error, continuing with original source: '
          'gid=$gid, ser=${image.ser}, retryCount=${getReDownloadCount(gid, image.ser)}');
    }

    final GalleryImage imageFetched = await fetchImageInfo(
      image.href!,
      itemSer: image.ser,
      image: image,
      gid: gid,
      cancelToken: cancelToken,
      sourceId: sourceIdToUse,
      showKey: dState.showKeyMap[gid] ?? showKey,
    );
    _checkCurrentAttempt(gid, cancelToken);

    if (imageFetched.imageUrl == null) {
      throw EhError(error: 'get imageUrl error');
    }

    // 同步更新内存最新 sourceId
    rememberImageSourceId(gid, image.ser, imageFetched.sourceId);

    // 更新并持久化 showKey
    final resShowKey = imageFetched.showKey;
    if (resShowKey != null && resShowKey.isNotEmpty) {
      await _updateAndPersistShowKey(gid, resShowKey);
      _checkCurrentAttempt(gid, cancelToken);
    }

    final newImageUrl = downloadOrigImage
        ? imageFetched.originImageUrl ?? imageFetched.imageUrl!
        : imageFetched.imageUrl!;

    logger.d('重下载 imageUrl:$newImageUrl');

    if (addAllImagesCallback != null) {
      addAllImagesCallback(gid, [imageFetched]);
    }

    if (putImageTaskCallback != null) {
      await putImageTaskCallback(
          gid, imageFetched, null, TaskStatus.running.value);
    }

    await downloadToPath(
      newImageUrl,
      downloadParentPath,
      fileNameWithoutExtension,
      gid: gid,
      fileExtension: fileExtension ?? _fileExtension(imageFetched, newImageUrl),
      cancelToken: cancelToken,
      onDownloadCompleteWithFileName: (fileName) async {
        _checkCurrentAttempt(gid, cancelToken);
        // 下载成功，重置重试计数与内存 sourceId
        resetReDownloadCount(gid, image.ser);
        clearImageSourceId(gid, image.ser);

        if (putImageTaskCallback != null) {
          await putImageTaskCallback(
            gid,
            imageFetched,
            fileName,
            TaskStatus.complete.value,
          );
        }
        _checkCurrentAttempt(gid, cancelToken);
        await onDownloadCompleteWithFileName?.call(fileName);
      },
      progressCallback: progressCallback,
      onNetworkBytesReceived: onNetworkBytesReceived,
    );
  }

  /// 下载文件到指定路径
  Future<void> downloadToPath(
    String url,
    String parentPath,
    String fileNameWithoutExtension, {
    required int gid,
    String? fileExtension,
    CancelToken? cancelToken,
    Future<void> Function(String fileName)? onDownloadCompleteWithFileName,
    ProgressCallback? progressCallback,
    void Function(int bytes)? onNetworkBytesReceived,
  }) async {
    _checkCurrentAttempt(gid, cancelToken);
    // This also protects the cache writer, which bypasses the downloader.
    final claimed = await _claimedFileName(gid, parentPath,
        baseName: fileNameWithoutExtension);
    if (claimed != null) {
      await onDownloadCompleteWithFileName?.call(claimed);
      return;
    }
    // 根据url读取缓存 存在的话直接将缓存写文件
    try {
      final filePath = await Api.saveImageFromExtendedCache(
        imageUrl: url,
        parentPath: parentPath,
        fileNameWithoutExtension: fileNameWithoutExtension,
        existingClaimedFileName: () {
          _checkCurrentAttempt(gid, cancelToken);
          return _claimedFileName(gid, parentPath,
              baseName: fileNameWithoutExtension);
        },
      );
      if (filePath != null) {
        logger.d('从缓存读取文件 $filePath');
        await onDownloadCompleteWithFileName?.call(path.basename(filePath));
        return;
      }
    } catch (e) {
      logger.e('$e');
    }

    final extension = fileExtension ?? _fileExtension(null, url);
    final fileName = '$fileNameWithoutExtension$extension';
    final destinationPath = parentPath.isContentUri
        ? path.join(
            Global.extStoreTempPath,
            'temp_download',
            '$gid',
            fileName,
          )
        : path.join(parentPath, fileName);

    final result = await _downloader.download(
      url: url,
      destinationPath: destinationPath,
      cancelToken: cancelToken,
      onReceiveProgress: progressCallback,
      onNetworkBytesReceived: onNetworkBytesReceived,
      isDestinationClaimed: parentPath.isContentUri
          ? null
          : () async =>
              await _claimedFileName(gid, parentPath,
                  baseName: fileNameWithoutExtension) ==
              fileName,
    );
    _checkCurrentAttempt(gid, cancelToken);

    if (parentPath.isContentUri) {
      final claimed = await _claimedFileName(gid, parentPath,
          baseName: fileNameWithoutExtension);
      if (claimed != null) {
        await onDownloadCompleteWithFileName?.call(claimed);
        return;
      }
      final file = File(result.path);
      final bytes = await file.readAsBytes();
      final created = await ss.createFileAsBytes(
        Uri.parse(parentPath),
        mimeType: '*/*',
        displayName: fileName,
        bytes: bytes,
      );
      if (created == null) {
        throw const FileSystemException(
            'Unable to write downloaded file to SAF');
      }
      await file.delete();
    }

    await onDownloadCompleteWithFileName?.call(fileName);
  }

  String _fileExtension(GalleryImage? image, String url) {
    final candidates = <String?>[
      image?.filename,
      Uri.tryParse(url)?.path,
      url,
    ];
    for (final candidate in candidates) {
      if (candidate == null || candidate.isEmpty) {
        continue;
      }
      final extension = path.extension(candidate).toLowerCase();
      if (RegExp(r'^\.[a-z0-9]{1,8}$').hasMatch(extension)) {
        return extension;
      }
    }
    return '.jpg';
  }

  /// 根据ser获取image信息
  Future<GalleryImage?> checkAndGetImageList(
    int gid,
    int itemSer,
    int fileCount,
    int firstPageCount,
    String? url, {
    CancelToken? cancelToken,
    Function? addAllImagesCallback,
    Function? getImageObjCallback,
  }) async {
    GalleryImage? tImage;
    if (getImageObjCallback != null) {
      tImage = await Function.apply(getImageObjCallback, [gid, itemSer]);
    }

    if (tImage == null && url != null) {
      logger.d('ser:$itemSer 所在页尚未获取， 开始获取');
      final imageList = await fetchImageList(
        ser: itemSer,
        fileCount: fileCount,
        firstPageCount: firstPageCount,
        url: url,
        cancelToken: cancelToken,
      );
      logger.d(
          'imageList.length: ${imageList.length}, sers: ${imageList.map((e) => e.ser).join(',')}');
      if (addAllImagesCallback != null) {
        addAllImagesCallback(gid, imageList);
      }
      if (getImageObjCallback != null) {
        tImage = await Function.apply(getImageObjCallback, [gid, itemSer]);
      }
    }

    return tImage;
  }

  /// 获取第一页的预览图数量
  Future<int> fetchFirstPageCount(
    String url, {
    CancelToken? cancelToken,
  }) async {
    final List<GalleryImage> moreImageList = await getGalleryImageList(
      url,
      page: 0,
      cancelToken: cancelToken,
      refresh: true, // 刷新画廊后加载缩略图不能从缓存读取，否则在改变每页数量后加载画廊会出错
    );
    return moreImageList.length;
  }

  /// 获取图片信息
  Future<GalleryImage> fetchImageInfo(
    String href, {
    required int itemSer,
    required GalleryImage image,
    required int gid,
    String? sourceId,
    CancelToken? cancelToken,
    String? showKey,
  }) async {
    GalleryImage? resultImage;
    final refresh = sourceId?.isNotEmpty ?? false;

    try {
      resultImage = await fetchImageInfoByApi(
        href,
        refresh: refresh,
        sourceId: sourceId,
        cancelToken: cancelToken,
        showKey: showKey,
      );
    } on EhError catch (e) {
      logger.e('获取图片信息失败 $e');
      if (e.type == EhErrorType.keyMismatch) {
        logger.d('showkey 不匹配，更新 showkey');
        resultImage = await fetchImageInfoByApi(
          href,
          refresh: refresh,
          sourceId: sourceId,
          cancelToken: cancelToken,
        );
      } else {
        rethrow;
      }
    } catch (e) {
      logger.e('获取图片信息失败 $e');
      rethrow;
    }

    logger.t('_image from fetch ${resultImage?.toJson()}');

    if (resultImage == null) {
      return image;
    }

    final GalleryImage imageCopyWith = image.copyWith(
      sourceId: resultImage.sourceId.oN,
      imageUrl: resultImage.imageUrl.oN,
      imageWidth: resultImage.imageWidth.oN,
      imageHeight: resultImage.imageHeight.oN,
      originImageUrl: resultImage.originImageUrl.oN,
      filename: resultImage.filename.oN,
      showKey: resultImage.showKey.oN,
    );

    return imageCopyWith;
  }

  /// 获取图片列表
  Future<List<GalleryImage>> fetchImageList({
    required int ser,
    required int fileCount,
    required String url,
    bool isRefresh = false,
    required int firstPageCount,
    CancelToken? cancelToken,
  }) async {
    logger.d('firstPageCount $firstPageCount');
    final int page = (ser - 1) ~/ firstPageCount;
    logger.d('ser:$ser 所在页码为$page');

    final List<GalleryImage> moreImageList = await getGalleryImageList(
      url,
      page: page,
      cancelToken: cancelToken,
      refresh: isRefresh, // 刷新画廊后加载缩略图不能从缓存读取，否则在改变每页数量后加载画廊会出错
    );

    logger.t('获取到的图片列表 ${moreImageList.length}');

    return moreImageList;
  }

  /// 生成文件名
  String genFileNameWithoutExtension(GalleryImage galleryImage, int maxSer) {
    final String fileNameWithoutExtension = '$maxSer'.length > _kDefNameLen
        ? sp.sprintf('%0${'$maxSer'.length}d', [galleryImage.ser])
        : sp.sprintf('%0${_kDefNameLen}d', [galleryImage.ser]);
    return fileNameWithoutExtension;
  }

  // ==================== 重试与换源记忆管理方法 ====================

  String _imageKey(int gid, int ser) => '${gid}_$ser';

  /// 记住单张图片最新解析到的 sourceId (nl)
  void rememberImageSourceId(int gid, int ser, String? sourceId) {
    if (sourceId == null || sourceId.isEmpty) {
      return;
    }
    dState.imageSourceIds[_imageKey(gid, ser)] = sourceId;
  }

  /// 优先从内存读取最新 sourceId，不存在时回退到传入参数或任务快照
  String? getImageSourceId(
    int gid,
    int ser, {
    String? fallback,
    GalleryImageTask? imageTask,
    GalleryImage? image,
  }) {
    final candidates = <String?>[
      dState.imageSourceIds[_imageKey(gid, ser)],
      fallback,
      imageTask?.sourceId,
      image?.sourceId,
    ];
    for (final candidate in candidates) {
      if (candidate != null && candidate.isNotEmpty) {
        return candidate;
      }
    }
    return null;
  }

  /// 清理单张图片的内存 sourceId
  void clearImageSourceId(int gid, int ser) {
    dState.imageSourceIds.remove(_imageKey(gid, ser));
  }

  /// 清理指定画廊的所有内存 sourceId
  void clearGalleryImageSourceIds(int gid) {
    dState.imageSourceIds
        .removeWhere((key, value) => key.startsWith('${gid}_'));
  }

  /// 获取重试次数
  int getReDownloadCount(int gid, int ser) {
    return dState.reDownloadCounts[_imageKey(gid, ser)] ?? 0;
  }

  /// 增加重试次数
  void incrementReDownloadCount(int gid, int ser) {
    final key = _imageKey(gid, ser);
    dState.reDownloadCounts[key] = getReDownloadCount(gid, ser) + 1;
    logger.d(
        'Image retry count updated: gid=$gid, ser=$ser, count=${dState.reDownloadCounts[key]}');
  }

  /// 重置重试次数
  void resetReDownloadCount(int gid, int ser) {
    dState.reDownloadCounts.remove(_imageKey(gid, ser));
    logger.t('Reset image retry count: gid=$gid, ser=$ser');
  }

  /// 清理指定画廊的所有重试计数
  void clearGalleryReDownloadCounts(int gid) {
    dState.reDownloadCounts
        .removeWhere((key, value) => key.startsWith('${gid}_'));
    logger.d('Cleared all retry counts for gallery: gid=$gid');
  }

  /// 判断是否应该使用换源
  bool shouldUseSourceId(int gid, int ser) {
    final count = getReDownloadCount(gid, ser);
    final shouldUse = count >= kMaxReDownloadRetries;
    logger.d(
        'Source change decision: gid=$gid, ser=$ser, retryCount=$count, threshold=$kMaxReDownloadRetries, useSourceId=$shouldUse');
    return shouldUse;
  }
}
