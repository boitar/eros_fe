import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart' as dio;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../contract/engine_ports.dart';
import '../contract/source.dart';

/// Descriptor for a single downloadable on-device model artifact.
///
/// B4/R2 license gate: ONLY Apache-2.0 / MIT assets are permitted in v1, and
/// every production artifact MUST pin an immutable commit URL and verified
/// 64-character lowercase hexadecimal SHA-256 digest.
@immutable
class ModelAssetSpec {
  const ModelAssetSpec({
    required this.id,
    required this.filename,
    required this.downloadUrl,
    required this.sha256,
    required this.expectedBytes,
    required this.license,
    this.extractDirName,
  });

  final String id;
  final String filename;
  final String downloadUrl;

  /// Required 64-char lowercase hex SHA-256 checksum.
  final String sha256;
  final int expectedBytes;
  final String license;

  /// When non-null, [filename] is a `.mlmodelc.zip` archive that extracts into
  /// a compiled CoreML bundle directory named [extractDirName].
  final String? extractDirName;

  bool get isArchive => extractDirName != null;

  /// Human-readable asset label for settings detail rows.
  String get displayName => extractDirName ?? filename;
}

/// Callback invoked by [ModelAssetsManager] to download a file to [savePath].
typedef ModelFileDownloader = Future<void> Function({
  required String url,
  required String savePath,
  required void Function(int received, int total) onProgress,
  CancelToken? cancel,
});

/// Manages on-demand local model assets, strict SHA-256 verification, iOS
/// iCloud backup exclusion (R4), 2-minute idle auto-unload, and memory-warning
/// unload.
class ModelAssetsManager {
  ModelAssetsManager({
    required this.modelsDir,
    required this.specs,
    this.deviceConditionProbe,
    ModelFileDownloader? downloader,
    this.idleUnloadDuration = const Duration(minutes: 2),
    this.onUnloadModels,
    this.allowUnverifiedForTest = false,
  }) : _downloader = downloader ?? _defaultDioDownloader,
       _state = ValueNotifier(
         const ModelDownloadState(ModelPhase.notDownloaded),
       ) {
    _refreshInitialState();
  }

  static final RegExp _sha256HexPattern = RegExp(r'^[0-9a-f]{64}$');

  /// Returns whether [digest] is a valid 64-char lowercase hexadecimal SHA-256.
  static bool isValidSha256(String digest) =>
      _sha256HexPattern.hasMatch(digest);

  /// Compliant Apache-2.0 model manifest (B4/R2: never GPL CTD / CC-BY-NC).
  /// Every URL is pinned to an immutable 40-char commit SHA and verified LFS
  /// / blob SHA-256 checksum.
  static const List<ModelAssetSpec> defaultSpecs = [
    ModelAssetSpec(
      id: 'detector_ogkalu',
      filename: 'detector-v4-s_int8.onnx',
      downloadUrl: 'https://huggingface.co/ogkalu/comic-text-and-bubble-detector/resolve/16e8a622f91fabc6b5b65c96d32d1183f8843546/detector-v4-s_int8.onnx',
      sha256:
          '5fe9e4f576e49d4e7e8b0e029d6d3cdc252abd4694113e1cae120e62c931ea79',
      expectedBytes: 11120765,
      license: 'Apache-2.0',
    ),
    ModelAssetSpec(
      id: 'ocr_encoder',
      filename: 'manga_ocr_encoder_int8.onnx',
      downloadUrl: 'https://huggingface.co/onnx-community/manga-ocr-base-ONNX/resolve/f9023406bb2f6b17df67bc4a327c56ecd20611f0/onnx/encoder_model_int8.onnx',
      sha256:
          'ddd1af56963093795705fa38da6ce7e6567d1658e7c7359db7e13fcd37dbf279',
      expectedBytes: 86967767,
      license: 'Apache-2.0',
    ),
    ModelAssetSpec(
      id: 'ocr_decoder',
      filename: 'manga_ocr_decoder_int8.onnx',
      downloadUrl: 'https://huggingface.co/onnx-community/manga-ocr-base-ONNX/resolve/f9023406bb2f6b17df67bc4a327c56ecd20611f0/onnx/decoder_model_int8.onnx',
      sha256:
          '2e7177d2b0a59f1c612b694ed70c13971bee765cc2b2bc7bc9376e4753652f27',
      expectedBytes: 29627936,
      license: 'Apache-2.0',
    ),
    ModelAssetSpec(
      id: 'ocr_vocab',
      filename: 'manga_ocr_vocab.txt',
      downloadUrl: 'https://huggingface.co/kha-white/manga-ocr-base/resolve/aa6573bd10b0d446cbf622e29c3e084914df9741/vocab.txt',
      sha256:
          '344fbb6b8bf18c57839e924e2c9365434697e0227fac00b88bb4899b78aa594d',
      expectedBytes: 24072,
      license: 'Apache-2.0',
    ),
  ];

