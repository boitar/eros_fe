import 'dart:ui';

import 'package:flutter/foundation.dart';

/// v1 只处理对白框和旁白框；拟声词不处理。
enum BubbleKind { dialogue, narration }

enum TextOrientation { vertical, horizontal }

enum DetectedClass { bubble, textBubble, textFree }

/// 图片标识。优先用 `eh:<imgkey10>`（从 href `/s/<imgkey>/<gid>-<ser>` 解析，即原图 SHA-1 前 10 位，
/// 不受重采样影响），解析不出时用 `sha1:<40hex>`（对实际解码的字节计算）。
typedef ImageKey = String;

/// `<sourceId>:<engineVersion>:<promptVersion>:<targetLang>`，例如 `google:v1:-:zh-Hans`
typedef ResultKey = String;

@immutable
class CachedBubbleLayout {
  const CachedBubbleLayout({
    required this.resultKey,
    required this.version,
    required this.text,
    required this.fontSizePolicy,
    required this.horizontalPolicy,
    required this.glyphs,
    this.overflowFallback = false,
    this.pageLayoutSignature,
    this.unifiedFontSizeNorm,
  });

  factory CachedBubbleLayout.fromJson(Map<String, Object?> json) =>
      CachedBubbleLayout(
        resultKey: json['resultKey'] as String,
        version: json['version'] as int,
        text: json['text'] as String,
        fontSizePolicy: json['fontSizePolicy'] as String,
        horizontalPolicy: json['horizontalPolicy'] as String,
        glyphs: (json['glyphs'] as List<Object?>)
            .cast<Map<String, Object?>>()
            .map(GlyphPlacement.fromJson)
            .toList(growable: false),
        overflowFallback: json['overflowFallback'] as bool? ?? false,
        pageLayoutSignature: json['pageLayoutSignature'] as String?,
        unifiedFontSizeNorm: (json['unifiedFontSizeNorm'] as num?)?.toDouble(),
      );

  final ResultKey resultKey;
  final int version;
  final String text;
  final String fontSizePolicy;
  final String horizontalPolicy;
  final List<GlyphPlacement> glyphs;
  final bool overflowFallback;

  /// Optional signature of the visible bubble set & inputs when
  /// `FontSizePolicy.unifyPage` is active so edits or visibility changes that
  /// affect the page-unified font size invalidate stale glyphs.
  final String? pageLayoutSignature;

  /// Actual normalized unified font size used when `FontSizePolicy.unifyPage`
  /// produced this layout (null under `perBubble`).
  final double? unifiedFontSizeNorm;

  bool matches({
    required ResultKey resultKey,
    required int version,
    required String text,
    required String fontSizePolicy,
    required String horizontalPolicy,
    String? pageLayoutSignature,
    double? unifiedFontSizeNorm,
  }) =>
      this.resultKey == resultKey &&
      this.version == version &&
      this.text == text &&
      this.fontSizePolicy == fontSizePolicy &&
      this.horizontalPolicy == horizontalPolicy &&
      this.pageLayoutSignature == pageLayoutSignature &&
      (unifiedFontSizeNorm == null ||
          (this.unifiedFontSizeNorm != null &&
              (this.unifiedFontSizeNorm! - unifiedFontSizeNorm).abs() <= 1e-6));

  Map<String, Object?> toJson() => {
    'resultKey': resultKey,
    'version': version,
    'text': text,
    'fontSizePolicy': fontSizePolicy,
    'horizontalPolicy': horizontalPolicy,
    'glyphs': [for (final g in glyphs) g.toJson()],
    if (overflowFallback) 'overflowFallback': overflowFallback,
    if (pageLayoutSignature != null) 'pageLayoutSignature': pageLayoutSignature,
    if (unifiedFontSizeNorm != null) 'unifiedFontSizeNorm': unifiedFontSizeNorm,
  };
}

