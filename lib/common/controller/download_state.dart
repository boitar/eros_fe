import 'dart:async';

import 'package:dio/dio.dart';
import 'package:eros_fe/common/controller/download/gallery_update_service.dart';
import 'package:eros_fe/component/quene_task/quene_task.dart';
import 'package:eros_fe/models/base/eh_models.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:executor/executor.dart';
import 'package:get/get.dart';

/// 轮询周期间隔 单位秒
const int kPeriodSeconds = 1;

/// 显示速度统计采样点数（N 个点对应 N-1 个周期，4 个点 = 最近 3 秒滑窗）
const int kMaxCount = 4;

/// 停滞检测采样点数（10 个点 = 最近 9 秒滑窗）
const int kCheckMaxCount = 10;

/// 连续无速度多少个周期后触发兜底停滞重试（约 30 秒级别，避免短暂波动误杀整本）
const int kRetryThresholdTime = 30;

/// 达到此次数后即换源下载（首次重试即触发换源）
const int kMaxReDownloadRetries = 1;

/// 单本画廊本轮缺页自动无感补下最大轮数
const int kMaxQuickRestartCount = 3;

class DownloadState {
  DownloadState();
  final RxMap<int, GalleryTask> galleryTaskMap = <int, GalleryTask>{}.obs;

  List<GalleryTask> get galleryTasks => galleryTaskMap.values.toList()
    ..sort((b, a) => (a.addTime ?? 0).compareTo(b.addTime ?? 0));

  final downloadSpeeds = <int, String>{};

  final errInfoMap = <int, String>{};

  // Availability is separate from persisted completion and user pause state.
  final unavailableGalleryFiles = <int>{};
  final claimedImageFiles = <int, Map<int, String>>{};

  late Executor executor;

  QueueTask queueTask = QueueTask();
  final Map<int, TaskCancelToken> taskCancelTokens = {};

  final Map<int, List<GalleryImage>> downloadMap = <int, List<GalleryImage>>{};
  final Map<int, CancelToken> cancelTokenMap = <int, CancelToken>{};
  final showKeyMap = <int, String>{};

  final Map<int, Timer?> chkTimers = {};
  final Map<int, int> preComplete = {};
  final Map<int, int> curComplete = {};

  /// 在途图片的当前已写入字节数（key: "gid_ser"），用于 iOS 后台进度估算，单图结束后清理
  final Map<String, int> downloadCounts = {};

  /// 当前下载会话单调递增的累计网络接收字节数（key: gid），用于速度滑窗与停滞检测
  final Map<int, int> receivedBytes = {};

  /// 速度与停滞滑窗采样历史（key: gid）
  final Map<int, List<int>> lastCounts = {};

  final Map<int, int> noSpeed = {};

  // 重试计数器：key: "gid_ser", value: 重试次数
  final Map<String, int> reDownloadCounts = {};

  // 内存中维护每张图片最新解析到的换源参数 nl (sourceId)：key: "gid_ser"
  final Map<String, String> imageSourceIds = {};

  // 单本画廊缺页自动无感补下轮数计数：key: gid
  final Map<int, int> quickRestartCounts = {};

  // 画廊任务额外信息 - 新增
  final Map<int, Map<String, dynamic>> galleryTaskExtraInfo = {};

  // 正在执行增量更新的画廊复用页统计
  final RxMap<int, GalleryIncrementalProgress> incrementalProgressMap =
      <int, GalleryIncrementalProgress>{}.obs;

  // 由更新流程创建的活跃下载任务 GID（含 0 复用或 SAF 降级全量下载场景），
  // 用于在「仅看可更新」筛选模式下持续展示正在进行的更新任务。
  final RxSet<int> updateCreatedTaskGids = <int>{}.obs;
}
