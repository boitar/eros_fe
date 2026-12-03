import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:image/image.dart' as img;

import '../contract/engine_ports.dart';
import '../contract/host.dart';
import '../contract/models.dart';
import '../contract/reader_translate_controller.dart';
import '../contract/settings.dart';
import '../contract/source.dart';
import '../engine/detector_ogkalu.dart';
import '../layout/layout_isolate.dart';
import '../layout/layout_models.dart';
import '../store/layer_repository.dart';
import '../store/patch_store.dart';
import 'lane_pool.dart';

/// Progress callback invoked as a page advances through pipeline stages.
typedef PageStageCallback = void Function(
  PageTranslatePhase phase, {
  double progress,
  List<Rect>? detectedBoxes,
  List<BubbleRender>? partialBubbles,
  String? revealedBubbleId,
});

/// Coordinates the 3-lane translation pipeline:
/// 1. `model` lane (concurrency 1): detect bubbles + OCR crops.
/// 2. `network` lane (concurrency 3): stream translations from provider.
/// 3. `render` lane (concurrency 1): contour layout + PNG patch generation.
class TranslateScheduler {
  TranslateScheduler({
    required this.lanes,
    required this.repository,
    required this.patchStore,
    required this.detector,
    required this.ocr,
    LayoutIsolateRunner? layoutRunner,
  }) : _layoutRunner = layoutRunner ?? const LayoutIsolateRunner();

  static const int priorityVisible = 0;
  static const int priorityRevisitRefresh = 5;
  static const int priorityPrefetchBase = 10;
  static const int priorityPrewarm = 50;

  final TranslateLanePool lanes;
  final LayerRepository repository;
  final PatchStore patchStore;
  final BubbleDetector detector;
  final MangaOcrEngine ocr;
  final LayoutIsolateRunner _layoutRunner;

  /// Runs detection + OCR on the `model` lane if no cached layer exists yet.
  Future<({TranslationLayer layer, Uint8List? imageBytes})>
  ensureDetectedLayer({
    required String gid,
    required TranslateImageRef imageRef,
    required String sourceLang,
    required int priority,
    required String tag,
    CancelToken? cancel,
    PageStageCallback? onStage,
  }) async {
    final cached = await repository.getLayer(imageRef.imageKey);
    if (cached != null) {
      return (layer: cached, imageBytes: null);
    }

    final handle = lanes.model
        .enqueue<({TranslationLayer layer, Uint8List bytes})>(
          priority: priority,
          tag: tag,
          action: () async {
            // Re-check cache in case an in-flight task just completed this image.
            final rechecked = await repository.getLayer(imageRef.imageKey);
            final bytes = await imageRef.loadBytes();
            if (rechecked != null) {
              return (layer: rechecked, bytes: bytes);
            }
            onStage?.call(PageTranslatePhase.detecting, progress: 0.15);

            final decoded = bytes.isNotEmpty ? img.decodeImage(bytes) : null;
            final width = decoded?.width ?? imageRef.width ?? 800;
            final height = decoded?.height ?? imageRef.height ?? 1200;
            final rgba = decoded != null
                ? _extractRgba(decoded)
                : Uint8List(width * height * 4);

            final detection = await detector.detect(
              DetectorInput(rgba, width, height),
            );
            final v1Bubbles = DetectorOgkalu.selectV1Bubbles(detection.boxes);
            onStage?.call(
              PageTranslatePhase.recognizing,
              progress: 0.35,
              detectedBoxes: [for (final b in v1Bubbles) b.textBox],
            );

            final crops = <OcrCrop>[];
            for (var i = 0; i < v1Bubbles.length; i++) {
              final b = v1Bubbles[i];
              final bubbleId = 'b$i';
              final orientation = b.textBox.height >= b.textBox.width * 1.15
                  ? TextOrientation.vertical
                  : TextOrientation.horizontal;
              crops.add(
                _cropGrayscale(
                  bubbleId: bubbleId,
                  rgba: rgba,
                  imgWidth: width,
                  imgHeight: height,
                  rect: b.textBox,
                  orientation: orientation,
                ),
              );
            }

            final recognized = <String, String>{};
            var doneCount = 0;
            await for (final line in ocr.recognize(crops, cancel: cancel)) {
              recognized[line.bubbleId] = line.text.trim();
              doneCount++;
              if (crops.isNotEmpty) {
                onStage?.call(
                  PageTranslatePhase.recognizing,
                  progress: 0.35 + (doneCount / crops.length) * 0.25,
                );
              }
            }

            final bubbles = <TranslationBubble>[];
            for (var i = 0; i < v1Bubbles.length; i++) {
              final b = v1Bubbles[i];
              final id = 'b$i';
              final text = recognized[id] ?? '';
              if (text.isEmpty) {
                continue;
              }
              final orientation = b.textBox.height >= b.textBox.width * 1.15
                  ? TextOrientation.vertical
                  : TextOrientation.horizontal;
              bubbles.add(
                TranslationBubble(
                  id: id,
                  order: bubbles.length,
                  kind: b.kind,
                  textBox: b.textBox,
                  bubbleBox: b.bubbleBox,
                  orientation: orientation,
                  sourceText: text,
                ),
              );
            }

            final layer = TranslationLayer(
              imageKey: imageRef.imageKey,
              gid: gid,
              ser: imageRef.ser,
              imageWidth: width,
              imageHeight: height,
              detectorId: detector.id,
              ocrId: ocr.id,
              sourceLang: sourceLang,
              bubbles: bubbles,
              updatedAt: DateTime.now().toUtc(),
            );
            await repository.saveLayer(layer);
            return (layer: layer, bytes: bytes);
          },
        );

    final out = await handle.future;
    return (layer: out.layer, imageBytes: out.bytes);
  }