/// Preserves a user's manual `editedText` that could not be unambiguously
/// auto-migrated across re-detection (e.g. split, merged, or tied IoU boxes).
@immutable
class UnmatchedBubbleEdit {
  const UnmatchedBubbleEdit({
    required this.oldBubbleId,
    required this.textBox,
    required this.editedText,
  });

  factory UnmatchedBubbleEdit.fromJson(Map<String, Object?> json) =>
      UnmatchedBubbleEdit(
        oldBubbleId: json['oldBubbleId'] as String,
        textBox: _readRect(json['textBox'] as Map<String, Object?>),
        editedText: json['editedText'] as String,
      );

  final String oldBubbleId;
  final Rect textBox;
  final String editedText;

  Map<String, Object?> toJson() => {
    'oldBubbleId': oldBubbleId,
    'textBox': _rectJson(textBox),
    'editedText': editedText,
  };

  @override
  bool operator ==(Object other) =>
      other is UnmatchedBubbleEdit &&
      other.oldBubbleId == oldBubbleId &&
      other.textBox == textBox &&
      other.editedText == editedText;

  @override
  int get hashCode => Object.hash(oldBubbleId, textBox, editedText);
}

@immutable
class TranslationBubble {
  const TranslationBubble({
    required this.id,
    required this.order,
    required this.kind,
    required this.textBox,
    this.bubbleBox,
    required this.orientation,
    required this.sourceText,
    this.ocrRevision = 0,
    this.hasAnalyzedMetrics = false,
    this.inkArgb,
    this.outlineArgb,
    this.outlineWidthNorm,
    this.backdropArgb,
    this.sourceEmNorm,
    this.sourceColPitchNorm,
    this.strokeRatioQ,
    this.sourceColumnCount,
    this.isFreeText = false,
    this.isLikelySfx = false,
    this.patchFile,
    this.patchRect,
    this.cachedLayout,
  });

  factory TranslationBubble.fromJson(Map<String, Object?> json) =>
      TranslationBubble(
        id: json['id'] as String,
        order: json['order'] as int,
        kind: BubbleKind.values.byName(json['kind'] as String),
        textBox: _readRect(json['textBox'] as Map<String, Object?>),
        bubbleBox: json['bubbleBox'] == null
            ? null
            : _readRect(json['bubbleBox'] as Map<String, Object?>),
        orientation: TextOrientation.values.byName(
          json['orientation'] as String,
        ),
        sourceText: json['sourceText'] as String,
        ocrRevision: json['ocrRevision'] as int? ?? 0,
        hasAnalyzedMetrics: json['hasAnalyzedMetrics'] as bool? ?? false,
        inkArgb: json['inkArgb'] as int?,
        outlineArgb: json['outlineArgb'] as int?,
        outlineWidthNorm: (json['outlineWidthNorm'] as num?)?.toDouble(),
        backdropArgb: json['backdropArgb'] as int?,
        sourceEmNorm: (json['sourceEmNorm'] as num?)?.toDouble(),
        sourceColPitchNorm: (json['sourceColPitchNorm'] as num?)?.toDouble(),
        strokeRatioQ: (json['strokeRatioQ'] as num?)?.toDouble(),
        sourceColumnCount: json['sourceColumnCount'] as int?,
        isFreeText: json['isFreeText'] as bool? ?? false,
        isLikelySfx: json['isLikelySfx'] as bool? ?? false,
        patchFile: json['patchFile'] as String?,
        patchRect: json['patchRect'] == null
            ? null
            : _readRect(json['patchRect'] as Map<String, Object?>),
        cachedLayout: json['cachedLayout'] == null
            ? null
            : CachedBubbleLayout.fromJson(
                json['cachedLayout'] as Map<String, Object?>,
              ),
      );

  final String id;
  final int order;
  final BubbleKind kind;

  /// Normalized to the full image, as are bubble and patch rectangles.
  final Rect textBox;
  final Rect? bubbleBox;
  final TextOrientation orientation;
  final String sourceText;
  final int ocrRevision;

