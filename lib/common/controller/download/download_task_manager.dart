import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:eros_fe/common/controller/cache_controller.dart';
import 'package:eros_fe/common/controller/download/download_cover_resolver.dart';
import 'package:eros_fe/common/controller/download/download_file_path.dart';
import 'package:eros_fe/common/controller/download/storage_adapter.dart';
import 'package:eros_fe/common/controller/download_state.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/store/db/entity/gallery_image_task.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:eros_fe/store/db/isar_helper.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as path;
import 'package:shared_storage/shared_storage.dart' as ss;
import 'package:synchronized/synchronized.dart';

@immutable
class TaskStatus {
  const TaskStatus(this.value);

  final int value;

  static TaskStatus from(int value) => TaskStatus(value);

  static const undefined = TaskStatus(0);
  static const enqueued = TaskStatus(1);
  static const running = TaskStatus(2);
  static const complete = TaskStatus(3);
  static const failed = TaskStatus(4);
  static const canceled = TaskStatus(5);
  static const paused = TaskStatus(6);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }

    return other is TaskStatus && other.value == value;
  }

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() {
    return 'TaskStatus{value: $value}';
  }
}

class DownloadTaskManager {
  DownloadTaskManager(
    this.dState, {
    StorageAdapter? storageAdapter,
    IsarHelper? taskStore,
    Map<int, Lock>? taskLocks,
  })  : storageAdapter = storageAdapter ?? StorageAdapter(taskStore: taskStore),
        taskStore = taskStore ?? isarHelper,
        _taskLocks = taskLocks ?? <int, Lock>{};
  static const int _reconcileConcurrency = 4;

  final DownloadState dState;
  CacheController get cacheController => Get.find();
  final IsarHelper taskStore;
  final StorageAdapter storageAdapter;
  final Map<int, Lock> _taskLocks;

  Lock _lockFor(int gid) => _taskLocks.putIfAbsent(gid, () => Lock());

  /// Serializes metadata/file operations for [gid] against task reconciliation
  /// and completion `.info` writes.
  Future<T> runWithTaskLock<T>(int gid, Future<T> Function() action) =>
      _lockFor(gid).synchronized(action);

  Future<void> _invoke(Function callback,
      [List<Object?> args = const []]) async {
    final result = Function.apply(callback, args);
    if (result is Future) {
      await result;
    }
  }

  void _cancelTask(int gid) {
    dState.taskCancelTokens[gid]?.cancel();
    final cancelToken = dState.cancelTokenMap[gid];
    if (cancelToken != null && !cancelToken.isCancelled) {
      cancelToken.cancel();
    }
  }

  void _resetDownloadStatistics(int gid) {
    dState.downloadCounts
        .removeWhere((key, value) => key.startsWith('${gid}_'));
    dState.receivedBytes.remove(gid);
    dState.lastCounts.remove(gid);
    dState.downloadSpeeds.remove(gid);
    dState.noSpeed.remove(gid);
    dState.imageSourceIds
        .removeWhere((key, value) => key.startsWith('${gid}_'));
  }

  /// 取消当前画廊的活动请求，但保留图片任务和临时文件。
  Future<void> cancelGalleryWork(
    int gid, {
    Function? cancelTimerCallback,
  }) async {
    await _lockFor(gid).synchronized(() async {
      if (cancelTimerCallback != null) {
        await _invoke(cancelTimerCallback, [gid]);
      }
      _cancelTask(gid);
      _resetDownloadStatistics(gid);
    });
  }