  /// Runs translation on the `network` lane and persists a new version under
  /// `provider.resultKeyFor(targetLang)`.
  Future<TranslationLayer> translateLayer({
    required TranslationLayer layer,
    required TranslateProvider provider,
    required String targetLang,
    required int priority,
    required String tag,
    bool forceRetranslate = false,
    List<String> context = const [],
    List<String>? onlyBubbleIds,
    CancelToken? cancel,
    void Function(String bubbleId, String text, double progress)? onChunk,
  }) async {
    final resultKey = provider.resultKeyFor(targetLang);
    List<TranslationBubble> targetBubbles;
    if (onlyBubbleIds != null) {
      targetBubbles = layer.bubbles
          .where((b) => onlyBubbleIds.contains(b.id))
          .toList();
    } else if (!forceRetranslate && layer.results.containsKey(resultKey)) {
      final staleIds = staleBubbleIdsFor(layer, resultKey);
      if (staleIds.isEmpty) {
        return layer;
      }
      targetBubbles = layer.bubbles
          .where((b) => staleIds.contains(b.id))
          .toList();
    } else {
      targetBubbles = layer.bubbles;
    }
    if (targetBubbles.isEmpty) {
      return layer;
    }

    final handle = lanes.network.enqueue<TranslationLayer>(
      priority: priority,
      tag: tag,
      action: () async {
        final req = TranslatePageRequest(
          gid: layer.gid,
          ser: layer.ser,
          from: layer.sourceLang,
          to: targetLang,
          segments: [
            for (final b in targetBubbles)
              SourceSegment(b.id, b.sourceText, b.kind),
          ],
          context: context,
        );

        final existingTexts =
            layer.results[resultKey]?.currentVersion.texts ?? const {};
        final existingRevs =
            layer.results[resultKey]?.currentVersion.ocrRevisions ?? const {};
        final translatedTexts = Map<String, String>.from(existingTexts);
        final ocrRevisions = Map<String, int>.from(existingRevs);
        for (final b in targetBubbles) {
          ocrRevisions[b.id] = b.ocrRevision;
        }

        final costCny = await provider.estimateCostCny(req);
        var received = 0;
        await for (final chunk in provider.translatePage(req, cancel: cancel)) {
          translatedTexts[chunk.bubbleId] = chunk.text;
          received++;
          final progress = 0.60 + (received / targetBubbles.length) * 0.25;
          onChunk?.call(chunk.bubbleId, chunk.text, progress);
        }

        final version = TranslationVersion(
          texts: translatedTexts,
          createdAt: DateTime.now().toUtc(),
          ocrRevisions: ocrRevisions,
          costCny: costCny,
          model: provider.config.model,
        );
        final saved = await repository.upsertSourceVersion(
          layer.imageKey,
          resultKey: resultKey,
          sourceId: provider.config.id,
          version: version,
        );
        return saved ?? layer;
      },
    );

    return handle.future;
  }

