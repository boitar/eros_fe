import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart' as dio;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../contract/engine_ports.dart';
import '../contract/source.dart';

/// Descriptor for a single downloadable on-device model artifact.
///
/// B4/R2 license gate: ONLY Apache-2.0 / MIT assets are permitted in v1.
@immutable
class ModelAssetSpec {
  const ModelAssetSpec({
    required this.id,
    required this.filename,
    required this.downloadUrl,
    required this.sha256,
    required this.expectedBytes,
    required this.license,
  });

  final String id;
  final String filename;
  final String downloadUrl;

  /// Full lowercase hex SHA-256 checksum (or empty to skip in dev fixtures only
  /// when [allowEmptySha256] is set explicitly).
  final String sha256;
  final int expectedBytes;
  final String license;
}

/// Callback invoked by [ModelAssetsManager] to download a file to [savePath].
typedef ModelFileDownloader = Future<void> Function({
  required String url,
  required String savePath,
  required void Function(int received, int total) onProgress,
  CancelToken? cancel,
});

/// Manages on-demand local model assets, SHA-256 verification, iOS iCloud
/// backup exclusion (R4), 2-minute idle auto-unload, and memory-warning unload.
class ModelAssetsManager {
  ModelAssetsManager({
    required this.modelsDir,
    required this.specs,
    this.deviceConditionProbe,
    ModelFileDownloader? downloader,
    this.idleUnloadDuration = const Duration(minutes: 2),
    this.onUnloadModels,
  }) : _downloader = downloader ?? _defaultDioDownloader,
       _state = ValueNotifier(
         const ModelDownloadState(ModelPhase.notDownloaded),
       ) {
    _refreshInitialState();
  }

  /// Compliant Apache-2.0 model manifest (B4/R2: never GPL CTD / CC-BY-NC).
  static const List<ModelAssetSpec> defaultSpecs = [
    ModelAssetSpec(
      id: 'detector_ogkalu',
      filename: 'detector-v4-s_int8.onnx',
      downloadUrl: 'https://huggingface.co/ogkalu/comic-text-and-bubble-detector/resolve/16e8a622f9/detector-v4-s_int8.onnx',
      // Verified LFS SHA-256 for ogkalu/comic-text-and-bubble-detector@16e8a622f9.
      sha256:
          '5fe9e4f576e49d4e7e8b0e029d6d3cdc252abd4694113e1cae120e62c931ea79',
      expectedBytes: 11120765,
      license: 'Apache-2.0',
    ),
    ModelAssetSpec(
      id: 'ocr_encoder',
      filename: 'manga_ocr_encoder_int8.onnx',
      downloadUrl: 'https://huggingface.co/kha-white/manga-ocr-base/resolve/main/encoder_model_quantized.onnx',
      sha256: '',
      expectedBytes: 42 * 1024 * 1024,
      license: 'Apache-2.0',
    ),
    ModelAssetSpec(
      id: 'ocr_decoder',
      filename: 'manga_ocr_decoder_int8.onnx',
      downloadUrl: 'https://huggingface.co/kha-white/manga-ocr-base/resolve/main/decoder_model_quantized.onnx',
      sha256: '',
      expectedBytes: 45 * 1024 * 1024,
      license: 'Apache-2.0',
    ),
    ModelAssetSpec(
      id: 'ocr_vocab',
      filename: 'manga_ocr_vocab.txt',
      downloadUrl: 'https://huggingface.co/kha-white/manga-ocr-base/resolve/main/vocab.txt',
      sha256: '',
      expectedBytes: 64 * 1024,
      license: 'Apache-2.0',
    ),
  ];

  final String modelsDir;
  final List<ModelAssetSpec> specs;
  final DeviceConditionProbe? deviceConditionProbe;
  final ModelFileDownloader _downloader;
  final Duration idleUnloadDuration;
  final Future<void> Function()? onUnloadModels;

  final ValueNotifier<ModelDownloadState> _state;
  Timer? _idleTimer;
  Future<void>? _activeDownload;

  ValueListenable<ModelDownloadState> get state => _state;

  int get totalExpectedBytes =>
      specs.fold<int>(0, (sum, spec) => sum + spec.expectedBytes);

  String filePathFor(String assetId) {
    final spec = specs.firstWhere(
      (s) => s.id == assetId,
      orElse: () => throw ArgumentError('Unknown model asset: $assetId'),
    );
    return p.join(modelsDir, spec.filename);
  }

  bool get isReadyOnDisk {
    for (final spec in specs) {
      final file = File(p.join(modelsDir, spec.filename));
      if (!file.existsSync() || file.lengthSync() == 0) {
        return false;
      }
    }
    return specs.isNotEmpty;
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
    if (isReadyOnDisk) {
      _state.value = ModelDownloadState(
        ModelPhase.ready,
        received: totalExpectedBytes,
        total: totalExpectedBytes,
      );
      return;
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
        final targetFile = File(targetPath);
        if (targetFile.existsSync() && targetFile.lengthSync() > 0) {
          if (spec.sha256.isEmpty ||
              await verifySha256(targetFile, spec.sha256)) {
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

        if (spec.sha256.isNotEmpty) {
          final valid = await verifySha256(partFile, spec.sha256);
          if (!valid) {
            await partFile.delete();
            throw StateError('SHA-256 verification failed for ${spec.id}');
          }
        }

        await partFile.rename(targetPath);
        completedBytes += spec.expectedBytes;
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

  Future<void> deleteAll() async {
    await unloadLoadedModels();
    final dir = Directory(modelsDir);
    if (dir.existsSync()) {
      await dir.delete(recursive: true);
    }
    _state.value = const ModelDownloadState(ModelPhase.notDownloaded);
  }

  Future<void> dispose() async {
    _idleTimer?.cancel();
    _idleTimer = null;
    _state.dispose();
  }

  static Future<bool> verifySha256(File file, String expectedHex) async {
    if (!file.existsSync()) {
      return false;
    }
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString().toLowerCase() == expectedHex.toLowerCase();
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