  /// 更新任务为已完成
  Future<GalleryTask?> galleryTaskComplete(
    int gid, {
    Function? cancelTimerCallback,
  }) async {
    return _lockFor(gid).synchronized(() async {
      final current = dState.galleryTaskMap[gid] ??
          await taskStore.findGalleryTaskByGidIsolate(gid);
      if (current == null) {
        logger.e('找不到任务: $gid');
        return null;
      }

      if (current.status == TaskStatus.failed.value ||
          current.status == TaskStatus.paused.value ||
          current.status == TaskStatus.canceled.value) {
        return current;
      }

      logger.t('更新任务为已完成');
      if (cancelTimerCallback != null) {
        await _invoke(cancelTimerCallback, [gid]);
      }
      _cancelTask(gid);
      _resetDownloadStatistics(gid);
      dState.quickRestartCounts.remove(gid);
      dState.reDownloadCounts
          .removeWhere((key, value) => key.startsWith('${gid}_'));

      final galleryTask = current.status == TaskStatus.complete.value
          ? current
          : current.copyWith(status: TaskStatus.complete.value);
      dState.galleryTaskMap[gid] = galleryTask;
      await taskStore.putGalleryTaskIsolate(galleryTask);
      await storageAdapter.writeTaskInfoFile(galleryTask);
      return galleryTask;
    });
  }

  /// 暂停任务
  Future<GalleryTask?> galleryTaskPaused(int gid,
      {bool silent = false, Function? cancelTimerCallback}) async {
    return _lockFor(gid).synchronized(() async {
      if (cancelTimerCallback != null) {
        await _invoke(cancelTimerCallback, [gid]);
      }
      logger.t('${dState.cancelTokenMap[gid]?.isCancelled}');
      _cancelTask(gid);
      _resetDownloadStatistics(gid);
      if (silent) {
        return null;
      }
      return _updateStatusLocked(gid, TaskStatus.paused);
    });
  }

  /// 恢复任务
  Future<void> galleryTaskResume(int gid,
      {Function? addGalleryTaskCallback}) async {
    await _lockFor(gid).synchronized(() async {
      final current = dState.galleryTaskMap[gid] ??
          await taskStore.findGalleryTaskByGidIsolate(gid);
      if (current == null) {
        return;
      }
      final galleryTask = await _reconcileTaskLockedSafely(current);
      if (dState.unavailableGalleryFiles.contains(gid) ||
          galleryTask.status == TaskStatus.complete.value) {
        return;
      }

      logger.d('恢复任务 $gid showKey:${galleryTask.showKey}');
      _resetDownloadStatistics(gid);
      final resumeTask = galleryTask.copyWith(
        status: TaskStatus.enqueued.value,
      );
      dState.galleryTaskMap[gid] = resumeTask;
      await taskStore.putGalleryTaskIsolate(resumeTask);
      logger.d('任务状态已重置为enqueued: gid=$gid');

      if (addGalleryTaskCallback != null) {
        logger.d('调用恢复任务回调: gid=$gid');
        await _invoke(addGalleryTaskCallback, [resumeTask]);
      }
    });
  }

  /// 重下任务
  Future<void> galleryTaskRestart(
    int gid, {
    Function? addGalleryTaskCallback,
  }) async {
    await _lockFor(gid).synchronized(() async {
      logger.d('开始重启任务: gid=$gid');
      _cancelTask(gid);
      _resetDownloadStatistics(gid);
      dState.quickRestartCounts.remove(gid);
      dState.errInfoMap.remove(gid);
      dState.reDownloadCounts
          .removeWhere((key, value) => key.startsWith('${gid}_'));

      final GalleryTask? galleryTask = dState.galleryTaskMap[gid] ??
          await taskStore.findGalleryTaskByGidIsolate(gid);
      if (galleryTask == null) {
        logger.e('重下任务失败: 找不到任务 gid=$gid');
        return;
      }

      logger.d(
          '重下任务: gid=$gid, 原状态=${galleryTask.status}, url=${galleryTask.url}');
      await _clearTaskFiles(galleryTask);
      dState.claimedImageFiles.remove(gid);
      dState.unavailableGalleryFiles.remove(gid);
      await taskStore.removeImageTask(gid);
      final rawTaskUrl = galleryTask.url ?? '';
      final cachePath = rawTaskUrl.startsWith('http')
          ? rawTaskUrl
          : '${Api.getBaseUrl()}$rawTaskUrl';
      await cacheController.clearDioCache(path: cachePath);

      final reTask = galleryTask.copyWith(
        completCount: 0,
        status: TaskStatus.enqueued.value,
        coverImage: null,
      );
      dState.galleryTaskMap[gid] = reTask;
      await taskStore.putGalleryTaskIsolate(reTask);
      logger.d('重置后的任务已保存到数据库: gid=$gid');

      if (addGalleryTaskCallback != null) {
        logger.d('调用添加任务回调: gid=$gid');
        await _invoke(addGalleryTaskCallback, [reTask]);
      }
    });
  }

