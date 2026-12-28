import 'dart:convert';

import 'package:eros_fe/utils/storage.dart';
import 'package:flutter/foundation.dart';

/// 年度报告入口引导持久化状态（冷启动胶囊冷却、已翻开年份、历史页横幅折叠状态）。
@immutable
class AnnualReportDiscoveryState {
  const AnnualReportDiscoveryState({
    this.openedYears = const <int>{},
    this.launchBannerDismissedAtMs,
    this.historyBannerCollapsedYear,
  });

  factory AnnualReportDiscoveryState.fromJson(Map<String, dynamic> json) {
    final rawYears = json['openedYears'];
    final years = <int>{};
    if (rawYears is List) {
      for (final item in rawYears) {
        final parsed = item is int ? item : int.tryParse('$item');
        if (parsed != null && parsed >= 2000 && parsed <= 2100) {
          years.add(parsed);
        }
      }
    }
    int? parseOptInt(dynamic v) =>
        v == null ? null : (v is int ? v : int.tryParse('$v'));

    return AnnualReportDiscoveryState(
      openedYears: Set<int>.unmodifiable(years),
      launchBannerDismissedAtMs: parseOptInt(json['launchBannerDismissedAtMs']),
      historyBannerCollapsedYear:
          parseOptInt(json['historyBannerCollapsedYear']),
    );
  }

  static const empty = AnnualReportDiscoveryState();

  final Set<int> openedYears;
  final int? launchBannerDismissedAtMs;
  final int? historyBannerCollapsedYear;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'openedYears': openedYears.toList()..sort(),
        if (launchBannerDismissedAtMs != null)
          'launchBannerDismissedAtMs': launchBannerDismissedAtMs,
        if (historyBannerCollapsedYear != null)
          'historyBannerCollapsedYear': historyBannerCollapsedYear,
      };

  AnnualReportDiscoveryState copyWith({
    Set<int>? openedYears,
    int? launchBannerDismissedAtMs,
    bool clearLaunchBannerDismissedAtMs = false,
    int? historyBannerCollapsedYear,
    bool clearHistoryBannerCollapsedYear = false,
  }) {
    return AnnualReportDiscoveryState(
      openedYears: openedYears ?? this.openedYears,
      launchBannerDismissedAtMs: clearLaunchBannerDismissedAtMs
          ? null
          : (launchBannerDismissedAtMs ?? this.launchBannerDismissedAtMs),
      historyBannerCollapsedYear: clearHistoryBannerCollapsedYear
          ? null
          : (historyBannerCollapsedYear ?? this.historyBannerCollapsedYear),
    );
  }
}

/// 年度报告入口引导持久化存储（复用 [StorageUtil]，并支持纯内存测试注入）。
class AnnualReportDiscoveryStore {
  AnnualReportDiscoveryStore({
    String? Function(String key)? readString,
    Future<bool>? Function(String key, String value)? writeString,
    DateTime Function()? clock,
  })  : _readString = readString ?? ((k) => storageUtil.getString(k)),
        _writeString = writeString ?? ((k, v) => storageUtil.setString(k, v)),
        _clock = clock ?? DateTime.now;

  static const String storageKey = 'annual_report_discovery_state_v1';
  static const Duration launchBannerCooldown = Duration(hours: 24);
  static const int minRecordsForPrompt = 5;

  static final AnnualReportDiscoveryStore instance =
      AnnualReportDiscoveryStore();

  final String? Function(String key) _readString;
  final Future<bool>? Function(String key, String value) _writeString;
  final DateTime Function() _clock;

  /// 状态变更通知器，供历史页横幅等轻量 UI 响应折叠/展开或打开事件。
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  AnnualReportDiscoveryState load() {
    try {
      final raw = _readString(storageKey);
      if (raw == null || raw.trim().isEmpty) {
        return AnnualReportDiscoveryState.empty;
      }
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AnnualReportDiscoveryState.fromJson(decoded);
      }
      if (decoded is Map) {
        return AnnualReportDiscoveryState.fromJson(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (_) {}
    return AnnualReportDiscoveryState.empty;
  }

  Future<void> _save(AnnualReportDiscoveryState state) async {
    try {
      await _writeString(storageKey, jsonEncode(state.toJson()));
    } catch (_) {}
    revision.value++;
  }

  /// 计算冷启动引导与历史页横幅的目标年份：
  /// - 12 月看当年；
  /// - 1 月看上年；
  /// - 2–11 月优先看上年（若上年尚未翻开即可提示）。
  int resolvePromptTargetYear([DateTime? now]) {
    final dt = now ?? _clock();
    if (dt.month == 12) {
      return dt.year;
    }
    return dt.year - 1;
  }

  bool isYearOpened(int year) => load().openedYears.contains(year);

  bool isLaunchBannerInCooldown([DateTime? now]) {
    final dismissedAt = load().launchBannerDismissedAtMs;
    if (dismissedAt == null || dismissedAt <= 0) {
      return false;
    }
    final nowMs = (now ?? _clock()).millisecondsSinceEpoch;
    return nowMs - dismissedAt < launchBannerCooldown.inMilliseconds;
  }

  /// 判断当前是否应当弹出冷启动悬浮邀请胶囊。
  bool shouldShowLaunchBanner({
    required bool isSafeMode,
    required int targetYear,
    required int recordCount,
    DateTime? now,
  }) {
    if (isSafeMode) {
      return false;
    }
    if (recordCount < minRecordsForPrompt) {
      return false;
    }
    final state = load();
    if (state.openedYears.contains(targetYear)) {
      return false;
    }
    final dismissedAt = state.launchBannerDismissedAtMs;
    if (dismissedAt != null && dismissedAt > 0) {
      final nowMs = (now ?? _clock()).millisecondsSinceEpoch;
      if (nowMs - dismissedAt < launchBannerCooldown.inMilliseconds) {
        return false;
      }
    }
    return true;
  }

  Future<void> markYearOpened(int year) async {
    final current = load();
    if (current.openedYears.contains(year)) {
      return;
    }
    final nextYears = <int>{...current.openedYears, year};
    await _save(current.copyWith(openedYears: Set<int>.unmodifiable(nextYears)));
  }

  Future<void> dismissLaunchBanner([DateTime? now]) async {
    final current = load();
    final nowMs = (now ?? _clock()).millisecondsSinceEpoch;
    await _save(current.copyWith(launchBannerDismissedAtMs: nowMs));
  }

  bool isHistoryBannerCollapsed(int year) =>
      load().historyBannerCollapsedYear == year;

  Future<void> collapseHistoryBanner(int year) async {
    final current = load();
    await _save(current.copyWith(historyBannerCollapsedYear: year));
  }

  Future<void> expandHistoryBanner() async {
    final current = load();
    await _save(current.copyWith(clearHistoryBannerCollapsedYear: true));
  }
}
