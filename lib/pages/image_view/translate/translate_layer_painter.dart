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

/// Paints translated bubbles, v2 ink-only transparent patches, wipe reveal
/// transitions, waiting shimmers, and source-switch flowing borders directly
/// inside [ExtendedImage.afterPaintImage] so zoom & pan stay pixel-locked.
///
/// Uses a strict **Two-Pass** architecture:
/// - **Pass 1**: All visible bubble erasure patches (and wipe blur veils)
/// - **Pass 2**: All visible bubble translated glyphs
/// so an adjacent or conjoined twin bubble's erasure patch can NEVER paint over
/// a neighboring bubble's rendered text.
abstract final class TranslateLayerPainter {
  static String? resolveFontFamilyName(String settingFamily) {
    return switch (settingFamily) {
      'song' => 'Songti SC',
      'kai' => 'Kaiti SC',
      _ => null,
    };
  }

  static FontWeight resolveFontWeight(int weight) {
    if (weight <= 400) {
      return FontWeight.w400;
    }
    if (weight <= 500) {
      return FontWeight.w500;
    }
    if (weight <= 600) {
      return FontWeight.w600;
    }
    return FontWeight.w700;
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
        final r = _denormalize(normBox, destinationRect).inflate(3);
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

    // Collect visible bubble paint records once for strict Two-Pass rendering.
    final items = <_BubblePaintItem>[];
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
      final settled =
          !isHiding &&
          p >= 0.999 &&
          elapsedAfterEnd >= ReaderTranslateBridge.accentFadeMs;
      final accentCool = anim == null
          ? 1.0
          : (elapsedAfterEnd / ReaderTranslateBridge.accentFadeMs).clamp(
              0.0,
              1.0,
            );
      items.add(
        _BubblePaintItem(
          bubble: bubble,
          under: anim?.under,
          patch: patch,
          progress: p,
          isHiding: isHiding,
          settled: settled,
          accentCool: accentCool,
        ),
      );
    }

    // 2. PASS 1: Draw all bubble erasure patches & wipe blur veils first.
    for (final item in items) {
      if (item.settled) {
        _drawPatch(
          canvas,
          destinationRect,
          item.bubble,
          item.patch,
          opacity: 1.0,
        );
      } else if (item.isHiding) {
        _drawPatch(
          canvas,
          destinationRect,
          item.bubble,
          item.patch,
          opacity: item.progress,
        );
      } else {
        _drawAnimatedBubbleBackground(
          canvas: canvas,
          destinationRect: destinationRect,
          sourceImage: sourceImage,
          bubble: item.bubble,
          under: item.under,
          patch: item.patch,
          progress: item.progress,
        );
      }
    }

    // 3. PASS 2: Draw all bubble translated glyphs on top of all patches.
    for (final item in items) {
      if (item.settled) {
        _drawSettledGlyphs(
          canvas: canvas,
          destinationRect: destinationRect,
          ser: ser,
          bubble: item.bubble,
          fontFamily: fontFamily,
          bridge: bridge,
        );
      } else if (item.isHiding) {
        _paintGlyphs(
          canvas,
          destinationRect,
          item.bubble,
          fontFamily: fontFamily,
          colorOverride: null,
          opacity: item.progress,
        );
      } else {
        _drawAnimatedBubbleGlyphs(
          canvas: canvas,
          destinationRect: destinationRect,
          bubble: item.bubble,
          under: item.under,
          progress: item.progress,
          fontFamily: fontFamily,
          accentCool: item.accentCool,
        );
      }
    }