  /// Precompiled CoreML (`iOS 16+` / `macOS 14+`, spec v7) model manifest for
  /// Apple platforms. All upstream weights are Apache-2.0 and every archive is
  /// verified by SHA-256 prior to sandboxed extraction.
  static const List<ModelAssetSpec> coreMlSpecs = [
    ModelAssetSpec(
      id: 'detector_coreml',
      filename: 'detector_v4_s_clean_fp16.mlmodelc.zip',
      extractDirName: 'detector_v4_s_clean_fp16.mlmodelc',
      downloadUrl: 'https://github.com/boitar/eros_fe/releases/download/translate-models-coreml-v1/detector_v4_s_clean_fp16.mlmodelc.zip',
      sha256:
          '1e51efddf2a09e4086d536dc7c633117af68204ded5ed2081b11d8b614dc21e2',
      expectedBytes: 18974038,
      license: 'Apache-2.0',
    ),
    ModelAssetSpec(
      id: 'ocr_encoder_coreml',
      filename: 'manga_ocr_encoder_w8.mlmodelc.zip',
      extractDirName: 'manga_ocr_encoder_w8.mlmodelc',
      downloadUrl: 'https://github.com/boitar/eros_fe/releases/download/translate-models-coreml-v1/manga_ocr_encoder_w8.mlmodelc.zip',
      sha256:
          'e7b3c40635c6864984a69ee84a6a5af020f19d25115c788859e28e22dd17c152',
      expectedBytes: 78750757,
      license: 'Apache-2.0',
    ),
    ModelAssetSpec(
      id: 'ocr_cross_proj_coreml',
      filename: 'manga_ocr_cross_proj_w8.mlmodelc.zip',
      extractDirName: 'manga_ocr_cross_proj_w8.mlmodelc',
      downloadUrl: 'https://github.com/boitar/eros_fe/releases/download/translate-models-coreml-v1/manga_ocr_cross_proj_w8.mlmodelc.zip',
      sha256:
          '29c60b0f56b2190ed9a1286f45e12bdaab24e37f720c895f7ac7f03e8a57527b',
      expectedBytes: 2187233,
      license: 'Apache-2.0',
    ),
    ModelAssetSpec(
      id: 'ocr_decoder_coreml',
      filename: 'manga_ocr_decoder_kv_cachedcross_w8.mlmodelc.zip',
      extractDirName: 'manga_ocr_decoder_kv_cachedcross_w8.mlmodelc',
      downloadUrl: 'https://github.com/boitar/eros_fe/releases/download/translate-models-coreml-v1/manga_ocr_decoder_kv_cachedcross_w8.mlmodelc.zip',
      sha256:
          '78121ac028b66747362d114c2440f7bc4027e53949bd88a7f652e4c5d0eb1f12',
      expectedBytes: 20436359,
      license: 'Apache-2.0',
    ),
    ModelAssetSpec(
      id: 'ocr_vocab',
      filename: 'manga_ocr_vocab.txt',
      downloadUrl: 'https://huggingface.co/kha-white/manga-ocr-base/resolve/aa6573bd10b0d446cbf622e29c3e084914df9741/vocab.txt',
      sha256:
          '344fbb6b8bf18c57839e924e2c9365434697e0227fac00b88bb4899b78aa594d',
      expectedBytes: 24072,
      license: 'Apache-2.0',
    ),
  ];

  /// Legacy ONNX artifacts cleaned up automatically on Apple devices after
  /// migrating to CoreML bundles.
  static const List<String> legacyOnnxFilenames = [
    'detector-v4-s_int8.onnx',
    'manga_ocr_encoder_int8.onnx',
    'manga_ocr_decoder_int8.onnx',
  ];

  /// Selects the appropriate model manifest for the current runtime platform.
  static List<ModelAssetSpec> get platformSpecs =>
      (Platform.isIOS || Platform.isMacOS) ? coreMlSpecs : defaultSpecs;

  static bool _licensesRegistered = false;

