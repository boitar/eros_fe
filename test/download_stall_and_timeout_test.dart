import 'dart:async';
import 'dart:io' hide HttpException;
import 'dart:io' as io show HttpException;

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:eros_fe/common/controller/cache_controller.dart';
import 'package:eros_fe/common/controller/download/download_monitor.dart';
import 'package:eros_fe/common/controller/download/download_task_manager.dart';
import 'package:eros_fe/common/controller/download/image_download_processor.dart';
import 'package:eros_fe/common/controller/download/resumable_file_downloader.dart';
import 'package:eros_fe/common/controller/download/storage_adapter.dart';
import 'package:eros_fe/common/controller/download_controller.dart'
    hide TaskStatus;
import 'package:eros_fe/common/controller/download_state.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/ios_background_download_service.dart';
import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/extension.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/gallery_image.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/network/app_dio/pdio.dart';
import 'package:eros_fe/store/db/entity/gallery_image_task.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:eros_fe/store/db/isar_helper.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:path/path.dart' as path;

class _FakeCacheController extends GetxController implements CacheController {
  final List<String> clearedPaths = <String>[];

  @override
  Future<void> clearDioCache({String path = ''}) async {
    clearedPaths.add(path);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected CacheController call: ${invocation.memberName}');
}

class _GatedCacheController extends _FakeCacheController {
  _GatedCacheController({required this.onClear});

  final Future<void> Function() onClear;

  @override
  Future<void> clearDioCache({String path = ''}) => onClear();
}

class _FakeEhSettingService extends GetxService implements EhSettingService {
  @override
  bool get nativeHttpClientAdapter => false;

  @override
  int multiDownload = 3;

  @override
  int concurrentGalleries = 1;

  @override
  bool iosBackgroundDownload = true;

  @override
  bool iosBackgroundDownloadNotify = true;

  @override
  RxBool vibrate = false.obs;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected EhSettingService call: ${invocation.memberName}');
}

class _MemoryTaskStore extends IsarHelper {
  final Map<int, GalleryTask> galleries = <int, GalleryTask>{};
  final Map<(int, int), GalleryImageTask> images = <(int, int), GalleryImageTask>{};

  @override
  Future<List<GalleryTask>> findAllGalleryTasksIsolate() async =>
      galleries.values.toList();

  @override
  Future<GalleryTask?> findGalleryTaskByGidIsolate(int gid) async =>
      galleries[gid];

  @override
  Future<void> putGalleryTaskIsolate(
    GalleryTask task, {
    bool replaceOnConflict = true,
  }) async {
    galleries[task.gid] = task;
  }

  @override
  Future<void> removeGalleryTask(int gid) async {
    galleries.remove(gid);
  }

  @override
  Future<List<GalleryImageTask>> findImageTaskAllByGidIsolate(int gid) async =>
      images.values.where((e) => e.gid == gid).toList();

  @override
  Future<GalleryImageTask?> findImageTaskAllByGidSer(int gid, int ser) async =>
      images[(gid, ser)];

  @override
  Future<void> putImageTask(GalleryImageTask imageTask) async {
    images[(imageTask.gid, imageTask.ser)] = imageTask;
  }

  @override
  Future<void> putImageTaskIsolate(GalleryImageTask imageTask) async {
    images[(imageTask.gid, imageTask.ser)] = imageTask;
  }

  @override
  Future<void> putAllImageTaskIsolate(List<GalleryImageTask> imageTasks) async {
    for (final task in imageTasks) {
      images[(task.gid, task.ser)] = task;
    }
  }

  @override
  Future<void> removeImageTask(int gid) async {
    images.removeWhere((key, _) => key.$1 == gid);
  }

  @override
  Future<List<GalleryImageTask>> onDownloadComplete(
    int gid,
    int ser,
    int status,
  ) async {
    final existing = images[(gid, ser)];
    if (existing != null) {
      images[(gid, ser)] = existing.copyWith(status: status);
    }
    return images.values
        .where((e) => e.gid == gid && e.status == status)
        .toList();
  }

  @override
  Future<List<GalleryImageTask>> onDownloadCompleteIsolate(
    int gid,
    int ser,
    int status,
  ) =>
      onDownloadComplete(gid, ser, status);
}

class _FakeBgBridge implements IosBackgroundDownloadBridge {
  final StreamController<Map<Object?, Object?>> _events =
      StreamController<Map<Object?, Object?>>.broadcast();
  final List<Map<String, Object?>> calls = <Map<String, Object?>>[];

  @override
  Stream<Map<Object?, Object?>> get events => _events.stream;

  @override
  Future<IosBackgroundDownloadStatus> getStatus() async =>
      const IosBackgroundDownloadStatus(isSessionActive: true);

  @override
  Future<bool> requestNotificationPermission() async => true;

  @override
  Future<IosBackgroundDownloadStatus?> startSession({
    required String title,
    required String subtitle,
    required int completedUnits,
    required int totalUnits,
    required bool allowSilentAudioKeepAlive,
    required bool requestNotificationPermission,
    required bool userInitiated,
  }) async {
    calls.add({'method': 'startSession', 'title': title, 'subtitle': subtitle});
    return const IosBackgroundDownloadStatus(
      activeMode: IosBackgroundDownloadMode.continuedProcessing,
      isSessionActive: true,
    );
  }

  @override
  Future<void> updateProgress({
    required String title,
    required String subtitle,
    required int completedUnits,
    required int totalUnits,
  }) async {
    calls.add({
      'method': 'updateProgress',
      'title': title,
      'subtitle': subtitle,
      'completedUnits': completedUnits,
      'totalUnits': totalUnits,
    });
  }

  @override
  Future<void> finishSession({
    required bool success,
    String? notifyTitle,
    String? notifyBody,
    bool onlyNotifyInBackground = true,
  }) async {
    calls.add({
      'method': 'finishSession',
      'success': success,
      'notifyTitle': notifyTitle,
      'notifyBody': notifyBody,
    });
  }

  @override
  Future<void> acknowledgeExpiration({int? sessionToken}) async {}

  Future<void> close() => _events.close();
}

class _ControllableImageProcessor extends ImageDownloadProcessor {
  _ControllableImageProcessor(
    super.dState,
    super.cacheController, {
    required this.onFetchImageInfo,
    required this.onDownloadToPath,
    super.onPersistShowKey,
    super.transientRetryDelays = const <Duration>[
      Duration(milliseconds: 5),
      Duration(milliseconds: 10),
      Duration(milliseconds: 15),
      Duration(milliseconds: 20),
    ],
  }) : super(
          downloader: ResumableFileDownloader(Dio()),
          nodeConnectionRetryDelay: const Duration(milliseconds: 5),
        );

  final Future<GalleryImage> Function(
    String href,
    int itemSer,
    GalleryImage image,
    int gid,
    String? sourceId,
    String? showKey,
  ) onFetchImageInfo;

