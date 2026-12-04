import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path/path.dart' as p;

/// Manages PNG background patches on disk (B5: PNG only, never WebP encode).
class PatchStore {
  PatchStore(this.rootDir);

  /// Versioned suffix for v2 ink-only transparent erasure patches.
  /// Legacy v1 patches (`.png` without `_v2.png`) trigger automatic rebuild.
  static const String currentPatchSuffix = '_v2.png';

  static bool isCurrentPatchFile(String? patchFile) =>
      patchFile != null && patchFile.endsWith(currentPatchSuffix);

  final String rootDir;

  /// Writes PNG bytes atomically and returns the path relative to [rootDir].
  Future<String> savePatch({
    required String gid,
    required String imageKey,
    required String bubbleId,
    required Uint8List pngBytes,
  }) async {
    final safeGid = _sanitize(gid);
    final safeKey = _sanitize(imageKey);
    final safeBubble = _sanitize(bubbleId);
    final relativePath = p.join(
      safeGid,
      '${safeKey}_$safeBubble$currentPatchSuffix',
    );
    final fullPath = resolvePath(relativePath);
    final dir = Directory(p.dirname(fullPath));
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    final tmpFile = File('$fullPath.tmp');
    await tmpFile.writeAsBytes(pngBytes, flush: true);
    await tmpFile.rename(fullPath);
    return relativePath;
  }

  String resolvePath(String patchFile) {
    final normalized = p.normalize(patchFile);
    if (p.isAbsolute(normalized) || normalized.startsWith('..')) {
      throw ArgumentError.value(
        patchFile,
        'patchFile',
        'Patch path must stay inside patch store',
      );
    }
    return p.join(rootDir, normalized);
  }

  Future<Uint8List?> readPatchBytes(String patchFile) async {
    final file = File(resolvePath(patchFile));
    if (!file.existsSync()) {
      return null;
    }
    return file.readAsBytes();
  }

  Future<void> deleteGallery(String gid) async {
    final dir = Directory(p.join(rootDir, _sanitize(gid)));
    if (dir.existsSync()) {
      await dir.delete(recursive: true);
    }
  }

  Future<void> deleteAll() async {
    final dir = Directory(rootDir);
    if (dir.existsSync()) {
      await dir.delete(recursive: true);
    }
  }

  Future<int> totalBytes() async {
    final dir = Directory(rootDir);
    if (!dir.existsSync()) {
      return 0;
    }
    var sum = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        sum += await entity.length();
      }
    }
    return sum;
  }

  /// Removes stale patches for [gid] that are not in [keepPatchFiles].
  Future<void> pruneGalleryPatches(
    String gid,
    Set<String> keepPatchFiles,
  ) async {
    final dir = Directory(p.join(rootDir, _sanitize(gid)));
    if (!dir.existsSync()) {
      return;
    }
    final keepFull = keepPatchFiles.map(resolvePath).toSet();
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is File && !keepFull.contains(entity.path)) {
        try {
          await entity.delete();
        } catch (_) {}
      }
    }
  }

  static String _sanitize(String raw) =>
      raw.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
}

/// Decoded [ui.Image] LRU cache retaining only the active group ± 1 group.
class PatchImageLruCache {
  PatchImageLruCache({
    required this.store,
    this.maxEntries = 48,
    Future<ui.Image?> Function(Uint8List bytes)? decoder,
  }) : _decoder = decoder ?? _defaultDecode;

  final PatchStore store;
  final int maxEntries;
  final Future<ui.Image?> Function(Uint8List bytes) _decoder;
  final LinkedHashMap<String, _CachedPatch> _entries = LinkedHashMap();
  final Map<String, int> _keyInvalidations = <String, int>{};
  int _generation = 0;
  bool _disposed = false;
  Set<int>? _retainedSers;

  Future<ui.Image?> getOrLoad(int ser, String patchFile) async {
    if (_disposed) {
      return null;
    }
    final existing = _entries.remove(patchFile);
    if (existing != null) {
      _entries[patchFile] = existing;
      return existing.image;
    }
    final gen = _generation;
    final keyGen = _keyInvalidations[patchFile] ?? 0;
    final bytes = await store.readPatchBytes(patchFile);
    if (bytes == null || bytes.isEmpty) {
      return null;
    }
    if (_isStaleLoad(ser, patchFile, gen, keyGen)) {
      return null;
    }
    final image = await _decoder(bytes);
    if (image == null) {
      return null;
    }
    if (_isStaleLoad(ser, patchFile, gen, keyGen)) {
      image.dispose();
      return null;
    }
    final stale = _entries.remove(patchFile);
    stale?.image.dispose();
    _entries[patchFile] = _CachedPatch(ser: ser, image: image);
    _evictOverflow();
    return image;
  }

  /// Retains only pages inside [retainedSers] (current group ± 1 group).
  void retainPages(Set<int> retainedSers) {
    _retainedSers = Set<int>.of(retainedSers);
    final toRemove = <String>[];
    for (final entry in _entries.entries) {
      if (!retainedSers.contains(entry.value.ser)) {
        toRemove.add(entry.key);
      }
    }
    for (final key in toRemove) {
      _entries.remove(key)?.image.dispose();
    }
  }

  void invalidate(String patchFile) {
    _keyInvalidations[patchFile] = (_keyInvalidations[patchFile] ?? 0) + 1;
    _entries.remove(patchFile)?.image.dispose();
  }

  int get length => _entries.length;

  void clear() {
    _generation++;
    _retainedSers = null;
    _keyInvalidations.clear();
    for (final entry in _entries.values) {
      entry.image.dispose();
    }
    _entries.clear();
  }

  void dispose() {
    _disposed = true;
    clear();
  }

  bool _isStaleLoad(int ser, String patchFile, int gen, int keyGen) {
    if (_disposed || _generation != gen) {
      return true;
    }
    if ((_keyInvalidations[patchFile] ?? 0) != keyGen) {
      return true;
    }
    final retained = _retainedSers;
    if (retained != null && !retained.contains(ser)) {
      return true;
    }
    return false;
  }

  void _evictOverflow() {
    while (_entries.length > maxEntries) {
      final oldestKey = _entries.keys.first;
      _entries.remove(oldestKey)?.image.dispose();
    }
  }

  static Future<ui.Image?> _defaultDecode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      return frame.image;
    } finally {
      codec.dispose();
    }
  }
}

class _CachedPatch {
  _CachedPatch({required this.ser, required this.image});

  final int ser;
  final ui.Image image;
}
