import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/widget/image/eh_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Colors;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../models/annual_report_models.dart';
import '../annual_report_adaptive.dart';
import '../annual_report_controller.dart';
import '../annual_report_theme.dart';

/// 弹射世界风纯弹射同步等待台（v8 终稿）。
///
/// - 60/120fps `Ticker` 驱动 3-substep 刚体物理：重力、左右斜导轨、双弹板角速度击球、
///   3 个发光碰撞器、防漏安全弹床、球体间弹性碰撞、微挤压形变与连击波纹；
/// - 严禁拖拽球体：所有球体视觉层包 [IgnorePointer]，机台任意位置连点/按住 100% 穿透触发双板齐弹；
/// - 适配 `vertical` / `split`（避让书本折痕）/ `tabletop`（上屏机台、下屏街机双拍板）。
class PinballSyncArena extends StatefulWidget {
  const PinballSyncArena({
    super.key,
    required this.controller,
    required this.layout,
    required this.palette,
    required this.privacyLevel,
    required this.onSkip,
    required this.onEnter,
  });

  final AnnualReportController controller;
  final AnnualReportLayoutSpec layout;
  final AnnualReportPalette palette;
  final AnnualReportPrivacyLevel privacyLevel;
  final VoidCallback onSkip;
  final VoidCallback onEnter;

  @override
  State<PinballSyncArena> createState() => _PinballSyncArenaState();
}

enum _BallKind { cover, tag, category }

class _PinballBody {
  _PinballBody({
    required this.id,
    required this.kind,
    required this.label,
    required this.safeLabel,
    this.imgUrl,
    required this.accentColor,
    required this.x,
    required this.y,
    required this.baseR,
    required this.width,
    required this.height,
    required this.mass,
    required this.vx,
    required this.vy,
    required this.rot,
    required this.vrot,
  }) : r = baseR;

  final int id;
  final _BallKind kind;
  final String label;
  final String safeLabel;
  final String? imgUrl;
  final Color accentColor;
  double x;
  double y;
  final double baseR;
  double r;
  final double width;
  final double height;
  final double mass;
  double vx;
  double vy;
  double rot;
  double vrot;
  double scale = 0.12;
  double vscale = 8.4;
  double squashX = 1.0;
  double squashY = 1.0;
}

class _Bumper {
  _Bumper({
    required this.x,
    required this.y,
    required this.r,
    required this.label,
  });

  final double x;
  final double y;
  final double r;
  final String label;
  double pulse = 0.0;
}

class _Ripple {
  _Ripple({
    required this.x,
    required this.y,
    required this.maxR,
    required this.isAmber,
  });

  final double x;
  final double y;
  double r = 8.0;
  final double maxR;
  double alpha = 0.82;
  final bool isAmber;
}

class _Spark {
  _Spark({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.isAmber,
  });

  double x;
  double y;
  double vx;
  double vy;
  double life = 1.0;
  final bool isAmber;
}

class _ComboPopup {
  _ComboPopup({
    required this.x,
    required this.y,
    required this.text,
    required this.isAmber,
  });

  final double x;
  double y;
  final String text;
  double life = 1.0;
  final bool isAmber;
}

class _FlipperState {
  _FlipperState(this.angle);

  double angle;
  double omega = 0.0;
  bool held = false;
  int pulseUntilMs = 0;
  double flash = 0.0;
}

class _CabinetMetrics {
  const _CabinetMetrics({
    required this.arenaSize,
    required this.topWall,
    required this.leftWall,
    required this.rightWall,
    required this.centerX,
    required this.flipperY,
    required this.leftPivotX,
    required this.rightPivotX,
    required this.flipperLen,
    required this.railTopY,
    required this.trampolineY,
  });

  final Size arenaSize;
  final double topWall;
  final double leftWall;
  final double rightWall;
  final double centerX;
  final double flipperY;
  final double leftPivotX;
  final double rightPivotX;
  final double flipperLen;
  final double railTopY;
  final double trampolineY;
}