  /// 手动重下必须从头开始，清理最终文件和临时文件，但保留任务目录。
  /// 自动重试不会调用此方法，因此不会影响已完成图片。
  Future<void> _clearTaskFiles(GalleryTask task) async {
    await _clearSafTempFiles(task.gid);

    final dirPath = task.realDirPath;
    if (dirPath == null || dirPath.isEmpty) {
      return;
    }

    if (dirPath.isContentUri) {
      final files = await ss.listFiles(
        Uri.parse(dirPath),
        columns: const [
          ss.DocumentFileColumn.displayName,
          ss.DocumentFileColumn.id,
        ],
      ).toList();
      await Future.wait(files.map((file) => ss.delete(file.uri)));
      return;
    }

    final directory = Directory(dirPath);
    if (!await directory.exists()) {
      // Explicit restart is the user's request to create a new download.
      await directory.create(recursive: true);
      return;
    }
    await for (final entity in directory.list()) {
      await entity.delete(recursive: entity is Directory);
    }
  }

  Future<void> _clearSafTempFiles(int gid) async {
    final tempRoot = Global.extStoreTempPath;
    if (tempRoot.isEmpty) {
      return;
    }

    final tempDirectory = Directory(
      path.join(tempRoot, 'temp_download', '$gid'),
    );
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  }

  /// 更新任务进度
  Future<GalleryTask?> galleryTaskUpdate(
    int gid, {
    int? countComplete,
    String? coverImg,
    bool completeWhenReached = false,
    void Function(GalleryTask completedTask)? onTaskCompleted,
  }) async {
    return _lockFor(gid).synchronized(() async {
      logger.t('galleryTaskCountUpdate gid:$gid count:$countComplete');
      final current = dState.galleryTaskMap[gid] ??
          await taskStore.findGalleryTaskByGidIsolate(gid);
      if (current == null) {
        return null;
      }

      final currentCount = current.completCount ?? 0;
      final nextCount = math.max(currentCount, countComplete ?? currentCount);
      final canComplete = current.status != TaskStatus.failed.value &&
          current.status != TaskStatus.paused.value &&
          current.status != TaskStatus.canceled.value;
      final shouldComplete = completeWhenReached &&
          canComplete &&
          current.fileCount > 0 &&
          nextCount >= current.fileCount;
      final nextTask = current.copyWith(
        completCount: nextCount,
        coverImage: coverImg ?? current.coverImage,
        status: shouldComplete ? TaskStatus.complete.value : current.status,
      );
      dState.curComplete[gid] = nextCount;
      dState.galleryTaskMap[gid] = nextTask;
      if (shouldComplete) {
        // Record completion atomically before any async persistence yields so
        // concurrent completions cannot observe an empty active list early.
        onTaskCompleted?.call(nextTask);
      }
      await taskStore.putGalleryTaskIsolate(nextTask);

      if (shouldComplete) {
        _cancelTask(gid);
        _resetDownloadStatistics(gid);
        dState.quickRestartCounts.remove(gid);
        dState.reDownloadCounts
            .removeWhere((key, value) => key.startsWith('${gid}_'));
        await storageAdapter.writeTaskInfoFile(nextTask);
      }
      return nextTask;
    });
  }

  /// 在任务锁保护下同步更新画廊 showKey 并持久化到数据库
  Future<GalleryTask?> updateGalleryShowKey(int gid, String showKey) async {
    if (showKey.isEmpty) {
      return dState.galleryTaskMap[gid];
    }
    return _lockFor(gid).synchronized(() async {
      final current = dState.galleryTaskMap[gid] ??
          await taskStore.findGalleryTaskByGidIsolate(gid);
      if (current == null) {
        return null;
      }
      if (current.showKey == showKey) {
        return current;
      }
      final updated = current.copyWith(showKey: showKey);
      dState.galleryTaskMap[gid] = updated;
      await taskStore.putGalleryTaskIsolate(updated);
      return updated;
    });
  }

