import 'dart:async';
import 'dart:convert';

import 'package:isar_community/isar.dart';

import '../contract/host.dart';
import '../contract/models.dart';
import '../contract/settings.dart';
import 'translation_entities.dart';

/// Resolves display text for [bubble] under [resultKey] while enforcing
/// `ocrRevision` freshness for non-edited translations.
///
/// Resolution order:
/// 1. `pin.editedText` (user manual edit always wins regardless of OCR revision).
/// 2. `pin(resultKey, version)` — ONLY if that version's `ocrRevisions[bubble.id]`
///    matches `bubble.ocrRevision`.
/// 3. `results[resultKey].currentVersion` — ONLY if its `ocrRevisions[bubble.id]`
///    matches `bubble.ocrRevision`.
/// 4. Otherwise `null` (stale / missing translation that needs re-translation).
bool _isUsableTranslation(TranslationBubble bubble, String? text) {
  if (text == null) {
    return false;
  }
  if (bubble.sourceText.trim().isNotEmpty && text.trim().isEmpty) {
    return false;
  }
  return true;
}

String? resolveFreshBubbleText(
  TranslationLayer layer,
  TranslationBubble bubble,
  ResultKey resultKey,
) {
  final pin = layer.pins[bubble.id];
  if (pin?.editedText case final edited?) {
    return edited;
  }

  if (pin != null) {
    final pinnedKey = pin.resultKey ?? resultKey;
    final pinnedResult = layer.results[pinnedKey];
    if (pinnedResult != null) {
      final versionIdx = pin.version;
      if (versionIdx != null &&
          versionIdx >= 0 &&
          versionIdx < pinnedResult.versions.length) {
        final v = pinnedResult.versions[versionIdx];
        if (isVersionFreshForBubble(v, bubble)) {
          final text = v.texts[bubble.id];
          if (_isUsableTranslation(bubble, text)) {
            return text;
          }
        }
      } else if (pin.resultKey != null && versionIdx == null) {
        final v = pinnedResult.currentVersion;
        if (isVersionFreshForBubble(v, bubble)) {
          final text = v.texts[bubble.id];
          if (_isUsableTranslation(bubble, text)) {
            return text;
          }
        }
      }
    }
  }

  final currentResult = layer.results[resultKey];
  if (currentResult == null) {
    return null;
  }
  final currentVersion = currentResult.currentVersion;
  if (!isVersionFreshForBubble(currentVersion, bubble)) {
    return null;
  }
  final text = currentVersion.texts[bubble.id];
  return _isUsableTranslation(bubble, text) ? text : null;
}

/// Returns `true` if [version] was translated against [bubble]'s current
/// `ocrRevision`.
bool isVersionFreshForBubble(
  TranslationVersion version,
  TranslationBubble bubble,
) => version.ocrRevisions[bubble.id] == bubble.ocrRevision;

/// Returns IDs of bubbles in [layer] whose translation under [resultKey] is
/// missing or stale relative to each bubble's current `ocrRevision` (skipping
/// bubbles pinned with a user manual `editedText`).
List<String> staleBubbleIdsFor(
  TranslationLayer layer,
  ResultKey resultKey, {
  Set<String>? onlyBubbleIds,
}) {
  final stale = <String>[];
  for (final bubble in layer.bubbles) {
    if (onlyBubbleIds != null && !onlyBubbleIds.contains(bubble.id)) {
      continue;
    }
    final pin = layer.pins[bubble.id];
    if (pin?.editedText != null) {
      continue;
    }
    if (resolveFreshBubbleText(layer, bubble, resultKey) == null) {
      stale.add(bubble.id);
    }
  }
  return stale;
}

/// Persistence layer for [TranslationLayer] and [GalleryTranslatePref].
abstract interface class LayerRepository {
  Future<TranslationLayer?> getLayer(ImageKey imageKey);

  Future<List<TranslationLayer>> getLayersByGallery(String gid);

  Future<void> saveLayer(TranslationLayer layer);

