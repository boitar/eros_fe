import 'dart:collection';
import 'dart:math' as math;

import '../contract/engine_ports.dart';
import '../contract/settings.dart';

/// Tracks reader page-turn pace and computes adaptive prefetch window `K`,
/// accounting for thermal throttling, low-power mode, and Wi-Fi-only policy.
///
/// Phase 1 thermal/heat tightening:
/// - `PrefetchPolicy.auto`: initial `1`, normal `1`, sustained fast turns `2`.
/// - `DeviceThermal.nominal`: normal policy (`auto` = 1–2, manual preserved).
/// - `DeviceThermal.fair`: conservative cap `1`.
/// - `DeviceThermal.serious` / `critical`: `0` (pause prefetch, visible only).
class ReadingPace {
  ReadingPace({DateTime Function()? clock, this.windowSize = 5})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final int windowSize;
  final Queue<Duration> _intervals = Queue<Duration>();

  DateTime? _lastTurnAt;
  int _direction = 1; // +1 forward, -1 backward

  int get direction => _direction;

  void recordTurn({required int fromSer, required int toSer}) {
    final now = _clock();
    if (toSer != fromSer) {
      _direction = toSer > fromSer ? 1 : -1;
    }
    final prev = _lastTurnAt;
    _lastTurnAt = now;
    if (prev == null) {
      return;
    }
    final delta = now.difference(prev);
    if (delta <= Duration.zero || delta > const Duration(minutes: 2)) {
      return;
    }
    _intervals.addLast(delta);
    while (_intervals.length > windowSize) {
      _intervals.removeFirst();
    }
  }

  /// Base adaptive window `K` in `[1, 5]` before device-condition degradation.
  int adaptiveWindow(PrefetchPolicy policy) => switch (policy) {
    PrefetchPolicy.p1 => 1,
    PrefetchPolicy.p2 => 2,
    PrefetchPolicy.p3 => 3,
    PrefetchPolicy.p5 => 5,
    PrefetchPolicy.auto => _computeAutoK(),
  };

  /// Effective prefetch window `K` after applying thermal, battery, and network
  /// constraints. Returns `0` when prefetching should pause completely.
  int effectiveWindow({
    required PrefetchPolicy policy,
    required DeviceCondition condition,
    required bool pauseOnLowPower,
    required bool wifiOnly,
    required bool isOfflineSource,
    bool foreground = true,
  }) {
    if (!foreground) {
      return 0;
    }
    if (condition.thermal == DeviceThermal.serious ||
        condition.thermal == DeviceThermal.critical) {
      return 0;
    }
    if (condition.lowPower && pauseOnLowPower) {
      return 0;
    }
    if (wifiOnly && !condition.wifi && !isOfflineSource) {
      return 0;
    }
    final baseK = adaptiveWindow(policy);
    if (condition.thermal == DeviceThermal.fair) {
      return math.min(baseK, 1);
    }
    return baseK.clamp(1, 5);
  }

  int _computeAutoK() {
    if (_intervals.length < 2) {
      return 1;
    }
    final totalMs = _intervals.fold<int>(0, (sum, d) => sum + d.inMilliseconds);
    final avgMs = totalMs / _intervals.length;
    if (avgMs < 2500) {
      return 2;
    }
    return 1;
  }
}