  /// Runs contour layout & PNG patch generation on the `render` lane.
  Future<({TranslationLayer layer, List<BubbleRender> renders})> renderLayer({
    required TranslationLayer layer,
    required ResultKey resultKey,
    required ImageTranslateSettings settings,
    required int priority,
    required String tag,
    Uint8List? imageBytes,
    Future<Uint8List> Function()? loadBytesIfNeeded,
  }) async {
    if (layer.bubbles.isEmpty) {
      return (layer: layer, renders: const <BubbleRender>[]);
    }

    final handle = lanes.render
        .enqueue<({TranslationLayer layer, List<BubbleRender> renders})>(
          priority: priority,
          tag: tag,
          action: () async {
            final needsPatches = layer.bubbles.any((b) => b.patchFile == null);
            Uint8List? bytes = imageBytes;
            if (needsPatches && bytes == null && loadBytesIfNeeded != null) {
              bytes = await loadBytesIfNeeded();
            }

            final inputs = <BubbleLayoutInput>[];
            for (final b in layer.bubbles) {
              final text = resolveFreshBubbleText(layer, b, resultKey);
              if (text == null || text.isEmpty) {
                continue;
              }
              inputs.add(
                BubbleLayoutInput(
                  bubbleId: b.id,
                  order: b.order,
                  kind: b.kind,
                  textBox: b.textBox,
                  bubbleBox: b.bubbleBox,
                  orientation: b.orientation,
                  sourceText: b.sourceText,
                  translatedText: text,
                ),
              );
            }

            if (inputs.isEmpty) {
              return (layer: layer, renders: const <BubbleRender>[]);
            }

            final outputs = await _layoutRunner.runPageLayout(
              PageLayoutInput(
                imageWidth: layer.imageWidth,
                imageHeight: layer.imageHeight,
                bubbles: inputs,
                encodedImageBytes: needsPatches ? bytes : null,
                fontSizePolicy: settings.fontSize,
                horizontalPolicy: settings.horizontal,
                generatePatches: needsPatches && bytes != null,
              ),
            );

            final outputById = {for (final o in outputs) o.bubbleId: o};
            final updatedBubbles = <TranslationBubble>[];
            var layerModified = false;

            for (final bubble in layer.bubbles) {
              final out = outputById[bubble.id];
              if (out == null || out.falsePositive) {
                updatedBubbles.add(bubble);
                continue;
              }
              var patchFile = bubble.patchFile;
              var patchRect = bubble.patchRect;
              if (patchFile == null && out.patchPngBytes != null) {
                patchFile = await patchStore.savePatch(
                  gid: layer.gid,
                  imageKey: layer.imageKey,
                  bubbleId: bubble.id,
                  pngBytes: out.patchPngBytes!,
                );
                patchRect = out.patchRect;
                layerModified = true;
              }
              final nextInk = out.inkArgb;
              if (bubble.inkArgb != nextInk) {
                layerModified = true;
              }
              updatedBubbles.add(
                TranslationBubble(
                  id: bubble.id,
                  order: bubble.order,
                  kind: bubble.kind,
                  textBox: bubble.textBox,
                  bubbleBox: bubble.bubbleBox,
                  orientation: bubble.orientation,
                  sourceText: bubble.sourceText,
                  ocrRevision: bubble.ocrRevision,
                  inkArgb: nextInk,
                  patchFile: patchFile,
                  patchRect: patchRect,
                ),
              );
            }

            var finalLayer = layer;
            if (layerModified) {
              finalLayer = layer.copyWith(
                bubbles: updatedBubbles,
                updatedAt: DateTime.now().toUtc(),
              );
              await repository.saveLayer(finalLayer);
            }

            final renders = <BubbleRender>[];
            for (final bubble in finalLayer.bubbles) {
              final out = outputById[bubble.id];
              final resolvedText = resolveFreshBubbleText(
                finalLayer,
                bubble,
                resultKey,
              );
              if (out == null || out.falsePositive || resolvedText == null) {
                continue;
              }
              final pin = finalLayer.pins[bubble.id];
              final pinValid = _isPinActiveForBubble(
                finalLayer,
                bubble,
                pin,
                resultKey,
              );
              final effectiveKey = pinValid
                  ? (pin?.resultKey ?? resultKey)
                  : resultKey;
              final sourceResult = finalLayer.results[effectiveKey];
              final versionCount = sourceResult?.versions.length ?? 1;
              final version = pinValid
                  ? (pin?.version ?? sourceResult?.current ?? 0)
                  : (sourceResult?.current ?? 0);

              renders.add(
                BubbleRender(
                  bubbleId: bubble.id,
                  order: bubble.order,
                  textBox: bubble.textBox,
                  text: resolvedText,
                  sourceText: bubble.sourceText,
                  glyphs: out.glyphs,
                  inkArgb: bubble.inkArgb ?? out.inkArgb,
                  resultKey: effectiveKey,
                  version: version.clamp(0, versionCount - 1),
                  versionCount: versionCount,
                  patchFile: bubble.patchFile,
                  patchRect: bubble.patchRect,
                  pinned: pinValid,
                  overflowFallback: out.overflowFallback,
                ),
              );
            }

            return (layer: finalLayer, renders: renders);
          },
        );

    return handle.future;
  }

  /// Detail-page prewarm: runs detect + OCR + translate ONLY (never layout or
  /// patch rendering) at low priority.
  Future<void> prewarmPage1({
    required GalleryPrewarmRequest request,
    required TranslateProvider provider,
    required String targetLang,
    required CancelToken cancel,
  }) async {
    final tag = 'prewarm:${request.gid}';
    final sourceLang = normalizeGalleryLanguage(request.galleryLanguage);
    final detected = await ensureDetectedLayer(
      gid: request.gid,
      imageRef: request.firstImage,
      sourceLang: sourceLang,
      priority: priorityPrewarm,
      tag: tag,
      cancel: cancel,
    );
    if (cancel.isCancelled) {
      return;
    }
    await translateLayer(
      layer: detected.layer,
      provider: provider,
      targetLang: targetLang,
      priority: priorityPrewarm,
      tag: tag,
      cancel: cancel,
    );
  }

