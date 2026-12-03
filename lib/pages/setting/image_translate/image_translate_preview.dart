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
/// Calls [ImageTranslateHost.renderPreview] whenever [fontFamily] or [sourceId]
/// changes, and lets the user hold anywhere on the preview to peek at the
/// original Japanese sample text.
class ImageTranslatePreviewCard extends StatefulWidget {
  const ImageTranslatePreviewCard({
    super.key,
    required this.host,
    required this.fontFamily,
    required this.sourceId,
    required this.sourceDisplayName,
    required this.fontLabel,
  });

  final ImageTranslateHost? host;
  final String fontFamily;
  final String sourceId;
  final String sourceDisplayName;
  final String fontLabel;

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
        oldWidget.sourceId != widget.sourceId) {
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

/// Pure vector comic panel + halftone screentone + hand-drawn oval speech
/// bubble (100% Apache-2.0, zero copyrighted manga art).
class _SelfDrawnMangaPreviewPainter extends CustomPainter {
  const _SelfDrawnMangaPreviewPainter({
    required this.peekingOriginal,
    required this.bubbles,
    required this.fontFamily,
  });

  final bool peekingOriginal;
  final List<BubbleRender> bubbles;
  final String? fontFamily;

  static const List<String> _kOriginalColumns = <String>[
    'この風は',
    '嵐の前の',
    '静けさか…',
  ];

  static const List<String> _kFallbackTranslatedColumns = <String>[
    '这阵风是',
    '暴风雨前',
    '的宁静吗',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // 1. Paper panel background.
    canvas.drawRect(rect, Paint()..color = const Color(0xFFF6F5F0));

    // 2. Subtle manga halftone screentone dots & speed lines.
    final tonePaint = Paint()..color = const Color(0x181C2230);
    const double step = 10.0;
    for (double y = 6; y < size.height; y += step) {
      for (double x = 6; x < size.width; x += step) {
        final dist =
            (Offset(x, y) - Offset(size.width * 0.25, size.height * 0.5))
                .distance;
        final radius = (dist / (size.width * 0.65)).clamp(0.4, 1.5);
        canvas.drawCircle(Offset(x, y), radius, tonePaint);
      }
    }

    // 3. Manga panel frame border.
    final frameRect = rect.deflate(10);
    canvas.drawRect(
      frameRect,
      Paint()
        ..color = const Color(0xFF1A1C22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // 4. Decorative diagonal ink accents in left corner.
    final inkLine = Paint()
      ..color = const Color(0x261A1C22)
      ..strokeWidth = 1.4;
    for (var i = 0; i < 6; i++) {
      canvas.drawLine(
        Offset(frameRect.left + 8 + i * 11, frameRect.top + 8),
        Offset(frameRect.left + 8, frameRect.top + 24 + i * 16),
        inkLine,
      );
    }

    // 5. Speech bubble with tail.
    final bubbleRect = Rect.fromCenter(
      center: Offset(size.width * 0.54, size.height * 0.47),
      width: size.width * 0.44,
      height: size.height * 0.72,
    );
    final bubblePath = Path()
      ..addOval(bubbleRect)
      ..moveTo(bubbleRect.left + 18, bubbleRect.bottom - 20)
      ..lineTo(bubbleRect.left - 22, bubbleRect.bottom - 6)
      ..lineTo(bubbleRect.left + 32, bubbleRect.bottom - 8)
      ..close();

    canvas.drawPath(bubblePath, Paint()..color = Colors.white);
    canvas.drawPath(
      bubblePath,
      Paint()
        ..color = const Color(0xFF1A1C22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round,
    );

    // 6. Bubble text: original Japanese when peeking, otherwise host preview
    // glyphs or clean vertical sample translation.
    if (peekingOriginal) {
      _paintVerticalColumns(
        canvas,
        bubbleRect,
        _kOriginalColumns,
        fontFamily: null,
        color: const Color(0xFF1E1F24),
      );
      return;
    }

    if (bubbles.isNotEmpty) {
      final first = bubbles.first;
      if (first.glyphs.isNotEmpty) {
        for (final glyph in first.glyphs) {
          final gx = rect.left + glyph.center.dx * rect.width;
          final gy = rect.top + glyph.center.dy * rect.height;
          final fontSize = (glyph.fontSize * rect.width).clamp(11.0, 28.0);
          final tp = TextPainter(
            text: TextSpan(
              text: glyph.char,
              style: TextStyle(
                color: Color(first.inkArgb),
                fontSize: fontSize,
                fontFamily: fontFamily,
                fontWeight: FontWeight.w500,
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
        return;
      }
      if (first.text.isNotEmpty) {
        final cols = first.text.split('\n');
        _paintVerticalColumns(
          canvas,
          bubbleRect,
          cols,
          fontFamily: fontFamily,
          color: Color(first.inkArgb),
        );
        return;
      }
    }

    _paintVerticalColumns(
      canvas,
      bubbleRect,
      _kFallbackTranslatedColumns,
      fontFamily: fontFamily,
      color: const Color(0xFF1A1C22),
    );
  }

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
        .clamp(12.0, 20.0);
    final pitch = fontSize * 1.38;
    final totalW = (colCount - 1) * pitch;
    final startX = bubbleRect.center.dx + totalW / 2;

    for (var c = 0; c < columns.length; c++) {
      final chars = columns[c].runes.map(String.fromCharCode).toList();
      final totalH = chars.length * fontSize * 1.08;
      final startY = bubbleRect.center.dy - totalH / 2 + fontSize * 0.54;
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
            startY + r * fontSize * 1.08 - tp.height / 2,
          ),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SelfDrawnMangaPreviewPainter oldDelegate) =>
      oldDelegate.peekingOriginal != peekingOriginal ||
      oldDelegate.bubbles != bubbles ||
      oldDelegate.fontFamily != fontFamily;
}
