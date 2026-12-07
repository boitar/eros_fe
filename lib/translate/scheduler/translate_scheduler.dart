import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;
import 'dart:ui' as ui show ImageByteFormat, instantiateImageCodec;

import 'package:flutter/foundation.dart' show debugPrint, immutable, kDebugMode;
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

/// Lightweight performance & candidate-count snapshot emitted only in debug
/// builds or when an explicit [TranslateScheduler.onMetrics] listener is
/// attached (zero overhead / zero log noise in release builds).
@immutable
class PageTranslateMetrics {
  const PageTranslateMetrics({
    required this.gid,
    required this.ser,
    required this.imageKey,
    required this.stage,
    this.isPrefetch = false,
    this.upgradedFromVersion,
    this.bubbleCount = 0,
    this.textBubbleCount = 0,
    this.textFreeRawCount = 0,
    this.textFreeKeptCount = 0,
    this.sfxFilteredCount = 0,
    this.ocrCropCount = 0,
    this.ocrDecoderSteps = 0,
    this.detectMs = 0,
    this.ocrMs = 0,
    this.layoutMs = 0,
    this.patchWriteCount = 0,
    this.unifyPageSecondPass = false,
    this.usedNativeDecodeFallback = false,
  });

  final String gid;
  final int ser;
  final String imageKey;
  final String stage;
  final bool isPrefetch;
  final int? upgradedFromVersion;
  final int bubbleCount;
  final int textBubbleCount;
  final int textFreeRawCount;
  final int textFreeKeptCount;
  final int sfxFilteredCount;
  final int ocrCropCount;
  final int ocrDecoderSteps;
  final int detectMs;
  final int ocrMs;
  final int layoutMs;
  final int patchWriteCount;
  final bool unifyPageSecondPass;
  final bool usedNativeDecodeFallback;