  /// 更新任务状态
  Future<GalleryTask?> galleryTaskUpdateStatus(
    int gid,
    TaskStatus status,
  ) async {
    return _lockFor(gid).synchronized(() => _updateStatusLocked(gid, status));
  }

  Future<GalleryTask?> _updateStatusLocked(
    int gid,
    TaskStatus status,
  ) async {
    loggerSimple.d(
        '===== DownloadTaskManager更新状态: gid=$gid, 状态=$status (${status.value})');
    final current = dState.galleryTaskMap[gid] ??
        await taskStore.findGalleryTaskByGidIsolate(gid);
    if (current == null) {
      logger.e('找不到任务: gid=$gid');
      return null;
    }

    // A stale worker is never allowed to downgrade a completed task.
    if (current.status == TaskStatus.complete.value &&
        status != TaskStatus.complete) {
      return current;
    }

    final task = current.copyWith(status: status.value);
    dState.galleryTaskMap[gid] = task;
    loggerSimple.d('保存到数据库: gid=$gid');
    await taskStore.putGalleryTaskIsolate(task);
    loggerSimple.d('数据库保存完成: gid=$gid');
    if (status == TaskStatus.paused || status == TaskStatus.complete) {
      _resetDownloadStatistics(gid);
    }
    return task;
  }

  static const unavailableFilesMessage =
      'Download files temporarily unavailable';

  void _markFilesUnavailable(int gid) {
    dState.unavailableGalleryFiles.add(gid);
    dState.errInfoMap[gid] = unavailableFilesMessage;
  }

  Future<GalleryTask> _reconcileTask(
    GalleryTask task, {
    bool writeInfoFile = false,
  }) {
    return _lockFor(task.gid).synchronized(() async {
      final reconciled = await _reconcileTaskLockedSafely(
        dState.galleryTaskMap[task.gid] ?? task,
      );
      if (writeInfoFile) {
        dState.galleryTaskMap[reconciled.gid] = reconciled;
        if (!dState.unavailableGalleryFiles.contains(reconciled.gid)) {
          await storageAdapter.writeTaskInfoFile(reconciled);
        }
      }
      return reconciled;
    });
  }

  Future<GalleryTask> _reconcileTaskLockedSafely(GalleryTask task) async {
    try {
      return await _reconcileTaskLocked(task);
    } on Object catch (error, stack) {
      // Failed checks must never schedule work against unverified final files.
      _markFilesUnavailable(task.gid);
      logger.e('恢复下载任务失败，保留原任务: gid=${task.gid}',
          error: error, stackTrace: stack);
      return dState.galleryTaskMap[task.gid] ?? task;
    }
  }

