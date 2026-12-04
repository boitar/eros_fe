import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path/path.dart' as p;

/// Manages PNG background patches on disk (B5: PNG only, never WebP encode).
class PatchStore {
  PatchStore(this.rootDir);

  /// Versioned suffix for v3 ink+outline transparent erasure patches.
  /// Legacy v1/v2 patches (without `_v3.png`) trigger automatic rebuild.
  static const String currentPatchSuffix = '_v3.png';

  static String generationSuffix(int detectionGeneration) =>
      '_g$detectionGeneration$currentPatchSuffix';

  static bool isCurrentPatchFile(String? patchFile, {int? expectedGeneration}) {
    if (patchFile == null || !patchFile.endsWith(currentPatchSuffix)) {
      return false;
    }
    if (expectedGeneration != null) {
      return patchFile.endsWith(generationSuffix(expectedGeneration));
    }
    return true;
  }

  final String rootDir;
  static int _tmpSeq = 0;
  final Map<String, Future<void>> _pathLocks = <String, Future<void>>{};

  /// Serializes write/delete operations targeting the same normalized relative
  /// patch path in FIFO order without blocking operations on distinct paths.
  Future<T> _withPathLock<T>(String relativePath, Future<T> Function() action) {
    final key = p.normalize(relativePath);
    final prev = _pathLocks[key] ?? Future<void>.value();
    final completer = Completer<T>();
    final next = prev.catchError((_) {}).then((_) async {
      try {
        completer.complete(await action());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    _pathLocks[key] = next;
    next.whenComplete(() {
      if (identical(_pathLocks[key], next)) {
        _pathLocks.remove(key);
      }
    });
    return completer.future;
  }

  /// Writes PNG bytes atomically via a unique per-write temporary file and
  /// returns the path relative to [rootDir].
  Future<String> savePatch({
    required String gid,
    required String imageKey,
    required String bubbleId,
    required Uint8List pngBytes,
    int detectionGeneration = 0,
  }) async {
    final safeGid = _sanitize(gid);
    final safeKey = _sanitize(imageKey);
    final safeBubble = _sanitize(bubbleId);
    final relativePath = p.join(
      safeGid,
      '${safeKey}_$safeBubble${generationSuffix(detectionGeneration)}',
    );
    return _withPathLock(relativePath, () async {
      final fullPath = resolvePath(relativePath);
      final dir = Directory(p.dirname(fullPath));
      if (!dir.existsSync()) {
        await dir.create(recursive: true);
      }
      final tmpFile = File('$fullPath.$pid.${_tmpSeq++}.tmp');
      try {
        await tmpFile.writeAsBytes(pngBytes, flush: true);
        await tmpFile.rename(fullPath);
        return relativePath;
      } catch (_) {
        try {
          if (tmpFile.existsSync()) {
            await tmpFile.delete();
          }
        } catch (_) {}
        rethrow;
      }
    });
  }

  /// Verifies that [patchFile] exists on disk and is non-empty so evicted
  /// temporary cache files (e.g. after iOS purges `tmp/`) trigger self-healing.
  Future<bool> patchExistsOnDisk(String? patchFile) async {
    if (patchFile == null || patchFile.isEmpty) {
      return false;
    }
    try {
      final file = File(resolvePath(patchFile));
      if (!file.existsSync()) {
        return false;
      }
      return await file.length() > 0;
    } catch (_) {
      return false;
    }
  }

  static final RegExp _generationFilePattern = RegExp(r'_g(\d+)_v\d+\.png$');

  /// Extracts the numeric detection generation from a patch filename (e.g.
  /// `img_b0_g42_v3.png` -> `42`), or returns `null` for legacy unversioned
  /// filenames without `_g<N>`.
  static int? parseGenerationFromFileName(String fileName) {
    final m = _generationFilePattern.firstMatch(fileName);
    if (m == null) {
      return null;
    }
    return int.tryParse(m.group(1)!);
  }

  /// Removes stale patches belonging to [imageKey] under [gid] whose generation
  /// is strictly older than [keepGeneration] (`fileGen < keepGeneration`), or
  /// legacy unversioned `.png` files when `keepGeneration > 0`. Never deletes
  /// patches with `fileGen >= keepGeneration` or in-flight `.tmp` files.
  Future<void> deleteStalePatchesForImage({
    required String gid,
    required String imageKey,
    required int keepGeneration,
  }) async {
    final dir = Directory(p.join(rootDir, _sanitize(gid)));
    if (!dir.existsSync()) {
      return;
    }
    final prefix = '${_sanitize(imageKey)}_';
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) {
          continue;
        }
        final name = p.basename(entity.path);
        if (!name.startsWith(prefix) || !name.endsWith('.png')) {
          continue;
        }
        final fileGen = parseGenerationFromFileName(name);
        final shouldDelete = fileGen != null
            ? fileGen < keepGeneration
            : keepGeneration > 0;
        if (shouldDelete) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    } catch (_) {
      // Directory may have been concurrently removed by cache clear / teardown.
    }
  }

  /// Best-effort deletion of a single corrupt/stale patch file on disk.
  Future<void> deletePatchFile(String patchFile) async {
    if (patchFile.isEmpty) {
      return;
    }
    await _withPathLock(patchFile, () async {
      try {
        final file = File(resolvePath(patchFile));
        if (file.existsSync()) {
          await file.delete();
        }
      } catch (_) {}
    });
  }

  /// Deletes [patchFile] ONLY if it still exists on disk with exact byte-for-
  /// byte equality against [expectedBytes], serialized per path against
  /// concurrent [savePatch] calls to eliminate compare-then-delete TOCTOU.
  Future<bool> deletePatchFileIfMatches(
    String patchFile,
    Uint8List expectedBytes,
  ) async {
    if (patchFile.isEmpty) {
      return false;
    }
    return _withPathLock(patchFile, () async {
      try {
        final file = File(resolvePath(patchFile));
        if (!file.existsSync()) {
          return false;
        }
        if (await file.length() != expectedBytes.length) {
          return false;
        }
        final currentBytes = await file.readAsBytes();
        if (currentBytes.length != expectedBytes.length) {
          return false;
        }
        for (var i = 0; i < expectedBytes.length; i++) {
          if (currentBytes[i] != expectedBytes[i]) {
            return false;
          }
        }
        await file.delete();
        return true;
      } catch (_) {
        return false;
      }
    });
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
  final Map<String, int> _latestLoadToken = <String, int>{};
  int _nextLoadToken = 0;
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
    final loadToken = ++_nextLoadToken;
    _latestLoadToken[patchFile] = loadToken;
    try {
      final bytes = await store.readPatchBytes(patchFile);
      if (bytes == null || bytes.isEmpty) {
        if (!_isStaleLoad(ser, patchFile, gen, keyGen) &&
            _latestLoadToken[patchFile] == loadToken &&
            !_entries.containsKey(patchFile)) {
          invalidate(patchFile);
        }
        return null;
      }
      if (_isStaleLoad(ser, patchFile, gen, keyGen)) {
        return null;
      }
      if (_latestLoadToken[patchFile] != loadToken) {
        final current = _entries.remove(patchFile);
        if (current != null) {
          _entries[patchFile] = current;
          return current.image;
        }
        return null;
      }
      ui.Image? image;
      try {
        image = await _decoder(bytes);
      } catch (_) {
        image = null;
      }
      if (image == null) {
        // Never delete or invalidate if this load has already been superseded
        // by dispose, clear, page eviction, or concurrent invalidation.
        if (_isStaleLoad(ser, patchFile, gen, keyGen)) {
          return null;
        }
        // Non-empty file failed to decode (corrupt/truncated PNG): delete ONLY
        // if disk bytes still match the exact corrupt bytes we read.
        final deleted =
            bytes.isNotEmpty &&
            await store.deletePatchFileIfMatches(patchFile, bytes);
        if (deleted &&
            !_isStaleLoad(ser, patchFile, gen, keyGen) &&
            _latestLoadToken[patchFile] == loadToken &&
            !_entries.containsKey(patchFile)) {
          invalidate(patchFile);
        }
        return null;
      }
      if (_isStaleLoad(ser, patchFile, gen, keyGen)) {
        image.dispose();
        return null;
      }
      if (_latestLoadToken[patchFile] != loadToken ||
          _entries.containsKey(patchFile)) {
        image.dispose();
        final current = _entries.remove(patchFile);
        if (current != null) {
          _entries[patchFile] = current;
          return current.image;
        }
        return null;
      }
      _entries[patchFile] = _CachedPatch(ser: ser, image: image);
      _evictOverflow();
      return image;
    } finally {
      if (_latestLoadToken[patchFile] == loadToken) {
        _latestLoadToken.remove(patchFile);
      }
    }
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
      _latestLoadToken.remove(key);
    }
  }

  void invalidate(String patchFile) {
    _keyInvalidations[patchFile] = (_keyInvalidations[patchFile] ?? 0) + 1;
    _latestLoadToken.remove(patchFile);
    _entries.remove(patchFile)?.image.dispose();
  }

  int get length => _entries.length;

  void clear() {
    _generation++;
    _retainedSers = null;
    _keyInvalidations.clear();
    _latestLoadToken.clear();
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
      _latestLoadToken.remove(oldestKey);
    }
  }

  static Future<ui.Image?> _defaultDecode(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        final frame = await codec.getNextFrame();
        return frame.image;
      } finally {
        codec.dispose();
      }
    } catch (_) {
      return null;
    }
  }
}

class _CachedPatch {
  _CachedPatch({required this.ser, required this.image});

  final int ser;
  final ui.Image image;
}