  /// Appends [version] under [resultKey], keeping all prior versions and
  /// advancing `current` to the newest version. Single-bubble pins are untouched.
  Future<TranslationLayer?> upsertSourceVersion(
    ImageKey imageKey, {
    required ResultKey resultKey,
    required String sourceId,
    required TranslationVersion version,
  });

  /// Switches the active version index for [resultKey] on [imageKey].
  Future<TranslationLayer?> selectSourceVersion(
    ImageKey imageKey, {
    required ResultKey resultKey,
    required int version,
  });

  /// Pins a single bubble (edited text or specific source/version).
  Future<TranslationLayer?> pinBubble(ImageKey imageKey, BubblePin pin);

  /// Removes a single bubble pin, restoring it to the page-level source.
  Future<TranslationLayer?> unpinBubble(ImageKey imageKey, String bubbleId);

  /// Updates a bubble's OCR source text and increments its `ocrRevision`.
  Future<TranslationLayer?> updateBubbleOcr(
    ImageKey imageKey, {
    required String bubbleId,
    required String sourceText,
  });

  Future<GalleryTranslatePref?> getGalleryPref(String gid);

  Future<void> saveGalleryPref(GalleryTranslatePref pref);

  Future<void> deleteGallery(String gid);

  Future<void> deleteAll();

  /// Removes layers older than [retention] relative to [now].
  Future<List<String>> pruneExpired(CacheRetention retention, {DateTime? now});

  Future<CacheUsage> cacheUsage({int patchBytes = 0});
}

/// Serializes concurrent read-modify-write operations targeting the same
/// [ImageKey] so overlapping async mutations never clobber one another.
class _KeyedAsyncLock {
  final Map<String, Future<void>> _tails = {};