  Future<GalleryTask> _reconcileTaskLocked(GalleryTask task) async {
    if (!await storageAdapter.downloadDirectoryAvailable(task)) {
      _markFilesUnavailable(task.gid);
      return task;
    }

    final imageTasks = await taskStore.findImageTaskAllByGidIsolate(task.gid);
    final infoTasks = await storageAdapter.readTaskImageInfo(task);
    final imagesBySer = <int, GalleryImageTask>{
      for (final image in imageTasks)
        if (image.ser > 0 && image.ser <= task.fileCount) image.ser: image,
    };
    final infoBySer = <int, GalleryImageTask>{
      for (final image in infoTasks) image.ser: image,
    };
    final reconciledImages = <GalleryImageTask>[];
    final changedImages = <GalleryImageTask>[];
    final claimedFiles = <int, String>{};
    final claimedNames = <String>{};

    for (var ser = 1; ser <= task.fileCount; ser++) {
      final stored = imagesBySer[ser];
      final info = infoBySer[ser];
      final image = stored ?? info;
      if (image == null) {
        continue;
      }
      String? claimedName;
      for (final name in <String?>{stored?.filePath, info?.filePath}) {
        if (!claimedNames.contains(name) &&
            await _downloadFileExists(task, name)) {
          claimedName = name;
          break;
        }
      }
      final fileName = claimedName ??
          (isDownloadFinalFileName(image.filePath)
              ? image.filePath
              : info?.filePath);
      final status = claimedName != null
          ? TaskStatus.complete.value
          : TaskStatus.enqueued.value;
      final nextImage = image.copyWith(status: status, filePath: fileName);
      reconciledImages.add(nextImage);
      if (claimedName != null) {
        claimedFiles[ser] = claimedName;
        claimedNames.add(claimedName);
      }
      if (stored == null ||
          stored.status != status ||
          stored.filePath != fileName) {
        changedImages.add(nextImage);
      }
    }

    final coverImage = await _resolveCoverImage(task, reconciledImages);
    // The directory may have been moved again while the checks were running.
    if (!await storageAdapter.downloadDirectoryAvailable(task)) {
      _markFilesUnavailable(task.gid);
      return task;
    }
    dState.unavailableGalleryFiles.remove(task.gid);
    if (dState.errInfoMap[task.gid] == unavailableFilesMessage) {
      dState.errInfoMap.remove(task.gid);
    }
    dState.claimedImageFiles[task.gid] = claimedFiles;
    final completeCount = claimedFiles.length;
    final nextStatus = task.fileCount > 0 && completeCount == task.fileCount
        ? TaskStatus.complete.value
        : (task.status == TaskStatus.complete.value ||
                task.status == TaskStatus.running.value
            ? TaskStatus.enqueued.value
            : task.status);
    for (final image in changedImages) {
      await taskStore.putImageTaskIsolate(image);
    }
    dState.curComplete[task.gid] = completeCount;
    if (changedImages.isEmpty &&
        task.completCount == completeCount &&
        task.status == nextStatus &&
        task.coverImage == coverImage) {
      return task;
    }
    final nextTask = task.copyWith(
      completCount: completeCount,
      status: nextStatus,
      coverImage: coverImage,
    );
    dState.galleryTaskMap[task.gid] = nextTask;
    await taskStore.putGalleryTaskIsolate(nextTask);
    if (nextStatus == TaskStatus.complete.value ||
        task.coverImage != coverImage) {
      await storageAdapter.writeTaskInfoFile(nextTask);
    }
    return nextTask;
  }

  Future<GalleryTask> reconcileGalleryTask(
    GalleryTask task, {
    bool writeInfoFile = false,
  }) {
    return _reconcileTask(task, writeInfoFile: writeInfoFile);
  }

  Future<String?> _resolveCoverImage(
    GalleryTask task,
    List<GalleryImageTask> imageTasks,
  ) async {
    GalleryImageTask? firstImageTask;
    for (final imageTask in imageTasks) {
      if (imageTask.ser == 1) {
        firstImageTask = imageTask;
        break;
      }
    }
    return resolveDownloadCoverImageFileName(
      candidates: [firstImageTask?.filePath, task.coverImage],
      isAvailable: (fileName) => _downloadFileExists(task, fileName),
    );
  }

  Future<bool> _downloadFileExists(GalleryTask task, String? fileName) {
    return storageAdapter.downloadFileExists(task.realDirPath, fileName);
  }

  Future<void> _reconcileAndResumeTasks({
    required List<GalleryTask> tasks,
    Function? addGalleryTaskCallback,
    Function? onTaskReconciledCallback,
  }) async {
    for (var start = 0; start < tasks.length; start += _reconcileConcurrency) {
      final end = math.min(start + _reconcileConcurrency, tasks.length);
      final batch = tasks.sublist(start, end);
      final reconciledTasks = await Future.wait<GalleryTask>(
        batch.map(_reconcileTask),
      );

      for (var index = 0; index < reconciledTasks.length; index++) {
        final task = reconciledTasks[index];
        if (onTaskReconciledCallback != null) {
          await _invoke(onTaskReconciledCallback, [task]);
        }
      }

      // Start resumable tasks after their own reconciliation instead of
      // waiting for every gallery in the database to finish.
      for (final task in reconciledTasks) {
        if (!dState.unavailableGalleryFiles.contains(task.gid) &&
            (task.status == TaskStatus.enqueued.value ||
                task.status == TaskStatus.running.value)) {
          logger.d('继续未完成的任务');
          if (addGalleryTaskCallback != null) {
            await _invoke(addGalleryTaskCallback, [task]);
          }
        }
      }
    }
  }

