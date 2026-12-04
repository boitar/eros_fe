import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:eros_fe/translate/translate.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter/material.dart';

import 'reader_translate_bridge.dart';
import 'translate_shaders.dart';

const Color kTranslateAccentBlue = Color(0xFF2F6FE0);

/// Wraps an [ExtendedImage] builder so translation state updates and wipe
/// animations repaint the image canvas via `afterPaintImage` without rebuilding
/// the image provider or losing zoom/pan state.
class ReaderTranslatePaintHost extends StatefulWidget {
  const ReaderTranslatePaintHost({
    super.key,
    required this.ser,
    required this.bridge,
    required this.builder,
  });

  final int ser;
  final ReaderTranslateBridge? bridge;
  final Widget Function(BuildContext context, AfterPaintImage? afterPaintImage)
  builder;

  @override
  State<ReaderTranslatePaintHost> createState() =>
      _ReaderTranslatePaintHostState();
}

class _ReaderTranslatePaintHostState extends State<ReaderTranslatePaintHost> {
  @override
  void initState() {
    super.initState();
    widget.bridge?.ensurePageWatched(widget.ser);
  }

  @override
  void didUpdateWidget(ReaderTranslatePaintHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bridge != widget.bridge || oldWidget.ser != widget.ser) {
      widget.bridge?.ensurePageWatched(widget.ser);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bridge = widget.bridge;
    if (bridge == null) {
      return widget.builder(context, null);
    }
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        bridge.controller.snapshot,
        bridge.controller.page(widget.ser),
        bridge.repaintTick,
        bridge.peekOriginal,
      ]),
      builder: (context, _) {
        final state = bridge.controller.page(widget.ser).value;
        final snap = bridge.snapshot;
        final tick = bridge.repaintTick.value;
        final hasBubbles = bridge.bubblesToPaint(widget.ser).isNotEmpty;
        final hasShimmer = snap.enabled && state.detectedBoxes.isNotEmpty;
        if (!hasBubbles && !hasShimmer) {
          return widget.builder(context, null);
        }
        // Return a fresh closure per tick/revision so ExtendedRenderImage
        // sees a distinct callback identity and schedules markNeedsPaint().
        return widget.builder(context, (
          Canvas canvas,
          Rect rect,
          ui.Image image,
          Paint paint,
        ) {
          // Keep `tick` referenced so the closure stays unique per frame.
          TranslateLayerPainter.paintPage(
            canvas: canvas,
            destinationRect: rect,
            sourceImage: image,
            ser: widget.ser,
            bridge: bridge,
            frameToken: tick,
          );
        });
      },
    );
  }
}

/// Paints translated bubbles, inpainted patches, wipe reveal transitions,
/// waiting shimmers, and source-switch flowing borders directly inside
/// [ExtendedImage.afterPaintImage] so zoom & pan stay pixel-locked.
abstract final class TranslateLayerPainter {
  static String? resolveFontFamilyName(String settingFamily) {
    return switch (settingFamily) {
      'song' => 'Songti SC',
      'kai' => 'Kaiti SC',
      _ => null,
    };
  }

  static void paintPage({
    required Canvas canvas,
    required Rect destinationRect,
    required ui.Image sourceImage,
    required int ser,
    required ReaderTranslateBridge bridge,
    int frameToken = 0,
  }) {
    if (destinationRect.isEmpty || bridge.peekOriginal.value) {
      return;
    }

    final state = bridge.controller.page(ser).value;
    final snap = bridge.snapshot;
    final nowMs = bridge.nowMs;
    final bubbles = bridge.bubblesToPaint(ser);
    final fontFamily = resolveFontFamilyName(bridge.fontFamily);

    // 1. Waiting shimmer over detected boxes not yet translated.
    final isWaiting =
        snap.enabled &&
        (state.phase == PageTranslatePhase.detecting ||
            state.phase == PageTranslatePhase.recognizing ||
            state.phase == PageTranslatePhase.translating ||
            state.phase == PageTranslatePhase.rendering);
    if (isWaiting && state.detectedBoxes.isNotEmpty) {
      final phase = (nowMs % 1100) / 1100.0;
      for (final normBox in state.detectedBoxes) {
        final hasShown = bubbles.any(
          (b) =>
              b.textBox.overlaps(normBox) &&
              (bridge.animationFor(ser, b.bubbleId)?.progressAt(nowMs) ?? 1.0) >
                  0.05,
        );
        if (hasShown) {
          continue;
        }
        final r = _denormalize(normBox, destinationRect).inflate(4);
        final rrect = RRect.fromRectAndRadius(r, const Radius.circular(8));
        canvas.drawRRect(rrect, Paint()..color = const Color(0x145AAAFF));
        final topY = r.top + r.height * (phase * 1.6 - 0.6);
        final botY = r.top + r.height * (phase * 1.6 - 0.1);
        canvas.drawRRect(
          rrect,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(r.left, topY),
              Offset(r.left, botY),
              const <Color>[
                Color(0x005AAAFF),
                Color(0x525AAAFF),
                Color(0x005AAAFF),
              ],
              const <double>[0.0, 0.5, 1.0],
            ),
        );
      }
    }

