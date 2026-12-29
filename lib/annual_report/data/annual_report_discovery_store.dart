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

  /// 年度报告季节展示窗口：每年 12 月 20 日（含）至次年 1 月 31 日（含）。
  static const int seasonStartMonth = 12;
  static const int seasonStartDay = 20;
  static const int seasonEndMonth = 1;
  static const int seasonEndDay = 31;

  static final AnnualReportDiscoveryStore instance =
      AnnualReportDiscoveryStore();

  /// 判断给定日期是否处于年度报告展示窗口（12/20 ~ 次年 01/31）。
  static bool isWithinSeasonAt(DateTime dt) {
    if (dt.month == seasonStartMonth && dt.day >= seasonStartDay) {
      return true;
    }
    if (dt.month == seasonEndMonth && dt.day <= seasonEndDay) {
      return true;
    }
    return false;
  }

  /// 返回给定日期对应的当季年度报告年份；窗口外（2/1 ~ 12/19）返回 `null`。
  /// - `12/20 ~ 12/31` -> `dt.year`
  /// - `01/01 ~ 01/31` -> `dt.year - 1`（跨年 1 月继续锁定上一届年报）
  /// - `02/01 ~ 12/19` -> `null`
  static int? resolveActiveSeasonYearAt(DateTime dt) {
    if (dt.month == seasonStartMonth && dt.day >= seasonStartDay) {
      return dt.year;
    }
    if (dt.month == seasonEndMonth && dt.day <= seasonEndDay) {
      return dt.year - 1;
    }
    return null;
  }

  /// 计算当前最高可生成的年度报告年份：
  /// 每年 12 月 20 日起才进入当年报告季，此前均锁定上一年（避免 1 月误切新年）。
  static int resolvePromptTargetYearFor(DateTime dt) {
    if (dt.month == seasonStartMonth && dt.day >= seasonStartDay) {
      return dt.year;
    }
    return dt.year - 1;
  }

  /// 静态入口显隐门控：仅在非安全模式且处于 12/20 ~ 次年 01/31 窗口内展示。
  static bool shouldShowEntryAt({
    required bool isSafeMode,
    required DateTime now,
  }) {
    return !isSafeMode && isWithinSeasonAt(now);
  }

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

  /// 判断当前（或指定日期）是否处于年度报告展示窗口（12/20 ~ 次年 01/31）。
  bool isWithinSeason([DateTime? now]) => isWithinSeasonAt(now ?? _clock());

  /// 返回当前（或指定日期）生效的当季年度报告年份；窗口外（2/1 ~ 12/19）返回 `null`。
  int? resolveActiveSeasonYear([DateTime? now]) =>
      resolveActiveSeasonYearAt(now ?? _clock());

  /// 统一 UI 入口显隐判断（非安全模式且处于展示窗口内）。
  bool shouldShowEntry({
    required bool isSafeMode,
    DateTime? now,
  }) {
    return shouldShowEntryAt(isSafeMode: isSafeMode, now: now ?? _clock());
  }

  /// 计算目标报告年份：`12/20 ~ 12/31` 返回当年，其余日期返回上一年。
  int resolvePromptTargetYear([DateTime? now]) =>
      resolvePromptTargetYearFor(now ?? _clock());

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
    final seasonYear = resolveActiveSeasonYear(now);
    if (seasonYear == null || targetYear != seasonYear) {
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