  /// True once real source-pixel visual metrics (`inkArgb`, `outlineArgb`,
  /// `backdropArgb`, `sourceEmNorm`, etc.) have been analyzed, allowing
  /// warm-cache merges to distinguish "analyzed as null" from "not yet analyzed".
  final bool hasAnalyzedMetrics;
  final int? inkArgb;
  final int? outlineArgb;
  final double? outlineWidthNorm;
  final int? backdropArgb;
  final double? sourceEmNorm;
  final double? sourceColPitchNorm;
  final double? strokeRatioQ;
  final int? sourceColumnCount;
  final bool isFreeText;
  final bool isLikelySfx;

  /// PNG path relative to the patch store.
  final String? patchFile;
  final Rect? patchRect;

  /// Compact cached glyph layout produced from the real contour during cold
  /// render so warm re-opens match cold rendering 100% without contour drift.
  final CachedBubbleLayout? cachedLayout;

  Map<String, Object?> toJson() => {
    'id': id,
    'order': order,
    'kind': kind.name,
    'textBox': _rectJson(textBox),
    'bubbleBox': bubbleBox == null ? null : _rectJson(bubbleBox!),
    'orientation': orientation.name,
    'sourceText': sourceText,
    'ocrRevision': ocrRevision,
    if (hasAnalyzedMetrics) 'hasAnalyzedMetrics': hasAnalyzedMetrics,
    'inkArgb': inkArgb,
    if (outlineArgb != null) 'outlineArgb': outlineArgb,
    if (outlineWidthNorm != null) 'outlineWidthNorm': outlineWidthNorm,
    if (backdropArgb != null) 'backdropArgb': backdropArgb,
    if (sourceEmNorm != null) 'sourceEmNorm': sourceEmNorm,
    if (sourceColPitchNorm != null) 'sourceColPitchNorm': sourceColPitchNorm,
    if (strokeRatioQ != null) 'strokeRatioQ': strokeRatioQ,
    if (sourceColumnCount != null) 'sourceColumnCount': sourceColumnCount,
    if (isFreeText) 'isFreeText': isFreeText,
    if (isLikelySfx) 'isLikelySfx': isLikelySfx,
    'patchFile': patchFile,
    'patchRect': patchRect == null ? null : _rectJson(patchRect!),
    if (cachedLayout != null) 'cachedLayout': cachedLayout!.toJson(),
  };
}

@immutable
class TranslationVersion {
  const TranslationVersion({
    required this.texts,
    required this.createdAt,
    required this.ocrRevisions,
    this.costCny,
    this.model,
  });

  factory TranslationVersion.fromJson(Map<String, Object?> json) =>
      TranslationVersion(
        texts: Map<String, String>.from(json['texts'] as Map<String, Object?>),
        createdAt: DateTime.parse(json['createdAt'] as String),
        ocrRevisions: Map<String, int>.from(
          json['ocrRevisions'] as Map<String, Object?>,
        ),
        costCny: (json['costCny'] as num?)?.toDouble(),
        model: json['model'] as String?,
      );

  final Map<String, String> texts;
  final Map<String, int> ocrRevisions;
  final DateTime createdAt;
  final double? costCny;
  final String? model;

  Map<String, Object?> toJson() => {
    'texts': texts,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'ocrRevisions': ocrRevisions,
    'costCny': costCny,
    'model': model,
  };
}

@immutable
class TranslationSourceResult {
  TranslationSourceResult({
    required this.resultKey,
    required this.sourceId,
    required List<TranslationVersion> versions,
    required this.current,
  }) : versions = List.unmodifiable(versions) {
    if (versions.isEmpty) {
      throw ArgumentError.value(versions, 'versions', 'Must contain a version');
    }
    RangeError.checkValidIndex(current, this.versions, 'current');
  }

  factory TranslationSourceResult.fromJson(Map<String, Object?> json) =>
      TranslationSourceResult(
        resultKey: json['resultKey'] as ResultKey,
        sourceId: json['sourceId'] as String,
        versions: (json['versions'] as List<Object?>)
            .cast<Map<String, Object?>>()
            .map(TranslationVersion.fromJson)
            .toList(),
        current: json['current'] as int,
      );