  final Future<void> Function(
    String url,
    String parentPath,
    String fileNameWithoutExtension,
    int gid,
    CancelToken? cancelToken,
    Future<void> Function(String fileName)? onDownloadCompleteWithFileName,
    ProgressCallback? progressCallback,
    void Function(int bytes)? onNetworkBytesReceived,
  ) onDownloadToPath;

  @override
  Future<GalleryImage> fetchImageInfo(
    String href, {
    required int itemSer,
    required GalleryImage image,
    required int gid,
    String? sourceId,
    CancelToken? cancelToken,
    String? showKey,
  }) =>
      onFetchImageInfo(href, itemSer, image, gid, sourceId, showKey);

  @override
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
  }) =>
      onDownloadToPath(
        url,
        parentPath,
        fileNameWithoutExtension,
        gid,
        cancelToken,
        onDownloadCompleteWithFileName,
        progressCallback,
        onNetworkBytesReceived,
      );
}

class _ScenarioImageProcessor extends ImageDownloadProcessor {
  _ScenarioImageProcessor(
    super.dState,
    super.cacheController, {
    required this.onPageDownload,
    super.onPersistShowKey,
  }) : super(
          downloader: ResumableFileDownloader(Dio()),
          nodeConnectionRetryDelay: const Duration(milliseconds: 2),
          transientRetryDelays: const <Duration>[
            Duration(milliseconds: 2),
            Duration(milliseconds: 2),
            Duration(milliseconds: 2),
            Duration(milliseconds: 2),
          ],
        );

  final Future<void> Function(
    int gid,
    int ser,
    bool reDownload,
    String parentPath,
    CancelToken? cancelToken,
    Future<void> Function(String fileName)? onComplete,
    Future<void> Function(int gid, GalleryImage image, String? fileName, int? status)?
        putImageTask,
  ) onPageDownload;

  @override
  Future<int> fetchFirstPageCount(
    String url, {
    CancelToken? cancelToken,
  }) async =>
      20;

  @override
  Future<GalleryImage?> checkAndGetImageList(
    int gid,
    int itemSer,
    int fileCount,
    int firstPageCount,
    String? url, {
    CancelToken? cancelToken,
    Function? addAllImagesCallback,
    Function? getImageObjCallback,
  }) async =>
      GalleryImage(
        ser: itemSer,
        token: 'tok-$itemSer',
        href: 'https://e-hentai.org/s/tok$itemSer/$gid-$itemSer',
      );

  @override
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
  }) =>
      onPageDownload(
        gid,
        preImage.ser,
        reDownload,
        downloadParentPath,
        cancelToken,
        onDownloadCompleteWithFileName,
        putImageTaskCallback,
      );
}