  String toLogLine() {
    if (stage == 'detect_ocr') {
      return '[TranslatePerf] stage=$stage ser=$ser prefetch=$isPrefetch '
          'upgradeFrom=${upgradedFromVersion ?? "-"} '
          'boxes(b=$bubbleCount,tb=$textBubbleCount,tf=$textFreeRawCount->$textFreeKeptCount) '
          'sfx=$sfxFilteredCount ocr(crops=$ocrCropCount,steps=$ocrDecoderSteps) '
          'detectMs=$detectMs ocrMs=$ocrMs';
    }
    return '[TranslatePerf] stage=$stage ser=$ser prefetch=$isPrefetch '
        'layoutMs=$layoutMs patches=$patchWriteCount '
        'unify2nd=$unifyPageSecondPass nativeFallback=$usedNativeDecodeFallback';
  }
}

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
    this.onMetrics,
  }) : _layoutRunner = layoutRunner ?? const LayoutIsolateRunner();

  static const int priorityVisible = 0;
  static const int priorityRevisitRefresh = 5;
  static const int priorityPrefetchBase = 10;
  static const int priorityPrewarm = 50;

  /// Opt-in console logging switch for [PageTranslateMetrics] in debug builds.
  /// Always a no-op in release builds (`kDebugMode == false`).
  static bool debugLogMetrics = false;

  final TranslateLanePool lanes;
  final LayerRepository repository;
  final PatchStore patchStore;
  final BubbleDetector detector;
  final MangaOcrEngine ocr;
  final LayoutIsolateRunner _layoutRunner;
  final void Function(PageTranslateMetrics metrics)? onMetrics;

  bool get _shouldCollectMetrics =>
      onMetrics != null || (kDebugMode && debugLogMetrics);

  void _emitMetrics(PageTranslateMetrics metrics) {
    final cb = onMetrics;
    if (cb != null) {
      try {
        cb(metrics);
      } catch (_) {
        // Telemetry callbacks must never abort or disrupt pipeline results.
      }
    }
    if (kDebugMode && debugLogMetrics) {
      try {
        debugPrint(metrics.toLogLine());
      } catch (_) {}
    }
  }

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
    bool isPrefetch = false,
    CancelToken? cancel,
    PageStageCallback? onStage,
  }) async {
    final cached = await repository.getLayer(imageRef.imageKey);
    if (cached != null && !needsDetectionUpgrade(cached, freeTextPolicy)) {
      return (layer: cached, imageBytes: null, decodedRgba: null);
    }

    final handle = lanes.model
        .enqueue<
          ({TranslationLayer layer, Uint8List? bytes, Uint8List? decodedRgba})
        >(
          priority: priority,
          tag: tag,
          action: () async {
            // Re-check cache BEFORE reading image bytes from disk/network in
            // case an in-flight task just completed this image.
            final rechecked = await repository.getLayer(imageRef.imageKey);
            if (rechecked != null &&
                !needsDetectionUpgrade(rechecked, freeTextPolicy)) {
              return (layer: rechecked, bytes: null, decodedRgba: null);
            }
            final upgradedFromVersion = rechecked?.pipelineVersion;
            if (cancel?.isCancelled == true) {
              throw const TranslateCancelled();
            }
            final bytes = await imageRef.loadBytes();
            if (cancel?.isCancelled == true) {
              throw const TranslateCancelled();
            }
            onStage?.call(PageTranslatePhase.detecting, progress: 0.15);

            final decoded = await decodeImageToRgba(bytes);
            if (cancel?.isCancelled == true) {
              throw const TranslateCancelled();
            }
            final width = decoded.width;
            final height = decoded.height;
            final rgba = decoded.rgba;

            final collectMetrics = _shouldCollectMetrics;
            final detectSw = collectMetrics ? (Stopwatch()..start()) : null;
            final detection = await detector.detect(
              DetectorInput(rgba, width, height),
            );
            final selected = DetectorOgkalu.selectBubbles(
              detection.boxes,
              freeTextPolicy: freeTextPolicy,
              imageWidth: width,
              imageHeight: height,
            );
            detectSw?.stop();
            onStage?.call(
              PageTranslatePhase.recognizing,
              progress: 0.35,
              detectedBoxes: [for (final b in selected) b.textBox],
            );

            final allRects = [for (final b in selected) b.textBox];
            final cropBounds = _computeAllOcrCropBounds(
              allRects,
              imgWidth: width,
              imgHeight: height,
            );
            final orientations = <TextOrientation>[
              for (final b in selected)
                BubbleRoiAnalyzer.detectTextOrientationFromRgba(
                  rgba: rgba,
                  imgWidth: width,
                  imgHeight: height,
                  textBox: b.textBox,
                ),
            ];

            final recognized = <String, String>{};
            final confidences = <String, double>{};
            var doneCount = 0;
            var ocrDecoderSteps = 0;
            final ocrSw = collectMetrics ? (Stopwatch()..start()) : null;
            const ocrChunkSize = 4;
            for (
              var start = 0;
              start < selected.length;
              start += ocrChunkSize
            ) {
              if (cancel?.isCancelled ?? false) {
                throw const TranslateCancelled();
              }
              final end = math.min(selected.length, start + ocrChunkSize);
              final batch = <OcrCrop>[
                for (var i = start; i < end; i++)
                  _cropGrayscaleWithBounds(
                    bubbleId: 'b$i',
                    rgba: rgba,
                    imgWidth: width,
                    bounds: cropBounds[i],
                    orientation: orientations[i],
                  ),
              ];
              await for (final line in ocr.recognize(batch, cancel: cancel)) {
                recognized[line.bubbleId] = _sanitizeOcrText(line.text);
                confidences[line.bubbleId] = line.confidence;
                ocrDecoderSteps += line.decoderSteps;
                doneCount++;
                if (selected.isNotEmpty) {
                  onStage?.call(
                    PageTranslatePhase.recognizing,
                    progress: 0.35 + (doneCount / selected.length) * 0.25,
                  );
                }
              }
            }
            ocrSw?.stop();

            final bubbles = <TranslationBubble>[];
            var sfxFilteredCount = 0;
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
              if (likelySfx) {
                sfxFilteredCount++;
              }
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

            final draftLayer = TranslationLayer(
              imageKey: imageRef.imageKey,
              gid: gid,
              ser: imageRef.ser,
              imageWidth: width,
              imageHeight: height,
              detectorId: detector.id,
              ocrId: ocr.id,
              sourceLang: resolvedSourceLang,
              bubbles: bubbles,
              pipelineVersion: TranslationLayer.currentPipelineVersion,
              freeTextPolicy: freeTextPolicy.name,
              updatedAt: DateTime.now().toUtc(),
            );
            // Commit atomically inside the repository write transaction so
            // `detectionGeneration` advances monotonically and user manual
            // `editedText` pins are migrated against the latest persisted pins
            // via strict 1-to-1 mutual-best IoU matching.
            final committed = await repository.commitDetectedLayer(draftLayer);
            if (collectMetrics || _shouldCollectMetrics) {
              var bubbleCount = 0;
              var textBubbleCount = 0;
              var textFreeRawCount = 0;
              for (final box in detection.boxes) {
                switch (box.cls) {
                  case DetectedClass.bubble:
                    bubbleCount++;
                  case DetectedClass.textBubble:
                    textBubbleCount++;
                  case DetectedClass.textFree:
                    textFreeRawCount++;
                }
              }
              var textFreeKeptCount = 0;
              for (final b in selected) {
                if (b.isFreeText) {
                  textFreeKeptCount++;
                }
              }
              _emitMetrics(
                PageTranslateMetrics(
                  gid: gid,
                  ser: imageRef.ser,
                  imageKey: imageRef.imageKey,
                  stage: 'detect_ocr',
                  isPrefetch: isPrefetch,
                  upgradedFromVersion: upgradedFromVersion,
                  bubbleCount: bubbleCount,
                  textBubbleCount: textBubbleCount,
                  textFreeRawCount: textFreeRawCount,
                  textFreeKeptCount: textFreeKeptCount,
                  sfxFilteredCount: sfxFilteredCount,
                  ocrCropCount: selected.length,
                  ocrDecoderSteps: ocrDecoderSteps,
                  detectMs: detectSw?.elapsedMilliseconds ?? 0,
                  ocrMs: ocrSw?.elapsedMilliseconds ?? 0,
                ),
              );
            }
            return (layer: committed, bytes: bytes, decodedRgba: rgba);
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
    int requestTimeoutSeconds =
        ImageTranslateSettings.defaultRequestTimeoutSeconds,
    bool forceRetranslate = false,
    List<String> context = const [],
    List<String>? onlyBubbleIds,
    CancelToken? cancel,
    bool Function()? shouldDispatch,
    void Function()? onRequestDispatched,
    void Function()? onOutboundDispatched,
    void Function(String bubbleId, String text, double progress)? onChunk,
  }) async {
    var dispatched = false;
    void notifyDispatched() {
      if (dispatched) {
        return;
      }
      dispatched = true;
      final cb = onRequestDispatched;
      if (cb != null) {
        try {
          cb();
        } catch (_) {
          // Dispatch handoff callbacks must never abort translation.
        }
      }
    }

    var outboundDispatched = false;
    void notifyOutboundDispatched() {
      if (outboundDispatched) {
        return;
      }
      outboundDispatched = true;
      final cb = onOutboundDispatched;
      if (cb != null) {
        try {
          cb();
        } catch (_) {
          // Outbound dispatch callbacks must never abort translation.
        }
      }
    }

    // Always re-evaluate outbound dispatch permission before every new HTTP /
    // native call (including per-bubble fallbacks after an initial malformed
    // batch response). Already-dispatched in-flight requests are unaffected;
    // `notifyDispatched` stays one-shot for spread handoff coordination.
    bool checkShouldDispatch() => shouldDispatch?.call() ?? true;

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
        notifyDispatched();
        return layer;
      }
      targetBubbles = visibleBubbles
          .where((b) => staleIds.contains(b.id))
          .toList();
    } else {
      targetBubbles = visibleBubbles;
    }
    if (targetBubbles.isEmpty) {
      notifyDispatched();
      return layer;
    }

    final handle = lanes.network.enqueue<TranslationLayer>(
      priority: priority,
      tag: tag,
      action: () async {
        try {
          if (cancel?.isCancelled == true || !checkShouldDispatch()) {
            throw const TranslateCancelled();
          }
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
            requestTimeoutSeconds: requestTimeoutSeconds,
            shouldDispatch: checkShouldDispatch,
            onRequestDispatched: () {
              notifyOutboundDispatched();
              notifyDispatched();
            },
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

          final sourceById = {
            for (final b in targetBubbles) b.id: b.sourceText,
          };
          final updatedThisRun = <String, String>{};
          final costCny = await provider.estimateCostCny(req);
          if (cancel?.isCancelled == true || !checkShouldDispatch()) {
            throw const TranslateCancelled();
          }
          var received = 0;
          final iterator = StreamIterator<TranslateChunk>(
            provider.translatePage(req, cancel: cancel),
          );
          try {
            // Real providers invoke `req.onRequestDispatched` right after
            // async setup (e.g. secret lookup) and right before issuing their
            // outbound HTTP/native call. Fall back to notifying on the first
            // emitted chunk (and in `finally`) for custom/fake providers that
            // do not call `req.onRequestDispatched`.
            while (await iterator.moveNext()) {
              notifyDispatched();
              if (cancel?.isCancelled == true) {
                throw const TranslateCancelled();
              }
              final chunk = iterator.current;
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
          } finally {
            await iterator.cancel();
          }

          if (cancel?.isCancelled == true) {
            throw const TranslateCancelled();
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
          if (cancel?.isCancelled == true) {
            throw const TranslateCancelled();
          }
          final saved = await repository.upsertSourceVersion(
            layer.imageKey,
            resultKey: resultKey,
            sourceId: provider.config.id,
            version: version,
            expectedDetectionGeneration: layer.detectionGeneration,
          );
          if (saved == null) {
            // Detection generation moved forward or the layer was cleared while
            // this network call was in flight; abort so callers (e.g. single-
            // bubble source switch / retranslate) never pin or publish stale IDs.
            throw const TranslateCancelled();
          }
          return saved;
        } finally {
          notifyDispatched();
        }
      },
    );

    return handle.future;
  }

  /// Returns `true` when [layer] is still the active detection generation in
  /// [repository] (or carries no persisted generation guard `<= 0`).
  Future<bool> _isLayerGenerationCurrent(TranslationLayer layer) async {
    if (layer.detectionGeneration <= 0) {
      return true;
    }
    final latest = await repository.getLayer(layer.imageKey);
    return latest != null &&
        latest.detectionGeneration == layer.detectionGeneration;
  }

  /// Runs contour layout & PNG patch generation on the `render` lane.
  ///
  /// Returns `committed == false` if the layer's `detectionGeneration` was
  /// superseded or cleared before saving; callers must discard stale renders
  /// and skip UI publishing when `committed == false`.
  Future<({TranslationLayer layer, List<BubbleRender> renders, bool committed})>
  renderLayer({
    required TranslationLayer layer,
    required ResultKey resultKey,
    required ImageTranslateSettings settings,
    required int priority,
    required String tag,
    bool isPrefetch = false,
    Uint8List? imageBytes,
    Uint8List? decodedRgba,
    Future<Uint8List> Function()? loadBytesIfNeeded,
  }) async {
    final visibleBubbles = visibleBubblesFor(layer, settings.freeText);
    if (visibleBubbles.isEmpty) {
      final isCurrent = await _isLayerGenerationCurrent(layer);
      return (
        layer: layer,
        renders: const <BubbleRender>[],
        committed: isCurrent,
      );
    }

    final handle = lanes.render
        .enqueue<
          ({TranslationLayer layer, List<BubbleRender> renders, bool committed})
        >(
          priority: priority,
          tag: tag,
          action: () async {
            // Rebuild patches when missing, stored in a legacy/previous
            // detectionGeneration format, OR evicted from disk (self-healing).
            final missingPatchIds = <String>{};
            for (final b in visibleBubbles) {
              final suffixOk = PatchStore.isCurrentPatchFile(
                b.patchFile,
                expectedGeneration: layer.detectionGeneration,
              );
              if (!suffixOk ||
                  !await patchStore.patchExistsOnDisk(b.patchFile)) {
                missingPatchIds.add(b.id);
              }
            }
            final needsPatches = missingPatchIds.isNotEmpty;

            // Pre-resolve display text & pin metadata once per visible bubble.
            final resolvedById =
                <
                  String,
                  ({
                    String text,
                    ResultKey effectiveKey,
                    int version,
                    int versionCount,
                    bool pinValid,
                  })
                >{};
            for (final bubble in visibleBubbles) {
              final resolvedText = resolveFreshBubbleText(
                layer,
                bubble,
                resultKey,
              );
              if (resolvedText == null || resolvedText.isEmpty) {
                continue;
              }
              final pin = layer.pins[bubble.id];
              final pinValid = _isPinActiveForBubble(
                layer,
                bubble,
                pin,
                resultKey,
              );
              final effectiveKey = pinValid
                  ? (pin?.resultKey ?? resultKey)
                  : resultKey;
              final sourceResult = layer.results[effectiveKey];
              final versionCount = sourceResult?.versions.length ?? 1;
              final int version =
                  (pinValid
                          ? (pin?.version ?? sourceResult?.current ?? 0)
                          : (sourceResult?.current ?? 0))
                      .clamp(0, math.max(0, versionCount - 1))
                      .toInt();
              resolvedById[bubble.id] = (
                text: resolvedText,
                effectiveKey: effectiveKey,
                version: version,
                versionCount: versionCount,
                pinValid: pinValid,
              );
            }

            if (resolvedById.isEmpty) {
              final isCurrent = await _isLayerGenerationCurrent(layer);
              return (
                layer: layer,
                renders: const <BubbleRender>[],
                committed: isCurrent,
              );
            }

            // Under `FontSizePolicy.unifyPage`, include image dimensions,
            // participating bubble geometry (`textBox` + `bubbleBox`),
            // measured `sourceEmNorm`, and exact text content when unmeasured
            // so any change that alters the page-unified font size invalidates
            // stale cached glyphs.
            final isUnifyPage = settings.fontSize == FontSizePolicy.unifyPage;
            final String? pageLayoutSig = isUnifyPage
                ? _computeUnifiedPageLayoutSignature(
                    imageWidth: layer.imageWidth,
                    imageHeight: layer.imageHeight,
                    visibleBubbles: visibleBubbles,
                    resolvedById: resolvedById,
                  )
                : null;

            // Per-bubble warm-cache reuse: each bubble whose patch is valid on
            // disk and whose `CachedBubbleLayout` matches keeps its exact cold-
            // contour glyphs even when another bubble on the same page is edited
            // or rebuilt!
            final cachedRendersById = <String, BubbleRender>{};
            final cachedUnifiedEmById = <String, double>{};
            final missIds = <String>{};
            for (final bubble in visibleBubbles) {
              final meta = resolvedById[bubble.id];
              if (meta == null) {
                continue;
              }
              final cachedLayout = bubble.cachedLayout;
              final patchValid = !missingPatchIds.contains(bubble.id);
              final hasUnifiedEm =
                  !isUnifyPage || cachedLayout?.unifiedFontSizeNorm != null;
              if (patchValid &&
                  cachedLayout != null &&
                  hasUnifiedEm &&
                  cachedLayout.matches(
                    resultKey: meta.effectiveKey,
                    version: meta.version,
                    text: meta.text,
                    fontSizePolicy: settings.fontSize.name,
                    horizontalPolicy: settings.horizontal.name,
                    pageLayoutSignature: pageLayoutSig,
                  )) {
                cachedRendersById[bubble.id] = BubbleRender(
                  bubbleId: bubble.id,
                  order: bubble.order,
                  textBox: bubble.textBox,
                  text: meta.text,
                  sourceText: bubble.sourceText,
                  glyphs: cachedLayout.glyphs,
                  inkArgb: bubble.inkArgb ?? 0xFF1A1A1A,
                  outlineArgb: bubble.outlineArgb,
                  outlineWidthNorm: bubble.outlineWidthNorm,
                  backdropArgb: bubble.backdropArgb,
                  isFreeText: bubble.isFreeText,
                  resultKey: meta.effectiveKey,
                  version: meta.version,
                  versionCount: meta.versionCount,
                  patchFile: bubble.patchFile,
                  patchRect: bubble.patchRect,
                  pinned: meta.pinValid,
                  overflowFallback: cachedLayout.overflowFallback,
                );
                if (cachedLayout.unifiedFontSizeNorm != null) {
                  cachedUnifiedEmById[bubble.id] =
                      cachedLayout.unifiedFontSizeNorm!;
                }
              } else {
                missIds.add(bubble.id);
              }
            }

            // Under `unifyPage`, verify all reused bubbles agree on the exact
            // same `unifiedFontSizeNorm` before allowing the fast warm return.
            if (isUnifyPage &&
                missIds.isEmpty &&
                cachedRendersById.length > 1) {
              double? refUnifiedEm;
              var unifiedConsistent = true;
              for (final id in cachedRendersById.keys) {
                final em = cachedUnifiedEmById[id];
                if (em == null) {
                  unifiedConsistent = false;
                  break;
                }
                if (refUnifiedEm == null) {
                  refUnifiedEm = em;
                } else if ((em - refUnifiedEm).abs() > 1e-6) {
                  unifiedConsistent = false;
                  break;
                }
              }
              if (!unifiedConsistent) {
                missIds.addAll(cachedRendersById.keys);
                cachedRendersById.clear();
                cachedUnifiedEmById.clear();
              }
            }

            if (missIds.isEmpty) {
              if (!await _isLayerGenerationCurrent(layer)) {
                return (
                  layer: layer,
                  renders: const <BubbleRender>[],
                  committed: false,
                );
              }
              return (
                layer: layer,
                renders: [
                  for (final b in visibleBubbles)
                    if (cachedRendersById[b.id] case final r?) r,
                ],
                committed: true,
              );
            }

            // Provide source image pixels for any cache-missed bubble (e.g.
            // single-bubble edit) whenever `loadBytesIfNeeded` is available so
            // it re-typesets against its true pixel contour rather than a
            // synthetic ellipse, while still skipping patch synthesis unless
            // patches are actually missing.
            Uint8List? bytes = imageBytes;
            Uint8List? rgba = decodedRgba;
            var resolvedWidth = layer.imageWidth;
            var resolvedHeight = layer.imageHeight;
            var usedNativeDecodeFallback = false;
            if (rgba == null && bytes == null && loadBytesIfNeeded != null) {
              bytes = await loadBytesIfNeeded();
            }
            if (rgba == null &&
                bytes != null &&
                bytes.isNotEmpty &&
                isLikelyNativeOnlyImageFormat(bytes)) {
              // O(1) header check detected AVIF/HEIC/JXL: go straight to
              // Flutter's native codec without a redundant pure-Dart decode.
              try {
                final nativeDecoded = await decodeImageToRgba(
                  bytes,
                  skipPureDart: true,
                );
                rgba = nativeDecoded.rgba;
                resolvedWidth = nativeDecoded.width;
                resolvedHeight = nativeDecoded.height;
                usedNativeDecodeFallback = true;
              } catch (_) {
                // Fall back to synthetic contour if native decode fails.
                bytes = null;
              }
            }

            final inputs = <BubbleLayoutInput>[];
            for (final b in visibleBubbles) {
              final meta = resolvedById[b.id];
              if (meta == null) {
                continue;
              }
              final reused = cachedRendersById.containsKey(b.id);
              inputs.add(
                BubbleLayoutInput(
                  bubbleId: b.id,
                  order: b.order,
                  kind: b.kind,
                  textBox: b.textBox,
                  bubbleBox: b.bubbleBox,
                  orientation: b.orientation,
                  sourceText: b.sourceText,
                  translatedText: meta.text,
                  isFreeText: b.isFreeText,
                  cachedInkArgb: b.inkArgb,
                  cachedOutlineArgb: b.outlineArgb,
                  cachedOutlineWidthNorm: b.outlineWidthNorm,
                  cachedBackdropArgb: b.backdropArgb,
                  cachedSourceEmNorm: b.sourceEmNorm,
                  cachedSourceColPitchNorm: b.sourceColPitchNorm,
                  cachedStrokeRatioQ: b.strokeRatioQ,
                  cachedSourceColumnCount: b.sourceColumnCount,
                  skipLayout: reused,
                  needsPatch: missingPatchIds.contains(b.id),
                ),
              );
            }

            if (inputs.isEmpty) {
              final isCurrent = await _isLayerGenerationCurrent(layer);
              return (
                layer: layer,
                renders: const <BubbleRender>[],
                committed: isCurrent,
              );
            }

            final collectMetrics = _shouldCollectMetrics;
            final layoutSw = collectMetrics ? (Stopwatch()..start()) : null;
            final shouldAttemptEncodedDecode =
                rgba == null && bytes != null && bytes.isNotEmpty;
            var hasSourcePixels =
                rgba != null || (bytes != null && bytes.isNotEmpty);
            var outputs = await _layoutRunner.runPageLayout(
              PageLayoutInput(
                imageWidth: resolvedWidth,
                imageHeight: resolvedHeight,
                bubbles: inputs,
                encodedImageBytes: rgba == null ? bytes : null,
                decodedRgba: rgba,
                fontSizePolicy: settings.fontSize,
                horizontalPolicy: settings.horizontal,
                generatePatches: needsPatches && hasSourcePixels,
                abortOnDecodeFailure: shouldAttemptEncodedDecode,
              ),
            );
            if (shouldAttemptEncodedDecode && outputs.isEmpty) {
              // Pure-Dart `package:image` could not decode this format (e.g.
              // extended WebP). Decode once via Flutter's native codec on
              // demand and re-run layout with real RGBA pixels.
              try {
                final nativeDecoded = await decodeImageToRgba(
                  bytes,
                  skipPureDart: true,
                );
                rgba = nativeDecoded.rgba;
                resolvedWidth = nativeDecoded.width;
                resolvedHeight = nativeDecoded.height;
                usedNativeDecodeFallback = true;
              } catch (_) {
                // Native decode also failed: fall back to synthetic geometry.
                bytes = null;
              }
              hasSourcePixels = rgba != null;
              outputs = await _layoutRunner.runPageLayout(
                PageLayoutInput(
                  imageWidth: resolvedWidth,
                  imageHeight: resolvedHeight,
                  bubbles: inputs,
                  encodedImageBytes: null,
                  decodedRgba: rgba,
                  fontSizePolicy: settings.fontSize,
                  horizontalPolicy: settings.horizontal,
                  generatePatches: needsPatches && hasSourcePixels,
                  abortOnDecodeFailure: false,
                ),
              );
            }

            final outputById = <String, BubbleLayoutOutput>{
              for (final o in outputs) o.bubbleId: o,
            };
            var unifyPageSecondPass = false;

            // Under `unifyPage`, if re-analyzing/re-laying out missed bubbles
            // shifted `unifiedFontSizeNorm` by > 1e-6 relative to any reused
            // bubble's cached unified font size, re-typeset those diverged
            // reused bubbles so the entire page strictly shares one font size.
            if (isUnifyPage && cachedRendersById.isNotEmpty) {
              double? computedUnifiedEm;
              for (final o in outputs) {
                if (o.unifiedFontSizeNorm != null) {
                  computedUnifiedEm = o.unifiedFontSizeNorm;
                  break;
                }
              }
              if (computedUnifiedEm != null) {
                final divergedIds = <String>{};
                for (final id in cachedRendersById.keys) {
                  final prevEm = cachedUnifiedEmById[id];
                  if (prevEm == null ||
                      (prevEm - computedUnifiedEm).abs() > 1e-6) {
                    divergedIds.add(id);
                  }
                }
                if (divergedIds.isNotEmpty) {
                  unifyPageSecondPass = true;
                  final allDivergedAnalyzed = divergedIds.every((id) {
                    for (final b in visibleBubbles) {
                      if (b.id == id) {
                        return b.hasAnalyzedMetrics;
                      }
                    }
                    return false;
                  });
                  final retypesetTargetIds = allDivergedAnalyzed
                      ? divergedIds
                      : <String>{
                          for (final b in visibleBubbles)
                            if (resolvedById.containsKey(b.id)) b.id,
                        };
                  for (final id in retypesetTargetIds) {
                    cachedRendersById.remove(id);
                    cachedUnifiedEmById.remove(id);
                  }
                  final secondPassInputs = <BubbleLayoutInput>[];
                  for (final b in visibleBubbles) {
                    final meta = resolvedById[b.id];
                    if (meta == null) {
                      continue;
                    }
                    final needsRetypeset = retypesetTargetIds.contains(b.id);
                    final firstOut = outputById[b.id];
                    final useFirstMetrics =
                        firstOut != null && firstOut.hasAnalyzedInk;
                    secondPassInputs.add(
                      BubbleLayoutInput(
                        bubbleId: b.id,
                        order: b.order,
                        kind: b.kind,
                        textBox: b.textBox,
                        bubbleBox: b.bubbleBox,
                        orientation:
                            useFirstMetrics &&
                                firstOut.detectedOrientation != null
                            ? firstOut.detectedOrientation!
                            : b.orientation,
                        sourceText: b.sourceText,
                        translatedText: meta.text,
                        isFreeText: b.isFreeText,
                        cachedInkArgb: useFirstMetrics
                            ? firstOut.inkArgb
                            : b.inkArgb,
                        cachedOutlineArgb: useFirstMetrics
                            ? firstOut.outlineArgb
                            : b.outlineArgb,
                        cachedOutlineWidthNorm: useFirstMetrics
                            ? firstOut.outlineWidthNorm
                            : b.outlineWidthNorm,
                        cachedBackdropArgb: useFirstMetrics
                            ? firstOut.backdropArgb
                            : b.backdropArgb,
                        cachedSourceEmNorm: useFirstMetrics
                            ? firstOut.sourceEmNorm
                            : b.sourceEmNorm,
                        cachedSourceColPitchNorm: useFirstMetrics
                            ? firstOut.sourceColPitchNorm
                            : b.sourceColPitchNorm,
                        cachedStrokeRatioQ: useFirstMetrics
                            ? firstOut.strokeRatioQ
                            : b.strokeRatioQ,
                        cachedSourceColumnCount: useFirstMetrics
                            ? firstOut.sourceColumnCount
                            : b.sourceColumnCount,
                        skipLayout: !needsRetypeset,
                        needsPatch: false,
                      ),
                    );
                  }
                  final retypesetOutputs = await _layoutRunner.runPageLayout(
                    PageLayoutInput(
                      imageWidth: resolvedWidth,
                      imageHeight: resolvedHeight,
                      bubbles: secondPassInputs,
                      encodedImageBytes: rgba == null ? bytes : null,
                      decodedRgba: rgba,
                      fontSizePolicy: settings.fontSize,
                      horizontalPolicy: settings.horizontal,
                      generatePatches: false,
                    ),
                  );
                  for (final o in retypesetOutputs) {
                    if (retypesetTargetIds.contains(o.bubbleId)) {
                      final prev = outputById[o.bubbleId];
                      outputById[o.bubbleId] = prev == null
                          ? o
                          : BubbleLayoutOutput(
                              bubbleId: o.bubbleId,
                              glyphs: o.glyphs,
                              inkArgb: o.inkArgb,
                              usedFontSize: o.usedFontSize,
                              outlineArgb: o.outlineArgb,
                              outlineWidthNorm: o.outlineWidthNorm,
                              backdropArgb: o.backdropArgb,
                              sourceEmNorm: o.sourceEmNorm,
                              sourceColPitchNorm: o.sourceColPitchNorm,
                              strokeRatioQ: o.strokeRatioQ,
                              sourceColumnCount: o.sourceColumnCount,
                              detectedOrientation: o.detectedOrientation,
                              patchPngBytes:
                                  o.patchPngBytes ?? prev.patchPngBytes,
                              patchRect: o.patchRect ?? prev.patchRect,
                              overflowFallback: o.overflowFallback,
                              falsePositive: o.falsePositive,
                              hasAnalyzedInk: o.hasAnalyzedInk,
                              unifiedFontSizeNorm: o.unifiedFontSizeNorm,
                              skippedLayout: o.skippedLayout,
                            );
                    }
                  }
                }
              }
            }
            layoutSw?.stop();

            // Compute post-analysis page layout signature using each bubble's
            // final `sourceEmNorm` and resolved image dimensions so the very
            // first warm reopen after a cold render hits the cache directly.
            final String? postPageLayoutSig = isUnifyPage
                ? _computeUnifiedPageLayoutSignature(
                    imageWidth: resolvedWidth,
                    imageHeight: resolvedHeight,
                    visibleBubbles: visibleBubbles,
                    resolvedById: resolvedById,
                    sourceEmOverrides: <String, double?>{
                      for (final b in visibleBubbles)
                        b.id:
                            (!cachedRendersById.containsKey(b.id) &&
                                outputById[b.id]?.hasAnalyzedInk == true)
                            ? outputById[b.id]!.sourceEmNorm
                            : b.sourceEmNorm,
                    },
                  )
                : null;

            final updatedBubbles = <TranslationBubble>[];
            final writtenPatchFiles = <String>[];
            var layerModified =
                resolvedWidth != layer.imageWidth ||
                resolvedHeight != layer.imageHeight;
            var savedNewPatch = false;

            for (final bubble in layer.bubbles) {
              if (cachedRendersById.containsKey(bubble.id)) {
                final existingCached = bubble.cachedLayout;
                if (isUnifyPage &&
                    existingCached != null &&
                    existingCached.pageLayoutSignature != postPageLayoutSig) {
                  // Unified font size stayed identical while a neighbor's
                  // post-analysis signature changed: refresh signature only so
                  // the next warm open hits directly without discarding glyphs.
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
                      hasAnalyzedMetrics: bubble.hasAnalyzedMetrics,
                      inkArgb: bubble.inkArgb,
                      outlineArgb: bubble.outlineArgb,
                      outlineWidthNorm: bubble.outlineWidthNorm,
                      backdropArgb: bubble.backdropArgb,
                      sourceEmNorm: bubble.sourceEmNorm,
                      sourceColPitchNorm: bubble.sourceColPitchNorm,
                      strokeRatioQ: bubble.strokeRatioQ,
                      sourceColumnCount: bubble.sourceColumnCount,
                      isFreeText: bubble.isFreeText,
                      isLikelySfx: bubble.isLikelySfx,
                      patchFile: bubble.patchFile,
                      patchRect: bubble.patchRect,
                      cachedLayout: CachedBubbleLayout(
                        resultKey: existingCached.resultKey,
                        version: existingCached.version,
                        text: existingCached.text,
                        fontSizePolicy: existingCached.fontSizePolicy,
                        horizontalPolicy: existingCached.horizontalPolicy,
                        glyphs: existingCached.glyphs,
                        overflowFallback: existingCached.overflowFallback,
                        pageLayoutSignature: postPageLayoutSig,
                        unifiedFontSizeNorm: existingCached.unifiedFontSizeNorm,
                      ),
                    ),
                  );
                  layerModified = true;
                } else {
                  updatedBubbles.add(bubble);
                }
                continue;
              }
              final out = outputById[bubble.id];
              if (out == null || out.falsePositive || out.skippedLayout) {
                updatedBubbles.add(bubble);
                continue;
              }
              var patchFile = bubble.patchFile;
              var patchRect = bubble.patchRect;
              if (missingPatchIds.contains(bubble.id) &&
                  out.patchPngBytes != null) {
                patchFile = await patchStore.savePatch(
                  gid: layer.gid,
                  imageKey: layer.imageKey,
                  bubbleId: bubble.id,
                  pngBytes: out.patchPngBytes!,
                  detectionGeneration: layer.detectionGeneration,
                );
                writtenPatchFiles.add(patchFile);
                patchRect = out.patchRect;
                layerModified = true;
                savedNewPatch = true;
              }
              final analyzed = out.hasAnalyzedInk;
              final nextHasAnalyzed = analyzed || bubble.hasAnalyzedMetrics;
              final nextInk = analyzed ? out.inkArgb : bubble.inkArgb;
              final nextOutline = analyzed
                  ? out.outlineArgb
                  : bubble.outlineArgb;
              final nextOutlineWidth = analyzed
                  ? out.outlineWidthNorm
                  : bubble.outlineWidthNorm;
              final nextBackdrop = analyzed
                  ? out.backdropArgb
                  : bubble.backdropArgb;
              final nextSourceEm = analyzed
                  ? out.sourceEmNorm
                  : bubble.sourceEmNorm;
              final nextSourceColPitch = analyzed
                  ? out.sourceColPitchNorm
                  : bubble.sourceColPitchNorm;
              final nextStrokeRatioQ = analyzed
                  ? out.strokeRatioQ
                  : bubble.strokeRatioQ;
              final nextSourceColCount = analyzed
                  ? out.sourceColumnCount
                  : bubble.sourceColumnCount;
              final nextOrientation =
                  analyzed && out.detectedOrientation != null
                  ? out.detectedOrientation!
                  : bubble.orientation;

              final meta = resolvedById[bubble.id];
              CachedBubbleLayout? nextCachedLayout = bubble.cachedLayout;
              if (meta != null && out.glyphs.isNotEmpty) {
                final candidateLayout = CachedBubbleLayout(
                  resultKey: meta.effectiveKey,
                  version: meta.version,
                  text: meta.text,
                  fontSizePolicy: settings.fontSize.name,
                  horizontalPolicy: settings.horizontal.name,
                  glyphs: out.glyphs,
                  overflowFallback: out.overflowFallback,
                  pageLayoutSignature: postPageLayoutSig,
                  unifiedFontSizeNorm: out.unifiedFontSizeNorm,
                );
                if (analyzed ||
                    bubble.cachedLayout == null ||
                    !bubble.cachedLayout!.matches(
                      resultKey: meta.effectiveKey,
                      version: meta.version,
                      text: meta.text,
                      fontSizePolicy: settings.fontSize.name,
                      horizontalPolicy: settings.horizontal.name,
                      pageLayoutSignature: postPageLayoutSig,
                      unifiedFontSizeNorm: out.unifiedFontSizeNorm,
                    )) {
                  nextCachedLayout = candidateLayout;
                  layerModified = true;
                }
              }

              if (analyzed &&
                  (!bubble.hasAnalyzedMetrics ||
                      bubble.inkArgb != nextInk ||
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
                  hasAnalyzedMetrics: nextHasAnalyzed,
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
                  cachedLayout: nextCachedLayout,
                ),
              );
            }

            var finalLayer = layer;
            var committed = true;
            if (layerModified) {
              finalLayer = layer.copyWith(
                imageWidth: resolvedWidth,
                imageHeight: resolvedHeight,
                bubbles: updatedBubbles,
                updatedAt: DateTime.now().toUtc(),
              );
              committed = await repository.saveLayer(
                finalLayer,
                expectedDetectionGeneration: layer.detectionGeneration,
              );
              // ONLY delete strictly older generation patches after the layer
              // save is confirmed committed so a stale render can NEVER delete
              // newer `g2` patches or publish stale UI.
              if (committed && savedNewPatch) {
                await patchStore.deleteStalePatchesForImage(
                  gid: layer.gid,
                  imageKey: layer.imageKey,
                  keepGeneration: layer.detectionGeneration,
                );
              }
              if (!committed) {
                // Clean up only the stale patch files written by this rejected
                // render attempt; never touch any newer generation's patches.
                for (final staleFile in writtenPatchFiles) {
                  await patchStore.deletePatchFile(staleFile);
                }
                return (
                  layer: finalLayer,
                  renders: const <BubbleRender>[],
                  committed: false,
                );
              }
            } else if (!await _isLayerGenerationCurrent(layer)) {
              return (
                layer: finalLayer,
                renders: const <BubbleRender>[],
                committed: false,
              );
            }

            final visibleAfter = visibleBubblesFor(
              finalLayer,
              settings.freeText,
            );
            final renders = <BubbleRender>[];
            for (final bubble in visibleAfter) {
              final reusedRender = cachedRendersById[bubble.id];
              if (reusedRender != null) {
                renders.add(reusedRender);
                continue;
              }
              final out = outputById[bubble.id];
              final meta = resolvedById[bubble.id];
              if (out == null || out.falsePositive || meta == null) {
                continue;
              }
              renders.add(
                BubbleRender(
                  bubbleId: bubble.id,
                  order: bubble.order,
                  textBox: bubble.textBox,
                  text: meta.text,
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
                  resultKey: meta.effectiveKey,
                  version: meta.version,
                  versionCount: meta.versionCount,
                  patchFile: bubble.patchFile,
                  patchRect: bubble.patchRect,
                  pinned: meta.pinValid,
                  overflowFallback: out.overflowFallback,
                ),
              );
            }

            if (collectMetrics || _shouldCollectMetrics) {
              _emitMetrics(
                PageTranslateMetrics(
                  gid: finalLayer.gid,
                  ser: finalLayer.ser,
                  imageKey: finalLayer.imageKey,
                  stage: 'render',
                  isPrefetch: isPrefetch,
                  layoutMs: layoutSw?.elapsedMilliseconds ?? 0,
                  patchWriteCount: writtenPatchFiles.length,
                  unifyPageSecondPass: unifyPageSecondPass,
                  usedNativeDecodeFallback: usedNativeDecodeFallback,
                ),
              );
            }

            return (layer: finalLayer, renders: renders, committed: true);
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
    int requestTimeoutSeconds =
        ImageTranslateSettings.defaultRequestTimeoutSeconds,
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
      isPrefetch: true,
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
      requestTimeoutSeconds: requestTimeoutSeconds,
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
        final allRects = [for (final other in layer.bubbles) other.textBox];
        final selfIdx = layer.bubbles.indexWhere((b) => b.id == bubble.id);
        final crop = cropGrayscaleForOcr(
          bubbleId: bubble.id,
          rgba: rgba,
          imgWidth: width,
          imgHeight: height,
          rect: bubble.textBox,
          orientation: bubble.orientation,
          siblingRects: allRects,
          selfIndex: selfIdx,
        );
        final lines = await ocr.recognize([crop]).toList();
        final newText = lines.isEmpty ? '' : _sanitizeOcrText(lines.first.text);
        if (newText.isEmpty) {
          // Empty OCR result: preserve the bubble's existing sourceText,
          // isLikelySfx classification, and ocrRevision untouched.
          return layer;
        }
        final confidence = lines.first.confidence;
        final updatedSfx =
            bubble.isFreeText &&
            isLikelySfxText(newText, confidence: confidence);
        return repository.updateBubbleOcr(
          layer.imageKey,
          bubbleId: bubbleId,
          sourceText: newText,
          isLikelySfx: updatedSfx,
          expectedDetectionGeneration: layer.detectionGeneration,
        );
      },
    );
    return handle.future;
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

  /// O(1) magic-header sniffer for formats that pure-Dart `package:image`
  /// cannot decode natively (AVIF, HEIC/HEIF, JPEG XL), allowing [renderLayer]
  /// to bypass an unnecessary isolate decode attempt and go straight to
  /// Flutter's native codec.
  static bool isLikelyNativeOnlyImageFormat(Uint8List bytes) {
    final len = bytes.length;
    if (len < 2) {
      return false;
    }
    // JPEG XL bare codestream: FF 0A
    if (bytes[0] == 0xFF && bytes[1] == 0x0A) {
      return true;
    }
    // JPEG XL ISOBMFF container: 00 00 00 0C 4A 58 4C 20 0D 0A 87 0A
    if (len >= 12 &&
        bytes[0] == 0x00 &&
        bytes[1] == 0x00 &&
        bytes[2] == 0x00 &&
        bytes[3] == 0x0C &&
        bytes[4] == 0x4A &&
        bytes[5] == 0x58 &&
        bytes[6] == 0x4C &&
        bytes[7] == 0x20 &&
        bytes[8] == 0x0D &&
        bytes[9] == 0x0A &&
        bytes[10] == 0x87 &&
        bytes[11] == 0x0A) {
      return true;
    }
    // ISO-BMFF `ftyp` box (AVIF / HEIC / HEIF): bytes[4..8] == "ftyp"
    if (len >= 12 &&
        bytes[4] == 0x66 &&
        bytes[5] == 0x74 &&
        bytes[6] == 0x79 &&
        bytes[7] == 0x70) {
      if (_isNativeOnlyIsoBrand(bytes, 8)) {
        return true;
      }
      // Scan compatible brands inside the `ftyp` box (capped at 64 bytes).
      final rawBoxSize =
          (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];
      final limit = math.min(
        len,
        rawBoxSize >= 16 ? math.min(rawBoxSize, 64) : 64,
      );
      for (var off = 16; off + 4 <= limit; off += 4) {
        if (_isNativeOnlyIsoBrand(bytes, off)) {
          return true;
        }
      }
    }
    return false;
  }

  static bool _isNativeOnlyIsoBrand(Uint8List bytes, int offset) {
    final b0 = bytes[offset];
    final b1 = bytes[offset + 1];
    final b2 = bytes[offset + 2];
    final b3 = bytes[offset + 3];
    // 'avif' / 'avis'
    if (b0 == 0x61 && b1 == 0x76 && b2 == 0x69 && (b3 == 0x66 || b3 == 0x73)) {
      return true;
    }
    // 'heic' / 'heix' / 'hevc' / 'hevx'
    if (b0 == 0x68 &&
        b1 == 0x65 &&
        ((b2 == 0x69 || b2 == 0x76) && (b3 == 0x63 || b3 == 0x78))) {
      return true;
    }
    // 'mif1' / 'msf1'
    if (b0 == 0x6D && (b1 == 0x69 || b1 == 0x73) && b2 == 0x66 && b3 == 0x31) {
      return true;
    }
    return false;
  }

  /// Decodes image bytes to RGBA pixels. Tries pure-Dart `package:image` first
  /// unless [skipPureDart] is set, then falls back to Flutter's native codec
  /// (which supports WebP / AVIF / HEIC / JPG / PNG). Throws
  /// [LocalRecognitionFailed] on empty or corrupt bytes instead of synthesizing
  /// a blank image.
  static Future<({Uint8List rgba, int width, int height})> decodeImageToRgba(
    Uint8List bytes, {
    bool skipPureDart = false,
  }) async {
    if (bytes.isEmpty) {
      throw const LocalRecognitionFailed('Empty image bytes');
    }
    if (!skipPureDart) {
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

  /// Maximum single-side dimension (px) for grayscale OCR crops (2× MangaOCR's
  /// 224×224 encoder input) so huge multi-megapixel pages never spike memory.
  static const int maxOcrCropDim = 448;
  static const int maxOcrCropPixels = maxOcrCropDim * maxOcrCropDim;

  static String _computeUnifiedPageLayoutSignature({
    required int imageWidth,
    required int imageHeight,
    required List<TranslationBubble> visibleBubbles,
    required Map<
      String,
      ({
        String text,
        ResultKey effectiveKey,
        int version,
        int versionCount,
        bool pinValid,
      })
    >
    resolvedById,
    Map<String, double?>? sourceEmOverrides,
  }) {
    final buf = StringBuffer('unify:${imageWidth}x$imageHeight;');
    for (final b in visibleBubbles) {
      final meta = resolvedById[b.id];
      if (meta == null) {
        continue;
      }
      final em =
          sourceEmOverrides != null && sourceEmOverrides.containsKey(b.id)
          ? sourceEmOverrides[b.id]
          : b.sourceEmNorm;
      buf
        ..write(b.id)
        ..write('@')
        ..write(
          em != null
              ? 'em=${em.toStringAsFixed(6)}'
              : 'txt=${meta.text.length}:${Uri.encodeComponent(meta.text)}',
        )
        ..write(':tb=')
        ..write(b.textBox.left.toStringAsFixed(6))
        ..write(',')
        ..write(b.textBox.top.toStringAsFixed(6))
        ..write(',')
        ..write(b.textBox.right.toStringAsFixed(6))
        ..write(',')
        ..write(b.textBox.bottom.toStringAsFixed(6))
        ..write(':bb=');
      final bb = b.bubbleBox;
      if (bb == null) {
        buf.write('null');
      } else {
        buf
          ..write(bb.left.toStringAsFixed(6))
          ..write(',')
          ..write(bb.top.toStringAsFixed(6))
          ..write(',')
          ..write(bb.right.toStringAsFixed(6))
          ..write(',')
          ..write(bb.bottom.toStringAsFixed(6));
      }
      buf.write(';');
    }
    return buf.toString();
  }

  /// Precomputes clamped four-way padded pixel bounds for every bubble in a
  /// page once, avoiding repeated per-sibling float-to-pixel conversions.
  static List<({int x0, int y0, int x1, int y1})> _computeAllOcrCropBounds(
    List<Rect> rects, {
    required int imgWidth,
    required int imgHeight,
  }) {
    final n = rects.length;
    if (n == 0) {
      return const [];
    }
    final raw = <({int x0, int y0, int x1, int y1})>[
      for (final rect in rects)
        () {
          final rx0 = (rect.left * imgWidth).floor().clamp(0, imgWidth - 1);
          final ry0 = (rect.top * imgHeight).floor().clamp(0, imgHeight - 1);
          final rx1 = (rect.right * imgWidth).ceil().clamp(rx0 + 1, imgWidth);
          final ry1 = (rect.bottom * imgHeight).ceil().clamp(
            ry0 + 1,
            imgHeight,
          );
          return (x0: rx0, y0: ry0, x1: rx1, y1: ry1);
        }(),
    ];

    final out = <({int x0, int y0, int x1, int y1})>[];
    for (var i = 0; i < n; i++) {
      final self = raw[i];
      final rawW = self.x1 - self.x0;
      final rawH = self.y1 - self.y0;
      final padX = (rawW * 0.045).round().clamp(3, 14);
      final padY = (rawH * 0.045).round().clamp(3, 14);

      var x0 = (self.x0 - padX).clamp(0, self.x0);
      var y0 = (self.y0 - padY).clamp(0, self.y0);
      var x1 = (self.x1 + padX).clamp(self.x1, imgWidth);
      var y1 = (self.y1 + padY).clamp(self.y1, imgHeight);

      for (var j = 0; j < n; j++) {
        if (j == i) {
          continue;
        }
        final sib = raw[j];
        if (sib.y0 < y1 && sib.y1 > y0) {
          if (sib.x1 <= self.x0) {
            final midX = ((sib.x1 + self.x0) / 2).ceil();
            x0 = math.max(x0, math.min(midX, self.x0));
          } else if (sib.x0 >= self.x1) {
            final midX = ((self.x1 + sib.x0) / 2).floor();
            x1 = math.min(x1, math.max(midX, self.x1));
          }
        }
        if (sib.x0 < x1 && sib.x1 > x0) {
          if (sib.y1 <= self.y0) {
            final midY = ((sib.y1 + self.y0) / 2).ceil();
            y0 = math.max(y0, math.min(midY, self.y0));
          } else if (sib.y0 >= self.y1) {
            final midY = ((self.y1 + sib.y0) / 2).floor();
            y1 = math.min(y1, math.max(midY, self.y1));
          }
        }
      }
      out.add((x0: x0, y0: y0, x1: x1, y1: y1));
    }
    return out;
  }

  static OcrCrop _cropGrayscaleWithBounds({
    required String bubbleId,
    required Uint8List rgba,
    required int imgWidth,
    required ({int x0, int y0, int x1, int y1}) bounds,
    required TextOrientation orientation,
  }) {
    final x0 = bounds.x0;
    final y0 = bounds.y0;
    final x1 = bounds.x1;
    final y1 = bounds.y1;
    final srcW = math.max(1, x1 - x0);
    final srcH = math.max(1, y1 - y0);
    final (outW, outH) = BubbleRoiAnalyzer.computeInpaintWorkDims(
      srcW,
      srcH,
      maxDim: maxOcrCropDim,
      maxPixels: maxOcrCropPixels,
    );
    final gray = Uint8List(outW * outH);
    if (outW == srcW && outH == srcH) {
      for (var y = 0; y < outH; y++) {
        final sy = y0 + y;
        final dstRow = y * outW;
        for (var x = 0; x < outW; x++) {
          final sx = x0 + x;
          final idx = (sy * imgWidth + sx) * 4;
          final r = rgba[idx];
          final g = rgba[idx + 1];
          final b = rgba[idx + 2];
          gray[dstRow + x] = ((r * 77 + g * 150 + b * 29) >> 8).clamp(0, 255);
        }
      }
    } else {
      for (var y = 0; y < outH; y++) {
        final sy = (y0 + ((y + 0.5) * srcH / outH).floor()).clamp(y0, y1 - 1);
        final dstRow = y * outW;
        for (var x = 0; x < outW; x++) {
          final sx = (x0 + ((x + 0.5) * srcW / outW).floor()).clamp(x0, x1 - 1);
          final idx = (sy * imgWidth + sx) * 4;
          final r = rgba[idx];
          final g = rgba[idx + 1];
          final b = rgba[idx + 2];
          gray[dstRow + x] = ((r * 77 + g * 150 + b * 29) >> 8).clamp(0, 255);
        }
      }
    }
    return OcrCrop(bubbleId, gray, outW, outH, orientation);
  }

  /// Crops a bubble ROI to grayscale for MangaOCR with ~4.5% edge padding
  /// (clamped to `[3, 14]` px) so boundary characters (e.g. leading digits like
  /// `1` in `18時から`) are never clipped, while clipping padding at the midpoint
  /// between adjacent sibling bubbles to prevent bleeding into neighbors and
  /// downsampling directly into a bounded grayscale buffer (`<= 448×448`).
  static OcrCrop cropGrayscaleForOcr({
    required String bubbleId,
    required Uint8List rgba,
    required int imgWidth,
    required int imgHeight,
    required Rect rect,
    required TextOrientation orientation,
    List<Rect> siblingRects = const <Rect>[],
    int? selfIndex,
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

    for (var j = 0; j < siblingRects.length; j++) {
      if (j == selfIndex) {
        continue;
      }
      final sibling = siblingRects[j];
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

    return _cropGrayscaleWithBounds(
      bubbleId: bubbleId,
      rgba: rgba,
      imgWidth: imgWidth,
      bounds: (x0: x0, y0: y0, x1: x1, y1: y1),
      orientation: orientation,
    );
  }
}