    // 4. Flowing luminous border on retained translations while switching source.
    if (bridge.isPageUpdatingExisting(ser)) {
      final phase = (nowMs % 900) / 900.0;
      for (final bubble in bubbles) {
        if (bridge.isBubbleShowingOriginal(ser, bubble.bubbleId)) {
          continue;
        }
        final rect = _denormalize(bubble.textBox, destinationRect).inflate(4);
        _drawFlowingDashedBorder(canvas, rect, phase);
      }
    }
  }

  /// Direct two-pass rendering helper for standalone / offscreen acceptance
  /// rendering (e.g. verifying real `p024.jpg` or synthetic pages with real
  /// Flutter fonts and v2 patches).
  static void paintSettledBubblesDirect({
    required Canvas canvas,
    required Rect destinationRect,
    required List<BubbleRender> bubbles,
    required Map<String, ui.Image> patchesByBubbleId,
    String? fontFamily,
  }) {
    // Pass 1: all patches.
    for (final bubble in bubbles) {
      _drawPatch(
        canvas,
        destinationRect,
        bubble,
        patchesByBubbleId[bubble.bubbleId],
        opacity: 1.0,
      );
    }
    // Pass 2: all glyphs.
    for (final bubble in bubbles) {
      _paintGlyphs(
        canvas,
        destinationRect,
        bubble,
        fontFamily: fontFamily,
        colorOverride: null,
        opacity: 1.0,
      );
    }
  }

  static void _drawSettledGlyphs({
    required Canvas canvas,
    required Rect destinationRect,
    required int ser,
    required BubbleRender bubble,
    required String? fontFamily,
    required ReaderTranslateBridge bridge,
  }) {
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

  static void _drawAnimatedBubbleBackground({
    required Canvas canvas,
    required Rect destinationRect,
    required ui.Image sourceImage,
    required BubbleRender bubble,
    required BubbleRender? under,
    required ui.Image? patch,
    required double progress,
  }) {
    final boxRect = _denormalize(bubble.textBox, destinationRect);
    final tightRect = boxRect.inflate(2);
    final softRadius = Radius.circular(
      (math.min(tightRect.width, tightRect.height) * 0.24).clamp(4.0, 18.0),
    );
    final softClip = RRect.fromRectAndRadius(tightRect, softRadius);
    final blurP = (progress / 0.22).clamp(0.0, 1.0);
    final fp = _easeInOutCubic(((progress - 0.18) / 0.54).clamp(0.0, 1.0));
    final fy = ui.lerpDouble(tightRect.top, tightRect.bottom, fp)!;

    // Below wipe frontier: tightly clipped soft-rounded patch/blur background.
    // Note: when `under != null` (source switch), only the erasure patch is
    // drawn in Pass 1; `under` glyphs + blur veil are drawn in Pass 2 so no
    // adjacent bubble's Pass-1 patch can ever cover outgoing glyphs.
    if (fy < tightRect.bottom) {
      final belowRect = Rect.fromLTRB(
        tightRect.left,
        fy,
        tightRect.right,
        tightRect.bottom,
      );
      canvas.save();
      canvas.clipRRect(softClip);
      canvas.clipRect(belowRect);

      final wipeProgram = TranslateShaders.wipeProgram;
      if (under != null) {
        _drawPatch(canvas, destinationRect, under, patch, opacity: 1.0);
      } else if (wipeProgram != null && blurP > 0.01) {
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
          ..setFloat(3, blurP * 3.8)
          ..setFloat(4, 0.14 * blurP)
          ..setImageSampler(0, sourceImage);
        canvas.save();
        canvas.translate(destinationRect.left, destinationRect.top);
        canvas.drawRect(
          tightRect.shift(-destinationRect.topLeft),
          Paint()..shader = shader,
        );
        canvas.restore();
      } else {
        if (blurP > 0.01) {
          final sigma = blurP * 3.8;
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
          final inkColor = Color(bubble.inkArgb);
          final isLightInk = inkColor.computeLuminance() > 0.5;
          final veilColor = isLightInk ? Colors.black : Colors.white;
          canvas.drawRect(
            boxRect,
            Paint()..color = veilColor.withValues(alpha: 0.14 * blurP),
          );
        }
      }
      canvas.restore();
    }

    // Above wipe frontier: draw clean v2 transparent ink-only patch.
    if (fp > 0) {
      final patchRect = _denormalize(
        bubble.patchRect ?? bubble.textBox,
        destinationRect,
      );
      final aboveRect = Rect.fromLTRB(
        math.min(tightRect.left, patchRect.left),
        math.min(tightRect.top, patchRect.top),
        math.max(tightRect.right, patchRect.right),
        fy,
      );
      canvas.save();
      canvas.clipRect(aboveRect);
      _drawPatch(canvas, destinationRect, bubble, patch, opacity: 1.0);
      canvas.restore();
    }
  }

  static void _drawAnimatedBubbleGlyphs({
    required Canvas canvas,
    required Rect destinationRect,
    required BubbleRender bubble,
    required BubbleRender? under,
    required double progress,
    required String? fontFamily,
    required double accentCool,
  }) {
    final boxRect = _denormalize(bubble.textBox, destinationRect);
    final tightRect = boxRect.inflate(2);
    final blurP = (progress / 0.22).clamp(0.0, 1.0);
    final fp = _easeInOutCubic(((progress - 0.18) / 0.54).clamp(0.0, 1.0));
    final fy = ui.lerpDouble(tightRect.top, tightRect.bottom, fp)!;

    // Draw outgoing (`under`) glyphs strictly in Pass 2 below the wipe frontier
    // so they always sit above every bubble's Pass-1 erasure patch.
    if (under != null && fy < tightRect.bottom) {
      final softRadius = Radius.circular(
        (math.min(tightRect.width, tightRect.height) * 0.24).clamp(4.0, 18.0),
      );
      final softClip = RRect.fromRectAndRadius(tightRect, softRadius);
      final belowRect = Rect.fromLTRB(
        tightRect.left,
        fy,
        tightRect.right,
        tightRect.bottom,
      );
      canvas.save();
      canvas.clipRRect(softClip);
      canvas.clipRect(belowRect);
      final sigma = blurP * 3.2;
      if (sigma > 0.2) {
        canvas.saveLayer(
          belowRect,
          Paint()
            ..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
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
      if (blurP > 0.01) {
        final inkColor = Color(bubble.inkArgb);
        final isLightInk = inkColor.computeLuminance() > 0.5;
        final veilColor = isLightInk ? Colors.black : Colors.white;
        canvas.drawRect(
          boxRect,
          Paint()..color = veilColor.withValues(alpha: 0.14 * blurP),
        );
      }
      canvas.restore();
    }

    if (fp <= 0) {
      return;
    }

    final inkColor = Color(bubble.inkArgb);
    final outlineBase = bubble.outlineArgb != null
        ? Color(bubble.outlineArgb!)
        : null;
    final backdropBase = bubble.backdropArgb != null
        ? Color(bubble.backdropArgb!)
        : null;
    final span = math.max(1.0, tightRect.height);
    final maxX = bubble.glyphs.isEmpty
        ? 0.0
        : bubble.glyphs.map((g) => g.center.dx).reduce(math.max);

    final minFontPx = bubble.overflowFallback ? 1.0 : 4.5;
    for (final glyph in bubble.glyphs) {
      final gx = destinationRect.left + glyph.center.dx * destinationRect.width;
      final gy = destinationRect.top + glyph.center.dy * destinationRect.height;
      final fontSize = (glyph.fontSize * destinationRect.height).clamp(
        minFontPx,
        128.0,
      );
      final col =
          ((maxX - glyph.center.dx) *
                  destinationRect.width /
                  math.max(1.0, fontSize))
              .round();
      final reach = ((gy - tightRect.top) / span) + col * 0.035;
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
      final outlineStrokeWidth = _resolveOutlineStrokeWidth(
        bubble,
        destinationRect,
        fontSize,
      );
      _paintSingleGlyph(
        canvas,
        glyph,
        Offset(gx, gy),
        fontSize,
        color,
        fontFamily,
        outlineColor: outlineBase?.withValues(alpha: alpha),
        outlineStrokeWidth: outlineStrokeWidth,
        backdropColor: outlineBase == null
            ? backdropBase?.withValues(alpha: alpha)
            : null,
      );
    }
  }

  static void _drawPatch(
    Canvas canvas,
    Rect destinationRect,
    BubbleRender bubble,
    ui.Image? patch, {
    required double opacity,
  }) {
    if (patch != null) {
      final normPatchRect = bubble.patchRect ?? bubble.textBox;
      final dest = _denormalize(normPatchRect, destinationRect);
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
    // NEVER draw a solid RRect over `bubble.patchRect` (which may be wider than
    // the text). If a patch PNG is transiently still decoding, paint only a
    // subtle inset oval strictly inside `bubble.textBox` so outlines stay safe.
    final textDest = _denormalize(bubble.textBox, destinationRect);
    final inset = math.min(
      2.0,
      math.min(textDest.width, textDest.height) * 0.08,
    );
    final ovalRect = textDest.deflate(inset);
    if (ovalRect.isEmpty) {
      return;
    }
    final isLightInk = Color(bubble.inkArgb).computeLuminance() > 0.5;
    final fillColor = isLightInk
        ? const Color(0xFF141416)
        : const Color(0xFFFCFCFD);
    canvas.drawOval(
      ovalRect,
      Paint()..color = fillColor.withValues(alpha: opacity * 0.92),
    );
  }

  static double _resolveOutlineStrokeWidth(
    BubbleRender bubble,
    Rect destinationRect,
    double fontSize,
  ) {
    final widthNorm = bubble.outlineWidthNorm;
    if (bubble.outlineArgb == null || widthNorm == null || widthNorm <= 0) {
      return 0;
    }
    // `PaintingStyle.stroke` straddles the glyph outline half-inside and
    // half-outside; painting stroke BEFORE solid fill at 2× the desired outer
    // thickness yields a crisp outer halo without eating into the glyph body.
    final outerPx = (widthNorm * destinationRect.height).clamp(
      fontSize * 0.11,
      fontSize * 0.24,
    );
    return outerPx * 2.0;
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
    final outlineColor = bubble.outlineArgb != null
        ? Color(bubble.outlineArgb!).withValues(alpha: opacity)
        : null;
    final backdropColor = outlineColor == null && bubble.backdropArgb != null
        ? Color(bubble.backdropArgb!).withValues(alpha: opacity)
        : null;
    if (bubble.glyphs.isEmpty && bubble.text.isNotEmpty) {
      final box = _denormalize(bubble.textBox, destinationRect);
      final fallbackFontSize = (box.height * 0.22).clamp(10.0, 24.0);
      final strokeWidth = _resolveOutlineStrokeWidth(
        bubble,
        destinationRect,
        fallbackFontSize,
      );
      if (outlineColor != null && strokeWidth > 0.2) {
        final strokeTp = TextPainter(
          text: TextSpan(
            text: bubble.text,
            style: TextStyle(
              fontSize: fallbackFontSize,
              fontFamily: fontFamily,
              height: 1.15,
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = strokeWidth
                ..strokeJoin = StrokeJoin.round
                ..strokeCap = StrokeCap.round
                ..color = outlineColor,
            ),
          ),
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.center,
        )..layout(maxWidth: math.max(8, box.width));
        strokeTp.paint(
          canvas,
          Offset(
            box.center.dx - strokeTp.width / 2,
            box.center.dy - strokeTp.height / 2,
          ),
        );
      }
      final tp = TextPainter(
        text: TextSpan(
          text: bubble.text,
          style: TextStyle(
            color: color,
            fontSize: fallbackFontSize,
            fontFamily: fontFamily,
            height: 1.15,
            shadows: backdropColor == null
                ? null
                : <Shadow>[
                    Shadow(
                      color: backdropColor.withValues(alpha: 0.72 * opacity),
                      blurRadius: math.max(1.5, fallbackFontSize * 0.14),
                    ),
                  ],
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
    final minFontPx = bubble.overflowFallback ? 1.0 : 4.5;
    for (final glyph in bubble.glyphs) {
      final gx = destinationRect.left + glyph.center.dx * destinationRect.width;
      final gy = destinationRect.top + glyph.center.dy * destinationRect.height;
      final fontSize = (glyph.fontSize * destinationRect.height).clamp(
        minFontPx,
        128.0,
      );
      final strokeWidth = _resolveOutlineStrokeWidth(
        bubble,
        destinationRect,
        fontSize,
      );
      _paintSingleGlyph(
        canvas,
        glyph,
        Offset(gx, gy),
        fontSize,
        color,
        fontFamily,
        outlineColor: outlineColor,
        outlineStrokeWidth: strokeWidth,
        backdropColor: backdropColor,
      );
    }
  }

  static void _paintSingleGlyph(
    Canvas canvas,
    GlyphPlacement glyph,
    Offset center,
    double fontSize,
    Color color,
    String? fontFamily, {
    Color? outlineColor,
    double outlineStrokeWidth = 0,
    Color? backdropColor,
  }) {
    final double effectiveFontSize;
    final double? letterSpacing;
    if (glyph.isTcy) {
      final charLen = glyph.char.runes.length;
      if (charLen >= 3) {
        effectiveFontSize = fontSize * 0.62;
        letterSpacing = -fontSize * 0.04;
      } else if (charLen == 2) {
        effectiveFontSize = fontSize * 0.80;
        letterSpacing = -fontSize * 0.03;
      } else {
        effectiveFontSize = fontSize;
        letterSpacing = null;
      }
    } else {
      effectiveFontSize = fontSize;
      letterSpacing = null;
    }

    final fontWeight = resolveFontWeight(glyph.fontWeight);
    final hasOutline = outlineColor != null && outlineStrokeWidth > 0.2;
    final shadows = (!hasOutline && backdropColor != null)
        ? <Shadow>[
            Shadow(
              color: backdropColor.withValues(alpha: 0.72 * color.a),
              blurRadius: math.max(1.5, effectiveFontSize * 0.14),
            ),
            Shadow(
              color: backdropColor.withValues(alpha: 0.42 * color.a),
              blurRadius: math.max(2.5, effectiveFontSize * 0.28),
            ),
          ]
        : null;

    final tp = TextPainter(
      text: TextSpan(
        text: glyph.char,
        style: TextStyle(
          color: color,
          fontSize: effectiveFontSize,
          fontFamily: fontFamily,
          fontWeight: fontWeight,
          letterSpacing: letterSpacing,
          height: 1.0,
          shadows: shadows,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    canvas.save();
    canvas.translate(center.dx, center.dy);
    if (glyph.rotate90) {
      canvas.rotate(math.pi / 2);
    }
    if (hasOutline) {
      final scaledStroke =
          outlineStrokeWidth * (effectiveFontSize / math.max(1.0, fontSize));
      final strokeTp = TextPainter(
        text: TextSpan(
          text: glyph.char,
          style: TextStyle(
            fontSize: effectiveFontSize,
            fontFamily: fontFamily,
            fontWeight: fontWeight,
            letterSpacing: letterSpacing,
            height: 1.0,
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = scaledStroke
              ..strokeJoin = StrokeJoin.round
              ..strokeCap = StrokeCap.round
              ..color = outlineColor,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      strokeTp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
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

class _BubblePaintItem {
  const _BubblePaintItem({
    required this.bubble,
    required this.under,
    required this.patch,
    required this.progress,
    required this.isHiding,
    required this.settled,
    required this.accentCool,
  });

  final BubbleRender bubble;
  final BubbleRender? under;
  final ui.Image? patch;
  final double progress;
  final bool isHiding;
  final bool settled;
  final double accentCool;
}
