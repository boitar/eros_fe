import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../annual_report_adaptive.dart';
import '../annual_report_theme.dart';

/// 供外部控制器命令式跳页与焦点恢复的控制句柄。
class StorySlideViewportController {
  void Function(int index)? _snapHandler;
  VoidCallback? _focusHandler;

  void snapTo(int index) {
    _snapHandler?.call(index);
  }

  /// 在弹射台等全屏浮层关闭后，把键盘焦点交还故事流以恢复方向键翻页。
  void requestFocus() {
    _focusHandler?.call();
  }
}

class _ParticleRepaintNotifier extends ChangeNotifier {
  void tick() => notifyListeners();
}

class _AmbientParticle {
  _AmbientParticle({
    required this.x,
    required this.y,
    required this.r,
    required this.vx,
    required this.vy,
    required this.alpha,
  });

  double x;
  double y;
  final double r;
  final double vx;
  final double vy;
  final double alpha;
}

/// 1:1 跟手拖拽 + 阻尼弹簧吸附 + 3 套 3D 翻页变换 + 动态光球与漂浮微粒的故事流视口。
///
/// - 横向（`split` / `bookFolded`）支持左右拖拽与底部居中横向章节条；
/// - 竖向（`compact` / `duoOuter` / `tabletop`）支持上下拖拽与右侧安全区内竖向章节条；
/// - 在末页（可滚动长卷）自动礼让内部 [summaryScrollController] 的滚动。
class StorySlideViewport extends StatefulWidget {
  const StorySlideViewport({
    super.key,
    required this.slides,
    required this.layout,
    required this.palette,
    required this.motionStyle,
    required this.controller,
    required this.summaryScrollController,
    required this.onSettledChanged,
    this.interactionEnabled = true,
    this.ambientTintOverride,
  });

  final List<Widget> slides;
  final AnnualReportLayoutSpec layout;
  final AnnualReportPalette palette;
  final AnnualReportMotionStyle motionStyle;
  final StorySlideViewportController controller;
  final ScrollController summaryScrollController;
  final ValueChanged<int> onSettledChanged;
  final bool interactionEnabled;

  /// 深色暗房特刊下基于当前展示封面的低饱和顶部边缘氛围色（可为空）。
  final Color? ambientTintOverride;

  @override
  State<StorySlideViewport> createState() => _StorySlideViewportState();
}

