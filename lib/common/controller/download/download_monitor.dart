import 'dart:async';
import 'dart:math';

import 'package:eros_fe/common/controller/download_state.dart';
import 'package:eros_fe/index.dart';

export 'package:eros_fe/common/controller/download_state.dart'
    show kCheckMaxCount, kMaxCount, kPeriodSeconds, kRetryThresholdTime;

class DownloadMonitor {
  DownloadMonitor(this.dState);
  final DownloadState dState;

  /// 初始化下载任务计时器
  void initDownloadStateChkTimer(int gid, {Function? onTimerCallback}) {
    dState.chkTimers[gid]?.cancel();
    // 每隔[kPeriodSeconds]时间， 执行一次
    dState.chkTimers[gid] = Timer.periodic(
      const Duration(seconds: kPeriodSeconds),
      (Timer timer) {
        if (onTimerCallback != null) {
          Function.apply(onTimerCallback, [gid, timer]);
          return;
        }

        // 此处为默认实现，当没有提供回调时使用
        final task = dState.galleryTaskMap[gid];
        if (task != null && task.fileCount == task.completCount) {
          cancelDownloadStateChkTimer(gid: gid);
          return;
        }

        if (dState.galleryTaskMap[gid]?.status == 2) {
          // 运行状态
          // 分别调用两个拆分后的方法
          updateDownloadSpeed(
            gid,
            maxCount: kMaxCount,
            periodSeconds: kPeriodSeconds,
          );

          checkDownloadStall(
            gid,
            checkMaxCount: kCheckMaxCount,
            periodSeconds: kPeriodSeconds,
          );
        }
      },
    );
  }

  /// 取消下载任务定时器
  void cancelDownloadStateChkTimer({int? gid}) {
    if (gid != null) {
      dState.downloadSpeeds.remove(gid);
      dState.noSpeed.remove(gid);
      dState.lastCounts.remove(gid);
      dState.receivedBytes.remove(gid);
      dState.downloadCounts
          .removeWhere((key, value) => key.startsWith('${gid}_'));
      dState.chkTimers.remove(gid)?.cancel();
    } else {
      for (final Timer? timer in dState.chkTimers.values) {
        timer?.cancel();
      }
      dState.chkTimers.clear();
      dState.downloadSpeeds.clear();
      dState.noSpeed.clear();
      dState.lastCounts.clear();
      dState.receivedBytes.clear();
      dState.downloadCounts.clear();
    }
  }

  /// 计算并更新下载速度显示（基于单调递增的 receivedBytes 滑窗）
  void updateDownloadSpeed(
    int gid, {
    int maxCount = kMaxCount,
    int periodSeconds = kPeriodSeconds,
    int maxHistoryLength = kCheckMaxCount,
  }) {
    final int totCurCount = dState.receivedBytes[gid] ?? 0;

    // 记录历史数据并裁剪上限，避免长任务无限增长
    final List<int> history = dState.lastCounts.putIfAbsent(gid, () => <int>[0]);
    history.add(totCurCount);
    final int keepLength = max(max(maxCount, maxHistoryLength), 2);
    if (history.length > keepLength) {
      history.removeRange(0, history.length - keepLength);
    }

    final int effectiveSamples = min(history.length, max(maxCount, 2));
    final int startIndex = history.length - effectiveSamples;
    final int oldest = history[startIndex];
    final int elapsedSeconds = max(effectiveSamples - 1, 1) * max(periodSeconds, 1);

    final int speedShow = (max(totCurCount - oldest, 0) / elapsedSeconds).round();

    logger.t(
        'speedShow:${renderSize(speedShow)}\n${history.sublist(startIndex).join(',')}');

    // 更新UI显示
    dState.downloadSpeeds[gid] = renderSize(speedShow);
  }

  /// 检查下载是否停滞并触发回调
  void checkDownloadStall(
    int gid, {
    int checkMaxCount = kCheckMaxCount,
    int periodSeconds = kPeriodSeconds,
    int retryThresholdTime = kRetryThresholdTime,
    Function? onRetryNeededCallback,
  }) {
    final int totCurCount = dState.receivedBytes[gid] ?? 0;

    // 确保历史数据存在
    final List<int> history = dState.lastCounts.putIfAbsent(gid, () => <int>[0]);

    // 统计本周期新增字节数：若刚执行过 updateDownloadSpeed，history.last == totCurCount，
    // 取上一采样点 history[length - 2]；若未先调用 updateDownloadSpeed，则与 history.last 比较。
    final int previousCount =
        history.length >= 2 && history.last == totCurCount
            ? history[history.length - 2]
            : history.last;
    final int tickDelta = max(totCurCount - previousCount, 0);

    final int effectiveSamples = min(history.length, max(checkMaxCount, 2));
    final int startIndex = history.length - effectiveSamples;
    final int windowDelta = max(totCurCount - history[startIndex], 0);
    final int elapsedSeconds =
        max(effectiveSamples - 1, 1) * max(periodSeconds, 1);
    final int speedCheck = (windowDelta / elapsedSeconds).round();

    logger.t(
        '检查下载停滞: ${history.sublist(startIndex).join(',')}, tickDelta:$tickDelta, speedCheck:${renderSize(speedCheck)}');

    // 按连续无新增字节的周期数精确计时，避免先有流量再停滞时因监测窗口延迟触发
    if (tickDelta == 0) {
      dState.noSpeed[gid] = (dState.noSpeed[gid] ?? 0) + 1;

      // 达到重试阈值时执行重试
      if ((dState.noSpeed[gid] ?? 0) >= retryThresholdTime) {
        logger.d('monitor 检测到下载停滞，正在重试 gid:$gid, 时间:${DateTime.now()}');

        // 如果提供了回调则调用
        if (onRetryNeededCallback != null) {
          Function.apply(onRetryNeededCallback, [gid]);
        }

        // 重置计数器，避免重复触发重试
        dState.noSpeed[gid] = 0;
      }
    } else {
      // 有新增字节时立即重置无速度计数
      dState.noSpeed[gid] = 0;
    }
  }
}