class _PinballSyncArenaState extends State<PinballSyncArena>
    with SingleTickerProviderStateMixin {
  static const int _maxBalls = 22;
  static const double _flipRestL = 0.44;
  static const double _flipUpL = -0.62;
  static const double _flipRestR = math.pi - 0.44;
  static const double _flipUpR = math.pi + 0.62;

  static const List<({String label, String safe, Color color})> _fallbackDefs = [
    (label: 'Doujinshi', safe: '同人志', color: Color(0xFFFF4D79)),
    (label: 'Manga', safe: '漫画单行本', color: Color(0xFFFF9F43)),
    (label: 'Artist CG', safe: '画师 CG', color: Color(0xFF9D7BFF)),
    (label: 'Cosplay', safe: '主题摄影', color: Color(0xFF58C9B9)),
    (label: '年度精选', safe: '年度归档', color: Color(0xFFE8B86D)),
  ];

  final math.Random _rng = math.Random();
  final FocusNode _focusNode = FocusNode();
  final Set<int> _activeArenaPointers = <int>{};
  final List<_PinballBody> _bodies = <_PinballBody>[];
  final List<_Ripple> _ripples = <_Ripple>[];
  final List<_Spark> _sparks = <_Spark>[];
  final List<_ComboPopup> _popups = <_ComboPopup>[];
  List<_Bumper> _bumpers = <_Bumper>[];

  final _FlipperState _leftFlipper = _FlipperState(_flipRestL);
  final _FlipperState _rightFlipper = _FlipperState(_flipRestR);

  late final Ticker _ticker;
  StreamSubscription<List<CloudFavoritePreviewItem>>? _dropsSub;
  Worker? _feverWorker;
  final List<Timer> _spawnTimers = <Timer>[];

  Duration? _lastElapsed;
  _CabinetMetrics? _metrics;
  Size _lastArenaSize = Size.zero;
  double _trampolineFlash = 0.0;
  int _comboCount = 0;
  int _nextBodyId = 1;
  int _fallbackCursor = 0;
  bool _leftPadPressed = false;
  bool _rightPadPressed = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
    _dropsSub = widget.controller.pinballDropsStream.listen(_enqueueWave);
    _feverWorker = ever<int>(widget.controller.feverCounter, (_) {
      if (mounted) {
        _triggerFeverBurst();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    for (final timer in _spawnTimers) {
      timer.cancel();
    }
    _spawnTimers.clear();
    _dropsSub?.cancel();
    _feverWorker?.dispose();
    _ticker.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  _CabinetMetrics _computeMetrics(Size arenaSize) {
    final w = math.max(120.0, arenaSize.width);
    final h = math.max(160.0, arenaSize.height);
    final mode = widget.layout.pinballLayoutMode;

    double topWall;
    double leftWall;
    double rightWall;
    double flipperY;
    double trampolineY;
    double railDrop;

    if (mode == PinballLayoutMode.tabletop) {
      topWall = 12;
      final playHalf = math.min(w * 0.44, 240.0);
      final cx = w * 0.5;
      leftWall = cx - playHalf;
      rightWall = cx + playHalf;
      trampolineY = h - 12;
      flipperY = h - 42;
      railDrop = math.min(46.0, (flipperY - topWall) * 0.22);
    } else if (mode == PinballLayoutMode.split) {
      topWall = 16;
      final cabW = math.min(w - 20, 440.0);
      final cx = w * 0.5;
      leftWall = cx - cabW * 0.5;
      rightWall = cx + cabW * 0.5;
      trampolineY = h - 22;
      flipperY = h - 68;
      railDrop = math.min(62.0, (flipperY - topWall) * 0.16);
    } else {
      topWall = 12;
      final playHalf = math.min(w * 0.46, 210.0);
      final cx = w * 0.5;
      leftWall = cx - playHalf;
      rightWall = cx + playHalf;
      trampolineY = h - 18;
      flipperY = h - 60;
      railDrop = math.min(54.0, (flipperY - topWall) * 0.16);
    }

    final centerX = (leftWall + rightWall) * 0.5;
    final cabSpan = math.max(100.0, rightWall - leftWall);
    final pivotInset = math.min(34.0, cabSpan * 0.12);
    final leftPivotX = leftWall + pivotInset;
    final rightPivotX = rightWall - pivotInset;
    final gapHalf = math.max(10.0, cabSpan * 0.04);
    final flipperLen = math.max(46.0, (rightPivotX - leftPivotX) * 0.5 - gapHalf);

    return _CabinetMetrics(
      arenaSize: arenaSize,
      topWall: topWall,
      leftWall: leftWall,
      rightWall: rightWall,
      centerX: centerX,
      flipperY: flipperY,
      leftPivotX: leftPivotX,
      rightPivotX: rightPivotX,
      flipperLen: flipperLen,
      railTopY: flipperY - railDrop,
      trampolineY: trampolineY,
    );
  }

  void _syncMetrics(Size arenaSize) {
    if (arenaSize.width <= 0 || arenaSize.height <= 0) {
      return;
    }
    if ((arenaSize.width - _lastArenaSize.width).abs() < 1 &&
        (arenaSize.height - _lastArenaSize.height).abs() < 1 &&
        _metrics != null) {
      return;
    }
    _lastArenaSize = arenaSize;
    final m = _computeMetrics(arenaSize);
    _metrics = m;

    final span = m.rightWall - m.leftWall;
    final playH = math.max(80.0, m.flipperY - m.topWall);
    final compactR = playH < 280 ? 14.0 : 18.0;
    final yearShort = (widget.controller.selectedYear.value % 100)
        .toString()
        .padLeft(2, '0');
    _bumpers = <_Bumper>[
      _Bumper(
        x: m.centerX - span * 0.25,
        y: m.topWall + playH * 0.24,
        r: compactR,
        label: 'XP',
      ),
      _Bumper(
        x: m.centerX + span * 0.25,
        y: m.topWall + playH * 0.24,
        r: compactR,
        label: '★',
      ),
      _Bumper(
        x: m.centerX,
        y: m.topWall + playH * 0.44,
        r: compactR - 2,
        label: yearShort,
      ),
    ];

    // 尺寸/折叠变化时把所有现有球体安全 clamp 回新机台内，不越界不跨折痕。
    for (final b in _bodies) {
      b.x = b.x.clamp(m.leftWall + b.r + 4, m.rightWall - b.r - 4);
      b.y = b.y.clamp(m.topWall + b.r + 4, m.flipperY - b.r - 12);
    }
  }

  void _enqueueWave(List<CloudFavoritePreviewItem> items) {
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final timer = Timer(Duration(milliseconds: i * 130), () {
        if (!mounted) {
          return;
        }
        _spawnFromPreview(item);
      });
      _spawnTimers.add(timer);
    }
  }

  void _spawnFromPreview(CloudFavoritePreviewItem item) {
    if (_bodies.length >= _maxBalls) {
      return;
    }
    final m = _metrics;
    if (m == null) {
      return;
    }
    final strict = widget.privacyLevel == AnnualReportPrivacyLevel.strict;

    // 交替投封面球、#tag 球与分类球，保证画面层次丰富。
    final mod = _nextBodyId % 3;
    final _BallKind kind;
    String label;
    String safeLabel;
    String? imgUrl;
    Color accentColor = widget.palette.accent;

    if (!strict &&
        item.imgUrl != null &&
        item.imgUrl!.isNotEmpty &&
        (mod == 1 || item.previewTags.isEmpty)) {
      kind = _BallKind.cover;
      label = item.title;
      safeLabel = item.category ?? '云端藏品';
      imgUrl = item.imgUrl;
    } else if (item.previewTags.isNotEmpty && mod == 2) {
      kind = _BallKind.tag;
      label = item.previewTags.first;
      safeLabel = '精选主题';
    } else {
      kind = _BallKind.category;
      label = item.category ?? '云端藏品';
      safeLabel = item.category ?? '云端藏品';
      accentColor = widget.palette.categoryColor(label);
    }

    _spawnRawBody(
      m: m,
      kind: kind,
      label: label,
      safeLabel: safeLabel,
      imgUrl: imgUrl,
      accentColor: accentColor,
    );
  }

  void _spawnFallbackBall() {
    if (_bodies.length >= _maxBalls) {
      _triggerFeverBurst();
      return;
    }
    final m = _metrics;
    if (m == null) {
      return;
    }
    final def = _fallbackDefs[_fallbackCursor++ % _fallbackDefs.length];
    _spawnRawBody(
      m: m,
      kind: _BallKind.category,
      label: def.label,
      safeLabel: def.safe,
      accentColor: def.color,
    );
  }

  void _spawnRawBody({
    required _CabinetMetrics m,
    required _BallKind kind,
    required String label,
    required String safeLabel,
    String? imgUrl,
    required Color accentColor,
  }) {
    final strict = widget.privacyLevel == AnnualReportPrivacyLevel.strict;
    final isCover = kind == _BallKind.cover && !strict;
    final displayText = strict ? safeLabel : label;
    final width = isCover
        ? 54.0
        : (displayText.length * 10.5 + 30.0).clamp(62.0, 122.0);
    final height = isCover ? 54.0 : 32.0;
    final baseR = isCover ? 27.0 : math.min(25.0, math.max(18.0, height * 0.52 + width * 0.08));
    final mass = isCover ? 1.5 : (kind == _BallKind.category ? 1.05 : 1.0);

    final minX = m.leftWall + baseR + 14;
    final maxX = math.max(minX + 10, m.rightWall - baseR - 14);
    final sx = minX + _rng.nextDouble() * (maxX - minX);
    final sy = m.topWall + baseR + 6 + _rng.nextDouble() * 18;

    _bodies.add(
      _PinballBody(
        id: _nextBodyId++,
        kind: kind,
        label: label,
        safeLabel: safeLabel,
        imgUrl: imgUrl,
        accentColor: accentColor,
        x: sx,
        y: sy,
        baseR: baseR,
        width: width,
        height: height,
        mass: mass,
        vx: (_rng.nextDouble() - 0.5) * 220,
        vy: 40 + _rng.nextDouble() * 80,
        rot: (_rng.nextDouble() - 0.5) * 0.32,
        vrot: (_rng.nextDouble() - 0.5) * 1.4,
      ),
    );
    _addRipple(sx, sy, 36, false);
  }

  void _triggerFeverBurst() {
    for (final b in _bodies) {
      b.vy = math.min(b.vy, -620 - _rng.nextDouble() * 180);
      b.vx += (_rng.nextDouble() - 0.5) * 320;
    }
    _triggerFlip(left: true, right: true, hold: false);
  }

  void _handleSpawnMorePressed() {
    if (_bodies.length >= _maxBalls) {
      _triggerFeverBurst();
      return;
    }
    final taken = widget.controller.takeMoreBalls(count: 3);
    if (taken.isEmpty) {
      for (var i = 0; i < 3; i++) {
        _spawnFallbackBall();
      }
    }
  }

  void _addRipple(double x, double y, double maxR, bool isAmber) {
    if (_ripples.length >= 28) {
      _ripples.removeAt(0);
    }
    _ripples.add(_Ripple(x: x, y: y, maxR: maxR, isAmber: isAmber));
  }

  void _triggerFlip({bool left = false, bool right = false, bool hold = false}) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (left) {
      if (hold) {
        _leftFlipper.held = true;
      } else {
        _leftFlipper.pulseUntilMs = math.max(_leftFlipper.pulseUntilMs, nowMs + 150);
      }
      _leftFlipper.flash = 1.0;
    }
    if (right) {
      if (hold) {
        _rightFlipper.held = true;
      } else {
        _rightFlipper.pulseUntilMs = math.max(_rightFlipper.pulseUntilMs, nowMs + 150);
      }
      _rightFlipper.flash = 1.0;
    }
  }

  void _releaseFlip({bool left = false, bool right = false}) {
    if (left) {
      _leftFlipper.held = false;
    }
    if (right) {
      _rightFlipper.held = false;
    }
  }

  void _onTick(Duration elapsed) {
    final prev = _lastElapsed;
    _lastElapsed = elapsed;
    if (prev == null || _metrics == null) {
      return;
    }
    final rawDt = math.min(0.025, (elapsed - prev).inMicroseconds / 1e6);
    if (rawDt <= 0) {
      return;
    }

    final m = _metrics!;
    const substeps = 3;
    final dt = rawDt / substeps;
    final playH = math.max(100.0, m.flipperY - m.topWall);
    final gravity = playH < 280 ? 580.0 : 720.0;
    final crowdBase = playH < 280 ? 0.80 : 1.0;
    final crowdScale =
        math.max(0.68, crowdBase - math.max(0, _bodies.length - 10) * 0.018);

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final leftActive = _leftFlipper.held || nowMs < _leftFlipper.pulseUntilMs;
    final rightActive = _rightFlipper.held || nowMs < _rightFlipper.pulseUntilMs;

    _leftFlipper.flash = math.max(0.0, _leftFlipper.flash - rawDt * 4.5);
    _rightFlipper.flash = math.max(0.0, _rightFlipper.flash - rawDt * 4.5);
    _trampolineFlash = math.max(0.0, _trampolineFlash - rawDt * 3.8);
    for (final bp in _bumpers) {
      bp.pulse = math.max(0.0, bp.pulse - rawDt * 5.2);
    }

    for (var s = 0; s < substeps; s++) {
      final diffL = (leftActive ? _flipUpL : _flipRestL) - _leftFlipper.angle;
      final stepL = diffL.sign * math.min(diffL.abs(), (leftActive ? 22.0 : 10.0) * dt);
      _leftFlipper.angle += stepL;
      _leftFlipper.omega = stepL / dt;

      final diffR = (rightActive ? _flipUpR : _flipRestR) - _rightFlipper.angle;
      final stepR = diffR.sign * math.min(diffR.abs(), (rightActive ? 22.0 : 10.0) * dt);
      _rightFlipper.angle += stepR;
      _rightFlipper.omega = stepR / dt;

      final lTipX = m.leftPivotX + math.cos(_leftFlipper.angle) * m.flipperLen;
      final lTipY = m.flipperY + math.sin(_leftFlipper.angle) * m.flipperLen;
      final rTipX = m.rightPivotX + math.cos(_rightFlipper.angle) * m.flipperLen;
      final rTipY = m.flipperY + math.sin(_rightFlipper.angle) * m.flipperLen;

      for (final b in _bodies) {
        b.r = b.baseR * crowdScale;
        b.vscale += ((crowdScale - b.scale) * 185 - b.vscale * 14) * dt;
        b.scale = math.max(0.08, b.scale + b.vscale * dt);
        b.squashX += (1.0 - b.squashX) * math.min(1.0, dt * 12);
        b.squashY += (1.0 - b.squashY) * math.min(1.0, dt * 12);

        b.vy += gravity * dt;
        b.vx *= math.pow(0.996, dt * 60);
        b.vy *= math.pow(0.997, dt * 60);
        b.vrot *= math.pow(0.985, dt * 60);

        final spd = math.sqrt(b.vx * b.vx + b.vy * b.vy);
        if (spd > 980) {
          b.vx = (b.vx / spd) * 980;
          b.vy = (b.vy / spd) * 980;
        }
        b.x += b.vx * dt;
        b.y += b.vy * dt;
        b.rot += b.vrot * dt;

        // 左右与顶部墙面碰撞
        if (b.x - b.r < m.leftWall) {
          b.x = m.leftWall + b.r;
          b.vx = b.vx.abs() * 0.82;
        } else if (b.x + b.r > m.rightWall) {
          b.x = m.rightWall - b.r;
          b.vx = -b.vx.abs() * 0.82;
        }
        if (b.y - b.r < m.topWall) {
          b.y = m.topWall + b.r;
          b.vy = b.vy.abs() * 0.78;
        }

        // 左右斜导轨 + 左右弹板线段碰撞
        _collideSegment(b, m.leftWall, m.railTopY, m.leftPivotX, m.flipperY, 5, 0.72, 0, 0, 0, false);
        _collideSegment(b, m.rightWall, m.railTopY, m.rightPivotX, m.flipperY, 5, 0.72, 0, 0, 0, false);
        _collideSegment(b, m.leftPivotX, m.flipperY, lTipX, lTipY, 7.5, 0.78, m.leftPivotX, m.flipperY, _leftFlipper.omega, true);
        _collideSegment(b, m.rightPivotX, m.flipperY, rTipX, rTipY, 7.5, 0.78, m.rightPivotX, m.flipperY, _rightFlipper.omega, true);

        // 发光碰撞器
        for (final bp in _bumpers) {
          final dx = b.x - bp.x;
          final dy = b.y - bp.y;
          final dist = math.max(0.001, math.sqrt(dx * dx + dy * dy));
          final minD = b.r + bp.r;
          if (dist < minD) {
            final nx = dx / dist;
            final ny = dy / dist;
            b.x = bp.x + nx * (minD + 1);
            b.y = bp.y + ny * (minD + 1);
            final kick = math.max(430.0, math.sqrt(b.vx * b.vx + b.vy * b.vy) * 1.05);
            b.vx = nx * kick;
            b.vy = ny * kick - 65;
            b.vrot += (_rng.nextDouble() - 0.5) * 4.2;
            b.squashX = 1.15;
            b.squashY = 0.86;
            bp.pulse = 1.0;
            _comboCount += 1;
            _addImpactEffects(
              bp.x + nx * bp.r,
              bp.y + ny * bp.r,
              maxR: 48,
              isAmber: true,
              popupText: 'COMBO ×$_comboCount',
            );
          }
        }

        // 底部防漏安全弹床
        if (b.y + b.r > m.trampolineY) {
          b.y = m.trampolineY - b.r;
          b.vy = (playH < 280 ? -480.0 : -590.0) - _rng.nextDouble() * 120;
          b.vx += (_rng.nextDouble() - 0.5) * 240;
          b.squashX = 1.16;
          b.squashY = 0.85;
          _trampolineFlash = 1.0;
          _addRipple(b.x, m.trampolineY, 38, false);
        }
      }

      // 球体间弹性碰撞
      for (var i = 0; i < _bodies.length; i++) {
        for (var j = i + 1; j < _bodies.length; j++) {
          final a = _bodies[i];
          final b = _bodies[j];
          final dx = b.x - a.x;
          final dy = b.y - a.y;
          final dist = math.max(0.001, math.sqrt(dx * dx + dy * dy));
          final minD = a.r + b.r;
          if (dist < minD) {
            final nx = dx / dist;
            final ny = dy / dist;
            final overlap = minD - dist;
            final invA = 1 / a.mass;
            final invB = 1 / b.mass;
            final invSum = invA + invB;
            a.x -= nx * overlap * (invA / invSum);
            a.y -= ny * overlap * (invA / invSum);
            b.x += nx * overlap * (invB / invSum);
            b.y += ny * overlap * (invB / invSum);
            final vn = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny;
            if (vn < 0) {
              final imp = -(1 + 0.84) * vn / invSum;
              a.vx -= imp * nx * invA;
              a.vy -= imp * ny * invA;
              b.vx += imp * nx * invB;
              b.vy += imp * ny * invB;
              if (vn.abs() > 150) {
                _comboCount += 1;
                _addRipple(a.x + nx * a.r, a.y + ny * a.r, 32, false);
              }
            }
          }
        }
      }
    }

    // 衰减波纹、火花碎粒与浮动 COMBO 跳字
    for (var i = _ripples.length - 1; i >= 0; i--) {
      final rp = _ripples[i];
      rp.r += (rp.maxR - rp.r) * math.min(1.0, rawDt * 11);
      rp.alpha -= rawDt * 2.2;
      if (rp.alpha <= 0.02) {
        _ripples.removeAt(i);
      }
    }
    for (var i = _sparks.length - 1; i >= 0; i--) {
      final sp = _sparks[i];
      sp.x += sp.vx * rawDt;
      sp.y += sp.vy * rawDt;
      sp.vy += 260 * rawDt;
      sp.life -= rawDt * 2.6;
      if (sp.life <= 0.02) {
        _sparks.removeAt(i);
      }
    }
    for (var i = _popups.length - 1; i >= 0; i--) {
      final pop = _popups[i];
      pop.y -= 48 * rawDt;
      pop.life -= rawDt * 1.7;
      if (pop.life <= 0.02) {
        _popups.removeAt(i);
      }
    }

    if (mounted) {
      setState(() {});
    }
  }

  void _addImpactEffects(
    double x,
    double y, {
    required double maxR,
    required bool isAmber,
    String? popupText,
  }) {
    _addRipple(x, y, maxR, isAmber);
    if (_sparks.length < 48) {
      for (var k = 0; k < 6; k++) {
        final angle = _rng.nextDouble() * math.pi * 2;
        final speed = 90 + _rng.nextDouble() * 170;
        _sparks.add(
          _Spark(
            x: x,
            y: y,
            vx: math.cos(angle) * speed,
            vy: math.sin(angle) * speed - 30,
            isAmber: isAmber || k.isEven,
          ),
        );
      }
    }
    if (popupText != null) {
      if (_popups.length >= 8) {
        _popups.removeAt(0);
      }
      _popups.add(
        _ComboPopup(x: x, y: y - 10, text: popupText, isAmber: isAmber),
      );
    }
  }

  void _collideSegment(
    _PinballBody body,
    double ax,
    double ay,
    double bx,
    double by,
    double capR,
    double restitution,
    double pivotX,
    double pivotY,
    double omega,
    bool isFlipper,
  ) {
    final abx = bx - ax;
    final aby = by - ay;
    final lenSq = abx * abx + aby * aby;
    final t = lenSq > 0
        ? (((body.x - ax) * abx + (body.y - ay) * aby) / lenSq).clamp(0.0, 1.0)
        : 0.0;
    final cx = ax + abx * t;
    final cy = ay + aby * t;
    final dx = body.x - cx;
    final dy = body.y - cy;
    final dist = math.max(0.0001, math.sqrt(dx * dx + dy * dy));
    final minDist = body.r + capR;
    if (dist < minDist) {
      final nx = dx / dist;
      final ny = dy / dist;
      body.x += nx * (minDist - dist + 0.5);
      body.y += ny * (minDist - dist + 0.5);
      double svx = 0;
      double svy = 0;
      if (isFlipper && omega.abs() > 0.05) {
        svx = -omega * (cy - pivotY);
        svy = omega * (cx - pivotX);
      }
      final vn = (body.vx - svx) * nx + (body.vy - svy) * ny;
      if (vn < 0) {
        body.vx -= (1 + restitution) * vn * nx;
        body.vy -= (1 + restitution) * vn * ny;
        if (isFlipper && omega.abs() > 2.5) {
          final lever = 0.55 + t * 0.65;
          final kick = 650 * lever;
          body.vx += nx * kick * 0.42 + (_rng.nextDouble() - 0.5) * 90;
          body.vy = math.min(body.vy - kick * 0.86, -600 * lever);
          body.vrot += (omega > 0 ? -1 : 1) * 3.2 * lever;
          body.squashX = 0.86;
          body.squashY = 1.18;
          _comboCount += 1;
          _addImpactEffects(
            cx,
            cy,
            maxR: 52,
            isAmber: true,
            popupText: '×$_comboCount',
          );
        }
      }
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    final isDown = event is KeyDownEvent;
    final isUp = event is KeyUpEvent;
    if (!isDown && !isUp) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.keyA) {
      if (isDown) {
        setState(() => _leftPadPressed = true);
        _triggerFlip(left: true, hold: true);
      } else {
        setState(() => _leftPadPressed = false);
        _releaseFlip(left: true);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.keyD) {
      if (isDown) {
        setState(() => _rightPadPressed = true);
        _triggerFlip(right: true, hold: true);
      } else {
        setState(() => _rightPadPressed = false);
        _releaseFlip(right: true);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.keyW) {
      if (isDown) {
        setState(() {
          _leftPadPressed = true;
          _rightPadPressed = true;
        });
        _triggerFlip(left: true, right: true, hold: true);
      } else {
        setState(() {
          _leftPadPressed = false;
          _rightPadPressed = false;
        });
        _releaseFlip(left: true, right: true);
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final layout = widget.layout;
    final mode = layout.pinballLayoutMode;

    return Focus(
      focusNode: _focusNode,
      onKeyEvent: _handleKeyEvent,
      child: ColoredBox(
        color: palette.bg,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0.0, -0.55),
              radius: 1.15,
              colors: [
                palette.orbA.withValues(alpha: 0.18),
                palette.bg,
              ],
            ),
          ),
          child: Padding(
            padding: layout.safePadding,
            child: switch (mode) {
              PinballLayoutMode.split => _buildSplitLayout(),
              PinballLayoutMode.tabletop => _buildTabletopLayout(),
              PinballLayoutMode.vertical => _buildVerticalLayout(),
            },
          ),
        ),
      ),
    );
  }

  /// 手机 / Duo 外屏：顶部 HUD + 中间全穿透弹射机台 + 底部控制条。
  Widget _buildVerticalLayout() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: _buildCompactTopHud(),
        ),
        Expanded(child: _buildArenaSurface()),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
          child: _buildCompactBottomHud(),
        ),
      ],
    );
  }

  /// 平板 / Duo 平展 / Duo 书本半折：左侧同步战报与掉落流 + 中轴折痕避让 + 右侧独立弹射机台。
  Widget _buildSplitLayout() {
    final layout = widget.layout;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: math.max(240.0, layout.leftPaneWidth - 14),
            child: _buildSplitSidePanel(),
          ),
          SizedBox(width: math.max(16.0, layout.verticalHingeGap)),
          Expanded(child: _buildArenaSurface()),
        ],
      ),
    );
  }

  /// Duo 桌面半折：上屏纯粹弹射机台 + 水平折痕避让 + 下屏街机双拍板控制台。
  Widget _buildTabletopLayout() {
    final layout = widget.layout;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        children: [
          SizedBox(
            height: math.max(180.0, layout.topPaneHeight - 10),
            child: _buildArenaSurface(),
          ),
          SizedBox(height: math.max(16.0, layout.horizontalHingeGap)),
          Expanded(child: _buildTabletopArcadeDeck()),
        ],
      ),
    );
  }

  /// 纯弹射交互表面：严禁拖拽球体，球体视觉层全包 [IgnorePointer]，
  /// 机台任意位置连点/按住 100% 穿透触发双板齐弹。
  Widget _buildArenaSurface() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final arenaSize = constraints.biggest;
        _syncMetrics(arenaSize);
        final m = _metrics;

        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) {
            _activeArenaPointers.add(event.pointer);
            _addRipple(event.localPosition.dx, event.localPosition.dy, 32, false);
            _triggerFlip(left: true, right: true, hold: true);
          },
          onPointerUp: (event) {
            _activeArenaPointers.remove(event.pointer);
            if (_activeArenaPointers.isEmpty) {
              _releaseFlip(left: true, right: true);
            }
          },
          onPointerCancel: (event) {
            _activeArenaPointers.remove(event.pointer);
            if (_activeArenaPointers.isEmpty) {
              _releaseFlip(left: true, right: true);
            }
          },
          child: ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (m != null)
                  CustomPaint(
                    painter: _PinballCabinetPainter(
                      metrics: m,
                      bumpers: _bumpers,
                      ripples: _ripples,
                      sparks: _sparks,
                      popups: _popups,
                      leftAngle: _leftFlipper.angle,
                      rightAngle: _rightFlipper.angle,
                      leftFlash: _leftFlipper.flash,
                      rightFlash: _rightFlipper.flash,
                      trampolineFlash: _trampolineFlash,
                      palette: widget.palette,
                      drawBackdrop:
                          widget.layout.pinballLayoutMode != PinballLayoutMode.vertical,
                    ),
                  ),
                // 关键约束：全部球体包裹 IgnorePointer，绝不拦截任意点击！
                IgnorePointer(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (final body in _bodies) _buildBallWidget(body),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBallWidget(_PinballBody b) {
    final palette = widget.palette;
    final strict = widget.privacyLevel == AnnualReportPrivacyLevel.strict;
    final soft = widget.privacyLevel == AnnualReportPrivacyLevel.soft;
    final isCover = b.kind == _BallKind.cover && !strict;

    Widget child;
    if (isCover) {
      Widget art = (b.imgUrl != null &&
              b.imgUrl!.isNotEmpty &&
              Get.isRegistered<EhSettingService>())
          ? EhNetworkImage(
              imageUrl: b.imgUrl!,
              fit: BoxFit.cover,
              placeholder: (_, _) => Container(color: palette.bgRaised),
              errorWidget: (_, _, _) => Container(color: palette.bgRaised),
            )
          : DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [palette.accent, palette.bgRaised, palette.amber],
                ),
              ),
            );
      if (soft) {
        art = ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: Transform.scale(scale: 1.1, child: art),
        );
      }
      child = Container(
        width: b.width,
        height: b.height,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: palette.amber.withValues(alpha: 0.85),
            width: 1.8,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.44),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipOval(
          child: Stack(
            fit: StackFit.expand,
            children: [
              art,
              Container(
                alignment: Alignment.bottomCenter,
                padding: const EdgeInsets.only(bottom: 4, left: 4, right: 4),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Color(0xD808060C), Colors.transparent],
                  ),
                ),
                child: soft
                    ? ImageFiltered(
                        imageFilter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                        child: Text(
                          b.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      )
                    : Text(
                        b.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
              ),
            ],
          ),
        ),
      );
    } else if (b.kind == _BallKind.tag && !strict) {
      child = Container(
        width: b.width,
        height: b.height,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: palette.bgElev.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: palette.accent.withValues(alpha: 0.55)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 8,
            ),
          ],
        ),
        child: Text(
          '#${b.label}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: palette.text1,
          ),
        ),
      );
    } else {
      final text = strict ? b.safeLabel : b.label;
      child = Container(
        width: b.width,
        height: b.height,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: palette.bgElev.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: b.accentColor.withValues(alpha: 0.6)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: b.accentColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: palette.text1,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Positioned(
      key: ValueKey<int>(b.id),
      left: b.x - b.width * 0.5,
      top: b.y - b.height * 0.5,
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..rotateZ(b.rot)
          ..scaleByDouble(b.scale * b.squashX, b.scale * b.squashY, 1.0, 1.0),
        child: child,
      ),
    );
  }

  Widget _buildCompactTopHud() {
    final palette = widget.palette;
    return Obx(() {
      final pct = (widget.controller.syncProgress.value * 100).round();
      final done = widget.controller.syncCompleted.value;
      return Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: palette.glass,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: palette.glassBorder),
                  ),
                  child: Row(
                    children: [
                      if (!done && widget.controller.isSyncing.value)
                        CupertinoActivityIndicator(
                          radius: 7,
                          color: palette.accent,
                        )
                      else
                        Icon(
                          done
                              ? CupertinoIcons.check_mark_circled_solid
                              : CupertinoIcons.exclamationmark_circle_fill,
                          size: 14,
                          color: done ? palette.teal : palette.amber,
                        ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          widget.controller.syncHeadline.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: palette.text1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _buildComboPill(),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: _buildProgressBar(widget.controller.syncProgress.value)),
              const SizedBox(width: 8),
              Text(
                '场上 ${_bodies.length} 球',
                style: TextStyle(
                  fontSize: 10,
                  color: palette.text2,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$pct%',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: palette.accent,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      );
    });
  }

  Widget _buildCompactBottomHud() {
    final palette = widget.palette;
    return Obx(() {
      final done = widget.controller.syncCompleted.value;
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              _keyCap('点屏幕'),
              const SizedBox(width: 5),
              Text(
                '双板齐弹',
                style: TextStyle(fontSize: 10.5, color: palette.text2),
              ),
            ],
          ),
          Row(
            children: [
              _miniButton('+ 落球', onTap: _handleSpawnMorePressed),
              const SizedBox(width: 6),
              if (!done) _miniButton('跳过', onTap: widget.onSkip),
              if (done) ...[
                const SizedBox(width: 4),
                _primarySmallButton('进入档案 →', onTap: widget.onEnter),
              ],
            ],
          ),
        ],
      );
    });
  }

  Widget _buildSplitSidePanel() {
    final palette = widget.palette;
    return Obx(() {
      final pct = (widget.controller.syncProgress.value * 100).round();
      final done = widget.controller.syncCompleted.value;
      final year = widget.controller.selectedYear.value;
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: palette.glass,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: palette.glassBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        if (!done && widget.controller.isSyncing.value)
                          CupertinoActivityIndicator(
                            radius: 7,
                            color: palette.accent,
                          )
                        else
                          Icon(
                            done
                                ? CupertinoIcons.check_mark_circled_solid
                                : CupertinoIcons.sparkles,
                            size: 15,
                            color: done ? palette.teal : palette.amber,
                          ),
                        const SizedBox(width: 7),
                        Text(
                          'WORLD FLIPPER SYNC',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: palette.accent,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                    _buildComboPill(),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '正在打捞 $year 云端收藏',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    color: palette.text1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.controller.syncHeadline.value,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: palette.text2),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '场上 ${_bodies.length} 球',
                      style: TextStyle(fontSize: 11, color: palette.text2),
                    ),
                    Text(
                      '$pct%',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: palette.accent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                _buildProgressBar(widget.controller.syncProgress.value, height: 7),
                const SizedBox(height: 12),
                Text(
                  '实时打捞掉落（已投放至右侧弹射台）',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: palette.text3,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final label in widget.controller.syncFeedLabels.take(10))
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: palette.bgElev,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: palette.hairline),
                        ),
                        child: widget.privacyLevel == AnnualReportPrivacyLevel.soft
                            ? ImageFiltered(
                                imageFilter:
                                    ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                                child: Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: palette.text2,
                                  ),
                                ),
                              )
                            : Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: palette.text2,
                                ),
                              ),
                      ),
                  ],
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: palette.bgElev,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: palette.hairline),
                  ),
                  child: Text(
                    '点右侧弹射台任意位置 = 双板齐弹（球体完全穿透不挡点击）· 键盘 ← / → 单板控制',
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.45,
                      color: palette.text3,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _miniButton('+ 落球 / FEVER', onTap: _handleSpawnMorePressed),
                    ),
                    const SizedBox(width: 8),
                    if (!done) _miniButton('跳过', onTap: widget.onSkip),
                  ],
                ),
                if (done) ...[
                  const SizedBox(height: 8),
                  _primarySmallButton(
                    '同步完成 · 进入 $year 档案 →',
                    onTap: widget.onEnter,
                    fullWidth: true,
                  ),
                ],
              ],
            ),
          ],
        ),
      );
    });
  }

  Widget _buildTabletopArcadeDeck() {
    final palette = widget.palette;
    return Obx(() {
      final pct = (widget.controller.syncProgress.value * 100).round();
      final done = widget.controller.syncCompleted.value;
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: palette.glass,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: palette.glassBorder),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.controller.syncHeadline.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: palette.text1,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '场上 ${_bodies.length} 球 · $pct%',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: palette.accent,
                  ),
                ),
                const SizedBox(width: 8),
                _buildComboPill(),
              ],
            ),
            const SizedBox(height: 8),
            _buildProgressBar(widget.controller.syncProgress.value, height: 6),
            const SizedBox(height: 10),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: _buildArcadePad(
                      title: '◀ 左弹板',
                      subtitle: '按住抬板 · 键盘 ← / A',
                      pressed: _leftPadPressed,
                      onDown: () {
                        setState(() => _leftPadPressed = true);
                        _triggerFlip(left: true, hold: true);
                      },
                      onUp: () {
                        setState(() => _leftPadPressed = false);
                        _releaseFlip(left: true);
                      },
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: _buildArcadePad(
                      title: '右弹板 ▶',
                      subtitle: '按住抬板 · 键盘 → / D',
                      pressed: _rightPadPressed,
                      onDown: () {
                        setState(() => _rightPadPressed = true);
                        _triggerFlip(right: true, hold: true);
                      },
                      onUp: () {
                        setState(() => _rightPadPressed = false);
                        _releaseFlip(right: true);
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '桌面半折街机模式：上屏纯展示、下屏双拍板',
                  style: TextStyle(fontSize: 10.5, color: palette.text3),
                ),
                Row(
                  children: [
                    _miniButton('+ 落球', onTap: _handleSpawnMorePressed),
                    const SizedBox(width: 6),
                    if (!done) _miniButton('跳过', onTap: widget.onSkip),
                    if (done) _primarySmallButton('进入档案 →', onTap: widget.onEnter),
                  ],
                ),
              ],
            ),
          ],
        ),
      );
    });
  }

  Widget _buildArcadePad({
    required String title,
    required String subtitle,
    required bool pressed,
    required VoidCallback onDown,
    required VoidCallback onUp,
  }) {
    final palette = widget.palette;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => onDown(),
      onPointerUp: (_) => onUp(),
      onPointerCancel: (_) => onUp(),
      child: AnimatedScale(
        scale: pressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 90),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: pressed ? palette.accent : palette.bgElev,
            border: Border.all(
              color: pressed
                  ? palette.amber
                  : palette.accent.withValues(alpha: 0.45),
              width: 1.5,
            ),
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: pressed ? palette.btnInk : palette.text1,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 10.5,
                  color: (pressed ? palette.btnInk : palette.text2)
                      .withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildComboPill() {
    final palette = widget.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: palette.amberSoft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: palette.amber.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$_comboCount',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: palette.amber,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 4),
          Text(
            'COMBO',
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: palette.amber,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressBar(double progress, {double height = 5}) {
    final palette = widget.palette;
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: Container(
        height: height,
        color: palette.hairline,
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: progress.clamp(0.0, 1.0),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [palette.accent, palette.amber],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _keyCap(String text) {
    final palette = widget.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: palette.bgElev,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: palette.hairline),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: palette.text1,
        ),
      ),
    );
  }

  Widget _miniButton(String label, {required VoidCallback onTap}) {
    final palette = widget.palette;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: palette.bgElev,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: palette.glassBorder),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: palette.text1,
          ),
        ),
      ),
    );
  }

  Widget _primarySmallButton(
    String label, {
    required VoidCallback onTap,
    bool fullWidth = false,
  }) {
    final palette = widget.palette;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: fullWidth ? double.infinity : null,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: palette.accent,
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: palette.btnInk,
          ),
        ),
      ),
    );
  }
}