  final ResultKey resultKey;
  final String sourceId;
  final List<TranslationVersion> versions;
  final int current;
  TranslationVersion get currentVersion => versions[current];

  Map<String, Object?> toJson() => {
    'resultKey': resultKey,
    'sourceId': sourceId,
    'versions': versions.map((item) => item.toJson()).toList(),
    'current': current,
  };
}

/// 单句钉住：整页重译、整页换来源都不覆盖，除非「恢复成整页来源」。
@immutable
class BubblePin {
  const BubblePin({
    required this.bubbleId,
    this.resultKey,
    this.version,
    this.editedText,
  });

  factory BubblePin.fromJson(Map<String, Object?> json) => BubblePin(
    bubbleId: json['bubbleId'] as String,
    resultKey: json['resultKey'] as ResultKey?,
    version: json['version'] as int?,
    editedText: json['editedText'] as String?,
  );

  final String bubbleId;
  final ResultKey? resultKey;
  final int? version;
  final String? editedText;

  Map<String, Object?> toJson() => {
    'bubbleId': bubbleId,
    'resultKey': resultKey,
    'version': version,
    'editedText': editedText,
  };
}

@immutable
class TranslationLayer {
  const TranslationLayer({
    required this.imageKey,
    required this.gid,
    required this.ser,
    required this.imageWidth,
    required this.imageHeight,
    required this.detectorId,
    required this.ocrId,
    required this.sourceLang,
    required this.bubbles,
    this.results = const {},
    this.pins = const {},
    this.unmatchedEdits = const [],
    required this.updatedAt,
    this.pipelineVersion = 1,
    this.freeTextPolicy,
    this.detectionGeneration = 0,
  });

  factory TranslationLayer.fromJson(Map<String, Object?> json) =>
      TranslationLayer(
        imageKey: json['imageKey'] as ImageKey,
        gid: json['gid'] as String,
        ser: json['ser'] as int,
        imageWidth: json['imageWidth'] as int,
        imageHeight: json['imageHeight'] as int,
        detectorId: json['detectorId'] as String,
        ocrId: json['ocrId'] as String,
        sourceLang: json['sourceLang'] as String,
        bubbles: (json['bubbles'] as List<Object?>)
            .cast<Map<String, Object?>>()
            .map(TranslationBubble.fromJson)
            .toList(),
        results: (json['results'] as Map<String, Object?>? ?? const {}).map(
          (id, item) => MapEntry(
            id,
            TranslationSourceResult.fromJson(item as Map<String, Object?>),
          ),
        ),
        pins: (json['pins'] as Map<String, Object?>? ?? const {}).map(
          (id, item) =>
              MapEntry(id, BubblePin.fromJson(item as Map<String, Object?>)),
        ),
        unmatchedEdits: (json['unmatchedEdits'] as List<Object?>? ?? const [])
            .cast<Map<String, Object?>>()
            .map(UnmatchedBubbleEdit.fromJson)
            .toList(growable: false),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
        pipelineVersion: json['pipelineVersion'] as int? ?? 1,
        freeTextPolicy: json['freeTextPolicy'] as String?,
        detectionGeneration: json['detectionGeneration'] as int? ?? 0,
      );

  /// Current v3 pipeline version (ink-projection orientation, true color +
  /// outline extraction, `text_free` detection + SFX tagging, `_v3.png` patch).
  static const int currentPipelineVersion = 3;

  final ImageKey imageKey;
  final String gid;
  final int ser;
  final int imageWidth, imageHeight;
  final String detectorId;
  final String ocrId;
  final String sourceLang;
  final List<TranslationBubble> bubbles;
  final Map<ResultKey, TranslationSourceResult> results;
  final Map<String, BubblePin> pins;
  final List<UnmatchedBubbleEdit> unmatchedEdits;
  final DateTime updatedAt;
  final int pipelineVersion;
  final String? freeTextPolicy;

