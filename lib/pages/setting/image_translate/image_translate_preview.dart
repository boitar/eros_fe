import 'dart:async';
import 'dart:math' as math;

import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/image_view/translate/translate_layer_painter.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Colors;

/// Copyright-free self-drawn manga speech-bubble preview card for the Image
/// Translation settings page.
///
/// Calls [ImageTranslateHost.renderPreview] whenever [fontFamily], [sourceId],
/// [fontSizePolicy], or [horizontalPolicy] changes, and lets the user hold
/// anywhere on the preview to peek at the original Japanese sample text.
class ImageTranslatePreviewCard extends StatefulWidget {
  const ImageTranslatePreviewCard({
    super.key,
    required this.host,
    required this.fontFamily,
    required this.sourceId,
    required this.sourceDisplayName,
    required this.fontLabel,
    this.fontSizePolicy = FontSizePolicy.perBubble,
    this.horizontalPolicy = HorizontalTextPolicy.followSource,
    this.targetLang = 'zh-Hans',
  });

  final ImageTranslateHost? host;
  final String fontFamily;
  final String sourceId;
  final String sourceDisplayName;
  final String fontLabel;
  final FontSizePolicy fontSizePolicy;
  final HorizontalTextPolicy horizontalPolicy;
  final String targetLang;

  @override
  State<ImageTranslatePreviewCard> createState() =>
      _ImageTranslatePreviewCardState();
}

