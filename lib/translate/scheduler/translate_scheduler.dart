import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;
import 'dart:ui' as ui show ImageByteFormat, instantiateImageCodec;

import 'package:image/image.dart' as img;

import '../contract/engine_ports.dart';
import '../contract/host.dart';
import '../contract/language_utils.dart';
import '../contract/models.dart';
import '../contract/reader_translate_controller.dart';
import '../contract/settings.dart';
import '../contract/source.dart';
import '../engine/detector_ogkalu.dart';
import '../engine/sfx_filter.dart';
import '../layout/chamfer_field.dart';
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

  /// Returns true when [cached] is missing, came from an older pipeline
  /// version (< [TranslationLayer.currentPipelineVersion]), or was detected
  /// with `freeText = off` while the user now wants out-of-bubble text.
  static bool needsDetectionUpgrade(
    TranslationLayer? cached,
    FreeTextPolicy freeTextPolicy,
  ) {
    if (cached == null) {
      return true;
    }
    if (cached.pipelineVersion < TranslationLayer.currentPipelineVersion) {
      return true;
    }
    if (cached.freeTextPolicy == FreeTextPolicy.off.name &&
        freeTextPolicy != FreeTextPolicy.off) {
      return true;
    }
    return false;
  }

  /// Filters [layer.bubbles] according to [freeTextPolicy]:
  /// - [FreeTextPolicy.off]: bubble text only.
  /// - [FreeTextPolicy.dialogueOnly]: bubble text + non-SFX out-of-bubble text.
  /// - [FreeTextPolicy.all]: bubble text + all out-of-bubble text.
  static List<TranslationBubble> visibleBubblesFor(
    TranslationLayer layer,
    FreeTextPolicy freeTextPolicy,
  ) {
    return switch (freeTextPolicy) {
      FreeTextPolicy.off => [
        for (final b in layer.bubbles)
          if (!b.isFreeText) b,
      ],
      FreeTextPolicy.dialogueOnly => [
        for (final b in layer.bubbles)
          if (!b.isFreeText || !b.isLikelySfx) b,
      ],
      FreeTextPolicy.all => layer.bubbles,
    };
  }

  /// Runs detection + OCR on the `model` lane if no up-to-date cached layer
  /// exists yet. Automatically upgrades legacy v1/v2 layers while preserving
  /// user manual [BubblePin.editedText] pins.
  Future<
    ({TranslationLayer layer, Uint8List? imageBytes, Uint8List? decodedRgba})
  >
  ensureDetectedLayer({
    required String gid,
    required TranslateImageRef imageRef,
    required String sourceLang,
    required int priority,
    required String tag,
    FreeTextPolicy freeTextPolicy = FreeTextPolicy.dialogueOnly,
    CancelToken? cancel,
    PageStageCallback? onStage,
  }) async {
    final cached = await repository.getLayer(imageRef.imageKey);
    if (cached != null && !needsDetectionUpgrade(cached, freeTextPolicy)) {
      return (layer: cached, imageBytes: null, decodedRgba: null);
    }

    final handle = lanes.model
        .enqueue<
          ({TranslationLayer layer, Uint8List bytes, Uint8List? decodedRgba})
        >(
          priority: priority,
          tag: tag,
          action: () async {
            // Re-check cache in case an in-flight task just completed this image.
            final rechecked = await repository.getLayer(imageRef.imageKey);
            final bytes = await imageRef.loadBytes();
            if (rechecked != null &&
                !needsDetectionUpgrade(rechecked, freeTextPolicy)) {
              return (layer: rechecked, bytes: bytes, decodedRgba: null);
            }
            onStage?.call(PageTranslatePhase.detecting, progress: 0.15);

            final decoded = await decodeImageToRgba(bytes);
            final width = decoded.width;
            final height = decoded.height;
            final rgba = decoded.rgba;

            final detection = await detector.detect(
              DetectorInput(rgba, width, height),
            );
            final selected = DetectorOgkalu.selectBubbles(
              detection.boxes,
              freeTextPolicy: freeTextPolicy,
            );
            onStage?.call(
              PageTranslatePhase.recognizing,
              progress: 0.35,
              detectedBoxes: [for (final b in selected) b.textBox],
            );

            final allRects = [for (final b in selected) b.textBox];
            final orientations = <TextOrientation>[];
            final crops = <OcrCrop>[];
            for (var i = 0; i < selected.length; i++) {
              final b = selected[i];
              final bubbleId = 'b$i';
              final orientation =
                  BubbleRoiAnalyzer.detectTextOrientationFromRgba(
                    rgba: rgba,
                    imgWidth: width,
                    imgHeight: height,
                    textBox: b.textBox,
                  );
              orientations.add(orientation);
              final siblings = <Rect>[
                for (var j = 0; j < allRects.length; j++)
                  if (j != i) allRects[j],
              ];
              crops.add(
                cropGrayscaleForOcr(
                  bubbleId: bubbleId,
                  rgba: rgba,
                  imgWidth: width,
                  imgHeight: height,
                  rect: b.textBox,
                  orientation: orientation,
                  siblingRects: siblings,
                ),
              );
            }

            final recognized = <String, String>{};
            final confidences = <String, double>{};
            var doneCount = 0;
            await for (final line in ocr.recognize(crops, cancel: cancel)) {
              recognized[line.bubbleId] = _sanitizeOcrText(line.text);
              confidences[line.bubbleId] = line.confidence;
              doneCount++;
              if (crops.isNotEmpty) {
                onStage?.call(
                  PageTranslatePhase.recognizing,
                  progress: 0.35 + (doneCount / crops.length) * 0.25,
                );
              }
            }

            final bubbles = <TranslationBubble>[];
            for (var i = 0; i < selected.length; i++) {
              final b = selected[i];
              final id = 'b$i';
              final text = recognized[id] ?? '';
              if (text.isEmpty) {
                continue;
              }
              final isFree = b.isFreeText;
              final likelySfx =
                  isFree &&
                  isLikelySfxText(text, confidence: confidences[id] ?? 1.0);
              bubbles.add(
                TranslationBubble(
                  id: id,
                  order: bubbles.length,
                  kind: b.kind,
                  textBox: b.textBox,
                  bubbleBox: b.bubbleBox,
                  orientation: orientations[i],
                  sourceText: text,
                  isFreeText: isFree,
                  isLikelySfx: likelySfx,
                ),
              );
            }

            final normalizedSource = normalizeTranslateLanguageTag(sourceLang);
            final resolvedSourceLang =
                normalizedSource ??
                inferSourceLanguageFromTexts(
                  bubbles.map((b) => b.sourceText),
                  fallback: 'ja',
                );

            final migratedPins = rechecked != null
                ? _migrateManualPins(rechecked, bubbles)
                : const <String, BubblePin>{};

            final layer = TranslationLayer(
              imageKey: imageRef.imageKey,
              gid: gid,
              ser: imageRef.ser,
              imageWidth: width,
              imageHeight: height,
              detectorId: detector.id,
              ocrId: ocr.id,
              sourceLang: resolvedSourceLang,
              bubbles: bubbles,
              pins: migratedPins,
              pipelineVersion: TranslationLayer.currentPipelineVersion,
              freeTextPolicy: freeTextPolicy.name,
              updatedAt: DateTime.now().toUtc(),
            );
            await repository.saveLayer(layer);
            return (layer: layer, bytes: bytes, decodedRgba: rgba);
          },
        );

    final out = await handle.future;
    return (
      layer: out.layer,
      imageBytes: out.bytes,
      decodedRgba: out.decodedRgba,
    );
  }

  /// Runs translation on the `network` lane and persists a new version under
  /// `provider.resultKeyFor(targetLang)`.
  Future<TranslationLayer> translateLayer({
    required TranslationLayer layer,
    required TranslateProvider provider,
    required String targetLang,
    required int priority,
    required String tag,
    FreeTextPolicy freeTextPolicy = FreeTextPolicy.dialogueOnly,
    bool forceRetranslate = false,
    List<String> context = const [],
    List<String>? onlyBubbleIds,
    CancelToken? cancel,
    void Function(String bubbleId, String text, double progress)? onChunk,
  }) async {
    final resultKey = provider.resultKeyFor(targetLang);
    final visibleBubbles = visibleBubblesFor(layer, freeTextPolicy);
    final visibleIds = <String>{for (final b in visibleBubbles) b.id};
    List<TranslationBubble> targetBubbles;
    if (onlyBubbleIds != null) {
      targetBubbles = layer.bubbles
          .where((b) => onlyBubbleIds.contains(b.id))
          .toList();
    } else if (!forceRetranslate && layer.results.containsKey(resultKey)) {
      final staleIds = staleBubbleIdsFor(
        layer,
        resultKey,
        onlyBubbleIds: visibleIds,
      );
      if (staleIds.isEmpty) {
        return layer;
      }
      targetBubbles = visibleBubbles
          .where((b) => staleIds.contains(b.id))
          .toList();
    } else {
      targetBubbles = visibleBubbles;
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

        final sourceById = {for (final b in targetBubbles) b.id: b.sourceText};
        final updatedThisRun = <String, String>{};
        final costCny = await provider.estimateCostCny(req);
        var received = 0;
        await for (final chunk in provider.translatePage(req, cancel: cancel)) {
          final src = sourceById[chunk.bubbleId];
          if (src != null &&
              src.trim().isNotEmpty &&
              chunk.text.trim().isEmpty) {
            continue;
          }
          translatedTexts[chunk.bubbleId] = chunk.text;
          updatedThisRun[chunk.bubbleId] = chunk.text;
          received++;
          final progress = 0.60 + (received / targetBubbles.length) * 0.25;
          onChunk?.call(chunk.bubbleId, chunk.text, progress);
        }

        for (final b in targetBubbles) {
          if (b.sourceText.trim().isNotEmpty) {
            final translated = updatedThisRun[b.id];
            if (translated == null || translated.trim().isEmpty) {
              throw const SourceUnavailable(
                'Translation provider returned empty translation',
              );
            }
          }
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
    Uint8List? decodedRgba,
    Future<Uint8List> Function()? loadBytesIfNeeded,
  }) async {
    final visibleBubbles = visibleBubblesFor(layer, settings.freeText);
    if (visibleBubbles.isEmpty) {
      return (layer: layer, renders: const <BubbleRender>[]);
    }

    final handle = lanes.render
        .enqueue<({TranslationLayer layer, List<BubbleRender> renders})>(
          priority: priority,
          tag: tag,
          action: () async {
            // Rebuild patches when missing OR stored in legacy v1/v2 format so
            // upgrading to v3 color/outline/ink patches requires no manual clear.
            final needsPatches = visibleBubbles.any(
              (b) => !PatchStore.isCurrentPatchFile(b.patchFile),
            );
            Uint8List? bytes = imageBytes;
            Uint8List? rgba = decodedRgba;
            var resolvedWidth = layer.imageWidth;
            var resolvedHeight = layer.imageHeight;
            if (needsPatches &&
                rgba == null &&
                bytes == null &&
                loadBytesIfNeeded != null) {
              bytes = await loadBytesIfNeeded();
            }
            if (needsPatches &&
                rgba == null &&
                bytes != null &&
                bytes.isNotEmpty) {
              // Ensure formats not supported by pure-Dart `package:image`
              // (such as AVIF/HEIC/extended WebP) still get real v3 patches
              // via Flutter's native codec fallback.
              img.Image? pureDecoded;
              try {
                pureDecoded = img.decodeImage(bytes);
              } catch (_) {
                pureDecoded = null;
              }
              if (pureDecoded == null) {
                try {
                  final nativeDecoded = await decodeImageToRgba(bytes);
                  rgba = nativeDecoded.rgba;
                  resolvedWidth = nativeDecoded.width;
                  resolvedHeight = nativeDecoded.height;
                } catch (_) {
                  // Fall back to synthetic contour if native decode fails.
                }
              }
            }

            final inputs = <BubbleLayoutInput>[];
            for (final b in visibleBubbles) {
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
                  isFreeText: b.isFreeText,
                  cachedInkArgb: b.inkArgb,
                  cachedOutlineArgb: b.outlineArgb,
                  cachedOutlineWidthNorm: b.outlineWidthNorm,
                  cachedBackdropArgb: b.backdropArgb,
                  cachedSourceEmNorm: b.sourceEmNorm,
                  cachedSourceColPitchNorm: b.sourceColPitchNorm,
                  cachedStrokeRatioQ: b.strokeRatioQ,
                  cachedSourceColumnCount: b.sourceColumnCount,
                ),
              );
            }

            if (inputs.isEmpty) {
              return (layer: layer, renders: const <BubbleRender>[]);
            }

            final hasSourcePixels = rgba != null || bytes != null;
            final outputs = await _layoutRunner.runPageLayout(
              PageLayoutInput(
                imageWidth: resolvedWidth,
                imageHeight: resolvedHeight,
                bubbles: inputs,
                encodedImageBytes: needsPatches && rgba == null ? bytes : null,
                decodedRgba: needsPatches ? rgba : null,
                fontSizePolicy: settings.fontSize,
                horizontalPolicy: settings.horizontal,
                generatePatches: needsPatches && hasSourcePixels,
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
              if (!PatchStore.isCurrentPatchFile(patchFile) &&
                  out.patchPngBytes != null) {
                patchFile = await patchStore.savePatch(
                  gid: layer.gid,
                  imageKey: layer.imageKey,
                  bubbleId: bubble.id,
                  pngBytes: out.patchPngBytes!,
                );
                patchRect = out.patchRect;
                layerModified = true;
              }
              final nextInk = out.hasAnalyzedInk ? out.inkArgb : bubble.inkArgb;
              final nextOutline = out.hasAnalyzedInk
                  ? out.outlineArgb
                  : bubble.outlineArgb;
              final nextOutlineWidth = out.hasAnalyzedInk
                  ? out.outlineWidthNorm
                  : bubble.outlineWidthNorm;
              final nextBackdrop = out.hasAnalyzedInk
                  ? out.backdropArgb
                  : bubble.backdropArgb;
              final nextSourceEm = out.hasAnalyzedInk
                  ? (out.sourceEmNorm ?? bubble.sourceEmNorm)
                  : bubble.sourceEmNorm;
              final nextSourceColPitch = out.hasAnalyzedInk
                  ? (out.sourceColPitchNorm ?? bubble.sourceColPitchNorm)
                  : bubble.sourceColPitchNorm;
              final nextStrokeRatioQ = out.hasAnalyzedInk
                  ? (out.strokeRatioQ ?? bubble.strokeRatioQ)
                  : bubble.strokeRatioQ;
              final nextSourceColCount = out.hasAnalyzedInk
                  ? (out.sourceColumnCount ?? bubble.sourceColumnCount)
                  : bubble.sourceColumnCount;
              final nextOrientation =
                  out.hasAnalyzedInk && out.detectedOrientation != null
                  ? out.detectedOrientation!
                  : bubble.orientation;

              if (out.hasAnalyzedInk &&
                  (bubble.inkArgb != nextInk ||
                      bubble.outlineArgb != nextOutline ||
                      bubble.outlineWidthNorm != nextOutlineWidth ||
                      bubble.backdropArgb != nextBackdrop ||
                      bubble.sourceEmNorm != nextSourceEm ||
                      bubble.sourceColPitchNorm != nextSourceColPitch ||
                      bubble.strokeRatioQ != nextStrokeRatioQ ||
                      bubble.sourceColumnCount != nextSourceColCount ||
                      bubble.orientation != nextOrientation)) {
                layerModified = true;
              }

              updatedBubbles.add(
                TranslationBubble(
                  id: bubble.id,
                  order: bubble.order,
                  kind: bubble.kind,
                  textBox: bubble.textBox,
                  bubbleBox: bubble.bubbleBox,
                  orientation: nextOrientation,
                  sourceText: bubble.sourceText,
                  ocrRevision: bubble.ocrRevision,
                  inkArgb: nextInk,
                  outlineArgb: nextOutline,
                  outlineWidthNorm: nextOutlineWidth,
                  backdropArgb: nextBackdrop,
                  sourceEmNorm: nextSourceEm,
                  sourceColPitchNorm: nextSourceColPitch,
                  strokeRatioQ: nextStrokeRatioQ,
                  sourceColumnCount: nextSourceColCount,
                  isFreeText: bubble.isFreeText,
                  isLikelySfx: bubble.isLikelySfx,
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

            final visibleAfter = visibleBubblesFor(
              finalLayer,
              settings.freeText,
            );
            final renders = <BubbleRender>[];
            for (final bubble in visibleAfter) {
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
                  outlineArgb: out.hasAnalyzedInk
                      ? out.outlineArgb
                      : bubble.outlineArgb,
                  outlineWidthNorm: out.hasAnalyzedInk
                      ? out.outlineWidthNorm
                      : bubble.outlineWidthNorm,
                  backdropArgb: out.hasAnalyzedInk
                      ? out.backdropArgb
                      : bubble.backdropArgb,
                  isFreeText: bubble.isFreeText,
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
    FreeTextPolicy freeTextPolicy = FreeTextPolicy.dialogueOnly,
  }) async {
    final tag = 'prewarm:${request.gid}';
    final sourceLang = normalizeGalleryLanguage(request.galleryLanguage);
    final detected = await ensureDetectedLayer(
      gid: request.gid,
      imageRef: request.firstImage,
      sourceLang: sourceLang,
      priority: priorityPrewarm,
      tag: tag,
      freeTextPolicy: freeTextPolicy,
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
      freeTextPolicy: freeTextPolicy,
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
        final decoded = await decodeImageToRgba(bytes);
        final width = decoded.width;
        final height = decoded.height;
        final rgba = decoded.rgba;
        final siblings = <Rect>[
          for (final other in layer.bubbles)
            if (other.id != bubble.id) other.textBox,
        ];
        final crop = cropGrayscaleForOcr(
          bubbleId: bubble.id,
          rgba: rgba,
          imgWidth: width,
          imgHeight: height,
          rect: bubble.textBox,
          orientation: bubble.orientation,
          siblingRects: siblings,
        );
        final lines = await ocr.recognize([crop]).toList();
        final newText = lines.isEmpty
            ? bubble.sourceText
            : _sanitizeOcrText(lines.first.text);
        return repository.updateBubbleOcr(
          layer.imageKey,
          bubbleId: bubbleId,
          sourceText: newText.isEmpty ? bubble.sourceText : newText,
        );
      },
    );
    return handle.future;
  }

  /// Preserves user manual [BubblePin.editedText] pins when upgrading an older
  /// layer by matching old bubbles to new bubbles via IoU >= 0.45.
  static Map<String, BubblePin> _migrateManualPins(
    TranslationLayer previous,
    List<TranslationBubble> nextBubbles,
  ) {
    if (previous.pins.isEmpty || nextBubbles.isEmpty) {
      return const <String, BubblePin>{};
    }
    final oldById = {for (final b in previous.bubbles) b.id: b};
    final migrated = <String, BubblePin>{};
    final claimedNewIds = <String>{};
    for (final entry in previous.pins.entries) {
      final pin = entry.value;
      if (pin.editedText == null) {
        continue;
      }
      final oldBubble = oldById[entry.key];
      if (oldBubble == null) {
        continue;
      }
      TranslationBubble? bestMatch;
      var bestIou = 0.45;
      for (final candidate in nextBubbles) {
        if (claimedNewIds.contains(candidate.id)) {
          continue;
        }
        final iou = _rectIou(oldBubble.textBox, candidate.textBox);
        if (iou >= bestIou) {
          bestIou = iou;
          bestMatch = candidate;
        }
      }
      if (bestMatch != null) {
        claimedNewIds.add(bestMatch.id);
        migrated[bestMatch.id] = BubblePin(
          bubbleId: bestMatch.id,
          editedText: pin.editedText,
        );
      }
    }
    return migrated;
  }

  static double _rectIou(Rect a, Rect b) {
    final inter = a.intersect(b);
    if (inter.width <= 0 || inter.height <= 0) {
      return 0;
    }
    final interArea = inter.width * inter.height;
    final unionArea = a.width * a.height + b.width * b.height - interArea;
    if (unionArea <= 0) {
      return 0;
    }
    return interArea / unionArea;
  }

  static final RegExp _excessiveDotsPattern = RegExp(r'[・…\.。]{6,}');
  static final RegExp _excessiveDashPattern = RegExp(r'[ー〜~―\-]{6,}');

  /// Collapses occasional MangaOCR decoder repetition loops on tiny noisy text
  /// (e.g. `ろうか・・・・・・・・・・...`) into clean ellipsis.
  static String _sanitizeOcrText(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    return trimmed
        .replaceAll(_excessiveDotsPattern, '……')
        .replaceAll(_excessiveDashPattern, 'ーー');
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

  static String normalizeGalleryLanguage(String? galleryLanguage) =>
      normalizeTranslateLanguageTag(galleryLanguage) ?? 'ja';

  /// Decodes image bytes to RGBA pixels. Tries pure-Dart `package:image` first,
  /// then falls back to Flutter's native codec (which supports WebP / AVIF /
  /// HEIC / JPG / PNG). Throws [LocalRecognitionFailed] on empty or corrupt
  /// bytes instead of synthesizing a blank image.
  static Future<({Uint8List rgba, int width, int height})> decodeImageToRgba(
    Uint8List bytes,
  ) async {
    if (bytes.isEmpty) {
      throw const LocalRecognitionFailed('Empty image bytes');
    }
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded != null && decoded.width > 0 && decoded.height > 0) {
        return (
          rgba: _extractRgba(decoded),
          width: decoded.width,
          height: decoded.height,
        );
      }
    } catch (_) {
      // Fall through to Flutter's native image codec.
    }

    try {
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        final frame = await codec.getNextFrame();
        final uiImage = frame.image;
        try {
          final byteData = await uiImage.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          if (byteData != null && uiImage.width > 0 && uiImage.height > 0) {
            return (
              rgba: byteData.buffer.asUint8List(
                byteData.offsetInBytes,
                byteData.lengthInBytes,
              ),
              width: uiImage.width,
              height: uiImage.height,
            );
          }
        } finally {
          uiImage.dispose();
        }
      } finally {
        codec.dispose();
      }
    } catch (e) {
      throw LocalRecognitionFailed('Image decode failed: $e');
    }
    throw const LocalRecognitionFailed('Unsupported or corrupted image data');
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

  /// Crops a bubble ROI to grayscale for MangaOCR with ~4.5% edge padding
  /// (clamped to `[3, 14]` px) so boundary characters (e.g. leading digits like
  /// `1` in `18時から`) are never clipped, while clipping padding at the midpoint
  /// between adjacent sibling bubbles to prevent bleeding into neighbors.
  static OcrCrop cropGrayscaleForOcr({
    required String bubbleId,
    required Uint8List rgba,
    required int imgWidth,
    required int imgHeight,
    required Rect rect,
    required TextOrientation orientation,
    List<Rect> siblingRects = const <Rect>[],
  }) {
    final rawX0 = (rect.left * imgWidth).floor().clamp(0, imgWidth - 1);
    final rawY0 = (rect.top * imgHeight).floor().clamp(0, imgHeight - 1);
    final rawX1 = (rect.right * imgWidth).ceil().clamp(rawX0 + 1, imgWidth);
    final rawY1 = (rect.bottom * imgHeight).ceil().clamp(rawY0 + 1, imgHeight);
    final rawW = rawX1 - rawX0;
    final rawH = rawY1 - rawY0;

    final padX = (rawW * 0.045).round().clamp(3, 14);
    final padY = (rawH * 0.045).round().clamp(3, 14);

    var x0 = (rawX0 - padX).clamp(0, rawX0);
    var y0 = (rawY0 - padY).clamp(0, rawY0);
    var x1 = (rawX1 + padX).clamp(rawX1, imgWidth);
    var y1 = (rawY1 + padY).clamp(rawY1, imgHeight);

    for (final sibling in siblingRects) {
      final sx0 = (sibling.left * imgWidth).floor().clamp(0, imgWidth - 1);
      final sy0 = (sibling.top * imgHeight).floor().clamp(0, imgHeight - 1);
      final sx1 = (sibling.right * imgWidth).ceil().clamp(sx0 + 1, imgWidth);
      final sy1 = (sibling.bottom * imgHeight).ceil().clamp(sy0 + 1, imgHeight);

      final vOverlap = sy0 < y1 && sy1 > y0;
      if (vOverlap) {
        if (sx1 <= rawX0) {
          final midX = ((sx1 + rawX0) / 2).ceil();
          x0 = math.max(x0, math.min(midX, rawX0));
        } else if (sx0 >= rawX1) {
          final midX = ((rawX1 + sx0) / 2).floor();
          x1 = math.min(x1, math.max(midX, rawX1));
        }
      }

      final hOverlap = sx0 < x1 && sx1 > x0;
      if (hOverlap) {
        if (sy1 <= rawY0) {
          final midY = ((sy1 + rawY0) / 2).ceil();
          y0 = math.max(y0, math.min(midY, rawY0));
        } else if (sy0 >= rawY1) {
          final midY = ((rawY1 + sy0) / 2).floor();
          y1 = math.min(y1, math.max(midY, rawY1));
        }
      }
    }

    final w = math.max(1, x1 - x0);
    final h = math.max(1, y1 - y0);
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
