import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:eros_fe/utils/liquid_glass.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import 'reader_translate_bridge.dart';
import 'reader_translate_menu.dart';
import 'translate_shaders.dart';

/// Visual chrome of [ReaderTranslateButton] matching its parent slider row so
/// we never nest a glass container inside another panel.
enum TranslateButtonChromeStyle {
  /// iOS / iPhone Duo: standalone circular Liquid Glass surface beside the
  /// glass slider capsule (`LiquidGlassSurface(enabled: true, useNativeGlass: false)`).
  nativeGlassCircle,

  /// Android card slider & desktop scrubber: no backing plate; OFF shows only
  /// the icon matching slider digits, ON shows the nebula liquid circle itself.
  bare,
}

/// Unified reader image-translation entry button shared by all three slider
/// rows (`ReaderDock`, `ReaderGlassBottomBar`, and `ReaderDesktopBottomBar`).
class ReaderTranslateButton extends StatefulWidget {
  const ReaderTranslateButton({
    super.key,
    required this.bridge,
    required this.size,
    this.hitTargetSize,
    required this.style,
    required this.menuDirection,
  });

  final ReaderTranslateBridge bridge;

  /// Visual circle diameter (44 on mobile/iOS/Duo, 32 on desktop glass).
  final double size;

  /// Hit target minimum dimension (44 on desktop glass where [size] is 32).
  final double? hitTargetSize;
  final TranslateButtonChromeStyle style;
  final TranslateMenuDirection menuDirection;

  @override
  State<ReaderTranslateButton> createState() => _ReaderTranslateButtonState();
}