  /// Registers Apache-2.0 attribution and verified SHA-256 manifests for all
  /// on-device comic translation models into Flutter's [LicenseRegistry] (R2).
  static void registerModelLicenses() {
    if (_licensesRegistered) {
      return;
    }
    _licensesRegistered = true;
    LicenseRegistry.addLicense(() async* {
      final detectorSpec = defaultSpecs.firstWhere(
        (s) => s.id == 'detector_ogkalu',
      );
      const apacheNotice =
          'Licensed under the Apache License, Version 2.0 (the "License"); '
          'you may not use this file except in compliance with the License. '
          'You may obtain a copy of the License at '
          'http://www.apache.org/licenses/LICENSE-2.0';
      yield LicenseEntryWithLineBreaks(
        const ['ogkalu/comic-text-and-bubble-detector'],
        [
          'Comic Text and Bubble Detector (RT-DETRv4-S INT8 ONNX)',
          'Upstream: https://huggingface.co/ogkalu/comic-text-and-bubble-detector',
          'License: ${detectorSpec.license} (Apache License, Version 2.0)',
          'Pinned Commit: 16e8a622f91fabc6b5b65c96d32d1183f8843546',
          'Artifact: ${detectorSpec.filename} (${detectorSpec.expectedBytes} bytes)',
          'Source URL: ${detectorSpec.downloadUrl}',
          'SHA-256: ${detectorSpec.sha256}',
          '',
          apacheNotice,
        ].join('\n'),
      );

      final ocrSpecs = defaultSpecs.where((s) => s.id.startsWith('ocr_'));
      const ocrPinnedCommits =
          'Pinned Commits: f9023406bb2f6b17df67bc4a327c56ecd20611f0 (ONNX), '
          'aa6573bd10b0d446cbf622e29c3e084914df9741 (vocab)';
      yield LicenseEntryWithLineBreaks(
        const ['manga-ocr (ONNX)'],
        [
          'Manga OCR Base (kha-white/manga-ocr & onnx-community/manga-ocr-base-ONNX)',
          'Upstream: https://github.com/kha-white/manga-ocr',
          'ONNX Conversion: https://huggingface.co/onnx-community/manga-ocr-base-ONNX',
          'License: Apache-2.0 (Apache License, Version 2.0)',
          ocrPinnedCommits,
          '',
          for (final spec in ocrSpecs) ...[
            'Artifact: ${spec.filename} (${spec.expectedBytes} bytes)',
            'Source URL: ${spec.downloadUrl}',
            'SHA-256: ${spec.sha256}',
            '',
          ],
          apacheNotice,
        ].join('\n'),
      );

      final coreMlDetector = coreMlSpecs.firstWhere(
        (s) => s.id == 'detector_coreml',
      );
      yield LicenseEntryWithLineBreaks(
        const ['ogkalu/comic-text-and-bubble-detector (CoreML)'],
        [
          'Comic Text and Bubble Detector (RT-DETRv4-S FP16 CoreML)',
          'Upstream: https://huggingface.co/ogkalu/comic-text-and-bubble-detector',
          'License: ${coreMlDetector.license} (Apache License, Version 2.0)',
          'Source Model Commit: 5084e7d2ff',
          'Artifact: ${coreMlDetector.filename} (${coreMlDetector.expectedBytes} bytes)',
          'Source URL: ${coreMlDetector.downloadUrl}',
          'SHA-256: ${coreMlDetector.sha256}',
          '',
          apacheNotice,
        ].join('\n'),
      );

      final coreMlOcrSpecs = coreMlSpecs.where(
        (s) => s.id.startsWith('ocr_') && s.isArchive,
      );
      yield LicenseEntryWithLineBreaks(
        const ['manga-ocr (CoreML)'],
        [
          'Manga OCR Base (kha-white/manga-ocr CoreML W8)',
          'Upstream: https://github.com/kha-white/manga-ocr',
          'License: Apache-2.0 (Apache License, Version 2.0)',
          'Source Model Commit: aa6573bd10b0d446cbf622e29c3e084914df9741',
          '',
          for (final spec in coreMlOcrSpecs) ...[
            'Artifact: ${spec.filename} (${spec.expectedBytes} bytes)',
            'Source URL: ${spec.downloadUrl}',
            'SHA-256: ${spec.sha256}',
            '',
          ],
          apacheNotice,
        ].join('\n'),
      );
    });
  }

  final String modelsDir;
  final List<ModelAssetSpec> specs;
  final DeviceConditionProbe? deviceConditionProbe;
  final ModelFileDownloader _downloader;
  final Duration idleUnloadDuration;
  final Future<void> Function()? onUnloadModels;