class _PinballCabinetPainter extends CustomPainter {
  const _PinballCabinetPainter({
    required this.metrics,
    required this.bumpers,
    required this.ripples,
    required this.sparks,
    required this.popups,
    required this.leftAngle,
    required this.rightAngle,
    required this.leftFlash,
    required this.rightFlash,
    required this.trampolineFlash,
    required this.palette,
    required this.drawBackdrop,
  });

  final _CabinetMetrics metrics;
  final List<_Bumper> bumpers;
  final List<_Ripple> ripples;
  final List<_Spark> sparks;
  final List<_ComboPopup> popups;
  final double leftAngle;
  final double rightAngle;
  final double leftFlash;
  final double rightFlash;
  final double trampolineFlash;
  final AnnualReportPalette palette;
  final bool drawBackdrop;

  @override
  void paint(Canvas canvas, Size size) {
    final m = metrics;

    if (drawBackdrop) {
      final bgRect = RRect.fromRectAndRadius(
        Rect.fromLTRB(
          m.leftWall - 6,
          m.topWall - 6,
          m.rightWall + 6,
          m.trampolineY + 12,
        ),
        const Radius.circular(20),
      );
      canvas.drawRRect(
        bgRect,
        Paint()..color = palette.bgElev.withValues(alpha: 0.55),
      );
    }

    // 暗房赤金中心靶环装饰线
    final courtRadius = math.min(
          m.rightWall - m.leftWall,
          m.flipperY - m.topWall,
        ) *
        0.24;
    canvas.drawCircle(
      Offset(m.centerX, m.topWall + (m.flipperY - m.topWall) * 0.34),
      courtRadius,
      Paint()
        ..color = palette.hairline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // 两侧边框与斜导轨
    final railPaint = Paint()
      ..color = palette.isLight
          ? const Color(0x3014161C)
          : const Color(0x30FFFFFF)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final leftPath = Path()
      ..moveTo(m.leftWall, m.topWall)
      ..lineTo(m.leftWall, m.railTopY)
      ..lineTo(m.leftPivotX, m.flipperY);
    final rightPath = Path()
      ..moveTo(m.rightWall, m.topWall)
      ..lineTo(m.rightWall, m.railTopY)
      ..lineTo(m.rightPivotX, m.flipperY);
    canvas.drawPath(leftPath, railPaint);
    canvas.drawPath(rightPath, railPaint);

    // 底部防漏安全弹床
    final trampPaint = Paint()
      ..color = (trampolineFlash > 0.05 ? palette.amber : palette.accent)
          .withValues(alpha: (0.28 + trampolineFlash * 0.65).clamp(0.0, 1.0))
      ..strokeWidth = 3 + trampolineFlash * 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(m.leftPivotX + 14, m.trampolineY),
      Offset(m.rightPivotX - 14, m.trampolineY),
      trampPaint,
    );

    // 顶部 3 个发光碰撞器
    for (final bp in bumpers) {
      final rr = bp.r + bp.pulse * 5;
      final col = bp.pulse > 0.1 ? palette.amber : palette.accent;
      canvas.drawCircle(
        Offset(bp.x, bp.y),
        rr + 5,
        Paint()..color = col.withValues(alpha: (0.10 + bp.pulse * 0.28).clamp(0.0, 1.0)),
      );
      canvas.drawCircle(
        Offset(bp.x, bp.y),
        rr,
        Paint()..color = palette.isLight ? Colors.white : const Color(0xFF1B1424),
      );
      canvas.drawCircle(
        Offset(bp.x, bp.y),
        rr,
        Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: bp.label,
          style: TextStyle(
            color: col,
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(bp.x - tp.width / 2, bp.y - tp.height / 2));
    }

    // 左右双弹板
    _drawFlipper(canvas, m.leftPivotX, m.flipperY, leftAngle, leftFlash);
    _drawFlipper(canvas, m.rightPivotX, m.flipperY, rightAngle, rightFlash);

    // 点击与碰撞扩散涟漪圈
    for (final rp in ripples) {
      final col = rp.isAmber ? palette.amber : palette.accent;
      canvas.drawCircle(
        Offset(rp.x, rp.y),
        rp.r,
        Paint()
          ..color = col.withValues(alpha: rp.alpha.clamp(0.0, 1.0))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }

    // 撞击火花碎粒
    for (final sp in sparks) {
      final col = sp.isAmber ? palette.amber : palette.accent;
      canvas.drawRect(
        Rect.fromCenter(center: Offset(sp.x, sp.y), width: 3.6, height: 3.6),
        Paint()..color = col.withValues(alpha: sp.life.clamp(0.0, 1.0)),
      );
    }

    // 浮动 COMBO ×N 跳字
    for (final pop in popups) {
      final col = pop.isAmber ? palette.amber : palette.accent;
      final tp = TextPainter(
        text: TextSpan(
          text: pop.text,
          style: TextStyle(
            color: col.withValues(alpha: pop.life.clamp(0.0, 1.0)),
            fontSize: 12,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(pop.x - tp.width / 2, pop.y - tp.height / 2));
    }
  }

  void _drawFlipper(
    Canvas canvas,
    double px,
    double py,
    double angle,
    double flash,
  ) {
    final tx = px + math.cos(angle) * metrics.flipperLen;
    final ty = py + math.sin(angle) * metrics.flipperLen;
    final p0 = Offset(px, py);
    final p1 = Offset(tx, ty);

    canvas.drawLine(
      p0,
      p1,
      Paint()
        ..color = (flash > 0.15 ? palette.amber : palette.accent)
            .withValues(alpha: (0.24 + flash * 0.48).clamp(0.0, 1.0))
        ..strokeWidth = 22 + flash * 8
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      p0,
      p1,
      Paint()
        ..shader = LinearGradient(
          colors: [palette.accent, palette.amber],
        ).createShader(Rect.fromPoints(p0, p1))
        ..strokeWidth = 13
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      p0,
      p1,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.62)
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      p0,
      8.5,
      Paint()..color = palette.isLight ? Colors.white : palette.bgCard,
    );
    canvas.drawCircle(
      p0,
      8.5,
      Paint()
        ..color = palette.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
  }

  @override
  bool shouldRepaint(covariant _PinballCabinetPainter oldDelegate) => true;
}