  /// Re-runs OCR for a single bubble and increments its `ocrRevision`.
  Future<TranslationLayer?> rerecognizeSingleBubble({
    required TranslationLayer layer,
    required String bubbleId,
    required TranslateImageRef imageRef,
    required String tag,
  }) async {
    final bubble = layer.bubbles.where((b) => b.id == bubbleId).firstOrNull;
    if (bubble == null) {
      return null;
    }
    final handle = lanes.model.enqueue<TranslationLayer?>(
      priority: priorityVisible,
      tag: tag,
      action: () async {
        final bytes = await imageRef.loadBytes();
        final decoded = bytes.isNotEmpty ? img.decodeImage(bytes) : null;
        final width = decoded?.width ?? layer.imageWidth;
        final height = decoded?.height ?? layer.imageHeight;
        final rgba = decoded != null
            ? _extractRgba(decoded)
            : Uint8List(width * height * 4);
        final crop = _cropGrayscale(
          bubbleId: bubble.id,
          rgba: rgba,
          imgWidth: width,
          imgHeight: height,
          rect: bubble.textBox,
          orientation: bubble.orientation,
        );
        final lines = await ocr.recognize([crop]).toList();
        final newText = lines.isEmpty
            ? bubble.sourceText
            : lines.first.text.trim();
        return repository.updateBubbleOcr(
          layer.imageKey,
          bubbleId: bubbleId,
          sourceText: newText.isEmpty ? bubble.sourceText : newText,
        );
      },
    );
    return handle.future;
  }

  static bool _isPinActiveForBubble(
    TranslationLayer layer,
    TranslationBubble bubble,
    BubblePin? pin,
    ResultKey defaultResultKey,
  ) {
    if (pin == null) {
      return false;
    }
    if (pin.editedText != null) {
      return true;
    }
    final key = pin.resultKey ?? defaultResultKey;
    final res = layer.results[key];
    if (res == null) {
      return false;
    }
    final idx = pin.version ?? res.current;
    if (idx < 0 || idx >= res.versions.length) {
      return false;
    }
    return isVersionFreshForBubble(res.versions[idx], bubble);
  }

  static String normalizeGalleryLanguage(String? galleryLanguage) {
    final lower = (galleryLanguage ?? '').trim().toLowerCase();
    if (lower.isEmpty ||
        lower == 'japanese' ||
        lower == 'ja' ||
        lower == 'jp') {
      return 'ja';
    }
    if (lower.startsWith('english') || lower == 'en') {
      return 'en';
    }
    if (lower.startsWith('korean') || lower == 'ko') {
      return 'ko';
    }
    if (lower.startsWith('chinese') || lower.startsWith('zh')) {
      return 'zh-Hans';
    }
    return lower;
  }

  static Uint8List _extractRgba(img.Image image) {
    final w = image.width;
    final h = image.height;
    final out = Uint8List(w * h * 4);
    var offset = 0;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final p = image.getPixel(x, y);
        out[offset++] = p.r.toInt().clamp(0, 255);
        out[offset++] = p.g.toInt().clamp(0, 255);
        out[offset++] = p.b.toInt().clamp(0, 255);
        out[offset++] = p.a.toInt().clamp(0, 255);
      }
    }
    return out;
  }

  static OcrCrop _cropGrayscale({
    required String bubbleId,
    required Uint8List rgba,
    required int imgWidth,
    required int imgHeight,
    required Rect rect,
    required TextOrientation orientation,
  }) {
    final x0 = (rect.left * imgWidth).floor().clamp(0, imgWidth - 1);
    final y0 = (rect.top * imgHeight).floor().clamp(0, imgHeight - 1);
    final x1 = (rect.right * imgWidth).ceil().clamp(x0 + 1, imgWidth);
    final y1 = (rect.bottom * imgHeight).ceil().clamp(y0 + 1, imgHeight);
    final w = x1 - x0;
    final h = y1 - y0;
    final gray = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      final sy = y0 + y;
      for (var x = 0; x < w; x++) {
        final sx = x0 + x;
        final idx = (sy * imgWidth + sx) * 4;
        final r = rgba[idx];
        final g = rgba[idx + 1];
        final b = rgba[idx + 2];
        gray[y * w + x] = ((r * 77 + g * 150 + b * 29) >> 8).clamp(0, 255);
      }
    }
    return OcrCrop(bubbleId, gray, w, h, orientation);
  }
}