class _ReaderTranslateButtonState extends State<ReaderTranslateButton>
    with TickerProviderStateMixin {
  static const Duration _kLongPressDuration = Duration(milliseconds: 450);
  static const double _kCancelSlopPx = 10.0;

  late final AnimationController _popController;
  late final AnimationController _pressController;
  late final AnimationController _liquidDriver;

  final MenuController _cupertinoMenuController = MenuController();
  final FocusNode _focusNode = FocusNode(debugLabel: 'ReaderTranslateButton');

  ReaderTranslateOverlayMenuHandle? _overlayMenu;
  OverlayEntry? _coachEntry;

  double _liquidLevel = 0.0;
  double _liquidTarget = 0.0;
  double _waveTimeSec = 0.0;
  Duration? _lastLiquidElapsed;
  Offset? _pointerDownPos;
  bool _pointerMovedTooFar = false;
  bool _longPressTriggered = false;
  bool _disposed = false;

  ReaderTranslateBridge get _bridge => widget.bridge;
  bool get _isIOS => PlatformCapabilities.hostPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    _popController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _pressController = AnimationController(
      vsync: this,
      duration: _kLongPressDuration,
    );
    _liquidDriver = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    )..addListener(_stepLiquid);

    _bridge.controller.snapshot.addListener(_onBridgeSnapshot);
    _bridge.coachMarkVisible.addListener(_onCoachVisibilityChanged);
    _syncLiquidTarget(immediate: true);
    unawaited(TranslateShaders.ensureLiquid());
  }

  @override
  void didUpdateWidget(ReaderTranslateButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bridge != widget.bridge) {
      oldWidget.bridge.controller.snapshot.removeListener(_onBridgeSnapshot);
      oldWidget.bridge.coachMarkVisible.removeListener(
        _onCoachVisibilityChanged,
      );
      _bridge.controller.snapshot.addListener(_onBridgeSnapshot);
      _bridge.coachMarkVisible.addListener(_onCoachVisibilityChanged);
      _syncLiquidTarget(immediate: true);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _bridge.controller.snapshot.removeListener(_onBridgeSnapshot);
    _bridge.coachMarkVisible.removeListener(_onCoachVisibilityChanged);
    _overlayMenu?.close();
    _removeCoachOverlay();
    _popController.dispose();
    _pressController.dispose();
    _liquidDriver.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onBridgeSnapshot() {
    if (!_bridge.snapshot.available) {
      _overlayMenu?.close();
      _removeCoachOverlay();
    }
    _syncLiquidTarget(immediate: false);
  }

  void _syncLiquidTarget({required bool immediate}) {
    final snap = _bridge.snapshot;
    final busy = snap.enabled && (snap.busy || snap.currentProgress < 0.999);
    final nextTarget = snap.enabled
        ? (busy ? math.max(0.14, snap.currentProgress * 0.92) : 1.12)
        : 0.0;
    _liquidTarget = nextTarget;
    if (immediate) {
      _liquidLevel = nextTarget;
      _lastLiquidElapsed = null;
      if (busy) {
        _ensureLiquidTicking();
      } else {
        _liquidDriver.stop();
      }
      return;
    }
    if (busy || (_liquidLevel - _liquidTarget).abs() > 0.005) {
      _ensureLiquidTicking();
    }
  }

  void _ensureLiquidTicking() {
    if (!_liquidDriver.isAnimating && !_disposed) {
      _lastLiquidElapsed = null;
      _liquidDriver.repeat();
    }
  }

  void _stepLiquid() {
    final elapsed = _liquidDriver.lastElapsedDuration ?? Duration.zero;
    final dt = _lastLiquidElapsed == null
        ? 1 / 60
        : ((elapsed - _lastLiquidElapsed!).inMicroseconds / 1e6).clamp(
            0.0,
            0.05,
          );
    _lastLiquidElapsed = elapsed;
    _waveTimeSec += dt;

    final diff = _liquidTarget - _liquidLevel;
    if (_liquidTarget <= 0.001) {
      // Closing drain completes within ~240ms.
      final drainStep = dt / 0.24;
      _liquidLevel = math.max(0.0, _liquidLevel - drainStep * 1.12);
    } else {
      final rate = diff > 0 ? 3.2 : 7.0;
      _liquidLevel += diff * math.min(1.0, dt * rate);
    }

    final snap = _bridge.snapshot;
    final busy = snap.enabled && (snap.busy || snap.currentProgress < 0.999);
    final settled = (_liquidTarget - _liquidLevel).abs() <= 0.004;
    if (settled) {
      _liquidLevel = _liquidTarget;
    }
    // Stop frame ticks once settled (OFF or fully translated) to avoid idle burn.
    if (!busy && settled) {
      _liquidDriver.stop();
      _lastLiquidElapsed = null;
    }
  }

  void _onCoachVisibilityChanged() {
    if (!mounted) {
      return;
    }
    if (_bridge.coachMarkVisible.value) {
      _showCoachOverlay();
    } else {
      _removeCoachOverlay();
    }
  }

  void _showCoachOverlay() {
    if (_coachEntry != null || !mounted) {
      return;
    }
    final rect = _globalRect();
    if (rect == null) {
      return;
    }
    _coachEntry = OverlayEntry(
      builder: (overlayContext) {
        final l10n = L10n.of(overlayContext);
        final screen = MediaQuery.sizeOf(overlayContext);
        const double maxWidth = 240;
        final double left = (rect.right - maxWidth).clamp(
          12.0,
          math.max(12.0, screen.width - maxWidth - 12),
        );
        final double bottom = (screen.height - rect.top + 12).clamp(
          12.0,
          math.max(12.0, screen.height - 80),
        );
        return Positioned(
          left: left,
          bottom: bottom,
          width: maxWidth,
          child: IgnorePointer(
            child: DecoratedBox(
              key: const ValueKey<String>('reader-translate-coach-mark'),
              decoration: BoxDecoration(
                color: const Color(0xEB1E222B),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x3D69B4FF), width: 0.75),
                boxShadow: const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 18,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      l10n.img_tr_coach_title,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: CupertinoColors.white,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.img_tr_coach_subtitle,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w400,
                        color: Color(0xB3FFFFFF),
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    Overlay.of(context, rootOverlay: true).insert(_coachEntry!);
  }

  void _removeCoachOverlay() {
    _coachEntry?.remove();
    _coachEntry = null;
  }

  Rect? _globalRect() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      return null;
    }
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _triggerToggle() {
    unawaited(HapticFeedback.lightImpact());
    _popController.forward(from: 0);
    unawaited(_bridge.controller.toggle());
  }

  Future<void> _openMenu({required bool fromLongPress}) async {
    _bridge.hideCoachMark(discovered: true);
    if (fromLongPress) {
      unawaited(HapticFeedback.mediumImpact());
    }
    final rect = _globalRect();
    if (rect == null || !mounted) {
      return;
    }

    if (_isIOS) {
      final shown = await showNativeReaderTranslateMenu(
        context: context,
        anchorRect: rect,
        bridge: _bridge,
      );
      if (!shown && mounted) {
        _cupertinoMenuController.open();
      }
      return;
    }

    _overlayMenu?.close();
    final handle = ReaderTranslateOverlayMenuHandle(
      bridge: _bridge,
      anchorRect: rect,
      direction: widget.menuDirection,
      onDismissed: () {
        if (!_disposed) {
          _overlayMenu = null;
        }
      },
    );
    _overlayMenu = handle;
    handle.show(context);
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (event.buttons == kSecondaryMouseButton) {
      return;
    }
    _pointerDownPos = event.position;
    _pointerMovedTooFar = false;
    _longPressTriggered = false;
    _pressController.forward(from: 0);
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (_longPressTriggered) {
      return;
    }
    final down = _pointerDownPos;
    if (down != null &&
        !_pointerMovedTooFar &&
        (event.position - down).distance > _kCancelSlopPx) {
      _pointerMovedTooFar = true;
      _pressController.reset();
    }
  }

  void _handlePointerUpOrCancel() {
    _pointerDownPos = null;
    if (!_longPressTriggered) {
      _pressController.reset();
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    // Intercept Space / Enter ONLY while this button has focus so it never
    // leaks to ViewKeyboardListener's toolbar toggle.
    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.enter) {
      _triggerToggle();
      return KeyEventResult.handled;
    }
    final shift = HardwareKeyboard.instance.isShiftPressed;
    if (key == LogicalKeyboardKey.contextMenu ||
        (shift && key == LogicalKeyboardKey.f10)) {
      unawaited(_openMenu(fromLongPress: false));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final double hitDimension = math.max(
      widget.size,
      widget.hitTargetSize ?? widget.size,
    );

    return ValueListenableBuilder<ReaderTranslateSnapshot>(
      valueListenable: _bridge.controller.snapshot,
      builder: (context, snap, _) {
        final percent = (snap.currentProgress * 100).round().clamp(0, 100);
        final semanticValue = !snap.enabled
            ? l10n.img_tr_semantic_off
            : snap.busy && percent < 100
            ? l10n.img_tr_semantic_on_progress(percent)
            : l10n.img_tr_semantic_on;
        final currentSer = snap.currentSers.isNotEmpty
            ? snap.currentSers.first
            : 1;

        Widget buttonVisual = ValueListenableBuilder<bool>(
          valueListenable: _bridge.confirmCheckmark,
          builder: (context, showCheck, _) {
            return AnimatedBuilder(
              animation: Listenable.merge(<Listenable>[
                _popController,
                _pressController,
                _liquidDriver,
              ]),
              builder: (context, _) {
                final popScale = _popController.isAnimating
                    ? 1.0 + 0.22 * math.sin(_popController.value * math.pi)
                    : 1.0;
                final pressScale =
                    _pressController.isAnimating || _pressController.value > 0
                    ? ui.lerpDouble(1.0, 0.94, _pressController.value)!
                    : 1.0;
                final scale = popScale * pressScale;

                Widget circle = SizedBox.square(
                  dimension: widget.size,
                  child: Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      // Nebula liquid fill clipped to a circle.
                      if (_liquidLevel > 0.005)
                        Positioned.fill(
                          child: ClipOval(
                            child: CustomPaint(
                              painter: _TranslateLiquidPainter(
                                level: _liquidLevel,
                                timeSec: _waveTimeSec,
                                ampScale: _liquidLevel > 1.02 ? 0.35 : 1.0,
                              ),
                            ),
                          ),
                        ),
                      // Foreground glyph: `✓` for 1.5s right after enable,
                      // otherwise crisp 「文A」 icon.
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: showCheck
                            ? Icon(
                                CupertinoIcons.checkmark_alt,
                                key: const ValueKey<String>('tr-icon-check'),
                                size: widget.size * 0.50,
                                color: CupertinoColors.white,
                              )
                            : CustomPaint(
                                key: const ValueKey<String>('tr-icon-glyph'),
                                size: Size.square(widget.size * 0.50),
                                painter: _TranslateGlyphPainter(
                                  color: snap.enabled
                                      ? CupertinoColors.white
                                      : const Color(0xFFF2F3F6),
                                ),
                              ),
                      ),
                      // Long-press 0–450ms circular blue progress ring.
                      if (_pressController.value > 0.02 && !_longPressTriggered)
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _LongPressRingPainter(
                              progress: _pressController.value,
                            ),
                          ),
                        ),
                    ],
                  ),
                );

                if (widget.style ==
                    TranslateButtonChromeStyle.nativeGlassCircle) {
                  circle = LiquidGlassSurface(
                    enabled: true,
                    useNativeGlass: false,
                    borderRadius: BorderRadius.circular(widget.size / 2),
                    child: circle,
                  );
                }

                return Transform.scale(scale: scale, child: circle);
              },
            );
          },
        );

        Widget interactive = Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _handlePointerDown,
          onPointerMove: _handlePointerMove,
          onPointerUp: (_) => _handlePointerUpOrCancel(),
          onPointerCancel: (_) => _handlePointerUpOrCancel(),
          child: RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            gestures: <Type, GestureRecognizerFactory>{
              TapGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                    () => TapGestureRecognizer(debugOwner: this),
                    (instance) {
                      instance.onTap = () {
                        if (_pointerMovedTooFar || _longPressTriggered) {
                          return;
                        }
                        _triggerToggle();
                      };
                    },
                  ),
              LongPressGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<
                    LongPressGestureRecognizer
                  >(
                    () => LongPressGestureRecognizer(
                      duration: _kLongPressDuration,
                      postAcceptSlopTolerance: null,
                      debugOwner: this,
                    ),
                    (instance) {
                      instance
                        ..onLongPressStart = (details) {
                          if (_pointerMovedTooFar) {
                            return;
                          }
                          _longPressTriggered = true;
                          _pressController.reset();
                          unawaited(_openMenu(fromLongPress: true));
                        }
                        ..onLongPressMoveUpdate = (details) {
                          if (!_isIOS) {
                            _overlayMenu?.updateSlidePosition(
                              details.globalPosition,
                            );
                          }
                        }
                        ..onLongPressEnd = (details) {
                          if (!_isIOS) {
                            _overlayMenu?.completeSlide();
                          }
                          _longPressTriggered = false;
                        }
                        ..onLongPressCancel = () {
                          _pressController.reset();
                          _longPressTriggered = false;
                        };
                    },
                  ),
            },
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onSecondaryTap: () {
                if (!_longPressTriggered) {
                  unawaited(_openMenu(fromLongPress: false));
                }
              },
              child: SizedBox.square(
                dimension: hitDimension,
                child: Center(child: buttonVisual),
              ),
            ),
          ),
        );

        if (_isIOS) {
          interactive = CupertinoMenuAnchor(
            controller: _cupertinoMenuController,
            menuChildren: buildCupertinoTranslateMenuChildren(
              context: context,
              bridge: _bridge,
            ),
            child: interactive,
          );
        }

        return Focus(
          focusNode: _focusNode,
          onKeyEvent: _handleKeyEvent,
          child: Semantics(
            key: const ValueKey<String>('reader-translate-button'),
            enabled: true,
            button: true,
            toggled: snap.enabled,
            label: l10n.img_tr_button_label,
            value: semanticValue,
            onTap: _triggerToggle,
            onLongPress: () => unawaited(_openMenu(fromLongPress: true)),
            customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
              CustomSemanticsAction(
                label: l10n.img_tr_action_switch_source,
              ): () =>
                  unawaited(_openMenu(fromLongPress: false)),
              CustomSemanticsAction(
                label: l10n.img_tr_action_retranslate_page,
              ): () =>
                  unawaited(_bridge.controller.retranslatePage(currentSer)),
              CustomSemanticsAction(label: l10n.img_tr_action_settings): () =>
                  unawaited(openImageTranslateSettings()),
            },
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: interactive,
            ),
          ),
        );
      },
    );
  }
}

