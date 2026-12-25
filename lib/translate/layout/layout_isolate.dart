import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:image/image.dart' as img;

import '../contract/models.dart';
import '../contract/settings.dart';
import '../engine/detector_ogkalu.dart';
import 'chamfer_field.dart';
import 'contour_typesetter.dart';
import 'layout_models.dart';

/// Pure-Dart Isolate runner for bubble contour analysis, PNG ink-only erasure
/// patch synthesis (B5), and v0.7 contour-aware typesetting.
///
/// Only [TransferableTypedData] and plain Map/primitive payloads cross isolate
/// boundaries; `ui.Image` is never transferred.
class LayoutIsolateRunner {
  const LayoutIsolateRunner({this.useIsolate = true});

  final bool useIsolate;

  Future<List<BubbleLayoutOutput>> runPageLayout(PageLayoutInput input) async {
    if (input.bubbles.isEmpty) {
      return const [];
    }
    if (!useIsolate) {
      return computePageLayoutSync(input);
    }

    final encodedTransfer = input.encodedImageBytes == null
        ? null
        : TransferableTypedData.fromList([input.encodedImageBytes!]);
    final rgbaTransfer = input.decodedRgba == null
        ? null
        : TransferableTypedData.fromList([input.decodedRgba!]);
    final payload = <String, Object?>{
      'imageWidth': input.imageWidth,
      'imageHeight': input.imageHeight,
      'fontSizePolicy': input.fontSizePolicy.index,
      'horizontalPolicy': input.horizontalPolicy.index,
      'generatePatches': input.generatePatches,
      'abortOnDecodeFailure': input.abortOnDecodeFailure,
      'bubbles': [for (final b in input.bubbles) b.toMap()],
      'imageData': encodedTransfer,
      'rgbaData': rgbaTransfer,
    };

    final rawResponse = await Isolate.run<Map<String, Object?>>(
      () => _isolateEntry(payload),
    );
    return _decodeResponse(rawResponse);
  }