  /// Only set to `true` in isolated unit tests using synthetic dummy fixtures.
  /// Production defaults to `false` (strict fail-closed SHA-256 verification).
  final bool allowUnverifiedForTest;

  final ValueNotifier<ModelDownloadState> _state;
  Timer? _idleTimer;
  Future<void>? _activeDownload;
  final Map<String, ({int length, int modifiedMicros, String sha256})>
  _verifiedCache = {};

  ValueListenable<ModelDownloadState> get state => _state;

  int get totalExpectedBytes =>
      specs.fold<int>(0, (sum, spec) => sum + spec.expectedBytes);

  ModelAssetSpec _specFor(String assetId) => specs.firstWhere(
    (s) => s.id == assetId,
    orElse: () => throw ArgumentError('Unknown model asset: $assetId'),
  );

  String _resolvedPath(ModelAssetSpec spec) =>
      p.join(modelsDir, spec.extractDirName ?? spec.filename);

  String _archiveMarkerPath(ModelAssetSpec spec) =>
      p.join(modelsDir, '${spec.extractDirName!}.sha256');

  bool _isArchiveDirReadySync(ModelAssetSpec spec) {
    final targetDir = Directory(_resolvedPath(spec));
    if (!targetDir.existsSync()) {
      return false;
    }
    final coremlData = File(p.join(targetDir.path, 'coremldata.bin'));
    if (!coremlData.existsSync() || coremlData.lengthSync() == 0) {
      return false;
    }
    if (allowUnverifiedForTest) {
      return true;
    }
    final markerFile = File(_archiveMarkerPath(spec));
    if (!markerFile.existsSync()) {
      return false;
    }
    return markerFile.readAsStringSync().trim().toLowerCase() == spec.sha256;
  }

  String filePathFor(String assetId) {
    final spec = _specFor(assetId);
    _assertChecksumConfigured(spec);
    return _resolvedPath(spec);
  }

  /// Resolves [assetId] and verifies its on-disk SHA-256 checksum before load.
  ///
  /// For archive specs (`.mlmodelc.zip`), verifies the extracted bundle
  /// directory contains `coremldata.bin` and matches its `.sha256` sidecar
  /// marker written after verifying the downloaded archive.
  ///
  /// Caches verified `(path, length, modified, sha256)` tuples in-process to
  /// avoid re-hashing ~127 MB on the UI isolate on every reload while keeping
  /// fail-closed integrity guarantees whenever a file changes on disk.
  Future<String> verifiedFilePathFor(String assetId) async {
    final spec = _specFor(assetId);
    _assertChecksumConfigured(spec);
    final path = _resolvedPath(spec);
    if (spec.isArchive) {
      final targetDir = Directory(path);
      final coremlData = File(p.join(path, 'coremldata.bin'));
      if (!targetDir.existsSync() ||
          !coremlData.existsSync() ||
          coremlData.lengthSync() == 0) {
        throw SourceUnavailable('Model asset ${spec.id} is not downloaded');
      }
      if (!allowUnverifiedForTest) {
        final markerFile = File(_archiveMarkerPath(spec));
        if (!markerFile.existsSync()) {
          throw StateError('SHA-256 verification failed for ${spec.id}');
        }
        final recorded = (await markerFile.readAsString()).trim().toLowerCase();
        if (recorded != spec.sha256) {
          throw StateError('SHA-256 verification failed for ${spec.id}');
        }
      }
      return path;
    }
    final file = File(path);
    if (!file.existsSync() || file.lengthSync() == 0) {
      _verifiedCache.remove(path);
      throw SourceUnavailable('Model asset ${spec.id} is not downloaded');
    }
    if (!allowUnverifiedForTest) {
      final stat = await file.stat();
      final cached = _verifiedCache[path];
      if (cached == null ||
          cached.length != stat.size ||
          cached.modifiedMicros != stat.modified.microsecondsSinceEpoch ||
          cached.sha256 != spec.sha256) {
        final valid = await verifySha256(file, spec.sha256);
        if (!valid) {
          _verifiedCache.remove(path);
          throw StateError('SHA-256 verification failed for ${spec.id}');
        }
        _verifiedCache[path] = (
          length: stat.size,
          modifiedMicros: stat.modified.microsecondsSinceEpoch,
          sha256: spec.sha256,
        );
      }
    }
    return path;
  }

  bool get isReadyOnDisk {
    for (final spec in specs) {
      if (!allowUnverifiedForTest && !isValidSha256(spec.sha256)) {
        return false;
      }
      if (spec.isArchive) {
        if (!_isArchiveDirReadySync(spec)) {
          return false;
        }
        continue;
      }
      final file = File(p.join(modelsDir, spec.filename));
      if (!file.existsSync() || file.lengthSync() == 0) {
        return false;
      }
    }
    return specs.isNotEmpty;
  }