class _TranslateLiquidPainter extends CustomPainter {
  _TranslateLiquidPainter({
    required this.level,
    required this.timeSec,
    required this.ampScale,
  });

  final double level;
  final double timeSec;
  final double ampScale;

  @override
  void paint(Canvas canvas, Size size) {
    if (level <= 0.005 || size.isEmpty) {
      return;
    }
    final program = TranslateShaders.liquidProgram;
    if (program != null) {
      final shader = program.fragmentShader()
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, timeSec)
        ..setFloat(3, level)
        ..setFloat(4, ampScale);
      canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
      return;
    }

    // Pure-Canvas fallback matching shaders/translate_liquid.frag visually.
    final w = size.width;
    final h = size.height;
    final base = h * (1.0 - level);
    final amp = h * 0.045 * ampScale;

    final wavePath = Path()..moveTo(0, h);
    for (double x = 0; x <= w; x += 2) {
      final px = (x / w) * 88.0;
      final y =
          base +
          math.sin(px * 0.16 + timeSec * 3.1) * amp +
          math.sin(px * 0.07 - timeSec * 2.2) * amp * 0.7;
      wavePath.lineTo(x, y);
    }
    wavePath
      ..lineTo(w, h)
      ..close();

    canvas.save();
    canvas.clipPath(wavePath);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), const <Color>[
          Color(0xFF2A63C9),
          Color(0xFF0A1A44),
        ]),
    );
    // Drifting blue-violet radial glows.
    final glows = <(Offset, double, Color)>[
      (
        Offset((0.30 + 0.20 * math.sin(timeSec * 0.7)) * w, 0.55 * h),
        0.55 * w,
        const Color(0x8C6EB4FF),
      ),
      (
        Offset(0.75 * w, (0.40 + 0.15 * math.cos(timeSec * 0.9)) * h),
        0.45 * w,
        const Color(0x59966EFF),
      ),
      (
        Offset((0.50 + 0.30 * math.cos(timeSec * 0.5)) * w, 0.85 * h),
        0.50 * w,
        const Color(0x732878FF),
      ),
    ];
    for (final (center, radius, color) in glows) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.radial(center, radius, <Color>[
            color,
            color.withValues(alpha: 0),
          ]),
      );
    }
    canvas.restore();

    // Wave crest highlight.
    final crestPath = Path();
    for (double x = 0; x <= w; x += 2) {
      final px = (x / w) * 88.0;
      final y =
          base +
          math.sin(px * 0.16 + timeSec * 3.1) * amp +
          math.sin(px * 0.07 - timeSec * 2.2) * amp * 0.7;
      if (x == 0) {
        crestPath.moveTo(x, y);
      } else {
        crestPath.lineTo(x, y);
      }
    }
    canvas.drawPath(
      crestPath,
      Paint()
        ..color = const Color(0xBFB9E1FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(_TranslateLiquidPainter oldDelegate) =>
      oldDelegate.level != level ||
      oldDelegate.timeSec != timeSec ||
      oldDelegate.ampScale != ampScale;
}

class _LongPressRingPainter extends CustomPainter {
  const _LongPressRingPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (math.min(size.width, size.height) / 2) - 1.5;
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * progress.clamp(0.0, 1.0),
      false,
      Paint()
        ..color = const Color(0xFF4E8CFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_LongPressRingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Crisp 「文A」 vector icon matching the prototype SVG.
class _TranslateGlyphPainter extends CustomPainter {
  const _TranslateGlyphPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 24.0;
    final sy = size.height / 24.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8 * math.min(sx, sy)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    Offset p(double x, double y) => Offset(x * sx, y * sy);

    // 「文」
    canvas.drawLine(p(3, 5), p(13, 5), paint);
    canvas.drawLine(p(8, 3), p(8, 5), paint);
    final leftStroke = Path()
      ..moveTo(5 * sx, 5 * sy)
      ..quadraticBezierTo(6.2 * sx, 8.8 * sy, 12 * sx, 12.5 * sy);
    canvas.drawPath(leftStroke, paint);
    final rightStroke = Path()
      ..moveTo(11 * sx, 5 * sy)
      ..quadraticBezierTo(10 * sx, 9.2 * sy, 4 * sx, 13.2 * sy);
    canvas.drawPath(rightStroke, paint);

    // 「A」
    final aPath = Path()
      ..moveTo(12.5 * sx, 21 * sy)
      ..lineTo(16.5 * sx, 11 * sy)
      ..lineTo(20.5 * sx, 21 * sy);
    canvas.drawPath(aPath, paint);
    canvas.drawLine(p(14, 17.5), p(19, 17.5), paint);
  }

  @override
  bool shouldRepaint(_TranslateGlyphPainter oldDelegate) =>
      oldDelegate.color != color;
}