  /// Synchronous entry point useful in unit tests and direct calls.
  static List<BubbleLayoutOutput> computePageLayoutSync(PageLayoutInput input) {
    if (input.bubbles.isEmpty) {
      return const [];
    }
    const analyzer = BubbleRoiAnalyzer();
    const typesetter = ContourTypesetter();

    img.Image? decoded;
    if (input.decodedRgba != null &&
        input.imageWidth > 0 &&
        input.imageHeight > 0 &&
        input.decodedRgba!.length >= input.imageWidth * input.imageHeight * 4) {
      final rgba = input.decodedRgba!;
      decoded = img.Image.fromBytes(
        width: input.imageWidth,
        height: input.imageHeight,
        bytes: rgba.buffer,
        bytesOffset: rgba.offsetInBytes,
        numChannels: 4,
      );
    } else if (input.encodedImageBytes != null &&
        input.encodedImageBytes!.isNotEmpty) {
      try {
        decoded = img.decodeImage(input.encodedImageBytes!);
      } catch (_) {
        decoded = null;
      }
      if (decoded == null && input.abortOnDecodeFailure) {
        return const [];
      }
    }

    final imgW = decoded?.width ?? input.imageWidth;
    final imgH = decoded?.height ?? input.imageHeight;

    // Split overlapping/shared twin-bubble safe boxes so neighboring bubbles
    // never collide during vertical/horizontal typesetting.
    final clippedSafeBoxes = DetectorOgkalu.computeClippedSafeBoxes(
      textBoxes: [for (final b in input.bubbles) b.textBox],
      bubbleBoxes: [for (final b in input.bubbles) b.bubbleBox],
    );

    final fields = <BubbleContourField>[];
    final patchBytesList = <Uint8List?>[];
    final patchRects = <Rect?>[];

    for (var i = 0; i < input.bubbles.length; i++) {
      final bubble = input.bubbles[i];
      final safeClip = input.bubbles.length > 1 ? clippedSafeBoxes[i] : null;
      if (decoded != null && !bubble.skipLayout) {
        final analyzed = analyzer.analyzeAndPatch(
          sourceImage: decoded,
          textBox: bubble.textBox,
          bubbleBox: bubble.bubbleBox,
          generatePatch: input.generatePatches && bubble.needsPatch,
          safeBoundsClip: safeClip,
          isFreeText: bubble.isFreeText,
          orientationHint: bubble.orientation,
          sourceText: bubble.sourceText,
        );
        fields.add(analyzed.field);
        patchBytesList.add(analyzed.patchPngBytes);
        patchRects.add(analyzed.patchRect);
      } else {
        fields.add(
          analyzer.buildSyntheticContour(
            textBox: bubble.textBox,
            bubbleBox: bubble.bubbleBox,
            imageWidth: imgW,
            imageHeight: imgH,
            safeBoundsClip: safeClip,
            inkArgb: bubble.cachedInkArgb,
            outlineArgb: bubble.cachedOutlineArgb,
            outlineWidthNorm: bubble.cachedOutlineWidthNorm,
            backdropArgb: bubble.cachedBackdropArgb,
            sourceEmNorm: bubble.cachedSourceEmNorm,
            sourceColPitchNorm: bubble.cachedSourceColPitchNorm,
            strokeRatioQ: bubble.cachedStrokeRatioQ,
            sourceColumnCount: bubble.cachedSourceColumnCount,
            orientation: bubble.orientation,
          ),
        );
        patchBytesList.add(null);
        patchRects.add(null);
      }
    }

    // Soft-anchor extreme outlier `sourceEmNorm` measurements on regular
    // dialogue bubbles when >= 3 valid dialogue measurements exist on the page.
    final dialogueEms = <double>[
      for (var i = 0; i < input.bubbles.length; i++)
        if (!input.bubbles[i].isFreeText &&
            input.bubbles[i].kind == BubbleKind.dialogue &&
            !fields[i].falsePositive &&
            fields[i].sourceEmNorm != null &&
            fields[i].sourceEmNorm! > 0)
          fields[i].sourceEmNorm!,
    ];
    if (dialogueEms.length >= 3) {
      dialogueEms.sort();
      final pageMedianEm = dialogueEms[dialogueEms.length ~/ 2];
      final minEm = pageMedianEm * 0.55;
      final maxEm = pageMedianEm * 1.90;
      for (var i = 0; i < input.bubbles.length; i++) {
        final bubble = input.bubbles[i];
        final field = fields[i];
        final em = field.sourceEmNorm;
        if (bubble.isFreeText ||
            bubble.kind != BubbleKind.dialogue ||
            field.falsePositive ||
            em == null ||
            em <= 0) {
          continue;
        }
        // Keep legitimately huge shout bubbles untouched if the text box
        // itself is very tall/wide relative to typical page text.
        final isLargeShoutBox =
            bubble.textBox.height > pageMedianEm * 12.0 &&
            bubble.textBox.width * (imgW / (imgH > 0 ? imgH : 1)) >
                pageMedianEm * 4.5;
        if (em > maxEm && !isLargeShoutBox) {
          fields[i] = field.copyWithSourceEm(maxEm);
        } else if (em < minEm) {
          fields[i] = field.copyWithSourceEm(minEm);
        }
      }
    }

    final unifiedFontSize = input.fontSizePolicy == FontSizePolicy.unifyPage
        ? typesetter.computeUnifiedPageFontSize(
            bubbles: [
              for (var i = 0; i < input.bubbles.length; i++)
                (
                  text: input.bubbles[i].translatedText,
                  textBox: input.bubbles[i].textBox,
                  bubbleBox: clippedSafeBoxes[i],
                ),
            ],
            imageWidth: imgW,
            imageHeight: imgH,
            fields: fields,
          )
        : null;

    final outputs = <BubbleLayoutOutput>[];
    for (var i = 0; i < input.bubbles.length; i++) {
      final bubble = input.bubbles[i];
      final field = fields[i];
      final patchPngBytes = patchBytesList[i];
      final patchRect = patchRects[i];
      final safeClip = clippedSafeBoxes[i];

      if (bubble.skipLayout) {
        outputs.add(
          BubbleLayoutOutput(
            bubbleId: bubble.bubbleId,
            glyphs: const [],
            inkArgb: field.inkArgb,
            usedFontSize: 0,
            hasAnalyzedInk: false,
            unifiedFontSizeNorm: unifiedFontSize,
            skippedLayout: true,
          ),
        );
        continue;
      }

      if (field.falsePositive) {
        outputs.add(
          BubbleLayoutOutput(
            bubbleId: bubble.bubbleId,
            glyphs: const [],
            inkArgb: field.inkArgb,
            usedFontSize: 0,
            falsePositive: true,
            hasAnalyzedInk: field.hasAnalyzedInk,
            unifiedFontSizeNorm: unifiedFontSize,
          ),
        );
        continue;
      }

      final effectiveSourceOrientation =
          field.detectedOrientation ?? bubble.orientation;
      final orientation = typesetter.resolveOrientation(
        effectiveSourceOrientation,
        input.horizontalPolicy,
        translatedText: bubble.translatedText,
      );
      final layout = typesetter.typeset(
        text: bubble.translatedText,
        textBox: bubble.textBox,
        bubbleBox: safeClip,
        field: field,
        orientation: orientation,
        imageWidth: imgW,
        imageHeight: imgH,
        baseFontSizeOverride: unifiedFontSize,
      );

      outputs.add(
        BubbleLayoutOutput(
          bubbleId: bubble.bubbleId,
          glyphs: layout.glyphs,
          inkArgb: field.inkArgb,
          outlineArgb: field.outlineArgb,
          outlineWidthNorm: field.outlineWidthNorm,
          backdropArgb: field.backdropArgb,
          sourceEmNorm: field.sourceEmNorm,
          sourceColPitchNorm: field.sourceColPitchNorm,
          strokeRatioQ: field.strokeRatioQ,
          sourceColumnCount: field.sourceColumnCount > 0
              ? field.sourceColumnCount
              : null,
          detectedOrientation: field.detectedOrientation,
          usedFontSize: layout.usedFontSize,
          patchPngBytes: patchPngBytes,
          patchRect: patchRect,
          overflowFallback: layout.overflowFallback,
          hasAnalyzedInk: field.hasAnalyzedInk,
          unifiedFontSizeNorm: unifiedFontSize,
        ),
      );
    }

    return outputs;
  }