  /// Recursively computes total on-disk bytes under [modelsDir], including
  /// extracted `.mlmodelc` bundle directories.
  Future<int> totalDiskBytes() async {
    final dir = Directory(modelsDir);
    if (!dir.existsSync()) {
      return 0;
    }
    var total = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (_) {
          // Best-effort size aggregation; ignore concurrently removed files.
        }
      }
    }
    return total;
  }

  void _refreshInitialState() {
    if (isReadyOnDisk) {
      _state.value = ModelDownloadState(
        ModelPhase.ready,
        received: totalExpectedBytes,
        total: totalExpectedBytes,
      );
    }
  }

  void _assertChecksumConfigured(ModelAssetSpec spec) {
    if (!allowUnverifiedForTest && !isValidSha256(spec.sha256)) {
      throw StateError(
        'Model asset ${spec.id} is missing a valid 64-char SHA-256 checksum',
      );
    }
  }

  /// Marks active inference use and resets the 2-minute idle unload timer (R4).
  void markUsed() {
    _idleTimer?.cancel();
    _idleTimer = Timer(idleUnloadDuration, () {
      unawaited(unloadLoadedModels());
    });
  }

  /// Unloads in-memory model sessions immediately (called on idle timeout or
  /// system memory pressure warning, R4).
  Future<void> unloadLoadedModels() async {
    _idleTimer?.cancel();
    _idleTimer = null;
    await onUnloadModels?.call();
  }

  /// Called by host when the OS signals a memory warning.
  Future<void> onMemoryWarning() => unloadLoadedModels();

  Future<void> downloadAll({CancelToken? cancel}) async {
    final existing = _activeDownload;
    if (existing != null) {
      return existing;
    }
    final future = _runDownload(cancel: cancel);
    _activeDownload = future;
    try {
      await future;
    } finally {
      if (identical(_activeDownload, future)) {
        _activeDownload = null;
      }
    }
  }

  Future<void> _runDownload({CancelToken? cancel}) async {
    if (cancel?.isCancelled == true) {
      throw const TranslateCancelled();
    }

    // Fail closed before any network or disk I/O if any spec lacks a valid SHA-256.
    try {
      specs.forEach(_assertChecksumConfigured);
    } catch (error) {
      _state.value = ModelDownloadState(ModelPhase.failed, error: error);
      rethrow;
    }

    final dir = Directory(modelsDir);
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    // R4: Exclude local model directory from iOS iCloud backup.
    await deviceConditionProbe?.excludeFromBackup(modelsDir);

    final totalBytes = totalExpectedBytes;
    var completedBytes = 0;

    try {
      for (final spec in specs) {
        if (cancel?.isCancelled == true) {
          throw const TranslateCancelled();
        }
        final targetPath = p.join(modelsDir, spec.filename);
        if (spec.isArchive) {
          if (_isArchiveDirReadySync(spec)) {
            completedBytes += spec.expectedBytes;
            _state.value = ModelDownloadState(
              ModelPhase.downloading,
              received: completedBytes,
              total: totalBytes,
            );
            continue;
          }
          await _downloadAndExtractArchive(
            spec: spec,
            completedBytes: completedBytes,
            totalBytes: totalBytes,
            cancel: cancel,
          );
          completedBytes += spec.expectedBytes;
          continue;
        }
        final targetFile = File(targetPath);
        if (targetFile.existsSync() && targetFile.lengthSync() > 0) {
          final existingOk =
              allowUnverifiedForTest ||
              await verifySha256(targetFile, spec.sha256);
          if (existingOk) {
            completedBytes += spec.expectedBytes;
            _state.value = ModelDownloadState(
              ModelPhase.downloading,
              received: completedBytes,
              total: totalBytes,
            );
            continue;
          }
          await targetFile.delete();
        }

        final partPath = '$targetPath.part';
        final partFile = File(partPath);
        if (partFile.existsSync()) {
          await partFile.delete();
        }

        _state.value = ModelDownloadState(
          ModelPhase.downloading,
          received: completedBytes,
          total: totalBytes,
        );

        await _downloader(
          url: spec.downloadUrl,
          savePath: partPath,
          cancel: cancel,
          onProgress: (received, _) {
            _state.value = ModelDownloadState(
              ModelPhase.downloading,
              received: completedBytes + received,
              total: totalBytes,
            );
          },
        );

        if (cancel?.isCancelled == true) {
          if (partFile.existsSync()) {
            await partFile.delete();
          }
          throw const TranslateCancelled();
        }

        _state.value = ModelDownloadState(
          ModelPhase.verifying,
          received: completedBytes + spec.expectedBytes,
          total: totalBytes,
        );

        if (!allowUnverifiedForTest) {
          final valid = await verifySha256(partFile, spec.sha256);
          if (!valid) {
            await partFile.delete();
            throw StateError('SHA-256 verification failed for ${spec.id}');
          }
        }

        if (cancel?.isCancelled == true) {
          if (partFile.existsSync()) {
            await partFile.delete();
          }
          throw const TranslateCancelled();
        }

        await partFile.rename(targetPath);
        if (!allowUnverifiedForTest) {
          final stat = await File(targetPath).stat();
          _verifiedCache[targetPath] = (
            length: stat.size,
            modifiedMicros: stat.modified.microsecondsSinceEpoch,
            sha256: spec.sha256,
          );
        }
        completedBytes += spec.expectedBytes;
      }

      if (specs.any((s) => s.isArchive)) {
        await cleanupLegacyOnnxFiles();
      }
      await deviceConditionProbe?.excludeFromBackup(modelsDir);
      _state.value = ModelDownloadState(
        ModelPhase.ready,
        received: totalBytes,
        total: totalBytes,
      );
    } on TranslateCancelled {
      _state.value = const ModelDownloadState(ModelPhase.notDownloaded);
      rethrow;
    } catch (error) {
      _state.value = ModelDownloadState(ModelPhase.failed, error: error);
      rethrow;
    }
  }

  Future<void> _downloadAndExtractArchive({
    required ModelAssetSpec spec,
    required int completedBytes,
    required int totalBytes,
    CancelToken? cancel,
  }) async {
    final zipPath = p.join(modelsDir, spec.filename);
    final partPath = '$zipPath.part';
    final partFile = File(partPath);
    if (partFile.existsSync()) {
      await partFile.delete();
    }

    _state.value = ModelDownloadState(
      ModelPhase.downloading,
      received: completedBytes,
      total: totalBytes,
    );

    await _downloader(
      url: spec.downloadUrl,
      savePath: partPath,
      cancel: cancel,
      onProgress: (received, _) {
        _state.value = ModelDownloadState(
          ModelPhase.downloading,
          received: completedBytes + received,
          total: totalBytes,
        );
      },
    );

    if (cancel?.isCancelled == true) {
      await _deleteFileBestEffort(partFile);
      throw const TranslateCancelled();
    }

    _state.value = ModelDownloadState(
      ModelPhase.verifying,
      received: completedBytes + spec.expectedBytes,
      total: totalBytes,
    );

    if (!allowUnverifiedForTest) {
      final valid = await verifySha256(partFile, spec.sha256);
      if (!valid) {
        await _deleteFileBestEffort(partFile);
        throw StateError('SHA-256 verification failed for ${spec.id}');
      }
    }

    if (cancel?.isCancelled == true) {
      await _deleteFileBestEffort(partFile);
      throw const TranslateCancelled();
    }

    final expectedRoot = spec.extractDirName!;
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final stagingDir = Directory(
      p.join(modelsDir, '.staging_${spec.id}_$stamp'),
    );
    final targetDirPath = _resolvedPath(spec);
    final backupDirPath = '$targetDirPath.old_$stamp';
    final markerFile = File(_archiveMarkerPath(spec));

    try {
      await extractMlModelArchiveSafely(
        zipPath: partPath,
        stagingDirPath: stagingDir.path,
        expectedRootDir: expectedRoot,
      );

      if (cancel?.isCancelled == true) {
        throw const TranslateCancelled();
      }

      final extractedBundle = Directory(p.join(stagingDir.path, expectedRoot));
      final existingTarget = Directory(targetDirPath);
      var movedOldToBackup = false;
      try {
        if (existingTarget.existsSync()) {
          await existingTarget.rename(backupDirPath);
          movedOldToBackup = true;
        }
        await extractedBundle.rename(targetDirPath);
      } catch (_) {
        if (movedOldToBackup && !existingTarget.existsSync()) {
          final backup = Directory(backupDirPath);
          if (backup.existsSync()) {
            await backup.rename(targetDirPath);
          }
        }
        rethrow;
      }

      if (movedOldToBackup) {
        await _deleteDirBestEffort(Directory(backupDirPath));
      }

      final markerTmp = File('${markerFile.path}.tmp_$stamp');
      await markerTmp.writeAsString('${spec.sha256}\n', flush: true);
      await markerTmp.rename(markerFile.path);
      await deviceConditionProbe?.excludeFromBackup(targetDirPath);
    } finally {
      await _deleteDirBestEffort(stagingDir);
      await _deleteFileBestEffort(partFile);
      await _deleteFileBestEffort(File(zipPath));
    }
  }

  /// Conservative cumulative extracted-bytes cap (512 MiB) for `.mlmodelc.zip`
  /// bundles to guard against zip bombs.
  static const int defaultMaxExtractedArchiveBytes = 512 * 1024 * 1024;

  /// Extracts a `.mlmodelc.zip` archive into [stagingDirPath] on a background
  /// isolate while rejecting Zip-Slip traversal, absolute paths, symlinks,
  /// foreign root entries, excessive total extracted bytes, and missing
  /// `coremldata.bin`.
  static Future<void> extractMlModelArchiveSafely({
    required String zipPath,
    required String stagingDirPath,
    required String expectedRootDir,
    int maxTotalBytes = defaultMaxExtractedArchiveBytes,
  }) {
    return Isolate.run<void>(() {
      final stagingDir = Directory(stagingDirPath);
      if (stagingDir.existsSync()) {
        stagingDir.deleteSync(recursive: true);
      }
      stagingDir.createSync(recursive: true);
      final stagingReal = stagingDir.resolveSymbolicLinksSync();

      try {
        final input = InputFileStream(zipPath);
        var totalWrittenBytes = 0;
        try {
          final archive = ZipDecoder().decodeBuffer(input);
          if (archive.files.isEmpty) {
            throw StateError('Archive is empty: $zipPath');
          }
          for (final entry in archive.files) {
            if (entry.isSymbolicLink || (entry.mode & 0xF000) == 0xA000) {
              throw StateError(
                'Archive contains forbidden symlink entry: ${entry.name}',
              );
            }
            final rawName = entry.name;
            if (rawName.isEmpty ||
                rawName.contains('\u0000') ||
                rawName.contains('\\') ||
                rawName.startsWith('/') ||
                p.posix.isAbsolute(rawName) ||
                RegExp(r'^[A-Za-z]:').hasMatch(rawName)) {
              throw StateError(
                'Archive contains unsafe entry path: ${entry.name}',
              );
            }
            final segments = rawName
                .split('/')
                .where((seg) => seg.isNotEmpty)
                .toList(growable: false);
            if (segments.isEmpty) {
              throw StateError(
                'Archive contains empty entry path: ${entry.name}',
              );
            }
            for (final seg in segments) {
              if (seg == '.' || seg == '..') {
                throw StateError(
                  'Archive contains path traversal segment: ${entry.name}',
                );
              }
            }
            if (segments.first != expectedRootDir) {
              throw StateError(
                'Archive entry ${entry.name} escapes expected root '
                '$expectedRootDir',
              );
            }

            final outPath = p.joinAll([stagingReal, ...segments]);
            if (!p.isWithin(stagingReal, outPath)) {
              throw StateError(
                'Archive entry resolves outside staging root: ${entry.name}',
              );
            }

            if (!entry.isFile || rawName.endsWith('/')) {
              Directory(outPath).createSync(recursive: true);
              continue;
            }

            if (entry.size < 0 ||
                totalWrittenBytes + entry.size > maxTotalBytes) {
              throw StateError(
                'Archive exceeds maximum extracted size ($maxTotalBytes bytes): '
                '${entry.name}',
              );
            }

            final outFile = File(outPath);
            outFile.parent.createSync(recursive: true);
            final resolvedParent = outFile.parent.resolveSymbolicLinksSync();
            if (!p.equals(stagingReal, resolvedParent) &&
                !p.isWithin(stagingReal, resolvedParent)) {
              throw StateError(
                'Archive entry parent resolves outside staging root: '
                '${entry.name}',
              );
            }

            final fileOut = OutputFileStream(outPath);
            final bounded = _BoundedOutputStream(
              fileOut,
              remainingBytes: maxTotalBytes - totalWrittenBytes,
              maxTotalBytes: maxTotalBytes,
            );
            try {
              entry.writeContent(bounded, freeMemory: true);
              totalWrittenBytes += bounded.writtenBytes;
            } finally {
              fileOut.closeSync();
              entry.clear();
            }
          }
        } finally {
          input.closeSync();
        }

        final coremlData = File(
          p.join(stagingReal, expectedRootDir, 'coremldata.bin'),
        );
        if (!coremlData.existsSync() || coremlData.lengthSync() == 0) {
          throw StateError(
            'Extracted CoreML bundle missing coremldata.bin: $expectedRootDir',
          );
        }
      } catch (_) {
        if (stagingDir.existsSync()) {
          try {
            stagingDir.deleteSync(recursive: true);
          } catch (_) {
            // Best-effort cleanup of failed staging directory.
          }
        }
        rethrow;
      }
    });
  }

  /// Removes legacy ONNX files left over from prior releases.
  Future<void> cleanupLegacyOnnxFiles() async {
    for (final filename in legacyOnnxFilenames) {
      await _deleteFileBestEffort(File(p.join(modelsDir, filename)));
      await _deleteFileBestEffort(File(p.join(modelsDir, '$filename.part')));
    }
  }

  static Future<void> _deleteFileBestEffort(File file) async {
    try {
      if (file.existsSync()) {
        await file.delete();
      }
    } catch (_) {
      // Ignore cleanup race.
    }
  }

  static Future<void> _deleteDirBestEffort(Directory dir) async {
    try {
      if (dir.existsSync()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {
      // Ignore cleanup race.
    }
  }

  Future<void> deleteAll() async {
    await unloadLoadedModels();
    _verifiedCache.clear();
    await cleanupLegacyOnnxFiles();
    final dir = Directory(modelsDir);
    if (dir.existsSync()) {
      await dir.delete(recursive: true);
    }
    _state.value = const ModelDownloadState(ModelPhase.notDownloaded);
  }

  Future<void> dispose() async {
    _idleTimer?.cancel();
    _idleTimer = null;
    _verifiedCache.clear();
    _state.dispose();
  }

  static Future<bool> verifySha256(File file, String expectedHex) async {
    if (!file.existsSync() || !isValidSha256(expectedHex)) {
      return false;
    }
    final path = file.path;
    final digestHex = await Isolate.run<String>(() async {
      final digest = await sha256.bind(File(path).openRead()).first;
      return digest.toString().toLowerCase();
    });
    return digestHex == expectedHex;
  }

  static Future<void> _defaultDioDownloader({
    required String url,
    required String savePath,
    required void Function(int received, int total) onProgress,
    CancelToken? cancel,
  }) async {
    final client = dio.Dio(
      dio.BaseOptions(
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(minutes: 5),
      ),
    );
    final dioCancel = dio.CancelToken();
    try {
      await client.download(
        url,
        savePath,
        cancelToken: dioCancel,
        onReceiveProgress: (received, total) {
          if (cancel?.isCancelled == true && !dioCancel.isCancelled) {
            dioCancel.cancel('cancelled');
            return;
          }
          onProgress(received, total);
        },
      );
    } on dio.DioException catch (e) {
      if (e.type == dio.DioExceptionType.cancel ||
          cancel?.isCancelled == true) {
        throw const TranslateCancelled();
      }
      rethrow;
    } finally {
      client.close();
    }
  }
}

/// [OutputStreamBase] wrapper that enforces a hard byte limit on extracted
/// archive writes so spoofed zip headers / zip bombs abort immediately.
class _BoundedOutputStream extends OutputStreamBase {
  _BoundedOutputStream(
    this._inner, {
    required this.remainingBytes,
    required this.maxTotalBytes,
  });

  final OutputFileStream _inner;
  final int remainingBytes;
  final int maxTotalBytes;
  int writtenBytes = 0;

  void _consume(int count) {
    if (count < 0 || writtenBytes + count > remainingBytes) {
      throw StateError(
        'Archive exceeds maximum extracted size ($maxTotalBytes bytes)',
      );
    }
    writtenBytes += count;
  }

  @override
  int get length => _inner.length;

  @override
  void flush() => _inner.flush();

  @override
  void writeByte(int value) {
    _consume(1);
    _inner.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, [int? len]) {
    final count = len ?? bytes.length;
    _consume(count);
    _inner.writeBytes(bytes, len);
  }

  @override
  void writeInputStream(InputStreamBase stream) {
    while (!stream.isEOS) {
      final chunk = stream.readBytes(64 * 1024).toUint8List();
      if (chunk.isEmpty) {
        break;
      }
      writeBytes(chunk);
    }
  }

  @override
  void writeUint16(int value) {
    _consume(2);
    _inner.writeUint16(value);
  }

  @override
  void writeUint32(int value) {
    _consume(4);
    _inner.writeUint32(value);
  }

  @override
  void writeUint64(int value) {
    _consume(8);
    _inner.writeUint64(value);
  }
}
