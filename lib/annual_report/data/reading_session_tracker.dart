import 'dart:async';
import 'dart:math' as math;

import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/utils/logger.dart';

import 'annual_report_store.dart';
import 'entities/annual_report_entities.dart';

typedef ReadingSessionPersistCallback = Future<void> Function(
  ReadingSessionEvent event,
);

/// Phase 3 轻量阅读器会话埋点追踪器。
///
/// 规则：
/// - 仅在阅读器成功呈现至少 1 页后开启本段会话计时，未加载出页面时不计入。
/// - 退出阅读器或切后台暂停时提交：仅当 `durationSec >= minDurationSec`（默认 3 秒）
///   且 `pagesRead >= 1` 时落盘，过滤误触。
/// - 单段会话只提交一次（幂等），切回前台并继续呈现页面时自动开启下一段会话。
/// - 落盘完全异步非阻塞且捕获全部异常，绝不影响阅读器关闭或主流程。
class ReadingSessionTracker {
  ReadingSessionTracker({
    required this.gid,
    int initialTotalPages = 0,
    this.minDurationSec = 3,
    DateTime Function()? clock,
    ReadingSessionPersistCallback? onPersist,
  })  : _totalPages = initialTotalPages,
        _clock = clock ?? DateTime.now,
        _onPersist = onPersist ?? _defaultPersist;

  final String gid;
  final int minDurationSec;
  final DateTime Function() _clock;
  final ReadingSessionPersistCallback _onPersist;

  int _totalPages;
  int? _startTimeMs;
  final Set<int> _viewedPages = <int>{};
  int _maxPageIndex = -1;
  bool _disposed = false;

  bool get hasActiveSegment => _startTimeMs != null && _viewedPages.isNotEmpty;

  /// 记录一次已实际呈现的页码（0-based）。
  void onPagePresented(int pageIndex, {int? totalPages}) {
    if (_disposed || gid.isEmpty || pageIndex < 0) {
      return;
    }
    if (totalPages != null && totalPages > 0) {
      _totalPages = totalPages;
    }
    _startTimeMs ??= _clock().millisecondsSinceEpoch;
    _viewedPages.add(pageIndex);
    if (pageIndex > _maxPageIndex) {
      _maxPageIndex = pageIndex;
    }
  }

  /// 结算当前阅读段（用于切后台暂停或退出阅读器）。
  ///
  /// 返回实际生成并触发落盘的 [ReadingSessionEvent]；若未满足落盘阈值或无活跃段则返回 `null`。
  ReadingSessionEvent? flush({bool finalize = false}) {
    final startMs = _startTimeMs;
    final pagesRead = _viewedPages.length;
    final maxPageIndex = _maxPageIndex;
    final totalPages = _totalPages;

    // 无论是否满足阈值，立即重置活跃段，确保同一段绝不重复提交。
    _startTimeMs = null;
    _viewedPages.clear();
    _maxPageIndex = -1;
    if (finalize) {
      _disposed = true;
    }

    if (gid.isEmpty || startMs == null || pagesRead <= 0) {
      return null;
    }

    final endMs = _clock().millisecondsSinceEpoch;
    final durationMs = math.max(0, endMs - startMs);
    final durationSec = durationMs ~/ 1000;
    if (durationSec < minDurationSec) {
      return null;
    }

    final resolvedTotal =
        totalPages > 0 ? totalPages : math.max(maxPageIndex + 1, pagesRead);
    final completed = resolvedTotal > 0 && maxPageIndex >= resolvedTotal - 1;

    final event = ReadingSessionEvent(
      gid: gid,
      startTime: startMs,
      endTime: endMs >= startMs ? endMs : startMs,
      durationSec: durationSec,
      pagesRead: pagesRead,
      maxPageIndex: maxPageIndex,
      totalPages: resolvedTotal,
      completed: completed,
    );

    _dispatchPersist(event);
    return event;
  }

  void _dispatchPersist(ReadingSessionEvent event) {
    try {
      final future = _onPersist(event);
      unawaited(
        future.catchError((Object e, StackTrace stack) {
          logger.w('persist reading session failed for gid=$gid: $e');
        }),
      );
    } catch (e) {
      logger.w('dispatch reading session persist failed for gid=$gid: $e');
    }
  }

  static Future<void> _defaultPersist(ReadingSessionEvent event) async {
    if (!isarHelper.isInitialized) {
      return;
    }
    await IsarAnnualReportStore(isarHelper.isar).recordReadingSession(event);
  }
}
