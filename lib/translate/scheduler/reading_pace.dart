import 'dart:collection';
import 'dart:math' as math;

import '../contract/engine_ports.dart';
import '../contract/settings.dart';

/// Tracks reader page-turn pace and computes adaptive prefetch window `K` (1–5),
/// accounting for thermal throttling, low-power mode, and Wi-Fi-only policy.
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
    if (condition.thermal == DeviceThermal.critical) {
      return 0;
    }
    if (condition.lowPower && pauseOnLowPower) {
      return 0;
    }
    if (wifiOnly && !condition.wifi && !isOfflineSource) {
      return 0;
    }
    final baseK = adaptiveWindow(policy);
    if (condition.thermal == DeviceThermal.serious) {
      return math.min(baseK, 1);
    }
    return baseK.clamp(1, 5);
  }

  int _computeAutoK() {
    if (_intervals.isEmpty) {
      return 2;
    }
    final totalMs = _intervals.fold<int>(0, (sum, d) => sum + d.inMilliseconds);
    final avgMs = totalMs / _intervals.length;
    if (avgMs < 2200) {
      return 5;
    }
    if (avgMs < 4000) {
      return 3;
    }
    if (avgMs < 8000) {
      return 2;
    }
    return 1;
  }
}