  Future<T> run<T>(String key, Future<T> Function() action) {
    final prev = _tails[key] ?? Future<void>.value();
    final completer = Completer<T>();
    final next = prev.catchError((_) {}).then((_) async {
      try {
        final value = await action();
        completer.complete(value);
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    _tails[key] = next;
    next.whenComplete(() {
      if (identical(_tails[key], next)) {
        _tails.remove(key);
      }
    });
    return completer.future;
  }
}

class IsarLayerRepository implements LayerRepository {
  IsarLayerRepository(this._isar);

  final Isar _isar;
  final _KeyedAsyncLock _keyLock = _KeyedAsyncLock();

  @override
  Future<TranslationLayer?> getLayer(ImageKey imageKey) async {
    final entity = await _isar.translationLayerEntitys.getByImageKey(imageKey);
    if (entity == null) {
      return null;
    }
    return _decodeLayer(entity.payloadJson);
  }

  @override
  Future<List<TranslationLayer>> getLayersByGallery(String gid) async {
    final entities = await _isar.translationLayerEntitys
        .where()
        .gidEqualTo(gid)
        .findAll();
    final layers = <TranslationLayer>[];
    for (final entity in entities) {
      final decoded = _decodeLayer(entity.payloadJson);
      if (decoded != null) {
        layers.add(decoded);
      }
    }
    layers.sort((a, b) => a.ser.compareTo(b.ser));
    return layers;
  }

  @override
  Future<void> saveLayer(TranslationLayer layer) =>
      _keyLock.run(layer.imageKey, () async {
        await _isar.writeTxn(() async {
          final existingEntity = await _isar.translationLayerEntitys
              .getByImageKey(layer.imageKey);
          final existing = existingEntity == null
              ? null
              : _decodeLayer(existingEntity.payloadJson);
          final merged = existing == null
              ? layer
              : _mergePreservingConcurrentResultsAndPins(existing, layer);
          await _isar.translationLayerEntitys.putByImageKey(
            _encodeEntity(merged),
          );
        });
      });

  /// Atomically reads, transforms, and writes [TranslationLayerEntity] inside a
  /// single Isar `writeTxn`, serialized per `imageKey`.
  Future<TranslationLayer?> _mutateLayerAtomically(
    ImageKey imageKey,
    TranslationLayer? Function(TranslationLayer existing) transform,
  ) => _keyLock.run(imageKey, () {
    return _isar.writeTxn<TranslationLayer?>(() async {
      final entity = await _isar.translationLayerEntitys.getByImageKey(
        imageKey,
      );
      if (entity == null) {
        return null;
      }
      final existing = _decodeLayer(entity.payloadJson);
      if (existing == null) {
        return null;
      }
      final updated = transform(existing);
      if (updated == null) {
        return null;
      }
      await _isar.translationLayerEntitys.putByImageKey(_encodeEntity(updated));
      return updated;
    });
  });

  @override
  Future<TranslationLayer?> upsertSourceVersion(
    ImageKey imageKey, {
    required ResultKey resultKey,
    required String sourceId,
    required TranslationVersion version,
  }) => _mutateLayerAtomically(
    imageKey,
    (existing) => _applyUpsertSourceVersion(
      existing,
      resultKey: resultKey,
      sourceId: sourceId,
      version: version,
    ),
  );

  @override
  Future<TranslationLayer?> selectSourceVersion(
    ImageKey imageKey, {
    required ResultKey resultKey,
    required int version,
  }) => _mutateLayerAtomically(
    imageKey,
    (existing) => _applySelectSourceVersion(
      existing,
      resultKey: resultKey,
      version: version,
    ),
  );

  @override
  Future<TranslationLayer?> pinBubble(ImageKey imageKey, BubblePin pin) =>
      _mutateLayerAtomically(
        imageKey,
        (existing) => existing.copyWith(
          pins: {...existing.pins, pin.bubbleId: pin},
          updatedAt: DateTime.now().toUtc(),
        ),
      );

  @override
  Future<TranslationLayer?> unpinBubble(ImageKey imageKey, String bubbleId) =>
      _mutateLayerAtomically(imageKey, (existing) {
        final nextPins = Map<String, BubblePin>.from(existing.pins)
          ..remove(bubbleId);
        return existing.copyWith(
          pins: nextPins,
          updatedAt: DateTime.now().toUtc(),
        );
      });

  @override
  Future<TranslationLayer?> updateBubbleOcr(
    ImageKey imageKey, {
    required String bubbleId,
    required String sourceText,
  }) => _mutateLayerAtomically(
    imageKey,
    (existing) => _applyUpdateBubbleOcr(
      existing,
      bubbleId: bubbleId,
      sourceText: sourceText,
    ),
  );

  @override
  Future<GalleryTranslatePref?> getGalleryPref(String gid) async {
    final entity = await _isar.galleryTranslatePrefEntitys.getByGid(gid);
    if (entity == null) {
      return null;
    }
    return GalleryTranslatePref(
      gid: entity.gid,
      enabled: entity.enabled,
      sourceId: entity.sourceId,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        entity.updatedAtMs,
        isUtc: true,
      ),
    );
  }

  @override
  Future<void> saveGalleryPref(GalleryTranslatePref pref) async {
    final entity = GalleryTranslatePrefEntity(
      gid: pref.gid,
      enabled: pref.enabled,
      sourceId: pref.sourceId,
      updatedAtMs: pref.updatedAt.toUtc().millisecondsSinceEpoch,
    );
    await _isar.writeTxn(() async {
      await _isar.galleryTranslatePrefEntitys.putByGid(entity);
    });
  }

  @override
  Future<void> deleteGallery(String gid) async {
    await _isar.writeTxn(() async {
      await _isar.translationLayerEntitys.where().gidEqualTo(gid).deleteAll();
    });
  }

  @override
  Future<void> deleteAll() async {
    await _isar.writeTxn(() async {
      await _isar.translationLayerEntitys.where().deleteAll();
    });
  }

  @override
  Future<List<String>> pruneExpired(
    CacheRetention retention, {
    DateTime? now,
  }) async {
    final cutoffMs = _retentionCutoffMs(retention, now: now);
    if (cutoffMs == null) {
      return const [];
    }
    final stale = await _isar.translationLayerEntitys
        .where()
        .updatedAtMsLessThan(cutoffMs)
        .findAll();
    if (stale.isEmpty) {
      return const [];
    }
    final affectedGids = stale.map((e) => e.gid).toSet().toList();
    final ids = stale.map((e) => e.id).toList();
    await _isar.writeTxn(() async {
      await _isar.translationLayerEntitys.deleteAll(ids);
    });
    return affectedGids;
  }

  @override
  Future<CacheUsage> cacheUsage({int patchBytes = 0}) async {
    final all = await _isar.translationLayerEntitys.where().findAll();
    final gids = <String>{};
    var bytes = patchBytes;
    for (final entity in all) {
      gids.add(entity.gid);
      bytes += utf8.encode(entity.payloadJson).length;
    }
    return CacheUsage(gids.length, bytes);
  }

  static TranslationLayerEntity _encodeEntity(TranslationLayer layer) =>
      TranslationLayerEntity(
        imageKey: layer.imageKey,
        gid: layer.gid,
        ser: layer.ser,
        updatedAtMs: layer.updatedAt.toUtc().millisecondsSinceEpoch,
        payloadJson: jsonEncode(layer.toJson()),
      );
}

/// Pure in-memory [LayerRepository] used by tests and fallback environments,
/// sharing the same per-`imageKey` atomic mutation guarantees as
/// [IsarLayerRepository].
class InMemoryLayerRepository implements LayerRepository {
  InMemoryLayerRepository({this.artificialDelay = Duration.zero});

  /// Optional delay used in concurrency tests to stress interleaved writes.
  final Duration artificialDelay;

  final Map<ImageKey, TranslationLayer> _layers = {};
  final Map<String, GalleryTranslatePref> _prefs = {};
  final _KeyedAsyncLock _keyLock = _KeyedAsyncLock();

  @override
  Future<TranslationLayer?> getLayer(ImageKey imageKey) async =>
      _layers[imageKey];

  @override
  Future<List<TranslationLayer>> getLayersByGallery(String gid) async {
    final list = _layers.values.where((l) => l.gid == gid).toList()
      ..sort((a, b) => a.ser.compareTo(b.ser));
    return list;
  }

  @override
  Future<void> saveLayer(TranslationLayer layer) =>
      _keyLock.run(layer.imageKey, () async {
        if (artificialDelay > Duration.zero) {
          await Future<void>.delayed(artificialDelay);
        }
        final existing = _layers[layer.imageKey];
        _layers[layer.imageKey] = existing == null
            ? layer
            : _mergePreservingConcurrentResultsAndPins(existing, layer);
      });

  Future<TranslationLayer?> _mutateLayerAtomically(
    ImageKey imageKey,
    TranslationLayer? Function(TranslationLayer existing) transform,
  ) => _keyLock.run(imageKey, () async {
    final existing = _layers[imageKey];
    if (existing == null) {
      return null;
    }
    if (artificialDelay > Duration.zero) {
      await Future<void>.delayed(artificialDelay);
    }
    final updated = transform(existing);
    if (updated == null) {
      return null;
    }
    _layers[imageKey] = updated;
    return updated;
  });

  @override
  Future<TranslationLayer?> upsertSourceVersion(
    ImageKey imageKey, {
    required ResultKey resultKey,
    required String sourceId,
    required TranslationVersion version,
  }) => _mutateLayerAtomically(
    imageKey,
    (existing) => _applyUpsertSourceVersion(
      existing,
      resultKey: resultKey,
      sourceId: sourceId,
      version: version,
    ),
  );

  @override
  Future<TranslationLayer?> selectSourceVersion(
    ImageKey imageKey, {
    required ResultKey resultKey,
    required int version,
  }) => _mutateLayerAtomically(
    imageKey,
    (existing) => _applySelectSourceVersion(
      existing,
      resultKey: resultKey,
      version: version,
    ),
  );

  @override
  Future<TranslationLayer?> pinBubble(ImageKey imageKey, BubblePin pin) =>
      _mutateLayerAtomically(
        imageKey,
        (existing) => existing.copyWith(
          pins: {...existing.pins, pin.bubbleId: pin},
          updatedAt: DateTime.now().toUtc(),
        ),
      );

  @override
  Future<TranslationLayer?> unpinBubble(ImageKey imageKey, String bubbleId) =>
      _mutateLayerAtomically(imageKey, (existing) {
        final nextPins = Map<String, BubblePin>.from(existing.pins)
          ..remove(bubbleId);
        return existing.copyWith(
          pins: nextPins,
          updatedAt: DateTime.now().toUtc(),
        );
      });

  @override
  Future<TranslationLayer?> updateBubbleOcr(
    ImageKey imageKey, {
    required String bubbleId,
    required String sourceText,
  }) => _mutateLayerAtomically(
    imageKey,
    (existing) => _applyUpdateBubbleOcr(
      existing,
      bubbleId: bubbleId,
      sourceText: sourceText,
    ),
  );

  @override
  Future<GalleryTranslatePref?> getGalleryPref(String gid) async => _prefs[gid];

  @override
  Future<void> saveGalleryPref(GalleryTranslatePref pref) async {
    _prefs[pref.gid] = pref;
  }

  @override
  Future<void> deleteGallery(String gid) async {
    _layers.removeWhere((_, layer) => layer.gid == gid);
  }

  @override
  Future<void> deleteAll() async {
    _layers.clear();
  }

  @override
  Future<List<String>> pruneExpired(
    CacheRetention retention, {
    DateTime? now,
  }) async {
    final cutoffMs = _retentionCutoffMs(retention, now: now);
    if (cutoffMs == null) {
      return const [];
    }
    final affected = <String>{};
    _layers.removeWhere((_, layer) {
      final expired = layer.updatedAt.toUtc().millisecondsSinceEpoch < cutoffMs;
      if (expired) {
        affected.add(layer.gid);
      }
      return expired;
    });
    return affected.toList();
  }

  @override
  Future<CacheUsage> cacheUsage({int patchBytes = 0}) async {
    final gids = <String>{};
    var bytes = patchBytes;
    for (final layer in _layers.values) {
      gids.add(layer.gid);
      bytes += utf8.encode(jsonEncode(layer.toJson())).length;
    }
    return CacheUsage(gids.length, bytes);
  }
}

/// Preserves concurrently updated `bubbles` (higher `ocrRevision` / `sourceText`
/// alongside newly rendered patch metadata), newer/longer `results`, and `pins`
/// when `saveLayer` writes a potentially stale layer snapshot.
TranslationLayer _mergePreservingConcurrentResultsAndPins(
  TranslationLayer existing,
  TranslationLayer incoming,
) {
  // When upgrading a legacy pipeline layer (e.g. v1/v2 -> v3) or re-detecting
  // to enable out-of-bubble free text (`off` -> non-`off`), replace the whole
  // detection snapshot cleanly so migrated pins survive and stale bubble IDs
  // are never resurrected alongside the new layout.
  final isPipelineUpgrade =
      incoming.pipelineVersion > existing.pipelineVersion ||
      (existing.freeTextPolicy == FreeTextPolicy.off.name &&
          incoming.freeTextPolicy != null &&
          incoming.freeTextPolicy != FreeTextPolicy.off.name);
  if (isPipelineUpgrade) {
    return incoming;
  }

  final existingBubblesById = <String, TranslationBubble>{
    for (final b in existing.bubbles) b.id: b,
  };
  final mergedBubbles = <TranslationBubble>[
    for (final inBubble in incoming.bubbles)
      _mergeBubble(existingBubblesById[inBubble.id], inBubble),
  ];
  final incomingIds = {for (final b in incoming.bubbles) b.id};
  for (final exBubble in existing.bubbles) {
    if (!incomingIds.contains(exBubble.id)) {
      mergedBubbles.add(exBubble);
    }
  }

  final mergedResults = <ResultKey, TranslationSourceResult>{
    ...existing.results,
  };
  for (final entry in incoming.results.entries) {
    final prior = mergedResults[entry.key];
    if (prior == null) {
      mergedResults[entry.key] = entry.value;
    } else {
      mergedResults[entry.key] = _pickNewerSourceResult(
        prior,
        entry.value,
        existingUpdatedAt: existing.updatedAt,
        incomingUpdatedAt: incoming.updatedAt,
      );
    }
  }

  // Always preserve `existing.pins` verbatim when updating an existing layer:
  // dedicated atomic mutations (`pinBubble` / `unpinBubble`) exclusively own
  // pin additions, edits, and removals, so a stale `saveLayer` snapshot can
  // neither overwrite a newer pin nor resurrect a removed pin.
  final mergedPins = Map<String, BubblePin>.unmodifiable(existing.pins);

  final mergedUpdatedAt = existing.updatedAt.isAfter(incoming.updatedAt)
      ? existing.updatedAt
      : incoming.updatedAt;

  return incoming.copyWith(
    bubbles: mergedBubbles,
    results: mergedResults,
    pins: mergedPins,
    updatedAt: mergedUpdatedAt,
  );
}

TranslationBubble _mergeBubble(
  TranslationBubble? existing,
  TranslationBubble incoming,
) {
  if (existing == null) {
    return incoming;
  }
  if (existing.ocrRevision > incoming.ocrRevision) {
    // Preserve the newer OCR text & revision while keeping any newly rendered
    // patch and visual analysis metadata from the concurrent render save.
    return TranslationBubble(
      id: existing.id,
      order: existing.order,
      kind: existing.kind,
      textBox: existing.textBox,
      bubbleBox: existing.bubbleBox,
      orientation: existing.orientation,
      sourceText: existing.sourceText,
      ocrRevision: existing.ocrRevision,
      inkArgb: incoming.inkArgb ?? existing.inkArgb,
      outlineArgb: incoming.outlineArgb ?? existing.outlineArgb,
      outlineWidthNorm: incoming.outlineWidthNorm ?? existing.outlineWidthNorm,
      backdropArgb: incoming.backdropArgb ?? existing.backdropArgb,
      sourceEmNorm: incoming.sourceEmNorm ?? existing.sourceEmNorm,
      sourceColPitchNorm:
          incoming.sourceColPitchNorm ?? existing.sourceColPitchNorm,
      strokeRatioQ: incoming.strokeRatioQ ?? existing.strokeRatioQ,
      sourceColumnCount:
          incoming.sourceColumnCount ?? existing.sourceColumnCount,
      isFreeText: existing.isFreeText,
      isLikelySfx: existing.isLikelySfx,
      patchFile: incoming.patchFile ?? existing.patchFile,
      patchRect: incoming.patchRect ?? existing.patchRect,
    );
  }
  return TranslationBubble(
    id: incoming.id,
    order: incoming.order,
    kind: incoming.kind,
    textBox: incoming.textBox,
    bubbleBox: incoming.bubbleBox,
    orientation: incoming.orientation,
    sourceText: incoming.sourceText,
    ocrRevision: incoming.ocrRevision,
    inkArgb: incoming.inkArgb ?? existing.inkArgb,
    outlineArgb: incoming.outlineArgb ?? existing.outlineArgb,
    outlineWidthNorm: incoming.outlineWidthNorm ?? existing.outlineWidthNorm,
    backdropArgb: incoming.backdropArgb ?? existing.backdropArgb,
    sourceEmNorm: incoming.sourceEmNorm ?? existing.sourceEmNorm,
    sourceColPitchNorm:
        incoming.sourceColPitchNorm ?? existing.sourceColPitchNorm,
    strokeRatioQ: incoming.strokeRatioQ ?? existing.strokeRatioQ,
    sourceColumnCount: incoming.sourceColumnCount ?? existing.sourceColumnCount,
    isFreeText: incoming.isFreeText,
    isLikelySfx: incoming.isLikelySfx,
    patchFile: incoming.patchFile ?? existing.patchFile,
    patchRect: incoming.patchRect ?? existing.patchRect,
  );
}

TranslationSourceResult _pickNewerSourceResult(
  TranslationSourceResult existing,
  TranslationSourceResult incoming, {
  required DateTime existingUpdatedAt,
  required DateTime incomingUpdatedAt,
}) {
  if (existing.versions.length != incoming.versions.length) {
    return existing.versions.length > incoming.versions.length
        ? existing
        : incoming;
  }
  final existingLatest = _latestVersionCreatedAt(existing);
  final incomingLatest = _latestVersionCreatedAt(incoming);
  if (existingLatest != null && incomingLatest != null) {
    if (existingLatest.isAfter(incomingLatest)) {
      return existing;
    }
    if (incomingLatest.isAfter(existingLatest)) {
      return incoming;
    }
  }
  return existingUpdatedAt.isAfter(incomingUpdatedAt) ? existing : incoming;
}

DateTime? _latestVersionCreatedAt(TranslationSourceResult result) {
  DateTime? latest;
  for (final version in result.versions) {
    final ts = version.createdAt.toUtc();
    if (latest == null || ts.isAfter(latest)) {
      latest = ts;
    }
  }
  return latest;
}

TranslationLayer? _decodeLayer(String rawJson) {
  try {
    final map = jsonDecode(rawJson);
    if (map is! Map<String, Object?>) {
      return null;
    }
    return TranslationLayer.fromJson(map);
  } catch (_) {
    return null;
  }
}

TranslationLayer _applyUpsertSourceVersion(
  TranslationLayer existing, {
  required ResultKey resultKey,
  required String sourceId,
  required TranslationVersion version,
}) {
  final prior = existing.results[resultKey];
  final versions = <TranslationVersion>[...?prior?.versions, version];
  final nextResult = TranslationSourceResult(
    resultKey: resultKey,
    sourceId: sourceId,
    versions: versions,
    current: versions.length - 1,
  );
  return existing.copyWith(
    results: {...existing.results, resultKey: nextResult},
    updatedAt: version.createdAt.toUtc(),
  );
}

TranslationLayer? _applySelectSourceVersion(
  TranslationLayer existing, {
  required ResultKey resultKey,
  required int version,
}) {
  final prior = existing.results[resultKey];
  if (prior == null || version < 0 || version >= prior.versions.length) {
    return null;
  }
  final nextResult = TranslationSourceResult(
    resultKey: resultKey,
    sourceId: prior.sourceId,
    versions: prior.versions,
    current: version,
  );
  return existing.copyWith(
    results: {...existing.results, resultKey: nextResult},
    updatedAt: DateTime.now().toUtc(),
  );
}

TranslationLayer _applyUpdateBubbleOcr(
  TranslationLayer existing, {
  required String bubbleId,
  required String sourceText,
}) {
  final nextBubbles = existing.bubbles.map((bubble) {
    if (bubble.id != bubbleId) {
      return bubble;
    }
    return TranslationBubble(
      id: bubble.id,
      order: bubble.order,
      kind: bubble.kind,
      textBox: bubble.textBox,
      bubbleBox: bubble.bubbleBox,
      orientation: bubble.orientation,
      sourceText: sourceText,
      ocrRevision: bubble.ocrRevision + 1,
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
    );
  }).toList();
  return existing.copyWith(
    bubbles: nextBubbles,
    updatedAt: DateTime.now().toUtc(),
  );
}

int? _retentionCutoffMs(CacheRetention retention, {DateTime? now}) {
  final base = (now ?? DateTime.now()).toUtc();
  return switch (retention) {
    CacheRetention.d7 =>
      base.subtract(const Duration(days: 7)).millisecondsSinceEpoch,
    CacheRetention.d30 =>
      base.subtract(const Duration(days: 30)).millisecondsSinceEpoch,
    CacheRetention.forever => null,
  };
}