class _StorySlideViewportState extends State<StorySlideViewport>
    with SingleTickerProviderStateMixin {
  static const List<List<double>> _slideOrbs = <List<double>>[
    [0.20, 0.16, 0.84, 0.80],
    [0.78, 0.20, 0.20, 0.82],
    [0.28, 0.76, 0.82, 0.18],
    [0.74, 0.26, 0.18, 0.76],
    [0.22, 0.24, 0.80, 0.80],
    [0.80, 0.18, 0.18, 0.78],
    [0.20, 0.74, 0.82, 0.22],
    [0.50, 0.14, 0.50, 0.86],
    [0.30, 0.18, 0.76, 0.84],
  ];

  late final Ticker _ticker;
  final FocusNode _focusNode = FocusNode();
  final _ParticleRepaintNotifier _particleNotifier = _ParticleRepaintNotifier();
  final math.Random _rng = math.Random(2026);
  List<_AmbientParticle> _particles = <_AmbientParticle>[];
  Size _lastParticleSize = Size.zero;

  double _pos = 0.0;
  double _velocity = 0.0;
  int _target = 0;
  int _settledIndex = 0;
  bool _isDragging = false;
  bool _isScrubbing = false;
  double _dragStartPos = 0.0;
  double _dragDeltaPx = 0.0;

  // 通用竖向嵌套滚动边界接力状态（覆盖 compact / duoOuter / tabletop 全部页面）
  bool _isNestedOverscrolling = false;
  int _nestedSlideIndex = 0;
  double _nestedStartPos = 0.0;
  double _nestedDeadzonePx = 0.0;
  bool _nestedStartedAtTop = false;
  bool _nestedStartedAtBottom = false;
  int _nestedDirection = 0;
  double _nestedAnchorGlobalY = 0.0;
  double _nestedLastGlobalY = 0.0;
  int _nestedLastMoveUs = 0;
  double _nestedVelocityPxPerSec = 0.0;
  int? _activePointerId;
  int _lastInnerScrollMs = 0;

  int _lastWheelMs = 0;
  Duration? _lastElapsed;

  int get _maxIndex => math.max(0, widget.slides.length - 1);

  @override
  void initState() {
    super.initState();
    widget.controller._snapHandler = _snapTo;
    widget.controller._focusHandler = _requestFocus;
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void didUpdateWidget(covariant StorySlideViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller._snapHandler = null;
      oldWidget.controller._focusHandler = null;
      widget.controller._snapHandler = _snapTo;
      widget.controller._focusHandler = _requestFocus;
    }
    if (_target > _maxIndex) {
      _target = _maxIndex;
      _pos = _pos.clamp(0.0, _maxIndex.toDouble());
    }
  }

  @override
  void dispose() {
    widget.controller._snapHandler = null;
    widget.controller._focusHandler = null;
    _ticker.dispose();
    _particleNotifier.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _requestFocus() {
    if (mounted) {
      _focusNode.requestFocus();
    }
  }

  void _resetNestedScrollState() {
    _isNestedOverscrolling = false;
    _nestedSlideIndex = _settledIndex;
    _nestedStartPos = _pos;
    _nestedDeadzonePx = 0.0;
    _nestedStartedAtTop = false;
    _nestedStartedAtBottom = false;
    _nestedDirection = 0;
    _nestedAnchorGlobalY = 0.0;
    _nestedLastGlobalY = 0.0;
    _nestedLastMoveUs = 0;
    _nestedVelocityPxPerSec = 0.0;
  }

  int _currentTimeUs() {
    if (_lastElapsed != null && _lastElapsed! > Duration.zero) {
      return _lastElapsed!.inMicroseconds;
    }
    return SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
  }

  void _beginNestedOverscroll({
    required int dir,
    required double currentGlobalY,
    required double initialDeltaPx,
    required double span,
  }) {
    final nowUs = _currentTimeUs();
    _isDragging = false;
    _isNestedOverscrolling = true;
    _nestedSlideIndex = _settledIndex;
    _nestedDirection = dir;
    _nestedStartPos = _pos;
    _velocity = 0.0;
    // 反推全局锚点，使首帧 globalDelta == _nestedAnchorGlobalY - currentGlobalY == initialDeltaPx，
    // 后续全靠无畸变 globalPosition.dy 驱动，完全免疫祖先 3D Transform 缩放/旋转/透视反馈。
    _nestedAnchorGlobalY = currentGlobalY + initialDeltaPx;
    _nestedLastGlobalY = currentGlobalY;
    _nestedLastMoveUs = nowUs;
    _nestedVelocityPxPerSec = 0.0;
    setState(() {
      _pos = _rubberband(_nestedStartPos + (initialDeltaPx / span));
    });
  }

  void _updateNestedOverscrollGlobal(double currentGlobalY, double span) {
    final nowUs = _currentTimeUs();
    final dtUs = nowUs - _nestedLastMoveUs;
    if (dtUs > 500) {
      // 上推去下一页时 currentGlobalY 减小，记为正速度；下拉回上一页时记为负速度。
      final instVel = ((_nestedLastGlobalY - currentGlobalY) * 1e6) / dtUs;
      _nestedVelocityPxPerSec = _nestedVelocityPxPerSec == 0.0
          ? instVel
          : (_nestedVelocityPxPerSec * 0.45 + instVel * 0.55);
      _nestedLastGlobalY = currentGlobalY;
      _nestedLastMoveUs = nowUs;
    }

    final globalDelta = _nestedAnchorGlobalY - currentGlobalY;
    final cancelled = (_nestedDirection > 0 && globalDelta <= 0) ||
        (_nestedDirection < 0 && globalDelta >= 0);
    if (cancelled) {
      _isNestedOverscrolling = false;
      _nestedDeadzonePx = 0.0;
      _nestedDirection = 0;
      _nestedVelocityPxPerSec = 0.0;
      setState(() {
        _pos = _nestedStartPos;
      });
      return;
    }
    setState(() {
      _pos = _rubberband(_nestedStartPos + (globalDelta / span));
    });
  }

  void _snapTo(int index) {
    final next = index.clamp(0, _maxIndex);
    _resetNestedScrollState();
    setState(() {
      _target = next;
    });
  }

  double _rubberband(double val) {
    if (val < 0) {
      return val * 0.28;
    }
    if (val > _maxIndex) {
      return _maxIndex + (val - _maxIndex) * 0.28;
    }
    return val;
  }

  void _ensureParticles(Size size) {
    if (size.isEmpty) {
      return;
    }
    if ((size.width - _lastParticleSize.width).abs() < 2 &&
        (size.height - _lastParticleSize.height).abs() < 2 &&
        _particles.isNotEmpty) {
      return;
    }
    _lastParticleSize = size;
    _particles = List<_AmbientParticle>.generate(
      22,
      (_) => _AmbientParticle(
        x: _rng.nextDouble() * size.width,
        y: _rng.nextDouble() * size.height,
        r: 0.9 + _rng.nextDouble() * 2.0,
        vx: (_rng.nextDouble() - 0.5) * 16,
        vy: -10 - _rng.nextDouble() * 20,
        alpha: 0.10 + _rng.nextDouble() * 0.26,
      ),
    );
  }

  void _onTick(Duration elapsed) {
    final prev = _lastElapsed;
    _lastElapsed = elapsed;
    if (prev == null) {
      return;
    }
    final dt = math.min(0.032, (elapsed - prev).inMicroseconds / 1e6);
    if (dt <= 0) {
      return;
    }

    var posChanged = false;
    if (!_isDragging && !_isScrubbing && !_isNestedOverscrolling) {
      final diff = _target - _pos;
      if (diff.abs() > 0.0012 || _velocity.abs() > 0.006) {
        _velocity += (diff * 195 - _velocity * 24) * dt;
        _pos += _velocity * dt;
        posChanged = true;
        if ((_target - _pos).abs() < 0.0018 && _velocity.abs() < 0.008) {
          _pos = _target.toDouble();
          _velocity = 0.0;
        }
        final nearest = _pos.round().clamp(0, _maxIndex);
        if ((nearest - _pos).abs() < 0.24 && _settledIndex != nearest) {
          _settledIndex = nearest;
          widget.onSettledChanged(_settledIndex);
        }
      } else if (_settledIndex != _target) {
        _settledIndex = _target;
        widget.onSettledChanged(_settledIndex);
        posChanged = true;
      }
    }

    // 漂浮微粒只驱动独立 RepaintBoundary 重绘，绝不触发整棵故事流 Widget 树 setState。
    if (!_lastParticleSize.isEmpty && _particles.isNotEmpty) {
      final boost = (_velocity * 48).clamp(-260.0, 260.0);
      for (final p in _particles) {
        p.x += p.vx * dt;
        p.y += (p.vy - boost) * dt;
        if (p.y < -8) {
          p.y = _lastParticleSize.height + 8;
        } else if (p.y > _lastParticleSize.height + 8) {
          p.y = -8;
        }
        if (p.x < -8) {
          p.x = _lastParticleSize.width + 8;
        } else if (p.x > _lastParticleSize.width + 8) {
          p.x = -8;
        }
      }
      _particleNotifier.tick();
    }

    if (posChanged && mounted) {
      setState(() {});
    }
  }

  /// 通用竖向嵌套滚动边界接力：
  /// 覆盖所有竖向翻页模式（`compact` / `duoOuter` / `tabletop`）下的全部页面（Slide 0..`_maxIndex`），
  /// 当内层 `SingleChildScrollView` 到达顶/底边界且手指贴屏继续推拉时，1:1 接力驱动 `_pos` 拉出相邻页，
  /// 松手吸附；同时严格忽略惯性撞边（`dragDetails == null`），避免甩动误跳页。
  bool _handleNestedVerticalScrollNotification(
    ScrollNotification notification,
    Size viewportSize,
  ) {
    if (widget.layout.isHorizontalNav ||
        !widget.interactionEnabled ||
        _isScrubbing ||
        _maxIndex <= 0 ||
        notification.metrics.axis != Axis.vertical) {
      return false;
    }

    const double boundaryEps = 1.5;
    const double midScrollDeadzonePx = 24.0;
    final metrics = notification.metrics;
    final span = math.max(180.0, viewportSize.height * 0.56);

    if (notification is ScrollStartNotification) {
      if (notification.dragDetails != null) {
        _isNestedOverscrolling = false;
        _nestedStartPos = _pos;
        _nestedDeadzonePx = 0.0;
        _nestedDirection = 0;
        _nestedStartedAtTop = metrics.pixels <= metrics.minScrollExtent + boundaryEps;
        _nestedStartedAtBottom =
            metrics.pixels >= metrics.maxScrollExtent - boundaryEps;
      }
      return false;
    }

    if (notification is OverscrollNotification) {
      // 严防惯性甩动误翻页：只响应手指贴屏主动拖动。
      final dragDetails = notification.dragDetails;
      if (dragDetails == null) {
        return false;
      }
      final currentGlobalY = dragDetails.globalPosition.dy;
      final over = notification.overscroll;

      if (_isNestedOverscrolling) {
        _updateNestedOverscrollGlobal(currentGlobalY, span);
        return false;
      }

      if (over == 0) {
        return false;
      }

      final dir = over > 0 ? 1 : -1;
      final canAdvance = dir > 0 &&
          _settledIndex < _maxIndex &&
          metrics.pixels >= metrics.maxScrollExtent - boundaryEps;
      final canRetreat = dir < 0 &&
          _settledIndex > 0 &&
          metrics.pixels <= metrics.minScrollExtent + boundaryEps;
      if (!canAdvance && !canRetreat) {
        _nestedDeadzonePx = 0.0;
        return false;
      }

      final startedAtEdge =
          (dir > 0 && _nestedStartedAtBottom) || (dir < 0 && _nestedStartedAtTop);
      if (startedAtEdge) {
        _beginNestedOverscroll(
          dir: dir,
          currentGlobalY: currentGlobalY,
          initialDeltaPx: over,
          span: span,
        );
        return false;
      }

      // 从页面中段拖到边界后不松手继续推：越过温和防误触死区后平滑接力翻页。
      if (_nestedDeadzonePx != 0 && (_nestedDeadzonePx > 0) != (over > 0)) {
        _nestedDeadzonePx = 0.0;
      }
      _nestedDeadzonePx += over;
      if (_nestedDeadzonePx.abs() >= midScrollDeadzonePx) {
        _beginNestedOverscroll(
          dir: dir,
          currentGlobalY: currentGlobalY,
          initialDeltaPx: _nestedDeadzonePx - (dir * midScrollDeadzonePx),
          span: span,
        );
      }
      return false;
    }

    if (notification is ScrollUpdateNotification) {
      if (notification.scrollDelta != null &&
          notification.scrollDelta!.abs() > 0.5) {
        _lastInnerScrollMs = DateTime.now().millisecondsSinceEpoch;
      }

      // BouncingScrollPhysics 越界兜底兼容（仅手指贴屏拖动，统一用全局 globalPosition.dy 驱动）。
      final dragDetails = notification.dragDetails;
      if (dragDetails != null) {
        final currentGlobalY = dragDetails.globalPosition.dy;
        if (metrics.pixels < metrics.minScrollExtent && _settledIndex > 0) {
          final over = metrics.pixels - metrics.minScrollExtent;
          if (!_isNestedOverscrolling) {
            if (_nestedStartedAtTop || over.abs() >= midScrollDeadzonePx) {
              final initialDelta = _nestedStartedAtTop
                  ? over
                  : math.min(0.0, over + midScrollDeadzonePx);
              _beginNestedOverscroll(
                dir: -1,
                currentGlobalY: currentGlobalY,
                initialDeltaPx: initialDelta,
                span: span,
              );
            }
          } else if (_nestedDirection < 0) {
            _updateNestedOverscrollGlobal(currentGlobalY, span);
          }
          return false;
        }
        if (metrics.pixels > metrics.maxScrollExtent &&
            _settledIndex < _maxIndex) {
          final over = metrics.pixels - metrics.maxScrollExtent;
          if (!_isNestedOverscrolling) {
            if (_nestedStartedAtBottom || over.abs() >= midScrollDeadzonePx) {
              final initialDelta = _nestedStartedAtBottom
                  ? over
                  : math.max(0.0, over - midScrollDeadzonePx);
              _beginNestedOverscroll(
                dir: 1,
                currentGlobalY: currentGlobalY,
                initialDeltaPx: initialDelta,
                span: span,
              );
            }
          } else if (_nestedDirection > 0) {
            _updateNestedOverscrollGlobal(currentGlobalY, span);
          }
          return false;
        }
      }

      // 若用户拉出下一页后不松手又反向滚回本页内容区，平滑退回并解除接力。
      if (_isNestedOverscrolling) {
        final returnedInside =
            (_nestedDirection > 0 &&
                metrics.pixels < metrics.maxScrollExtent - 2.0) ||
            (_nestedDirection < 0 &&
                metrics.pixels > metrics.minScrollExtent + 2.0);
        if (returnedInside) {
          _isNestedOverscrolling = false;
          _nestedDeadzonePx = 0.0;
          _nestedDirection = 0;
          _nestedVelocityPxPerSec = 0.0;
          setState(() {
            _pos = _nestedStartPos;
          });
        }
      } else {
        if (metrics.pixels > metrics.minScrollExtent + 6.0) {
          _nestedStartedAtTop = false;
        }
        if (metrics.pixels < metrics.maxScrollExtent - 6.0) {
          _nestedStartedAtBottom = false;
        }
        _nestedDeadzonePx = 0.0;
      }
      return false;
    }

    if (notification is ScrollEndNotification) {
      _finishNestedOverscroll();
    }
    return false;
  }

  void _finishNestedOverscroll() {
    if (!_isNestedOverscrolling) {
      _nestedDeadzonePx = 0.0;
      _nestedStartedAtTop = false;
      _nestedStartedAtBottom = false;
      _nestedDirection = 0;
      _nestedVelocityPxPerSec = 0.0;
      return;
    }
    final delta = _pos - _nestedStartPos;
    final vel = _nestedVelocityPxPerSec;
    final baseIdx = _nestedSlideIndex;
    int nextTarget = baseIdx;
    if ((delta > 0.14 || (delta > 0.05 && vel > 420)) && baseIdx < _maxIndex) {
      nextTarget = baseIdx + 1;
    } else if ((delta < -0.14 || (delta < -0.05 && vel < -420)) &&
        baseIdx > 0) {
      nextTarget = baseIdx - 1;
    }
    final carryVelocity = (vel / 600).clamp(-6.0, 6.0);
    _resetNestedScrollState();
    setState(() {
      _target = nextTarget.clamp(0, _maxIndex);
      if (nextTarget != baseIdx) {
        _velocity = carryVelocity;
      }
    });
  }

  bool _summaryCanScrollInDirection(double deltaY) {
    if (_settledIndex != _maxIndex || !widget.summaryScrollController.hasClients) {
      return false;
    }
    final position = widget.summaryScrollController.position;
    if (deltaY > 0) {
      // 向下滚动查看长卷底部内容
      return position.pixels < position.maxScrollExtent - 2;
    } else if (deltaY < 0) {
      // 向上滚动回到长卷顶部
      return position.pixels > position.minScrollExtent + 2;
    }
    return false;
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (!widget.interactionEnabled || event is! PointerScrollEvent) {
      return;
    }
    final dx = event.scrollDelta.dx;
    final dy = event.scrollDelta.dy;
    if (_settledIndex == _maxIndex && _summaryCanScrollInDirection(dy)) {
      return;
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    // 若非末页刚通过内层滚动消费过滚轮，短暂礼让避免错乱连跳。
    if (!widget.layout.isHorizontalNav &&
        dy.abs() >= dx.abs() &&
        nowMs - _lastInnerScrollMs < 220) {
      return;
    }
    final primary = dx.abs() > dy.abs() ? dx : dy;
    if (nowMs - _lastWheelMs < 380 || primary.abs() < 12) {
      return;
    }
    _lastWheelMs = nowMs;
    _snapTo(_target + (primary > 0 ? 1 : -1));
  }

  KeyEventResult _handleKeyEvent(FocusNode _, KeyEvent event) {
    if (!widget.interactionEnabled || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.space) {
      if (_settledIndex == _maxIndex && key == LogicalKeyboardKey.arrowDown) {
        return KeyEventResult.ignored;
      }
      _snapTo(_target + 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowUp) {
      if (_settledIndex == _maxIndex &&
          key == LogicalKeyboardKey.arrowUp &&
          _summaryCanScrollInDirection(-1)) {
        return KeyEventResult.ignored;
      }
      _snapTo(_target - 1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _onDragStart(DragStartDetails details) {
    if (!widget.interactionEnabled || _isNestedOverscrolling) {
      return;
    }
    _isDragging = true;
    _dragStartPos = _pos;
    _dragDeltaPx = 0.0;
    _velocity = 0.0;
  }

  void _onDragUpdate(DragUpdateDetails details, Size viewportSize) {
    if (!_isDragging || !widget.interactionEnabled || _isNestedOverscrolling) {
      return;
    }
    final horiz = widget.layout.isHorizontalNav;
    final delta = horiz ? details.delta.dx : details.delta.dy;
    // 第 9 页竖向滑页时若内部列表还没滚到顶部，不抢手势。
    if (!horiz && _settledIndex == _maxIndex && _summaryCanScrollInDirection(-delta)) {
      _isDragging = false;
      return;
    }
    _dragDeltaPx += delta;
    final span = math.max(180.0, (horiz ? viewportSize.width : viewportSize.height) * 0.62);
    setState(() {
      _pos = _rubberband(_dragStartPos - (_dragDeltaPx / span));
    });
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_isDragging || _isNestedOverscrolling) {
      _isDragging = false;
      return;
    }
    _isDragging = false;
    final horiz = widget.layout.isHorizontalNav;
    final primaryVel = horiz
        ? details.velocity.pixelsPerSecond.dx
        : details.velocity.pixelsPerSecond.dy;
    final baseIdx = _dragStartPos.round();
    final delta = _pos - _dragStartPos;

    int nextTarget = _pos.round();
    if (primaryVel < -320 || delta > 0.20) {
      nextTarget = math.min(_maxIndex, baseIdx + 1);
    } else if (primaryVel > 320 || delta < -0.20) {
      nextTarget = math.max(0, baseIdx - 1);
    }
    setState(() {
      _target = nextTarget.clamp(0, _maxIndex);
      _velocity = (-primaryVel / 600).clamp(-6.0, 6.0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final horiz = layout.isHorizontalNav;

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Listener(
        onPointerSignal: _handlePointerSignal,
        onPointerDown: (event) {
          _activePointerId ??= event.pointer;
        },
        onPointerUp: (event) {
          if (_activePointerId == null || _activePointerId == event.pointer) {
            _activePointerId = null;
            _finishNestedOverscroll();
          }
        },
        onPointerCancel: (event) {
          if (_activePointerId == null || _activePointerId == event.pointer) {
            _activePointerId = null;
            _finishNestedOverscroll();
          }
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            _ensureParticles(size);

            Widget viewport = Stack(
              fit: StackFit.expand,
              children: [
                // 独立 RepaintBoundary 隔离方向 A 暗房顶部边缘氛围晕染与轻量静态胶片微粒
                IgnorePointer(
                  key: const ValueKey<String>('ambient-stage'),
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _AmbientStagePainter(
                        posProvider: () => _pos,
                        orbs: _slideOrbs,
                        particles: _particles,
                        palette: widget.palette,
                        ambientTintOverride: widget.ambientTintOverride,
                        repaint: _particleNotifier,
                      ),
                    ),
                  ),
                ),

                // 3D 翻页内容层（严格裁剪已离场页，静止时仅渲染当前 1 页，避免背景重影）
                ..._buildTransformedSlides(size, horiz),

                // 章节拖拽指示条（横屏底部居中横向条 / 竖屏右侧安全区内竖向条）
                _buildScrubRail(layout, horiz),
              ],
            );

            // 挂接单轴手势（竖屏末页监听顶部下拽回第 8 页，不抢内部正常滚动）
            if (horiz) {
              viewport = GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: _onDragStart,
                onHorizontalDragUpdate: (d) => _onDragUpdate(d, size),
                onHorizontalDragEnd: _onDragEnd,
                child: viewport,
              );
            } else {
              viewport = NotificationListener<ScrollNotification>(
                onNotification: (n) =>
                    _handleNestedVerticalScrollNotification(n, size),
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onVerticalDragStart:
                      _settledIndex == _maxIndex ? null : _onDragStart,
                  onVerticalDragUpdate: _settledIndex == _maxIndex
                      ? null
                      : (d) => _onDragUpdate(d, size),
                  onVerticalDragEnd:
                      _settledIndex == _maxIndex ? null : _onDragEnd,
                  child: viewport,
                ),
              );
            }

            return viewport;
          },
        ),
      ),
    );
  }

  List<Widget> _buildTransformedSlides(Size size, bool horiz) {
    final entries = <({int index, double zOrder, Widget widget})>[];

    for (var i = 0; i < widget.slides.length; i++) {
      final offset = i - _pos;
      final abs = offset.abs();
      if (abs >= 0.995) {
        continue;
      }

      final interactive =
          (abs < 0.25 || (_isNestedOverscrolling && i == _nestedSlideIndex)) &&
              widget.interactionEnabled;
      final built = _applyMotionTransform(
        index: i,
        child: widget.slides[i],
        offset: offset,
        abs: abs,
        size: size,
        horiz: horiz,
        interactive: interactive,
      );
      final zOrder = switch (widget.motionStyle) {
        AnnualReportMotionStyle.flip => abs < 0.5 ? 25.0 - abs : 10.0 - abs,
        _ => offset < 0 ? 10.0 + i : 20.0 + i,
      };
      entries.add((index: i, zOrder: zOrder, widget: built));
    }

    entries.sort((a, b) => a.zOrder.compareTo(b.zOrder));
    return entries.map((e) => e.widget).toList(growable: false);
  }

  Widget _applyMotionTransform({
    required int index,
    required Widget child,
    required double offset,
    required double abs,
    required Size size,
    required bool horiz,
    required bool interactive,
  }) {
    final palette = widget.palette;
    final motion = widget.motionStyle;
    final w = math.max(1.0, size.width);
    final h = math.max(1.0, size.height);

    Matrix4 matrix = Matrix4.identity()..setEntry(3, 2, 0.00075);
    double opacity = 1.0;
    double glareOpacity = 0.0;
    double sheetBgOpacity = 0.0;
    double borderRadius = 0.0;
    Rect? clipRect;

    if (motion == AnnualReportMotionStyle.deck) {
      if (offset < 0) {
        final prog = math.min(1.0, -offset);
        final scale = 1.0 - prog * (horiz ? 0.11 : 0.13);
        if (horiz) {
          matrix.translateByDouble(-prog * w * 0.14, 0.0, 0.0, 1.0);
          matrix.rotateY(prog * 0.11);
        } else {
          matrix.translateByDouble(0.0, -prog * h * 0.14, 0.0, 1.0);
          matrix.rotateX(prog * 0.12);
        }
        matrix.scaleByDouble(scale, scale, 1.0, 1.0);
        opacity = (1.0 - prog * 1.35).clamp(0.0, 1.0);
        borderRadius = prog * 22;
      } else {
        final prog = math.min(1.0, offset);
        final scale = 1.0 - prog * 0.025;
        if (horiz) {
          matrix.translateByDouble(prog * w, 0.0, 0.0, 1.0);
        } else {
          matrix.translateByDouble(0.0, prog * h, 0.0, 1.0);
        }
        matrix.scaleByDouble(scale, scale, 1.0, 1.0);
        opacity = math.max(0.0, 1.0 - math.max(0.0, prog - 0.85) * 6.0);
        borderRadius = prog * 28;
        sheetBgOpacity = (prog / 0.14).clamp(0.0, 1.0);
      }
    } else if (motion == AnnualReportMotionStyle.flip) {
      final clamped = offset.clamp(-1.0, 1.0);
      if (horiz) {
        matrix.translateByDouble(clamped * w * 0.32, 0.0, 0.0, 1.0);
        matrix.rotateY(-clamped * 1.24);
      } else {
        matrix.translateByDouble(0.0, clamped * h * 0.34, 0.0, 1.0);
        matrix.rotateX(-clamped * 1.28);
      }
      opacity = (1.0 - abs * 2.0).clamp(0.0, 1.0);
      glareOpacity = math.min(0.55, abs * 0.68);
      sheetBgOpacity = (abs / 0.15).clamp(0.0, 1.0);
    } else {
      // curtain 幕帘视差
      if (offset < 0) {
        final prog = math.min(1.0, -offset);
        final scale = 1.0 - prog * 0.065;
        if (horiz) {
          matrix.translateByDouble(-prog * w * 0.24, 0.0, 0.0, 1.0);
        } else {
          matrix.translateByDouble(0.0, -prog * h * 0.28, 0.0, 1.0);
        }
        matrix.scaleByDouble(scale, scale, 1.0, 1.0);
        opacity = (1.0 - prog * 1.35).clamp(0.0, 1.0);
      } else {
        final prog = math.min(1.0, offset);
        if (horiz) {
          matrix.translateByDouble(prog * w * 0.12, 0.0, 0.0, 1.0);
          clipRect = Rect.fromLTWH(prog * w, 0, w * (1 - prog), h);
        } else {
          matrix.translateByDouble(0.0, prog * h * 0.14, 0.0, 1.0);
          clipRect = Rect.fromLTWH(0, prog * h, w, h * (1 - prog));
        }
        borderRadius = prog * 36;
        sheetBgOpacity = (prog / 0.14).clamp(0.0, 1.0);
      }
    }

    // 固定 3 槽带 Key 的 Stack + 恒定树深 ClipRRect + 外层 ValueKey<int>(index)：
    // 确保无论 _pos 过渡中 zOrder 重排、sheetBgOpacity/glareOpacity 显隐，还是
    // borderRadius 越过 0.5 / clipRect 生效，正在拖拽的页面 Element 与内部
    // SingleChildScrollView 都 100% 保留同一实例，绝不中途卸载掐断手势。
    final Widget content = Stack(
      fit: StackFit.expand,
      children: [
        KeyedSubtree(
          key: const ValueKey<String>('sheet-bg'),
          child: sheetBgOpacity > 0
              ? IgnorePointer(
                  child: Opacity(
                    opacity: sheetBgOpacity,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [palette.bgCard, palette.bg],
                        ),
                        border: Border(
                          top: BorderSide(color: palette.edgeLight),
                        ),
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        KeyedSubtree(
          key: const ValueKey<String>('slide-body'),
          child: child,
        ),
        KeyedSubtree(
          key: const ValueKey<String>('glare'),
          child: glareOpacity > 0
              ? IgnorePointer(
                  child: Opacity(
                    opacity: glareOpacity,
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0x38FFFFFF),
                            Color(0x08FFFFFF),
                            Color(0x73000000),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );

    return Positioned.fill(
      key: ValueKey<int>(index),
      child: IgnorePointer(
        ignoring: !interactive,
        child: Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform(
            alignment: Alignment.center,
            transform: matrix,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(borderRadius),
              clipper: clipRect != null
                  ? _RectClipper(clipRect, borderRadius)
                  : null,
              clipBehavior: (clipRect != null || borderRadius > 0.5)
                  ? Clip.antiAlias
                  : Clip.none,
              child: content,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScrubRail(AnnualReportLayoutSpec layout, bool horiz) {
    final palette = widget.palette;
    final nearest = _pos.round().clamp(0, _maxIndex);
    final count = widget.slides.length;

    Widget buildDots() {
      final dots = List<Widget>.generate(count, (i) {
        final active = i == nearest;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _snapTo(i),
          child: Padding(
            padding: const EdgeInsets.all(2.5),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: horiz ? (active ? 18 : 5) : 5,
              height: horiz ? 5 : (active ? 17 : 5),
              decoration: BoxDecoration(
                color: active
                    ? palette.accent
                    : palette.text3.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
        );
      });

      final railBody = Container(
        padding: horiz
            ? const EdgeInsets.symmetric(horizontal: 9, vertical: 4)
            : const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        decoration: BoxDecoration(
          color: palette.glass.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: palette.hairline),
        ),
        child: horiz
            ? Row(mainAxisSize: MainAxisSize.min, children: dots)
            : Column(mainAxisSize: MainAxisSize.min, children: dots),
      );

      return LayoutBuilder(
        builder: (ctx, _) {
          return GestureDetector(
            onPanStart: (_) => _isScrubbing = true,
            onPanUpdate: (details) {
              final box = ctx.findRenderObject() as RenderBox?;
              if (box == null || !box.hasSize) {
                return;
              }
              final local = box.globalToLocal(details.globalPosition);
              final frac = horiz
                  ? (local.dx / math.max(1.0, box.size.width))
                  : (local.dy / math.max(1.0, box.size.height));
              setState(() {
                _pos = frac.clamp(0.0, 1.0) * _maxIndex;
                _target = _pos.round().clamp(0, _maxIndex);
              });
            },
            onPanEnd: (_) {
              _isScrubbing = false;
              _snapTo(_pos.round());
            },
            child: railBody,
          );
        },
      );
    }

    if (horiz) {
      return Positioned(
        key: const ValueKey<String>('scrub-rail'),
        left: layout.safePadding.left,
        right: layout.safePadding.right,
        bottom: layout.safePadding.bottom + 10,
        child: Center(child: buildDots()),
      );
    }

    // 竖屏 / Duo 外屏 / 桌面半折：贴右侧安全区内侧（桌面半折放到上半屏偏中，绝不压水平折痕）
    final rightEdge = layout.safePadding.right + 6;
    if (layout.isTabletop) {
      return Positioned(
        key: const ValueKey<String>('scrub-rail'),
        right: rightEdge,
        top: layout.safePadding.top + layout.topPaneHeight * 0.25,
        child: buildDots(),
      );
    }
    return Positioned(
      key: const ValueKey<String>('scrub-rail'),
      right: rightEdge,
      top: 0,
      bottom: 0,
      child: Center(child: buildDots()),
    );
  }
}

class _RectClipper extends CustomClipper<RRect> {
  const _RectClipper(this.rect, this.radius);

  final Rect rect;
  final double radius;

  @override
  RRect getClip(Size size) =>
      RRect.fromRectAndRadius(rect, Radius.circular(radius));

  @override
  bool shouldReclip(covariant _RectClipper oldClipper) =>
      oldClipper.rect != rect || oldClipper.radius != radius;
}

class _AmbientStagePainter extends CustomPainter {
  const _AmbientStagePainter({
    required this.posProvider,
    required this.orbs,
    required this.particles,
    required this.palette,
    this.ambientTintOverride,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final double Function() posProvider;
  final List<List<double>> orbs;
  final List<_AmbientParticle> particles;
  final AnnualReportPalette palette;
  final Color? ambientTintOverride;

  @override
  void paint(Canvas canvas, Size size) {
    final pos = posProvider();
    final lo = pos.floor().clamp(0, orbs.length - 1);
    final hi = pos.ceil().clamp(0, orbs.length - 1);
    final frac = (pos - lo).clamp(0.0, 1.0);
    final a = orbs[lo];
    final b = orbs[hi];

    // 方向 A · 暗房特刊低饱和顶部边缘氛围晕染（不糊文字、告别廉价紫光球）
    final topColor = (!palette.isLight && ambientTintOverride != null)
        ? ambientTintOverride!.withValues(alpha: 0.20)
        : palette.orbA;
    final topCenter = Offset(
      size.width * (0.78 + (a[0] + (b[0] - a[0]) * frac - 0.5) * 0.14),
      size.height * 0.08,
    );
    final topRadius = size.shortestSide * 0.72;
    canvas.drawCircle(
      topCenter,
      topRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [topColor, topColor.withValues(alpha: 0.0)],
        ).createShader(Rect.fromCircle(center: topCenter, radius: topRadius)),
    );

    final bottomCenter = Offset(size.width * 0.14, size.height * 0.92);
    final bottomRadius = size.shortestSide * 0.62;
    canvas.drawCircle(
      bottomCenter,
      bottomRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [palette.orbB, palette.orbB.withValues(alpha: 0.0)],
        ).createShader(
          Rect.fromCircle(center: bottomCenter, radius: bottomRadius),
        ),
    );

    // 极克制静态胶片微粒纹路（固定随机种子，零每帧重算抖动）
    if (palette.grainOpacity > 0) {
      final grainColor = (palette.isLight
              ? const Color(0xFF171412)
              : const Color(0xFFFAF6F2))
          .withValues(alpha: palette.grainOpacity * 0.75);
      final grainPaint = Paint()..color = grainColor;
      final grainRng = math.Random(1987);
      const grainCount = 72;
      for (var i = 0; i < grainCount; i++) {
        final gx = grainRng.nextDouble() * size.width;
        final gy = grainRng.nextDouble() * size.height;
        final gr = 0.55 + grainRng.nextDouble() * 0.65;
        canvas.drawCircle(Offset(gx, gy), gr, grainPaint);
      }
    }

    // 柔和漂浮微光尘（仅在低存在感下保留呼吸感）
    for (final p in particles) {
      canvas.drawCircle(
        Offset(p.x, p.y),
        p.r * 0.75,
        Paint()
          ..color = palette.particleColor.withValues(alpha: p.alpha * 0.42),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AmbientStagePainter oldDelegate) =>
      oldDelegate.palette != palette ||
      oldDelegate.ambientTintOverride != ambientTintOverride ||
      oldDelegate.particles != particles;
}
