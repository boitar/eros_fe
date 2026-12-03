import 'dart:convert';

import 'package:isar_community/isar.dart';

import '../contract/host.dart';
import '../contract/models.dart';
import '../contract/settings.dart';
import 'translation_entities.dart';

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

class IsarLayerRepository implements LayerRepository {
  IsarLayerRepository(this._isar);

  final Isar _isar;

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
  Future<void> saveLayer(TranslationLayer layer) async {
    final entity = TranslationLayerEntity(
      imageKey: layer.imageKey,
      gid: layer.gid,
      ser: layer.ser,
      updatedAtMs: layer.updatedAt.toUtc().millisecondsSinceEpoch,
      payloadJson: jsonEncode(layer.toJson()),
    );
    await _isar.writeTxn(() async {
      await _isar.translationLayerEntitys.putByImageKey(entity);
    });
  }

  @override
  Future<TranslationLayer?> upsertSourceVersion(
    ImageKey imageKey, {
    required ResultKey resultKey,
    required String sourceId,
    required TranslationVersion version,
  }) async {
    final existing = await getLayer(imageKey);
    if (existing == null) {
      return null;
    }
    final updated = _applyUpsertSourceVersion(
      existing,
      resultKey: resultKey,
      sourceId: sourceId,
      version: version,
    );
    await saveLayer(updated);
    return updated;
  }

  @override
  Future<TranslationLayer?> selectSourceVersion(
    ImageKey imageKey, {
    required ResultKey resultKey,
    required int version,
  }) async {
    final existing = await getLayer(imageKey);
    if (existing == null) {
      return null;
    }
    final updated = _applySelectSourceVersion(
      existing,
      resultKey: resultKey,
      version: version,
    );
    if (updated == null) {
      return null;
    }
    await saveLayer(updated);
    return updated;
  }

  @override
  Future<TranslationLayer?> pinBubble(ImageKey imageKey, BubblePin pin) async {
    final existing = await getLayer(imageKey);
    if (existing == null) {
      return null;
    }
    final updated = existing.copyWith(
      pins: {...existing.pins, pin.bubbleId: pin},
      updatedAt: DateTime.now().toUtc(),
    );
    await saveLayer(updated);
    return updated;
  }

  @override
  Future<TranslationLayer?> unpinBubble(
    ImageKey imageKey,
    String bubbleId,
  ) async {
    final existing = await getLayer(imageKey);
    if (existing == null) {
      return null;
    }
    final nextPins = Map<String, BubblePin>.from(existing.pins)
      ..remove(bubbleId);
    final updated = existing.copyWith(
      pins: nextPins,
      updatedAt: DateTime.now().toUtc(),
    );
    await saveLayer(updated);
    return updated;
  }

  @override
  Future<TranslationLayer?> updateBubbleOcr(
    ImageKey imageKey, {
    required String bubbleId,
    required String sourceText,
  }) async {
    final existing = await getLayer(imageKey);
    if (existing == null) {
      return null;
    }
    final updated = _applyUpdateBubbleOcr(
      existing,
      bubbleId: bubbleId,
      sourceText: sourceText,
    );
    await saveLayer(updated);
    return updated;
  }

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
}

/// Pure in-memory [LayerRepository] used by tests and fallback environments.
class InMemoryLayerRepository implements LayerRepository {
  final Map<ImageKey, TranslationLayer> _layers = {};
  final Map<String, GalleryTranslatePref> _prefs = {};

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
  Future<void> saveLayer(TranslationLayer layer) async {
    _layers[layer.imageKey] = layer;
  }

  @override
  Future<TranslationLayer?> upsertSourceVersion(
    ImageKey imageKey, {
    required ResultKey resultKey,
    required String sourceId,
    required TranslationVersion version,
  }) async {
    final existing = _layers[imageKey];
    if (existing == null) {
      return null;
    }
    final updated = _applyUpsertSourceVersion(
      existing,
      resultKey: resultKey,
      sourceId: sourceId,
      version: version,
    );
    _layers[imageKey] = updated;
    return updated;
  }

  @override
  Future<TranslationLayer?> selectSourceVersion(
    ImageKey imageKey, {
    required ResultKey resultKey,
    required int version,
  }) async {
    final existing = _layers[imageKey];
    if (existing == null) {
      return null;
    }
    final updated = _applySelectSourceVersion(
      existing,
      resultKey: resultKey,
      version: version,
    );
    if (updated == null) {
      return null;
    }
    _layers[imageKey] = updated;
    return updated;
  }

  @override
  Future<TranslationLayer?> pinBubble(ImageKey imageKey, BubblePin pin) async {
    final existing = _layers[imageKey];
    if (existing == null) {
      return null;
    }
    final updated = existing.copyWith(
      pins: {...existing.pins, pin.bubbleId: pin},
      updatedAt: DateTime.now().toUtc(),
    );
    _layers[imageKey] = updated;
    return updated;
  }

  @override
  Future<TranslationLayer?> unpinBubble(
    ImageKey imageKey,
    String bubbleId,
  ) async {
    final existing = _layers[imageKey];
    if (existing == null) {
      return null;
    }
    final nextPins = Map<String, BubblePin>.from(existing.pins)
      ..remove(bubbleId);
    final updated = existing.copyWith(
      pins: nextPins,
      updatedAt: DateTime.now().toUtc(),
    );
    _layers[imageKey] = updated;
    return updated;
  }

  @override
  Future<TranslationLayer?> updateBubbleOcr(
    ImageKey imageKey, {
    required String bubbleId,
    required String sourceText,
  }) async {
    final existing = _layers[imageKey];
    if (existing == null) {
      return null;
    }
    final updated = _applyUpdateBubbleOcr(
      existing,
      bubbleId: bubbleId,
      sourceText: sourceText,
    );
    _layers[imageKey] = updated;
    return updated;
  }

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