  /// 移除任务
  Future<void> removeDownloadGalleryTask({
    required int gid,
    bool shouldDeleteContent = true,
  }) async {
    final GalleryTask? task = dState.galleryTaskMap[gid] ??
        await taskStore.findGalleryTaskByGidIsolate(gid);
    if (task == null) {
      return;
    }

    // 取消任务
    _cancelTask(task.gid);
    _resetDownloadStatistics(task.gid);
    dState.quickRestartCounts.remove(gid);
    dState.reDownloadCounts
        .removeWhere((key, value) => key.startsWith('${gid}_'));
    dState.errInfoMap.remove(gid);
    dState.showKeyMap.remove(gid);

    dState.galleryTaskMap.remove(gid);
    dState.claimedImageFiles.remove(gid);
    dState.unavailableGalleryFiles.remove(gid);

    // 删除文件
    String? dirPath = task.realDirPath;
    logger.t('dirPath: $dirPath');
    if (dirPath != null && shouldDeleteContent) {
      if (dirPath.isContentUri) {
        // SAF
        await ss.delete(Uri.parse(dirPath));
      } else {
        final dir = Directory(dirPath);
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      }
    }

    // 删除数据库记录
    await taskStore.removeImageTask(task.gid);
    await taskStore.removeGalleryTask(task.gid);
  }

  // 初始化任务列表
  Future<void> initGalleryTasks(
      {Function? addGalleryTaskCallback,
      Function? downloadTaskMigrationCallback,
      bool waitForReconciliation = true,
      Function? onTaskReconciledCallback}) async {
    if (downloadTaskMigrationCallback != null) {
      await _invoke(downloadTaskMigrationCallback);
    }

    final tasks = await taskStore.findAllGalleryTasksIsolate();

    // 先把数据库中的任务放入内存。修复文件状态和封面可能需要较长时间，
    // 不能因为这段后台修复让下载列表在启动期间保持空白。
    for (final task in tasks) {
      dState.galleryTaskMap[task.gid] = task;
    }

    final reconciliation = _reconcileAndResumeTasks(
      tasks: tasks,
      addGalleryTaskCallback: addGalleryTaskCallback,
      onTaskReconciledCallback: onTaskReconciledCallback,
    );
    if (waitForReconciliation) {
      await reconciliation;
    } else {
      // The download page can render the database snapshot immediately while
      // file checks and recovery continue in the background.
      unawaited(reconciliation.catchError((Object error, StackTrace stack) {
        logger.e(
          '后台恢复下载任务失败',
          error: error,
          stackTrace: stack,
        );
      }));
    }
  }

  Future<void> restoreGalleryTasks({
    bool init = false,
    Function? getDownloadPathCallback,
    Function? restoreTasksWithPathCallback,
    Function? restoreTasksWithSAFCallback,
    Function? onInitCallback,
    Function? resetDownloadViewAnimationKeyCallback,
  }) async {
    if (getDownloadPathCallback == null) {
      return;
    }

    final String currentDownloadPath =
        await Function.apply(getDownloadPathCallback, []);
    logger.d('_currentDownloadPath: $currentDownloadPath');

    if (currentDownloadPath.isContentUri) {
      if (restoreTasksWithSAFCallback != null) {
        await Function.apply(
            restoreTasksWithSAFCallback, [currentDownloadPath]);
      }
    } else {
      if (restoreTasksWithPathCallback != null) {
        await Function.apply(
            restoreTasksWithPathCallback, [currentDownloadPath]);
      }
    }

    if (init) {
      if (onInitCallback != null) {
        await _invoke(onInitCallback);
      }
      if (resetDownloadViewAnimationKeyCallback != null) {
        await _invoke(resetDownloadViewAnimationKeyCallback);
      }
    }
  }
}