  /// Monotonically incremented on every fresh detection / pipeline upgrade so
  /// stale in-flight translations, renders, and cached patch files targeting
  /// previous `b$i` IDs are atomically rejected.
  final int detectionGeneration;

  /// 决议顺序：pin.editedText > pin(resultKey,version) > results[resultKey].current > null
  ///
  /// 除 `pin.editedText`（用户手改永远优先）外，非手改译文必须满足版本的
  /// `ocrRevisions[bubbleId] == bubble.ocrRevision`，与 `layer_repository.dart`
  /// 的 `resolveFreshBubbleText` 保持完全一致，不返回过期译文。
  String? textFor(String bubbleId, ResultKey resultKey) {
    final pin = pins[bubbleId];
    if (pin?.editedText case final text?) {
      return text;
    }
    TranslationBubble? bubble;
    for (final item in bubbles) {
      if (item.id == bubbleId) {
        bubble = item;
        break;
      }
    }
    bool isFresh(TranslationVersion v) =>
        bubble == null || v.ocrRevisions[bubbleId] == bubble.ocrRevision;

    final pinnedResult = results[pin?.resultKey ?? resultKey];
    final version = pin?.version;
    if (pinnedResult != null) {
      if (version != null &&
          version >= 0 &&
          version < pinnedResult.versions.length) {
        final v = pinnedResult.versions[version];
        if (isFresh(v)) {
          final pinnedText = v.texts[bubbleId];
          if (pinnedText != null) {
            return pinnedText;
          }
        }
      } else if (pin?.resultKey != null && version == null) {
        final v = pinnedResult.currentVersion;
        if (isFresh(v)) {
          final pinnedText = v.texts[bubbleId];
          if (pinnedText != null) {
            return pinnedText;
          }
        }
      }
    }
    final currentVersion = results[resultKey]?.currentVersion;
    if (currentVersion == null || !isFresh(currentVersion)) {
      return null;
    }
    return currentVersion.texts[bubbleId];
  }

  TranslationLayer copyWith({
    ImageKey? imageKey,
    String? gid,
    int? ser,
    int? imageWidth,
    int? imageHeight,
    String? detectorId,
    String? ocrId,
    String? sourceLang,
    List<TranslationBubble>? bubbles,
    Map<ResultKey, TranslationSourceResult>? results,
    Map<String, BubblePin>? pins,
    List<UnmatchedBubbleEdit>? unmatchedEdits,
    DateTime? updatedAt,
    int? pipelineVersion,
    String? freeTextPolicy,
    int? detectionGeneration,
  }) => TranslationLayer(
    imageKey: imageKey ?? this.imageKey,
    gid: gid ?? this.gid,
    ser: ser ?? this.ser,
    imageWidth: imageWidth ?? this.imageWidth,
    imageHeight: imageHeight ?? this.imageHeight,
    detectorId: detectorId ?? this.detectorId,
    ocrId: ocrId ?? this.ocrId,
    sourceLang: sourceLang ?? this.sourceLang,
    bubbles: bubbles ?? this.bubbles,
    results: results ?? this.results,
    pins: pins ?? this.pins,
    unmatchedEdits: unmatchedEdits ?? this.unmatchedEdits,
    updatedAt: updatedAt ?? this.updatedAt,
    pipelineVersion: pipelineVersion ?? this.pipelineVersion,
    freeTextPolicy: freeTextPolicy ?? this.freeTextPolicy,
    detectionGeneration: detectionGeneration ?? this.detectionGeneration,
  );