Future<void> _waitUntil(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 4),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('Condition not met within $timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Dio timeouts and dynamic globalDioConfig', () {
    late DioHttpConfig previousConfig;

    setUp(() {
      Get.testMode = true;
      Get.put<EhSettingService>(_FakeEhSettingService());
      Api.cacheOption = CacheOptions(store: MemCacheStore());
      previousConfig = globalDioConfig;
      DioHttpClient.resetClients();
    });

    tearDown(() {
      DioHttpClient.resetClients();
      globalDioConfig = previousConfig;
      Get.reset();
    });

    test('AppDio interprets DioHttpConfig timeouts in milliseconds, not seconds', () {
      final ehDio = AppDio(dioConfig: ehDioConfig);
      expect(ehDio.options.connectTimeout, const Duration(milliseconds: 10000));
      expect(ehDio.options.sendTimeout, const Duration(milliseconds: 8000));
      expect(ehDio.options.receiveTimeout, const Duration(milliseconds: 20000));

      final exDio = AppDio(dioConfig: exDioConfig);
      expect(exDio.options.connectTimeout, const Duration(milliseconds: 15000));
      expect(exDio.options.sendTimeout, const Duration(milliseconds: 8000));
      expect(exDio.options.receiveTimeout, const Duration(milliseconds: 25000));

      final defaultDio = AppDio(dioConfig: const DioHttpConfig());
      expect(defaultDio.options.connectTimeout, const Duration(minutes: 1));
      expect(defaultDio.options.sendTimeout, const Duration(minutes: 1));
      expect(defaultDio.options.receiveTimeout, const Duration(minutes: 1));

      switchGlobalDioConfig(true);
      expect(globalDioConfig.connectTimeout, exDioConfig.connectTimeout);
      expect(globalDioConfig.sendTimeout, exDioConfig.sendTimeout);
      expect(globalDioConfig.receiveTimeout, exDioConfig.receiveTimeout);
    });

    test('ImageDownloadProcessor dynamically follows globalDioConfig changes and client resets',
        () {
      final state = DownloadState();
      final cache = _FakeCacheController();
      globalDioConfig = const DioHttpConfig(
        baseUrl: 'https://e-hentai.org',
        proxy: 'DIRECT',
        connectTimeout: 10000,
      );
      final processor = ImageDownloadProcessor(state, cache);
      final initialDio = processor.activeDio;
      expect(initialDio.options.baseUrl, 'https://e-hentai.org');
      expect(initialDio.options.connectTimeout, const Duration(seconds: 10));

      // Simulate runtime proxy / site / SNI change + resetClients().
      globalDioConfig = globalDioConfig.copyWith(
        baseUrl: 'https://exhentai.org',
        proxy: 'PROXY 127.0.0.1:7890',
        sniGeneration: 2,
        connectTimeout: 15000,
      );
      DioHttpClient.resetClients();

      final updatedDio = processor.activeDio;
      expect(identical(updatedDio, initialDio), isFalse);
      expect(updatedDio.options.baseUrl, 'https://exhentai.org');
      expect(updatedDio.options.connectTimeout, const Duration(seconds: 15));

      // Injected custom downloader remains pinned for unit tests.
      final customDio = Dio(BaseOptions(baseUrl: 'https://custom.invalid'));
      final injectedProcessor = ImageDownloadProcessor(
        state,
        cache,
        downloader: ResumableFileDownloader(customDio),
      );
      expect(identical(injectedProcessor.activeDio, customDio), isTrue);
    });
  });

  group('ImageDownloadProcessor retry, sourceId memory, showKey persistence, and error classification',
      () {
    test('classifies all error categories accurately', () {
      expect(
        ImageDownloadProcessor.classifyImageDownloadError(
          DioException.requestCancelled(
            requestOptions: RequestOptions(path: '/'),
            reason: 'cancelled',
          ),
        ),
        ImageDownloadErrorKind.cancel,
      );
      expect(
        ImageDownloadProcessor.classifyImageDownloadError(CancelException()),
        ImageDownloadErrorKind.cancel,
      );
      expect(
        ImageDownloadProcessor.classifyImageDownloadError(
          EhError(type: EhErrorType.image509),
        ),
        ImageDownloadErrorKind.rateLimitOrQuota,
      );
      expect(
        ImageDownloadProcessor.classifyImageDownloadError(
          DioException.badResponse(
            statusCode: 429,
            requestOptions: RequestOptions(path: '/'),
            response: Response<void>(
              requestOptions: RequestOptions(path: '/'),
              statusCode: 429,
            ),
          ),
        ),
        ImageDownloadErrorKind.rateLimitOrQuota,
      );
      for (final err in <Object>[
        DioException.connectionTimeout(
          timeout: const Duration(seconds: 10),
          requestOptions: RequestOptions(path: '/'),
        ),
        DioException.receiveTimeout(
          timeout: const Duration(seconds: 20),
          requestOptions: RequestOptions(path: '/'),
        ),
        DioException.sendTimeout(
          timeout: const Duration(seconds: 8),
          requestOptions: RequestOptions(path: '/'),
        ),
        DioException.connectionError(
          requestOptions: RequestOptions(path: '/'),
          reason: 'dead H@H node',
        ),
        DioException.badCertificate(
          requestOptions: RequestOptions(path: '/'),
        ),
        const SocketException('Connection refused'),
        const HandshakeException('TLS failed'),
        TimeoutException('timed out'),
        NetworkException(message: 'timeout'),
      ]) {
        expect(
          ImageDownloadProcessor.classifyImageDownloadError(err),
          ImageDownloadErrorKind.nodeConnection,
          reason: 'Expected nodeConnection for $err',
        );
      }

      for (final err in <Object>[
        DioException.badResponse(
          statusCode: 503,
          requestOptions: RequestOptions(path: '/'),
          response: Response<void>(
            requestOptions: RequestOptions(path: '/'),
            statusCode: 503,
          ),
        ),
        const ResumableDownloadException('truncated'),
        const io.HttpException('Connection closed while receiving data'),
        BadServiceException(message: '502', code: 502),
      ]) {
        expect(
          ImageDownloadProcessor.classifyImageDownloadError(err),
          ImageDownloadErrorKind.transient,
          reason: 'Expected transient for $err',
        );
      }

      for (final err in <Object>[
        const FileSystemException('SAF write failed'),
        DioException(
          requestOptions: RequestOptions(path: '/'),
          error: const FileSystemException('No space left on device'),
        ),
        CloudflareChallengeException(),
        EhError(type: EhErrorType.banned),
        UnauthorisedException(),
      ]) {
        expect(
          ImageDownloadProcessor.classifyImageDownloadError(err),
          ImageDownloadErrorKind.fatal,
          reason: 'Expected fatal for $err',
        );
      }

      expect(
        ImageDownloadProcessor.defaultNodeConnectionRetryDelay,
        const Duration(milliseconds: 300),
      );
      expect(
        ImageDownloadProcessor.defaultTransientRetryDelays,
        const <Duration>[
          Duration(seconds: 2),
          Duration(seconds: 4),
          Duration(seconds: 8),
          Duration(seconds: 16),
        ],
      );
      expect(ImageDownloadProcessor.defaultMaxRetries, 4);
    });

    test('chains fresh memory sourceId across consecutive H@H node failures and persists showKey',
        () async {
      final state = DownloadState();
      final store = _MemoryTaskStore();
      final taskManager = DownloadTaskManager(state, taskStore: store);
      final cache = _FakeCacheController();
      const gid = 2001;
      final initialTask = GalleryTask(
        gid: gid,
        token: 'abcdef1234',
        title: 'Test Gallery',
        dirPath: '/tmp/g2001',
        fileCount: 2,
        status: TaskStatus.running.value,
      );
      state.galleryTaskMap[gid] = initialTask;
      store.galleries[gid] = initialTask;
      final token = CancelToken();
      state.cancelTokenMap[gid] = token;

      final requestedSourceIds = <String?>[];
      final requestedShowKeys = <String?>[];
      var fetchAttempt = 0;

      final processor = _ControllableImageProcessor(
        state,
        cache,
        onPersistShowKey: (targetGid, key) async {
          await taskManager.updateGalleryShowKey(targetGid, key);
        },
        onFetchImageInfo: (href, ser, image, g, sourceId, showKey) async {
          requestedSourceIds.add(sourceId);
          requestedShowKeys.add(showKey);
          fetchAttempt++;
          return image.copyWith(
            imageUrl: 'https://node-$fetchAttempt.hath.network/p1.jpg'.oN,
            sourceId: 'nl-node-$fetchAttempt'.oN,
            showKey: 'sk-v$fetchAttempt'.oN,
          );
        },
        onDownloadToPath: (
          url,
          parentPath,
          name,
          g,
          cancelToken,
          onComplete,
          progressCallback,
          onNetworkBytesReceived,
        ) async {
          if (fetchAttempt < 3) {
            throw DioException.connectionTimeout(
              timeout: const Duration(seconds: 10),
              requestOptions: RequestOptions(path: url),
            );
          }
          onNetworkBytesReceived?.call(512);
          progressCallback?.call(512, 512);
          await onComplete?.call('$name.jpg');
        },
      );

      String? completedFile;
      await processor.downloadImageFlow(
        const GalleryImage(
          ser: 1,
          href: 'https://e-hentai.org/s/abc/2001-1',
        ),
        GalleryImageTask(
          gid: gid,
          token: 'abc',
          ser: 1,
          sourceId: 'stale-db-nl',
        ),
        gid,
        '/tmp/g2001',
        2,
        cancelToken: token,
        onDownloadCompleteWithFileName: (fileName) async {
          completedFile = fileName;
        },
      );

      expect(completedFile, '0001.jpg');
      // Attempt 0: fresh fetch (no sourceId) -> returns nl-node-1
      // Retry 1 (kMaxReDownloadRetries == 1): uses memory nl-node-1 (NOT stale-db-nl!) -> returns nl-node-2
      // Retry 2: uses memory nl-node-2 -> returns nl-node-3 -> succeeds!
      expect(requestedSourceIds, [null, 'nl-node-1', 'nl-node-2']);
      // Subsequent attempts read the latest updated showKey from dState.showKeyMap.
      expect(requestedShowKeys, [null, 'sk-v1', 'sk-v2']);
      // showKey was written back to galleryTaskMap and persisted to store.
      expect(state.showKeyMap[gid], 'sk-v3');
      expect(state.galleryTaskMap[gid]?.showKey, 'sk-v3');
      expect(store.galleries[gid]?.showKey, 'sk-v3');
      // Retry counters, memory sourceId, and in-flight downloadCounts cleaned on completion.
      expect(state.reDownloadCounts, isEmpty);
      expect(state.imageSourceIds, isEmpty);
      expect(state.downloadCounts, isEmpty);
      expect(state.receivedBytes[gid], 512);
    });

    test('403 link refresh updates memory sourceId and persists showKey before subsequent retry',
        () async {
      final state = DownloadState();
      final cache = _FakeCacheController();
      const gid = 2002;
      state.galleryTaskMap[gid] = GalleryTask(
        gid: gid,
        token: 'tok',
        title: '403 Test',
        dirPath: '/tmp/g2002',
        fileCount: 1,
        status: TaskStatus.running.value,
      );
      final persistedShowKeys = <String>[];
      final token = CancelToken();
      state.cancelTokenMap[gid] = token;

      final requestedSourceIds = <String?>[];
      var fetchCount = 0;
      var downloadAttempt = 0;

      final processor = _ControllableImageProcessor(
        state,
        cache,
        onPersistShowKey: (targetGid, key) async {
          persistedShowKeys.add(key);
          state.galleryTaskMap[targetGid] =
              state.galleryTaskMap[targetGid]!.copyWith(showKey: key);
        },
        onFetchImageInfo: (href, ser, image, g, sourceId, showKey) async {
          requestedSourceIds.add(sourceId);
          fetchCount++;
          return image.copyWith(
            imageUrl: 'https://node-$fetchCount.hath.network/p1.jpg'.oN,
            sourceId: 'nl-$fetchCount'.oN,
            showKey: 'sk-$fetchCount'.oN,
          );
        },
        onDownloadToPath: (
          url,
          parentPath,
          name,
          g,
          cancelToken,
          onComplete,
          progressCallback,
          onNetworkBytesReceived,
        ) async {
          downloadAttempt++;
          if (downloadAttempt == 1) {
            throw DioException.badResponse(
              statusCode: 403,
              requestOptions: RequestOptions(path: url),
              response: Response<void>(
                requestOptions: RequestOptions(path: url),
                statusCode: 403,
              ),
            );
          }
          if (downloadAttempt == 2) {
            // The refreshed URL from handleExpiredLink hits a dead node!
            throw const SocketException('node unreachable');
          }
          await onComplete?.call('$name.jpg');
        },
      );

      await processor.downloadImageFlow(
        const GalleryImage(ser: 1, href: 'https://e-hentai.org/s/x/2002-1'),
        GalleryImageTask(
          gid: gid,
          token: 'x',
          ser: 1,
          imageUrl: 'https://expired.hath.network/p1.jpg',
          sourceId: 'nl-initial',
        ),
        gid,
        '/tmp/g2002',
        2,
        cancelToken: token,
      );

      // 403 branch used nl-initial -> received nl-1 and persisted sk-1;
      // then socket failure retry used the updated memory nl-1 -> received nl-2 and persisted sk-2!
      expect(requestedSourceIds, ['nl-initial', 'nl-1']);
      expect(persistedShowKeys, ['sk-1', 'sk-2']);
      expect(state.galleryTaskMap[gid]?.showKey, 'sk-2');
    });

    test('enforces single-layer max 4 retries (5 attempts total) and never retries 509/429/fatal I/O',
        () async {
      Future<int> runWithError(Object errorToThrow) async {
        final state = DownloadState();
        final cache = _FakeCacheController();
        final token = CancelToken();
        state.cancelTokenMap[10] = token;
        var attempts = 0;

        final processor = _ControllableImageProcessor(
          state,
          cache,
          onFetchImageInfo: (href, ser, image, g, sourceId, showKey) async =>
              image.copyWith(
            imageUrl: 'https://node.hath.network/p1.jpg'.oN,
            sourceId: 'nl-1'.oN,
          ),
          onDownloadToPath: (
            url,
            parentPath,
            name,
            g,
            cancelToken,
            onComplete,
            progressCallback,
            onNetworkBytesReceived,
          ) async {
            attempts++;
            throw errorToThrow;
          },
        );

        await expectLater(
          processor.downloadImageFlow(
            const GalleryImage(ser: 1, href: 'https://e-hentai.org/s/a/10-1'),
            null,
            10,
            '/tmp/g10',
            2,
            cancelToken: token,
          ),
          throwsA(same(errorToThrow)),
        );
        return attempts;
      }

      // Node connection error: 1 initial + 4 retries = 5 attempts (NOT 2x4).
      expect(
        await runWithError(const SocketException('dead node')),
        5,
      );
      // Transient 503 error: 1 initial + 4 retries = 5 attempts.
      expect(
        await runWithError(
          DioException.badResponse(
            statusCode: 503,
            requestOptions: RequestOptions(path: '/'),
            response: Response<void>(
              requestOptions: RequestOptions(path: '/'),
              statusCode: 503,
            ),
          ),
        ),
        5,
      );
      // 509 / 429 / fatal FileSystemException: 1 attempt only, zero retries.
      expect(await runWithError(EhError(type: EhErrorType.image509)), 1);
      expect(
        await runWithError(BadRequestException(message: 'Too Many', code: 429)),
        1,
      );
      expect(
        await runWithError(const FileSystemException('SAF write failed')),
        1,
      );
    });

    test('monotonic receivedBytes never regresses across retries and clears downloadCounts in finally',
        () async {
      final state = DownloadState();
      final monitor = DownloadMonitor(state);
      final cache = _FakeCacheController();
      final token = CancelToken();
      state.cancelTokenMap[55] = token;
      var attempt = 0;

      final processor = _ControllableImageProcessor(
        state,
        cache,
        onFetchImageInfo: (href, ser, image, g, sourceId, showKey) async =>
            image.copyWith(imageUrl: 'https://node.hath.network/p1.jpg'.oN),
        onDownloadToPath: (
          url,
          parentPath,
          name,
          g,
          cancelToken,
          onComplete,
          progressCallback,
          onNetworkBytesReceived,
        ) async {
          attempt++;
          if (attempt == 1) {
            // Simulates resuming from 5000-byte .part with only 200 new bytes before failing.
            onNetworkBytesReceived?.call(200);
            progressCallback?.call(5200, 10000);
            monitor.updateDownloadSpeed(55);
            expect(state.receivedBytes[55], 200);
            expect(state.downloadCounts['55_1'], 5200);
            expect(state.downloadSpeeds[55], '200.00 B');
            throw const ResumableDownloadException('stream cut');
          }
          // Retry starts fresh from 0 in downloadCounts, but receivedBytes advances monotonically!
          expect(state.downloadCounts['55_1'], isNull);
          onNetworkBytesReceived?.call(300);
          progressCallback?.call(300, 10000);
          monitor.updateDownloadSpeed(55);
          expect(state.receivedBytes[55], 500);
          expect(state.downloadSpeeds[55], '250.00 B');
          await onComplete?.call('$name.jpg');
        },
      );

      await processor.downloadImageFlow(
        const GalleryImage(ser: 1, href: 'https://e-hentai.org/s/a/55-1'),
        null,
        55,
        '/tmp/g55',
        2,
        cancelToken: token,
      );

      expect(state.receivedBytes[55], 500);
      expect(state.downloadCounts, isEmpty);
    });

    test('cancelling CancelToken during long retry backoff aborts immediately', () async {
      final state = DownloadState();
      final cache = _FakeCacheController();
      final token = CancelToken();
      state.cancelTokenMap[66] = token;
      final firstAttemptFailed = Completer<void>();

      final processor = _ControllableImageProcessor(
        state,
        cache,
        transientRetryDelays: const <Duration>[Duration(seconds: 30)],
        onFetchImageInfo: (href, ser, image, g, sourceId, showKey) async =>
            image.copyWith(imageUrl: 'https://node.hath.network/p1.jpg'.oN),
        onDownloadToPath: (
          url,
          parentPath,
          name,
          g,
          cancelToken,
          onComplete,
          progressCallback,
          onNetworkBytesReceived,
        ) async {
          if (!firstAttemptFailed.isCompleted) {
            firstAttemptFailed.complete();
          }
          throw const ResumableDownloadException('cut');
        },
      );

      final future = processor.downloadImageFlow(
        const GalleryImage(ser: 1, href: 'https://e-hentai.org/s/a/66-1'),
        null,
        66,
        '/tmp/g66',
        2,
        cancelToken: token,
      );

      await firstAttemptFailed.future;
      await Future<void>.delayed(const Duration(milliseconds: 10));
      token.cancel('user paused');

      await expectLater(
        future,
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.cancel,
          ),
        ),
      ).timeout(const Duration(seconds: 1));
    });

    test('cancelled worker resuming after clearDioCache does not mutate reDownloadCounts',
        () async {
      final state = DownloadState();
      final cacheGate = Completer<void>();
      final cacheStarted = Completer<void>();
      final cache = _GatedCacheController(
        onClear: () async {
          cacheStarted.complete();
          await cacheGate.future;
        },
      );
      final token = CancelToken();
      state.cancelTokenMap[77] = token;

      final processor = _ControllableImageProcessor(
        state,
        cache,
        onFetchImageInfo: (href, ser, image, g, sourceId, showKey) async =>
            throw StateError('Should not fetch after cancel'),
        onDownloadToPath: (
          url,
          parentPath,
          name,
          g,
          cancelToken,
          onComplete,
          progressCallback,
          onNetworkBytesReceived,
        ) async =>
            throw StateError('Should not download after cancel'),
      );

      final future = processor.downloadImageFlow(
        const GalleryImage(ser: 1, href: 'https://e-hentai.org/s/a/77-1'),
        null,
        77,
        '/tmp/g77',
        2,
        reDownload: true,
        cancelToken: token,
      );

      await cacheStarted.future;
      token.cancel('paused mid cache clear');
      cacheGate.complete();

      await expectLater(
        future,
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.cancel,
          ),
        ),
      );
      expect(state.reDownloadCounts, isEmpty);
    });

    test('cancelled worker resuming after showKey persistence aborts before TaskStatus.running writes in both initial and 403 paths',
        () async {
      // 1) Initial getImageDownloadInfo path (with direct putImageTaskCallback & addAllImagesCallback).
      {
        final state = DownloadState();
        final cache = _FakeCacheController();
        final token = CancelToken();
        state.cancelTokenMap[78] = token;
        final persistStarted = Completer<void>();
        final persistGate = Completer<void>();
        final writtenStatuses = <int?>[];
        var addAllImagesCalls = 0;

        final processor = _ControllableImageProcessor(
          state,
          cache,
          onPersistShowKey: (gid, showKey) async {
            persistStarted.complete();
            await persistGate.future;
          },
          onFetchImageInfo: (href, ser, image, g, sourceId, showKey) async =>
              image.copyWith(
            imageUrl: 'https://node.hath.network/p1.jpg'.oN,
            sourceId: 'nl-1'.oN,
            showKey: 'sk-new'.oN,
          ),
          onDownloadToPath: (
            url,
            parentPath,
            name,
            g,
            cancelToken,
            onComplete,
            progressCallback,
            onNetworkBytesReceived,
          ) async =>
              throw StateError('Should not start file download after cancel'),
        );

        final future = processor.getImageDownloadInfo(
          const GalleryImage(ser: 1, href: 'https://e-hentai.org/s/a/78-1'),
          null,
          78,
          2,
          cancelToken: token,
          addAllImagesCallback: (int gid, List<GalleryImage> images) {
            addAllImagesCalls++;
          },
          putImageTaskCallback: (int gid, GalleryImage image, String? fileName,
              int? status) async {
            writtenStatuses.add(status);
          },
        );

        await persistStarted.future;
        token.cancel('paused while persisting showKey');
        persistGate.complete();

        await expectLater(
          future,
          throwsA(
            isA<DioException>().having(
              (e) => e.type,
              'type',
              DioExceptionType.cancel,
            ),
          ),
        );
        expect(addAllImagesCalls, 0);
        expect(writtenStatuses, isNot(contains(TaskStatus.running.value)));
        expect(writtenStatuses, isEmpty);
      }

      // 2) 403 handleExpiredLink path.
      {
        final state = DownloadState();
        final cache = _FakeCacheController();
        final token = CancelToken();
        state.cancelTokenMap[79] = token;
        final persistStarted = Completer<void>();
        final persistGate = Completer<void>();
        final writtenStatuses = <int?>[];

        final processor = _ControllableImageProcessor(
          state,
          cache,
          onPersistShowKey: (gid, showKey) async {
            persistStarted.complete();
            await persistGate.future;
          },
          onFetchImageInfo: (href, ser, image, g, sourceId, showKey) async =>
              image.copyWith(
            imageUrl: 'https://node-refreshed.hath.network/p1.jpg'.oN,
            sourceId: 'nl-refreshed'.oN,
            showKey: 'sk-403'.oN,
          ),
          onDownloadToPath: (
            url,
            parentPath,
            name,
            g,
            cancelToken,
            onComplete,
            progressCallback,
            onNetworkBytesReceived,
          ) async {
            if (url.contains('expired')) {
              throw DioException.badResponse(
                statusCode: 403,
                requestOptions: RequestOptions(path: url),
                response: Response<void>(
                  requestOptions: RequestOptions(path: url),
                  statusCode: 403,
                ),
              );
            }
            throw StateError('Should not download refreshed URL after cancel');
          },
        );

        final future = processor.downloadImageFlow(
          const GalleryImage(ser: 1, href: 'https://e-hentai.org/s/a/79-1'),
          GalleryImageTask(
            gid: 79,
            token: 'a',
            ser: 1,
            imageUrl: 'https://expired.hath.network/p1.jpg',
            sourceId: 'nl-old',
          ),
          79,
          '/tmp/g79',
          2,
          cancelToken: token,
          putImageTaskCallback: (gid, image, fileName, status) async {
            writtenStatuses.add(status);
          },
        );

        await persistStarted.future;
        token.cancel('paused while persisting showKey in 403 refresh');
        persistGate.complete();

        await expectLater(
          future,
          throwsA(
            isA<DioException>().having(
              (e) => e.type,
              'type',
              DioExceptionType.cancel,
            ),
          ),
        );
        expect(writtenStatuses, isNot(contains(TaskStatus.running.value)));
        expect(writtenStatuses, isEmpty);
      }
    });
  });

  group('DownloadController single-image isolation, 3-round auto-recovery, and pause finalization',
      () {
    late Directory tempRoot;
    late _MemoryTaskStore store;
    late _FakeBgBridge bgBridge;
    late IosBackgroundDownloadService bgService;
    late _FakeEhSettingService settings;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('eros-stall-ctrl-');
      Get.testMode = true;
      settings = _FakeEhSettingService();
      Get.put<EhSettingService>(settings);
      Get.put<CacheController>(_FakeCacheController());
      store = _MemoryTaskStore();
      bgBridge = _FakeBgBridge();
      bgService = IosBackgroundDownloadService(
        bridge: bgBridge,
        isSupportedPlatform: true,
        throttleInterval: Duration.zero,
      );
    });

    tearDown(() async {
      await bgService.dispose();
      await bgBridge.close();
      Get.reset();
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    Future<GalleryTask> seedGallery(int gid, int fileCount) async {
      final dir = await Directory(path.join(tempRoot.path, 'g_$gid'))
          .create(recursive: true);
      final task = GalleryTask(
        gid: gid,
        token: 'tok$gid',
        url: '/g/$gid/tok$gid/',
        title: 'Gallery $gid',
        dirPath: dir.path,
        fileCount: fileCount,
        completCount: 0,
        status: TaskStatus.enqueued.value,
      );
      store.galleries[gid] = task;
      return task;
    }

    Future<void> writePageFile(
      String dirPath,
      int gid,
      int ser,
      Future<void> Function(int gid, GalleryImage image, String? fileName, int? status)?
          putImageTask,
      Future<void> Function(String fileName)? onComplete,
    ) async {
      final fileName = '${ser.toString().padLeft(4, '0')}.jpg';
      await File(path.join(dirPath, fileName)).writeAsBytes(<int>[1, 2, 3, 4]);
      await putImageTask?.call(
        gid,
        GalleryImage(ser: ser, token: 'tok-$ser'),
        fileName,
        TaskStatus.complete.value,
      );
      await onComplete?.call(fileName);
    }

    test('isolates failing page so other pages finish, then auto-recovers missing page with reDownload=true',
        () async {
      final task = await seedGallery(301, 3);
      var page2Attempts = 0;
      final page2ReDownloadFlags = <bool>[];
      final completedPages = <int>[];

      final controller = DownloadController(
        taskStore: store,
        storageAdapterOverride: StorageAdapter(taskStore: store),
        iosBackgroundDownloadServiceOverride: bgService,
        autoRecoveryDelay: const Duration(milliseconds: 25),
        skipAsyncInit: true,
        imageProcessorBuilder: (state, cache, persistShowKey) =>
            _ScenarioImageProcessor(
          state,
          cache,
          onPersistShowKey: persistShowKey,
          onPageDownload: (gid, ser, reDownload, parentPath, cancelToken,
              onComplete, putImageTask) async {
            if (ser == 2) {
              page2Attempts++;
              page2ReDownloadFlags.add(reDownload);
              if (page2Attempts == 1) {
                throw const SocketException('dead H@H node');
              }
            }
            completedPages.add(ser);
            await writePageFile(parentPath, gid, ser, putImageTask, onComplete);
          },
        ),
      );
      controller.onInit();
      addTearDown(controller.onClose);

      controller.dState.galleryTaskMap[task.gid] = task;
      controller.addGalleryTaskForTest(task, groupCount: 3, userInitiated: true);

      await _waitUntil(
        () =>
            controller.dState.galleryTaskMap[301]?.status ==
                TaskStatus.complete.value &&
            !controller.gallerySlotManager.isGalleryActive(301),
      );

      expect(completedPages.toSet(), {1, 2, 3});
      expect(page2Attempts, 2);
      // Auto-recovery round forces reDownload: true on missing pages.
      expect(page2ReDownloadFlags.last, isTrue);
      expect(controller.dState.quickRestartCounts, isEmpty);
      expect(controller.dState.imageSourceIds, isEmpty);
      expect(controller.dState.receivedBytes, isEmpty);
      expect(controller.gallerySlotManager.isGalleryActive(301), isFalse);
      await _waitUntil(
        () => bgBridge.calls.any((c) => c['method'] == 'finishSession'),
      );
      expect(
        bgBridge.calls.lastWhere((c) => c['method'] == 'finishSession')['success'],
        isTrue,
      );
    });

    test('pauses gallery after 3 failed recovery rounds, sets localized errInfo, releases slot for next gallery, and resets count on manual resume',
        () async {
      await L10n.load(const Locale('zh', 'CN'));
      addTearDown(() => L10n.load(const Locale('en')));

      final task1 = await seedGallery(401, 3);
      final task2 = await seedGallery(402, 1);
      var page2Calls = 0;
      var allowPage2Success = false;

      final controller = DownloadController(
        taskStore: store,
        storageAdapterOverride: StorageAdapter(taskStore: store),
        iosBackgroundDownloadServiceOverride: bgService,
        autoRecoveryDelay: const Duration(milliseconds: 20),
        skipAsyncInit: true,
        imageProcessorBuilder: (state, cache, persistShowKey) =>
            _ScenarioImageProcessor(
          state,
          cache,
          onPersistShowKey: persistShowKey,
          onPageDownload: (gid, ser, reDownload, parentPath, cancelToken,
              onComplete, putImageTask) async {
            if (gid == 401 && ser == 2 && !allowPage2Success) {
              page2Calls++;
              throw DioException.connectionTimeout(
                timeout: const Duration(seconds: 10),
                requestOptions: RequestOptions(path: '/$gid/$ser'),
              );
            }
            await writePageFile(parentPath, gid, ser, putImageTask, onComplete);
          },
        ),
      );
      controller.onInit();
      addTearDown(controller.onClose);

      controller.dState.galleryTaskMap[task1.gid] = task1;
      controller.dState.galleryTaskMap[task2.gid] = task2;
      controller.addGalleryTaskForTest(task1, groupCount: 3, userInitiated: true);
      controller.addGalleryTaskForTest(task2, groupCount: 1, userInitiated: true);

      // Wait until gallery 401 exhausts initial + 3 recovery rounds and pauses,
      // releasing its slot so waiting gallery 402 automatically runs and completes!
      await _waitUntil(
        () =>
            controller.dState.galleryTaskMap[401]?.status ==
                TaskStatus.paused.value &&
            controller.dState.galleryTaskMap[402]?.status ==
                TaskStatus.complete.value,
      );

      // 1 initial round + 3 auto-recovery rounds = 4 total page attempts.
      expect(page2Calls, 4);
      expect(controller.dState.galleryTaskMap[401]?.completCount, 2);
      expect(
        controller.dState.errInfoMap[401],
        '缺 1 张，节点连接失败',
      );
      expect(controller.dState.quickRestartCounts[401], isNull);
      expect(controller.gallerySlotManager.isGalleryActive(401), isFalse);

      // Manual resume resets recovery count, clears errInfo, and finishes page 2.
      allowPage2Success = true;
      controller.dState.quickRestartCounts[401] = 2;
      await controller.galleryTaskResume(401, userInitiated: true);

      await _waitUntil(
        () =>
            controller.dState.galleryTaskMap[401]?.status ==
            TaskStatus.complete.value,
      );
      expect(controller.dState.errInfoMap[401], isNull);
      expect(controller.dState.quickRestartCounts[401], isNull);
    });

    test('manual pause during 2s auto-recovery delay cancels pending recovery timer',
        () async {
      final task = await seedGallery(501, 2);
      var page2Calls = 0;

      final controller = DownloadController(
        taskStore: store,
        storageAdapterOverride: StorageAdapter(taskStore: store),
        iosBackgroundDownloadServiceOverride: bgService,
        autoRecoveryDelay: const Duration(milliseconds: 120),
        skipAsyncInit: true,
        imageProcessorBuilder: (state, cache, persistShowKey) =>
            _ScenarioImageProcessor(
          state,
          cache,
          onPersistShowKey: persistShowKey,
          onPageDownload: (gid, ser, reDownload, parentPath, cancelToken,
              onComplete, putImageTask) async {
            if (ser == 2) {
              page2Calls++;
              throw const SocketException('dead node');
            }
            await writePageFile(parentPath, gid, ser, putImageTask, onComplete);
          },
        ),
      );
      controller.onInit();
      addTearDown(controller.onClose);

      controller.dState.galleryTaskMap[task.gid] = task;
      controller.addGalleryTaskForTest(task, groupCount: 2, userInitiated: true);

      // Wait until round 1 schedules auto-recovery (quickRestartCounts == 1).
      await _waitUntil(() => controller.dState.quickRestartCounts[501] == 1);
      expect(page2Calls, 1);

      // User manually pauses during the cooldown window.
      await controller.galleryTaskPaused(501);
      await Future<void>.delayed(const Duration(milliseconds: 220));

      expect(page2Calls, 1);
      expect(
        controller.dState.galleryTaskMap[501]?.status,
        TaskStatus.paused.value,
      );
      expect(controller.dState.quickRestartCounts[501], isNull);
    });

    test('fatal local I/O error fails gallery immediately without auto-recovery rounds',
        () async {
      final task = await seedGallery(601, 2);
      var page2Calls = 0;

      final controller = DownloadController(
        taskStore: store,
        storageAdapterOverride: StorageAdapter(taskStore: store),
        iosBackgroundDownloadServiceOverride: bgService,
        autoRecoveryDelay: const Duration(milliseconds: 20),
        skipAsyncInit: true,
        imageProcessorBuilder: (state, cache, persistShowKey) =>
            _ScenarioImageProcessor(
          state,
          cache,
          onPersistShowKey: persistShowKey,
          onPageDownload: (gid, ser, reDownload, parentPath, cancelToken,
              onComplete, putImageTask) async {
            if (ser == 2) {
              page2Calls++;
              throw const FileSystemException('Unable to write to SAF');
            }
            await writePageFile(parentPath, gid, ser, putImageTask, onComplete);
          },
        ),
      );
      controller.onInit();
      addTearDown(controller.onClose);

      controller.dState.galleryTaskMap[task.gid] = task;
      controller.addGalleryTaskForTest(task, groupCount: 2, userInitiated: true);

      await _waitUntil(
        () =>
            controller.dState.galleryTaskMap[601]?.status ==
            TaskStatus.failed.value,
      );

      expect(page2Calls, 1);
      expect(controller.dState.quickRestartCounts[601], isNull);
      expect(controller.dState.errInfoMap[601], contains('Unable to write to SAF'));
      expect(controller.gallerySlotManager.isGalleryActive(601), isFalse);
      await _waitUntil(
        () => bgBridge.calls.any((c) => c['method'] == 'finishSession'),
      );
      expect(
        bgBridge.calls.lastWhere((c) => c['method'] == 'finishSession')['success'],
        isFalse,
      );
    });

    test('removeDownloadGalleryTask cleans up receivedBytes, imageSourceIds, and quickRestartCounts',
        () async {
      final task = await seedGallery(701, 2);
      final controller = DownloadController(
        taskStore: store,
        storageAdapterOverride: StorageAdapter(taskStore: store),
        iosBackgroundDownloadServiceOverride: bgService,
        skipAsyncInit: true,
      );
      controller.onInit();
      addTearDown(controller.onClose);

      controller.dState.galleryTaskMap[701] = task;
      controller.dState.receivedBytes[701] = 1024;
      controller.dState.downloadCounts['701_1'] = 512;
      controller.dState.imageSourceIds['701_1'] = 'nl-abc';
      controller.dState.quickRestartCounts[701] = 2;
      controller.dState.errInfoMap[701] = 'err';

      await controller.removeDownloadGalleryTask(
        gid: 701,
        shouldDeleteContent: false,
      );

      expect(controller.dState.receivedBytes, isNot(contains(701)));
      expect(controller.dState.downloadCounts, isEmpty);
      expect(controller.dState.imageSourceIds, isEmpty);
      expect(controller.dState.quickRestartCounts, isNot(contains(701)));
      expect(controller.dState.errInfoMap, isNot(contains(701)));
    });

    test('pause/resume racing while round finalization awaits DB query cannot schedule duplicate recovery',
        () async {
      final dbGate = Completer<void>();
      final dbQueryEntered = Completer<void>();
      var roundFinishedQueryIntercepted = false;
      final gatedStore = _GatedMemoryTaskStore(
        onFindImages: (gid, callIndex) async {
          // Intercept the first query after page 2 fails (inside _onGalleryRoundFinished).
          if (gid == 801 && !roundFinishedQueryIntercepted && callIndex >= 4) {
            roundFinishedQueryIntercepted = true;
            dbQueryEntered.complete();
            await dbGate.future;
          }
        },
      );

      final dir = await Directory(path.join(tempRoot.path, 'g_801'))
          .create(recursive: true);
      final task = GalleryTask(
        gid: 801,
        token: 'tok801',
        url: '/g/801/tok801/',
        title: 'Race Gallery',
        dirPath: dir.path,
        fileCount: 2,
        completCount: 0,
        status: TaskStatus.enqueued.value,
      );
      gatedStore.galleries[801] = task;

      var page2Calls = 0;
      var failPage2 = true;
      final controller = DownloadController(
        taskStore: gatedStore,
        storageAdapterOverride: StorageAdapter(taskStore: gatedStore),
        iosBackgroundDownloadServiceOverride: bgService,
        autoRecoveryDelay: const Duration(milliseconds: 30),
        skipAsyncInit: true,
        imageProcessorBuilder: (state, cache, persistShowKey) =>
            _ScenarioImageProcessor(
          state,
          cache,
          onPersistShowKey: persistShowKey,
          onPageDownload: (gid, ser, reDownload, parentPath, cancelToken,
              onComplete, putImageTask) async {
            if (ser == 2) {
              page2Calls++;
              if (failPage2) {
                throw const SocketException('dead node');
              }
            }
            await writePageFile(parentPath, gid, ser, putImageTask, onComplete);
          },
        ),
      );
      controller.onInit();
      addTearDown(controller.onClose);

      controller.dState.galleryTaskMap[801] = task;
      controller.addGalleryTaskForTest(task, groupCount: 2, userInitiated: true);

      await dbQueryEntered.future.timeout(const Duration(seconds: 3));
      // User pauses while _onGalleryRoundFinished is suspended on DB read!
      await controller.galleryTaskPaused(801);
      // Release DB query -> stale _onGalleryRoundFinished MUST NOT schedule recovery!
      dbGate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(page2Calls, 1);
      expect(
        controller.dState.galleryTaskMap[801]?.status,
        TaskStatus.paused.value,
      );
      expect(controller.dState.quickRestartCounts[801], isNull);

      // Now resume and allow success -> completes cleanly with exactly one more call.
      failPage2 = false;
      await controller.galleryTaskResume(801, userInitiated: true);
      await _waitUntil(
        () =>
            controller.dState.galleryTaskMap[801]?.status ==
            TaskStatus.complete.value,
      );
      expect(page2Calls, 2);
    });

    test('removeDownloadGalleryTask cancels and waits for active worker before deleting directory',
        () async {
      final task = await seedGallery(901, 1);
      final workerStarted = Completer<void>();
      final workerExited = Completer<void>();
      var dirExistedWhenWorkerFinished = false;

      final controller = DownloadController(
        taskStore: store,
        storageAdapterOverride: StorageAdapter(taskStore: store),
        iosBackgroundDownloadServiceOverride: bgService,
        skipAsyncInit: true,
        imageProcessorBuilder: (state, cache, persistShowKey) =>
            _ScenarioImageProcessor(
          state,
          cache,
          onPersistShowKey: persistShowKey,
          onPageDownload: (gid, ser, reDownload, parentPath, cancelToken,
              onComplete, putImageTask) async {
            workerStarted.complete();
            await cancelToken!.whenCancel;
            await Future<void>.delayed(const Duration(milliseconds: 30));
            dirExistedWhenWorkerFinished = await Directory(parentPath).exists();
            workerExited.complete();
            throw DioException.requestCancelled(
              requestOptions: RequestOptions(path: '/$gid/$ser'),
              reason: 'removed',
            );
          },
        ),
      );
      controller.onInit();
      addTearDown(controller.onClose);

      controller.dState.galleryTaskMap[901] = task;
      controller.addGalleryTaskForTest(task, groupCount: 1, userInitiated: true);
      await workerStarted.future.timeout(const Duration(seconds: 3));

      await controller.removeDownloadGalleryTask(
        gid: 901,
        shouldDeleteContent: true,
      );

      expect(workerExited.isCompleted, isTrue);
      expect(dirExistedWhenWorkerFinished, isTrue);
      expect(await Directory(task.dirPath!).exists(), isFalse);
      expect(controller.dState.galleryTaskMap[901], isNull);
    });

    test('removeDownloadGalleryTask defers directory deletion when drain timeout expires before straggler exits',
        () async {
      final task = await seedGallery(902, 1);
      final workerStarted = Completer<void>();
      final releaseStraggler = Completer<void>();

      final controller = DownloadController(
        taskStore: store,
        storageAdapterOverride: StorageAdapter(taskStore: store),
        iosBackgroundDownloadServiceOverride: bgService,
        removeDrainTimeout: const Duration(milliseconds: 30),
        skipAsyncInit: true,
        imageProcessorBuilder: (state, cache, persistShowKey) =>
            _ScenarioImageProcessor(
          state,
          cache,
          onPersistShowKey: persistShowKey,
          onPageDownload: (gid, ser, reDownload, parentPath, cancelToken,
              onComplete, putImageTask) async {
            workerStarted.complete();
            await releaseStraggler.future;
            throw DioException.requestCancelled(
              requestOptions: RequestOptions(path: '/$gid/$ser'),
              reason: 'removed late',
            );
          },
        ),
      );
      controller.onInit();
      addTearDown(controller.onClose);

      controller.dState.galleryTaskMap[902] = task;
      controller.addGalleryTaskForTest(task, groupCount: 1, userInitiated: true);
      await workerStarted.future.timeout(const Duration(seconds: 3));

      await controller.removeDownloadGalleryTask(
        gid: 902,
        shouldDeleteContent: true,
      );

      // DB/task/slot already cleaned up promptly, while directory stays intact
      // and protected against restore / reuse until straggler exits!
      final canonicalDir = path.canonicalize(task.dirPath!);
      expect(controller.dState.galleryTaskMap[902], isNull);
      expect(store.galleries[902], isNull);
      expect(controller.gallerySlotManager.isGalleryActive(902), isFalse);
      expect(await Directory(task.dirPath!).exists(), isTrue);
      expect(controller.deferredDeleteDirsForTest, contains(canonicalDir));
      expect(controller.unretiredOldDirsForTest, contains(canonicalDir));

      // Once straggler finally unwinds, deferred cleanup removes the directory
      // and clears both protection markers.
      releaseStraggler.complete();
      await _waitUntil(
        () =>
            !Directory(task.dirPath!).existsSync() &&
            !controller.deferredDeleteDirsForTest.contains(canonicalDir) &&
            !controller.unretiredOldDirsForTest.contains(canonicalDir),
      );
    });
  });
}

class _GatedMemoryTaskStore extends _MemoryTaskStore {
  _GatedMemoryTaskStore({required this.onFindImages});

  final Future<void> Function(int gid, int callIndex) onFindImages;
  final Map<int, int> _findCounts = <int, int>{};

  @override
  Future<List<GalleryImageTask>> findImageTaskAllByGidIsolate(int gid) async {
    final next = (_findCounts[gid] ?? 0) + 1;
    _findCounts[gid] = next;
    await onFindImages(gid, next);
    return super.findImageTaskAllByGidIsolate(gid);
  }
}