  static Map<String, Object?> _isolateEntry(Map<String, Object?> payload) {
    final transfer = payload['imageData'] as TransferableTypedData?;
    final bytes = transfer?.materialize().asUint8List();
    final rgbaTransfer = payload['rgbaData'] as TransferableTypedData?;
    final rgba = rgbaTransfer?.materialize().asUint8List();
    final rawBubbles = payload['bubbles'] as List<Object?>;
    final bubbles = [
      for (final item in rawBubbles)
        BubbleLayoutInput.fromMap(item as Map<String, Object?>),
    ];

    final input = PageLayoutInput(
      imageWidth: payload['imageWidth'] as int,
      imageHeight: payload['imageHeight'] as int,
      bubbles: bubbles,
      encodedImageBytes: bytes,
      decodedRgba: rgba,
      fontSizePolicy: FontSizePolicy.values[payload['fontSizePolicy'] as int],
      horizontalPolicy:
          HorizontalTextPolicy.values[payload['horizontalPolicy'] as int],
      generatePatches: payload['generatePatches'] as bool,
      abortOnDecodeFailure: payload['abortOnDecodeFailure'] as bool? ?? false,
    );

    final outputs = computePageLayoutSync(input);
    final metas = <Map<String, Object?>>[];
    final patches = <TransferableTypedData?>[];
    for (final out in outputs) {
      metas.add(out.toMetaMap());
      patches.add(
        out.patchPngBytes == null
            ? null
            : TransferableTypedData.fromList([out.patchPngBytes!]),
      );
    }
    return {'metas': metas, 'patches': patches};
  }

  static List<BubbleLayoutOutput> _decodeResponse(
    Map<String, Object?> response,
  ) {
    final metas = response['metas'] as List<Object?>;
    final patches = response['patches'] as List<Object?>;
    final result = <BubbleLayoutOutput>[];
    for (var i = 0; i < metas.length; i++) {
      final patchTransfer = patches[i] as TransferableTypedData?;
      final patchBytes = patchTransfer?.materialize().asUint8List();
      result.add(
        BubbleLayoutOutput.fromMap(
          metas[i] as Map<String, Object?>,
          patchBytes: patchBytes,
        ),
      );
    }
    return result;
  }
}