  Map<String, Object?> toJson() => {
    'imageKey': imageKey,
    'gid': gid,
    'ser': ser,
    'imageWidth': imageWidth,
    'imageHeight': imageHeight,
    'detectorId': detectorId,
    'ocrId': ocrId,
    'sourceLang': sourceLang,
    'bubbles': bubbles.map((item) => item.toJson()).toList(),
    'results': results.map((id, item) => MapEntry(id, item.toJson())),
    'pins': pins.map((id, item) => MapEntry(id, item.toJson())),
    if (unmatchedEdits.isNotEmpty)
      'unmatchedEdits': [for (final item in unmatchedEdits) item.toJson()],
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'pipelineVersion': pipelineVersion,
    if (freeTextPolicy != null) 'freeTextPolicy': freeTextPolicy,
    if (detectionGeneration != 0) 'detectionGeneration': detectionGeneration,
  };
}

/// 按画廊记住开关状态和来源。
@immutable
class GalleryTranslatePref {
  const GalleryTranslatePref({
    required this.gid,
    this.enabled,
    this.sourceId,
    required this.updatedAt,
  });

  factory GalleryTranslatePref.fromJson(Map<String, Object?> json) =>
      GalleryTranslatePref(
        gid: json['gid'] as String,
        enabled: json['enabled'] as bool?,
        sourceId: json['sourceId'] as String?,
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );

  final String gid;
  final bool? enabled;
  final String? sourceId;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => {
    'gid': gid,
    'enabled': enabled,
    'sourceId': sourceId,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };
}

/// 给绘制器用的排版结果（纯数据，坐标归一化）。
@immutable
class GlyphPlacement {
  const GlyphPlacement(
    this.char,
    this.center,
    this.fontSize, {
    this.rotate90 = false,
    this.isTcy = false,
    this.fontWeight = 500,
  });

  factory GlyphPlacement.fromJson(Map<String, Object?> json) => GlyphPlacement(
    json['c'] as String,
    Offset((json['x'] as num).toDouble(), (json['y'] as num).toDouble()),
    (json['s'] as num).toDouble(),
    rotate90: json['r'] as bool? ?? false,
    isTcy: json['t'] as bool? ?? false,
    fontWeight: json['w'] as int? ?? 500,
  );

  final String char;
  final Offset center;
  final double fontSize;
  final bool rotate90;

  /// Whether this glyph cell is a vertical tate-chu-yoko run (e.g. `24`, `!?`).
  final bool isTcy;

  /// CSS-style numeric font weight (`400`..`700`, default `500`).
  final int fontWeight;

  Map<String, Object?> toJson() => {
    'c': char,
    'x': center.dx,
    'y': center.dy,
    's': fontSize,
    if (rotate90) 'r': true,
    if (isTcy) 't': true,
    if (fontWeight != 500) 'w': fontWeight,
  };
}

@immutable
class BubbleRender {
  const BubbleRender({
    required this.bubbleId,
    required this.order,
    required this.textBox,
    required this.text,
    required this.sourceText,
    required this.glyphs,
    required this.inkArgb,
    required this.resultKey,
    required this.version,
    required this.versionCount,
    this.outlineArgb,
    this.outlineWidthNorm,
    this.backdropArgb,
    this.isFreeText = false,
    this.patchFile,
    this.patchRect,
    this.pinned = false,
    this.overflowFallback = false,
  });
  final String bubbleId;
  final int order;

  /// Normalized to the full image, as are bubble and patch rectangles.
  final Rect textBox;
  final String text, sourceText;
  final List<GlyphPlacement> glyphs;
  final int inkArgb;
  final int? outlineArgb;
  final double? outlineWidthNorm;
  final int? backdropArgb;
  final bool isFreeText;
  final ResultKey resultKey;
  final int version, versionCount;

  /// PNG path relative to the patch store.
  final String? patchFile;
  final Rect? patchRect;
  final bool pinned;
  final bool overflowFallback;
}

Map<String, double> _rectJson(Rect rect) => {
  'left': rect.left,
  'top': rect.top,
  'right': rect.right,
  'bottom': rect.bottom,
};

Rect _readRect(Map<String, Object?> json) => Rect.fromLTRB(
  (json['left'] as num).toDouble(),
  (json['top'] as num).toDouble(),
  (json['right'] as num).toDouble(),
  (json['bottom'] as num).toDouble(),
);