    // 2. Render each bubble (instant for cache, animated wipe for fresh).
    for (final bubble in bubbles) {
      if (bridge.isBubbleShowingOriginal(ser, bubble.bubbleId)) {
        continue;
      }
      final anim = bridge.animationFor(ser, bubble.bubbleId);
      final p = anim?.progressAt(nowMs) ?? (snap.enabled ? 1.0 : 0.0);
      if (p <= 0.005) {
        continue;
      }
      final patch = bridge.cachedPatchImage(
        ser,
        bubble.bubbleId,
        patchFile: bubble.patchFile,
      );
      final isHiding = anim?.isHiding ?? false;
      final elapsedAfterEnd = anim == null
          ? ReaderTranslateBridge.accentFadeMs + 1
          : nowMs - (anim.startMs + anim.durationMs);

      if (!isHiding &&
          p >= 0.999 &&
          elapsedAfterEnd >= ReaderTranslateBridge.accentFadeMs) {
        _drawSettledBubble(
          canvas: canvas,
          destinationRect: destinationRect,
          ser: ser,
          bubble: bubble,
          patch: patch,
          fontFamily: fontFamily,
          bridge: bridge,
        );
      } else {
        _drawAnimatedBubble(
          canvas: canvas,
          destinationRect: destinationRect,
          sourceImage: sourceImage,
          bubble: bubble,
          under: anim?.under,
          patch: patch,
          progress: p,
          isHiding: isHiding,
          fontFamily: fontFamily,
          accentCool: anim == null
              ? 1.0
              : (elapsedAfterEnd / ReaderTranslateBridge.accentFadeMs).clamp(
                  0.0,
                  1.0,
                ),
        );
      }
    }