class _ImageTranslatePreviewCardState extends State<ImageTranslatePreviewCard> {
  PreviewRender? _preview;
  bool _peekingOriginal = false;
  Offset? _downPos;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshPreview());
  }

  @override
  void didUpdateWidget(ImageTranslatePreviewCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.host != widget.host ||
        oldWidget.fontFamily != widget.fontFamily ||
        oldWidget.sourceId != widget.sourceId ||
        oldWidget.fontSizePolicy != widget.fontSizePolicy ||
        oldWidget.horizontalPolicy != widget.horizontalPolicy ||
        oldWidget.targetLang != widget.targetLang) {
      unawaited(_refreshPreview());
    }
  }

  Future<void> _refreshPreview() async {
    final host = widget.host;
    if (host == null) {
      return;
    }
    final id = ++_requestId;
    try {
      final render = await host.renderPreview(
        fontFamily: widget.fontFamily,
        sourceId: widget.sourceId,
      );
      if (mounted && id == _requestId) {
        setState(() => _preview = render);
      }
    } catch (_) {
      // Keep fallback sample glyphs if preview fails.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final resolvedFont = TranslateLayerPainter.resolveFontFamilyName(
      widget.fontFamily,
    );

    final tagText = _peekingOriginal
        ? l10n.img_tr_set_preview_original
        : '${widget.sourceDisplayName} · ${widget.fontLabel} · ${l10n.img_tr_set_preview_hold}';

    return Semantics(
      image: true,
      label: l10n.img_tr_set_preview_hold,
      child: Listener(
        key: const ValueKey<String>('image-translate-preview-card'),
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          _downPos = event.position;
          setState(() => _peekingOriginal = true);
        },
        onPointerMove: (event) {
          final down = _downPos;
          if (_peekingOriginal &&
              down != null &&
              (event.position - down).distance > 12) {
            setState(() => _peekingOriginal = false);
          }
        },
        onPointerUp: (_) {
          _downPos = null;
          if (_peekingOriginal) {
            setState(() => _peekingOriginal = false);
          }
        },
        onPointerCancel: (_) {
          _downPos = null;
          if (_peekingOriginal) {
            setState(() => _peekingOriginal = false);
          }
        },
        child: AspectRatio(
          aspectRatio: 560 / 280,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                CustomPaint(
                  painter: _SelfDrawnMangaPreviewPainter(
                    peekingOriginal: _peekingOriginal,
                    bubbles: _preview?.bubbles ?? const <BubbleRender>[],
                    fontFamily: resolvedFont,
                    horizontalPolicy: widget.horizontalPolicy,
                  ),
                ),
                Positioned(
                  left: 10,
                  bottom: 10,
                  right: 10,
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xBF14161B),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: Text(
                          tagText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: CupertinoColors.white,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Pure vector comic panel + halftone screentone + oval speech bubble +
/// compact horizontal narration box (100% Apache-2.0, zero copyrighted manga
/// art). Coordinates match `ImageTranslateService.renderPreview` 1:1 on the
/// 560x280 canvas.
class _SelfDrawnMangaPreviewPainter extends CustomPainter {
  const _SelfDrawnMangaPreviewPainter({
    required this.peekingOriginal,
    required this.bubbles,
    required this.fontFamily,
    required this.horizontalPolicy,
  });

  final bool peekingOriginal;
  final List<BubbleRender> bubbles;
  final String? fontFamily;
  final HorizontalTextPolicy horizontalPolicy;

  // Normalized coordinates matching ImageTranslateService.preview* constants.
  static const Rect _kOvalBubbleNorm = Rect.fromLTRB(0.50, 0.08, 0.90, 0.84);
  static const Rect _kNarrationNorm = Rect.fromLTRB(0.06, 0.10, 0.44, 0.44);

  static const List<String> _kOriginalOvalCols = <String>['今日もいい', '天気だね！'];
  static const String _kOriginalNarration = '放課後の教室にて';

  static const List<String> _kFallbackOvalCols = <String>['今天天气', '真不错呢！'];
  static const String _kFallbackNarration = '放学后的教室里';

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // 1. Paper panel background.
    canvas.drawRect(rect, Paint()..color = const Color(0xFFF6F5F0));

    // 2. Subtle manga halftone screentone dots.
    final tonePaint = Paint()..color = const Color(0x161C2230);
    const double step = 10.0;
    for (double y = 6; y < size.height; y += step) {
      for (double x = 6; x < size.width; x += step) {
        final dist =
            (Offset(x, y) - Offset(size.width * 0.25, size.height * 0.55))
                .distance;
        final radius = (dist / (size.width * 0.65)).clamp(0.4, 1.4);
        canvas.drawCircle(Offset(x, y), radius, tonePaint);
      }
    }

    // 3. Manga panel frame border.
    final frameRect = rect.deflate(8);
    canvas.drawRect(
      frameRect,
      Paint()
        ..color = const Color(0xFF1A1C22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // 4. Compact narration box (top-left, clear of bottom-left caption pill).
    final narrationRect = _denorm(_kNarrationNorm, rect);
    final narrationRRect = RRect.fromRectAndRadius(
      narrationRect,
      const Radius.circular(6),
    );
    canvas.drawRRect(narrationRRect, Paint()..color = Colors.white);
    canvas.drawRRect(
      narrationRRect,
      Paint()
        ..color = const Color(0xFF1A1C22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    // 5. Oval speech bubble (right side) with pointer tail.
    final bubbleRect = _denorm(_kOvalBubbleNorm, rect);
    final bubblePath = Path()
      ..addOval(bubbleRect)
      ..moveTo(
        bubbleRect.left + bubbleRect.width * 0.10,
        bubbleRect.bottom - 22,
      )
      ..lineTo(bubbleRect.left - 14, bubbleRect.bottom - 8)
      ..lineTo(bubbleRect.left + bubbleRect.width * 0.22, bubbleRect.bottom - 8)
      ..close();

    canvas.drawPath(bubblePath, Paint()..color = Colors.white);
    canvas.drawPath(
      bubblePath,
      Paint()
        ..color = const Color(0xFF1A1C22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeJoin = StrokeJoin.round,
    );

    // 6. Bubble text: original Japanese when peeking, otherwise real typeset
    // glyphs from host.renderPreview (using rect.height for fontSize!).
    if (peekingOriginal) {
      _paintVerticalColumns(
        canvas,
        bubbleRect,
        _kOriginalOvalCols,
        fontFamily: null,
        color: const Color(0xFF1E1F24),
      );
      _paintHorizontalCentered(
        canvas,
        narrationRect,
        _kOriginalNarration,
        fontFamily: null,
        color: const Color(0xFF1E1F24),
      );
      return;
    }

    final hasRealGlyphs = bubbles.any((b) => b.glyphs.isNotEmpty);
    if (hasRealGlyphs) {
      for (final bubble in bubbles) {
        if (bubble.glyphs.isEmpty) {
          continue;
        }
        final color = Color(bubble.inkArgb);
        for (final glyph in bubble.glyphs) {
          final gx = rect.left + glyph.center.dx * rect.width;
          final gy = rect.top + glyph.center.dy * rect.height;
          // ContourTypesetter normalizes glyph.fontSize to imageHeight.
          final baseSize = (glyph.fontSize * rect.height).clamp(8.0, 48.0);
          final tcyLen = glyph.char.runes.length;
          final fontSize = glyph.isTcy
              ? (tcyLen >= 3 ? baseSize * 0.62 : baseSize * 0.80)
              : baseSize;
          final tp = TextPainter(
            text: TextSpan(
              text: glyph.char,
              style: TextStyle(
                color: color,
                fontSize: fontSize,
                fontFamily: fontFamily,
                fontWeight: TranslateLayerPainter.resolveFontWeight(
                  glyph.fontWeight,
                ),
                height: 1.0,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          canvas.save();
          canvas.translate(gx, gy);
          if (glyph.rotate90) {
            canvas.rotate(math.pi / 2);
          }
          tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
          canvas.restore();
        }
      }
      return;
    }

    // Fallback when host is unavailable or returned no glyphs.
    if (horizontalPolicy == HorizontalTextPolicy.alwaysHorizontal) {
      _paintHorizontalCentered(
        canvas,
        bubbleRect.deflate(14),
        '今天天气\n真不错呢！',
        fontFamily: fontFamily,
        color: const Color(0xFF1A1C22),
      );
    } else {
      _paintVerticalColumns(
        canvas,
        bubbleRect,
        _kFallbackOvalCols,
        fontFamily: fontFamily,
        color: const Color(0xFF1A1C22),
      );
    }
    if (horizontalPolicy == HorizontalTextPolicy.alwaysVertical) {
      _paintVerticalColumns(
        canvas,
        narrationRect,
        const <String>['放学后的', '教室里'],
        fontFamily: fontFamily,
        color: const Color(0xFF1A1C22),
      );
    } else {
      _paintHorizontalCentered(
        canvas,
        narrationRect,
        _kFallbackNarration,
        fontFamily: fontFamily,
        color: const Color(0xFF1A1C22),
      );
    }
  }

  static Rect _denorm(Rect norm, Rect container) => Rect.fromLTRB(
    container.left + norm.left * container.width,
    container.top + norm.top * container.height,
    container.left + norm.right * container.width,
    container.top + norm.bottom * container.height,
  );

  void _paintVerticalColumns(
    Canvas canvas,
    Rect bubbleRect,
    List<String> columns, {
    required String? fontFamily,
    required Color color,
  }) {
    final maxChars = columns.fold<int>(
      1,
      (acc, col) => math.max(acc, col.runes.length),
    );
    final colCount = math.max(1, columns.length);
    final fontSize = math
        .min(
          (bubbleRect.height * 0.62) / maxChars,
          (bubbleRect.width * 0.56) / colCount,
        )
        .clamp(11.0, 20.0);
    final pitch = fontSize * 1.32;
    final totalW = (colCount - 1) * pitch;
    final startX = bubbleRect.center.dx + totalW / 2;

    for (var c = 0; c < columns.length; c++) {
      final chars = columns[c].runes.map(String.fromCharCode).toList();
      final totalH = chars.length * fontSize * 1.06;
      final startY = bubbleRect.center.dy - totalH / 2 + fontSize * 0.5;
      final x = startX - c * pitch;

      for (var r = 0; r < chars.length; r++) {
        final tp = TextPainter(
          text: TextSpan(
            text: chars[r],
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
        tp.paint(
          canvas,
          Offset(
            x - tp.width / 2,
            startY + r * fontSize * 1.06 - tp.height / 2,
          ),
        );
      }
    }
  }

  void _paintHorizontalCentered(
    Canvas canvas,
    Rect boxRect,
    String text, {
    required String? fontFamily,
    required Color color,
  }) {
    final fontSize = (boxRect.height * 0.24).clamp(11.0, 18.0);
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontFamily: fontFamily,
          fontWeight: FontWeight.w500,
          height: 1.25,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: math.max(24, boxRect.width - 14));
    tp.paint(
      canvas,
      Offset(
        boxRect.center.dx - tp.width / 2,
        boxRect.center.dy - tp.height / 2,
      ),
    );
  }

  @override
  bool shouldRepaint(_SelfDrawnMangaPreviewPainter oldDelegate) =>
      oldDelegate.peekingOriginal != peekingOriginal ||
      oldDelegate.bubbles != bubbles ||
      oldDelegate.fontFamily != fontFamily ||
      oldDelegate.horizontalPolicy != horizontalPolicy;
}