    // 3. Flowing luminous border on retained translations while switching source.
    if (bridge.isPageUpdatingExisting(ser)) {
      final phase = (nowMs % 900) / 900.0;
      for (final bubble in bubbles) {
        if (bridge.isBubbleShowingOriginal(ser, bubble.bubbleId)) {
          continue;
        }
        final rect = _denormalize(bubble.textBox, destinationRect).inflate(5);
        _drawFlowingDashedBorder(canvas, rect, phase);
      }
    }
  }

  static void _drawSettledBubble({
    required Canvas canvas,
    required Rect destinationRect,
    required int ser,
    required BubbleRender bubble,
    required ui.Image? patch,
    required String? fontFamily,
    required ReaderTranslateBridge bridge,
  }) {
    _drawPatch(canvas, destinationRect, bubble, patch, opacity: 1.0);
    final picture = bridge.getOrRecordGlyphPicture(
      ser: ser,
      bubble: bubble,
      destSize: destinationRect.size,
      fontFamily: fontFamily ?? 'system',
      record: () {
        final recorder = ui.PictureRecorder();
        final c = Canvas(recorder);
        _paintGlyphs(
          c,
          Offset.zero & destinationRect.size,
          bubble,
          fontFamily: fontFamily,
          colorOverride: null,
          opacity: 1.0,
        );
        return recorder.endRecording();
      },
    );
    canvas.save();
    canvas.translate(destinationRect.left, destinationRect.top);
    canvas.drawPicture(picture);
    canvas.restore();
  }

  static void _drawAnimatedBubble({
    required Canvas canvas,
    required Rect destinationRect,
    required ui.Image sourceImage,
    required BubbleRender bubble,
    required BubbleRender? under,
    required ui.Image? patch,
    required double progress,
    required bool isHiding,
    required String? fontFamily,
    required double accentCool,
  }) {
    if (isHiding) {
      _drawPatch(canvas, destinationRect, bubble, patch, opacity: progress);
      _paintGlyphs(
        canvas,
        destinationRect,
        bubble,
        fontFamily: fontFamily,
        colorOverride: null,
        opacity: progress,
      );
      return;
    }

    final boxRect = _denormalize(bubble.textBox, destinationRect);
    final padRect = boxRect.inflate(6);
    final blurP = (progress / 0.22).clamp(0.0, 1.0);
    final fp = _easeInOutCubic(((progress - 0.18) / 0.54).clamp(0.0, 1.0));
    final fy = ui.lerpDouble(padRect.top, padRect.bottom, fp)!;

    // Below wipe frontier: blurred original (or previous translated text when
    // switching source) + subtle white veil.
    if (fy < padRect.bottom) {
      final belowRect = Rect.fromLTRB(
        padRect.left,
        fy,
        padRect.right,
        padRect.bottom,
      );
      canvas.save();
      canvas.clipRect(belowRect);

      final wipeProgram = TranslateShaders.wipeProgram;
      if (under == null && wipeProgram != null && blurP > 0.01) {
        final shader = wipeProgram.fragmentShader()
          ..setFloat(0, destinationRect.width)
          ..setFloat(1, destinationRect.height)
          ..setFloat(
            2,
            ((fy - destinationRect.top) / destinationRect.height).clamp(
              0.0,
              1.0,
            ),
          )
          ..setFloat(3, blurP * 4.5)
          ..setFloat(4, 0.18 * blurP)
          ..setImageSampler(0, sourceImage);
        canvas.save();
        canvas.translate(destinationRect.left, destinationRect.top);
        canvas.drawRect(
          padRect.shift(-destinationRect.topLeft),
          Paint()..shader = shader,
        );
        canvas.restore();
      } else {
        if (under != null) {
          _drawPatch(canvas, destinationRect, under, patch, opacity: 1.0);
          final sigma = blurP * 3.5;
          if (sigma > 0.2) {
            canvas.saveLayer(
              belowRect,
              Paint()
                ..imageFilter = ui.ImageFilter.blur(
                  sigmaX: sigma,
                  sigmaY: sigma,
                ),
            );
          }
          _paintGlyphs(
            canvas,
            destinationRect,
            under,
            fontFamily: fontFamily,
            colorOverride: null,
            opacity: 1.0,
          );
          if (sigma > 0.2) {
            canvas.restore();
          }
        } else if (blurP > 0.01) {
          final sigma = blurP * 4.5;
          canvas.saveLayer(
            belowRect,
            Paint()
              ..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          );
          canvas.drawImageRect(
            sourceImage,
            Rect.fromLTWH(
              0,
              0,
              sourceImage.width.toDouble(),
              sourceImage.height.toDouble(),
            ),
            destinationRect,
            Paint(),
          );
          canvas.restore();
        }
        if (blurP > 0.01) {
          canvas.drawRect(
            boxRect,
            Paint()..color = Colors.white.withValues(alpha: 0.18 * blurP),
          );
        }
      }
      canvas.restore();
    }

    // Above wipe frontier: draw clean patch + reveal translated glyphs with
    // #2F6FE0 accent blue cooling to ink color.
    if (fp > 0) {
      final aboveRect = Rect.fromLTRB(
        padRect.left,
        padRect.top,
        padRect.right,
        fy,
      );
      canvas.save();
      canvas.clipRect(aboveRect);
      _drawPatch(canvas, destinationRect, bubble, patch, opacity: 1.0);
      canvas.restore();

      final inkColor = Color(bubble.inkArgb);
      final span = math.max(1.0, padRect.height);
      final maxX = bubble.glyphs.isEmpty
          ? 0.0
          : bubble.glyphs.map((g) => g.center.dx).reduce(math.max);

      for (final glyph in bubble.glyphs) {
        final gx =
            destinationRect.left + glyph.center.dx * destinationRect.width;
        final gy =
            destinationRect.top + glyph.center.dy * destinationRect.height;
        final fontSize = (glyph.fontSize * destinationRect.height).clamp(
          6.0,
          128.0,
        );
        final col =
            ((maxX - glyph.center.dx) *
                    destinationRect.width /
                    math.max(1.0, fontSize))
                .round();
        final reach = ((gy - padRect.top) / span) + col * 0.035;
        final t = ((fp - reach) / 0.10).clamp(0.0, 1.0);
        if (t <= 0) {
          continue;
        }
        final alpha = _easeInOutCubic(t);
        final cool =
            (((fp - reach - 0.05) / 0.45).clamp(0.0, 1.0) *
                    (((progress - 0.55) / 0.45) + 0.35).clamp(0.0, 1.0))
                .clamp(accentCool, 1.0);
        final color = Color.lerp(
          kTranslateAccentBlue,
          inkColor,
          cool,
        )!.withValues(alpha: alpha);
        _paintSingleGlyph(
          canvas,
          glyph,
          Offset(gx, gy),
          fontSize,
          color,
          fontFamily,
        );
      }
    }
  }

  static void _drawPatch(
    Canvas canvas,
    Rect destinationRect,
    BubbleRender bubble,
    ui.Image? patch, {
    required double opacity,
  }) {
    final normPatchRect = bubble.patchRect ?? bubble.textBox;
    final dest = _denormalize(normPatchRect, destinationRect);
    if (patch != null) {
      final paint = Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Colors.white.withValues(alpha: opacity);
      canvas.drawImageRect(
        patch,
        Rect.fromLTWH(0, 0, patch.width.toDouble(), patch.height.toDouble()),
        dest,
        paint,
      );
      return;
    }
    // Fallback clean bubble background fill when patch PNG is not yet decoded.
    canvas.drawRRect(
      RRect.fromRectAndRadius(dest.inflate(2), const Radius.circular(6)),
      Paint()..color = const Color(0xFFFCFCFD).withValues(alpha: opacity),
    );
  }

  static void _paintGlyphs(
    Canvas canvas,
    Rect destinationRect,
    BubbleRender bubble, {
    required String? fontFamily,
    required Color? colorOverride,
    required double opacity,
  }) {
    final color = (colorOverride ?? Color(bubble.inkArgb)).withValues(
      alpha: opacity,
    );
    if (bubble.glyphs.isEmpty && bubble.text.isNotEmpty) {
      // Fallback paragraph layout if a bubble provides text without glyphs.
      final box = _denormalize(bubble.textBox, destinationRect);
      final tp = TextPainter(
        text: TextSpan(
          text: bubble.text,
          style: TextStyle(
            color: color,
            fontSize: (box.height * 0.22).clamp(10.0, 24.0),
            fontFamily: fontFamily,
            height: 1.15,
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout(maxWidth: math.max(8, box.width));
      tp.paint(
        canvas,
        Offset(box.center.dx - tp.width / 2, box.center.dy - tp.height / 2),
      );
      return;
    }
    for (final glyph in bubble.glyphs) {
      final gx = destinationRect.left + glyph.center.dx * destinationRect.width;
      final gy = destinationRect.top + glyph.center.dy * destinationRect.height;
      final fontSize = (glyph.fontSize * destinationRect.height).clamp(
        6.0,
        128.0,
      );
      _paintSingleGlyph(
        canvas,
        glyph,
        Offset(gx, gy),
        fontSize,
        color,
        fontFamily,
      );
    }
  }

  static void _paintSingleGlyph(
    Canvas canvas,
    GlyphPlacement glyph,
    Offset center,
    double fontSize,
    Color color,
    String? fontFamily,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: glyph.char,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontFamily: fontFamily,
          fontWeight: FontWeight.w500,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    canvas.save();
    canvas.translate(center.dx, center.dy);
    if (glyph.rotate90) {
      canvas.rotate(math.pi / 2);
    }
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    canvas.restore();
  }

  static void _drawFlowingDashedBorder(Canvas canvas, Rect rect, double phase) {
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(10));
    final path = Path()..addRRect(rrect);
    final paint = Paint()
      ..color = const Color(0xBF468CFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    const dash = 10.0;
    const gap = 8.0;
    const step = dash + gap;
    final shift = phase * step * 2;
    for (final metric in path.computeMetrics()) {
      var dist = -(shift % step);
      while (dist < metric.length) {
        final start = math.max(0.0, dist);
        final end = math.min(metric.length, dist + dash);
        if (end > start) {
          canvas.drawPath(metric.extractPath(start, end), paint);
        }
        dist += step;
      }
    }
  }

  static Rect _denormalize(Rect norm, Rect dest) => Rect.fromLTRB(
    dest.left + norm.left * dest.width,
    dest.top + norm.top * dest.height,
    dest.left + norm.right * dest.width,
    dest.top + norm.bottom * dest.height,
  );

  static double _easeInOutCubic(double t) =>
      t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
}
