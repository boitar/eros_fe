import 'dart:typed_data';

import 'package:eros_fe/utils/logger.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart' as fort;

import '../contract/source.dart';

enum OrtTensorType { float32, int64, uint8 }

@immutable
class OrtTensor {
  const OrtTensor.float32(Float32List this.data, this.shape)
    : type = OrtTensorType.float32;

  const OrtTensor.int64(Int64List this.data, this.shape)
    : type = OrtTensorType.int64;

  const OrtTensor.uint8(Uint8List this.data, this.shape)
    : type = OrtTensorType.uint8;

  final TypedData data;
  final List<int> shape;
  final OrtTensorType type;

  Float32List get asFloat32 {
    if (data is Float32List) {
      return data as Float32List;
    }
    throw StateError('Expected Float32List tensor, got $type');
  }

  Int64List get asInt64 {
    if (data is Int64List) {
      return data as Int64List;
    }
    throw StateError('Expected Int64List tensor, got $type');
  }

  Uint8List get asUint8 {
    if (data is Uint8List) {
      return data as Uint8List;
    }
    throw StateError('Expected Uint8List tensor, got $type');
  }

  int get elementCount => shape.fold<int>(1, (acc, dim) => acc * dim);

  Map<String, Object?> toChannelMap() => {
    'type': type.name,
    'shape': shape,
    'bytes': Uint8List.view(
      data.buffer,
      data.offsetInBytes,
      data.lengthInBytes,
    ),
  };

  static OrtTensor fromChannelMap(Map<Object?, Object?> map) {
    final typeName = map['type'] as String;
    final shape = (map['shape'] as List<Object?>).cast<int>();
    final raw = map['bytes'] as Uint8List;
    final aligned = Uint8List.fromList(raw);
    return switch (typeName) {
      'float32' => OrtTensor.float32(aligned.buffer.asFloat32List(), shape),
      'int64' => OrtTensor.int64(aligned.buffer.asInt64List(), shape),
      'uint8' => OrtTensor.uint8(aligned, shape),
      _ => throw FormatException('Unsupported ORT tensor type: $typeName'),
    };
  }
}

/// An opened ONNX Runtime inference session.
abstract interface class OrtSession {
  Future<Map<String, OrtTensor>> run(Map<String, OrtTensor> inputs);

  Future<void> close();
}

/// Pluggable ONNX Runtime backend port.
///
/// Decouples detector & OCR implementations from any specific ORT binding
/// (`flutter_onnxruntime`, test fakes, or custom bridges).
abstract interface class OrtSessionPort {
  Future<bool> isAvailable();

  Future<OrtSession> openSession(String modelPath);
}

/// Production [OrtSessionPort] backed by `flutter_onnxruntime` (MIT).
///
/// Supports iOS 16+, macOS 14+, Android, Windows, and Linux; degrades
/// gracefully (`isAvailable() == false` -> [SourceUnavailable]) when the native
/// runtime is unavailable on the host environment.
///
/// Execution-provider reliability:
/// - Dynamic int8 models (`DynamicQuantizeLinear` / `MatMulInteger` /
///   `ConvInteger`) fail or fragment heavily under CoreML EP (verified on ORT
///   1.28.0: `detector-v4-s_int8.onnx` crashes Espresso across 144 partitions,
///   while CPU opens in ~87ms and infers in ~100ms). When no explicit
///   [preferredProviders] are supplied, dynamic int8 models prefer pure CPU.
/// - For any session opened with a hardware EP (`CORE_ML` / `NNAPI` /
///   `XNNPACK`), session creation errors automatically retry with `[CPU]`, and
///   first-run hardware EP inference errors seamlessly recreate a CPU session
///   and retry once.
class FlutterOnnxRuntimePort implements OrtSessionPort {
  FlutterOnnxRuntimePort({
    fort.OnnxRuntime? runtime,
    this.intraOpNumThreads = 2,
    this.interOpNumThreads = 1,
    this.preferredProviders,
  }) : _runtime = runtime ?? fort.OnnxRuntime();

  final fort.OnnxRuntime _runtime;
  final int intraOpNumThreads;
  final int interOpNumThreads;
  final List<fort.OrtProvider>? preferredProviders;

  @override
  Future<bool> isAvailable() async {
    try {
      final providers = await _runtime.getAvailableProviders();
      return providers.isNotEmpty;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } on UnsupportedError {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<OrtSession> openSession(String modelPath) async {
    try {
      final providers = preferredProviders ?? await _selectProviders(modelPath);
      final hasHardwareEp = _containsHardwareProvider(providers);
      try {
        final session = await _createSessionWithProviders(modelPath, providers);
        return _FlutterOrtSession(
          session,
          modelPath: modelPath,
          usedHardwareEp: hasHardwareEp,
          reopenCpuSession: hasHardwareEp
              ? () => _createSessionWithProviders(modelPath, const [
                  fort.OrtProvider.CPU,
                ])
              : null,
        );
      } on MissingPluginException {
        rethrow;
      } on UnsupportedError {
        rethrow;
      } catch (e, stack) {
        if (!hasHardwareEp) {
          rethrow;
        }
        logger.w(
          'ORT openSession with hardware EP ($providers) failed for '
          '$modelPath; falling back to CPU: $e',
          stackTrace: stack,
        );
        final cpuSession = await _createSessionWithProviders(modelPath, const [
          fort.OrtProvider.CPU,
        ]);
        return _FlutterOrtSession(
          cpuSession,
          modelPath: modelPath,
          usedHardwareEp: false,
        );
      }
    } on MissingPluginException {
      throw const SourceUnavailable(
        'On-device ONNX Runtime plugin is not registered on this platform',
      );
    } on FlutterError catch (e) {
      throw SourceUnavailable(e.message);
    } on PlatformException catch (e) {
      throw LocalRecognitionFailed(
        e.message?.isNotEmpty == true
            ? '[${e.code}] ${e.message}'
            : 'Failed to open ONNX Runtime session (${e.code})',
      );
    } on UnsupportedError catch (e) {
      throw SourceUnavailable(
        e.message ?? 'On-device ONNX Runtime is unsupported on this platform',
      );
    } catch (e) {
      if (e is TranslateFailure) {
        rethrow;
      }
      throw LocalRecognitionFailed('On-device ONNX Runtime error: $e');
    }
  }

  Future<fort.OrtSession> _createSessionWithProviders(
    String modelPath,
    List<fort.OrtProvider> providers,
  ) {
    final options = fort.OrtSessionOptions(
      intraOpNumThreads: intraOpNumThreads,
      interOpNumThreads: interOpNumThreads,
      providers: providers.isEmpty ? null : providers,
    );
    return _runtime.createSession(modelPath, options: options);
  }

  Future<List<fort.OrtProvider>> _selectProviders(String modelPath) async {
    try {
      final available = await _runtime.getAvailableProviders();
      if (available.isEmpty) {
        return const [];
      }
      // Dynamic int8 quantized models (ConvInteger / MatMulInteger /
      // DynamicQuantizeLinear) crash or severely fragment on CoreML EP.
      if (_isDynamicInt8Model(modelPath) &&
          available.contains(fort.OrtProvider.CPU)) {
        return const [fort.OrtProvider.CPU];
      }
      final chosen = <fort.OrtProvider>[];
      // Prefer hardware acceleration where available, with CPU fallback.
      for (final candidate in const [
        fort.OrtProvider.CORE_ML,
        fort.OrtProvider.NNAPI,
        fort.OrtProvider.XNNPACK,
        fort.OrtProvider.CPU,
      ]) {
        if (available.contains(candidate)) {
          chosen.add(candidate);
        }
      }
      return chosen.isEmpty ? available : chosen;
    } catch (_) {
      return const [];
    }
  }

  static bool _isDynamicInt8Model(String modelPath) {
    final lower = modelPath.toLowerCase();
    return lower.contains('int8') || lower.contains('quant');
  }

  static bool _containsHardwareProvider(List<fort.OrtProvider> providers) {
    for (final p in providers) {
      if (p == fort.OrtProvider.CORE_ML ||
          p == fort.OrtProvider.NNAPI ||
          p == fort.OrtProvider.XNNPACK) {
        return true;
      }
    }
    return false;
  }
}

class _FlutterOrtSession implements OrtSession {
  _FlutterOrtSession(
    this._inner, {
    required this.modelPath,
    required this.usedHardwareEp,
    this.reopenCpuSession,
  });

  fort.OrtSession? _inner;
  final String modelPath;
  bool usedHardwareEp;
  final Future<fort.OrtSession> Function()? reopenCpuSession;
  Future<fort.OrtSession>? _reopenFuture;
  Future<void>? _closeFuture;
  bool _hasSucceededOnce = false;
  bool _closed = false;

  @override
  Future<Map<String, OrtTensor>> run(Map<String, OrtTensor> inputs) async {
    if (_closed) {
      throw StateError('ONNX Runtime session already closed');
    }
    // If another concurrent call is already recreating the CPU session, wait
    // for it instead of running against the dying hardware-EP session.
    final pendingReopen = _reopenFuture;
    if (pendingReopen != null) {
      await pendingReopen;
      if (_closed) {
        throw StateError('ONNX Runtime session already closed');
      }
    }

    var activeSession = _inner;
    if (activeSession == null) {
      if (usedHardwareEp && reopenCpuSession != null && !_closed) {
        activeSession = await _recreateCpuSession();
        if (_closed) {
          throw StateError('ONNX Runtime session already closed');
        }
      } else {
        throw StateError('ONNX Runtime session already closed');
      }
    }
    try {
      final out = await _runOnce(activeSession, inputs);
      _hasSucceededOnce = true;
      return out;
    } on PlatformException catch (e, stack) {
      if (_closed) {
        throw StateError('ONNX Runtime session already closed');
      }
      if (usedHardwareEp &&
          !_hasSucceededOnce &&
          reopenCpuSession != null &&
          !_isInputSchemaError(e)) {
        logger.w(
          'ORT first inference on hardware EP failed for $modelPath '
          '(${e.code}: ${e.message}); recreating CPU session and retrying',
          stackTrace: stack,
        );
        final cpuSession = await _recreateCpuSession();
        if (_closed) {
          throw StateError('ONNX Runtime session already closed');
        }
        try {
          final out = await _runOnce(cpuSession, inputs);
          _hasSucceededOnce = true;
          return out;
        } on PlatformException catch (retryErr) {
          if (_closed) {
            throw StateError('ONNX Runtime session already closed');
          }
          throw LocalRecognitionFailed(
            retryErr.message?.isNotEmpty == true
                ? '[${retryErr.code}] ${retryErr.message}'
                : 'ONNX Runtime inference failed (${retryErr.code})',
          );
        }
      }
      throw LocalRecognitionFailed(
        e.message?.isNotEmpty == true
            ? '[${e.code}] ${e.message}'
            : 'ONNX Runtime inference failed (${e.code})',
      );
    }
  }

  Future<fort.OrtSession> _recreateCpuSession() {
    final existing = _reopenFuture;
    if (existing != null) {
      return existing;
    }
    late final Future<fort.OrtSession> future;
    future = () async {
      try {
        final previous = _inner;
        _inner = null;
        if (previous != null) {
          try {
            await previous.close();
          } catch (_) {}
        }
        if (_closed) {
          throw StateError('ONNX Runtime session already closed');
        }
        final created = await reopenCpuSession!();
        if (_closed) {
          try {
            await created.close();
          } catch (_) {}
          throw StateError('ONNX Runtime session already closed');
        }
        _inner = created;
        usedHardwareEp = false;
        return created;
      } finally {
        if (identical(_reopenFuture, future)) {
          _reopenFuture = null;
        }
      }
    }();
    _reopenFuture = future;
    return future;
  }

  Future<Map<String, OrtTensor>> _runOnce(
    fort.OrtSession session,
    Map<String, OrtTensor> inputs,
  ) async {
    final ortInputs = <String, fort.OrtValue>{};
    Map<String, fort.OrtValue>? ortOutputs;
    try {
      for (final entry in inputs.entries) {
        ortInputs[entry.key] = await _toOrtValue(entry.value);
      }

      ortOutputs = await session.run(ortInputs);
      final result = <String, OrtTensor>{};
      for (final entry in ortOutputs.entries) {
        result[entry.key] = await _fromOrtValue(entry.value);
      }
      return result;
    } finally {
      for (final val in ortInputs.values) {
        try {
          await val.dispose();
        } catch (_) {}
      }
      if (ortOutputs != null) {
        for (final val in ortOutputs.values) {
          try {
            await val.dispose();
          } catch (_) {}
        }
      }
    }
  }

  static bool _isInputSchemaError(PlatformException e) {
    final msg = '${e.code} ${e.message ?? ''}'.toLowerCase();
    return msg.contains('invalid feed input name') ||
        msg.contains('invalid dimensions') ||
        msg.contains('unexpected input data type') ||
        msg.contains('missing required inputs');
  }

  @override
  Future<void> close() {
    final existingClose = _closeFuture;
    if (existingClose != null) {
      return existingClose;
    }
    _closed = true;
    final future = () async {
      final inFlightReopen = _reopenFuture;
      if (inFlightReopen != null) {
        // `_recreateCpuSession` exclusively owns closing the previous `_inner`
        // handle and closing any newly opened CPU session once `_closed` is
        // observed. Waiting for it avoids double-closing the old native handle
        // while still guaranteeing cleanup completes before `close()` returns.
        try {
          await inFlightReopen;
        } catch (_) {}
        return;
      }
      final current = _inner;
      _inner = null;
      if (current != null) {
        try {
          await current.close();
        } catch (_) {}
      }
    }();
    _closeFuture = future;
    return future;
  }

  static Future<fort.OrtValue> _toOrtValue(OrtTensor tensor) async {
    final Object typed = switch (tensor.type) {
      OrtTensorType.float32 => tensor.asFloat32,
      OrtTensorType.int64 => tensor.asInt64,
      OrtTensorType.uint8 => tensor.asUint8,
    };
    return fort.OrtValue.fromList(typed, tensor.shape);
  }

  static Future<OrtTensor> _fromOrtValue(fort.OrtValue value) async {
    final flat = await value.asFlattenedList();
    final shape = List<int>.unmodifiable(value.shape);
    switch (value.dataType) {
      case fort.OrtDataType.float32:
      case fort.OrtDataType.float16:
      case fort.OrtDataType.bfloat16:
        final buf = Float32List(flat.length);
        for (var i = 0; i < flat.length; i++) {
          buf[i] = (flat[i] as num).toDouble();
        }
        return OrtTensor.float32(buf, shape);
      case fort.OrtDataType.int64:
      case fort.OrtDataType.int32:
      case fort.OrtDataType.int16:
      case fort.OrtDataType.int8:
      case fort.OrtDataType.uint32:
      case fort.OrtDataType.uint64:
      case fort.OrtDataType.uint16:
        final buf = Int64List(flat.length);
        for (var i = 0; i < flat.length; i++) {
          buf[i] = (flat[i] as num).toInt();
        }
        return OrtTensor.int64(buf, shape);
      case fort.OrtDataType.uint8:
      case fort.OrtDataType.bool:
        final buf = Uint8List(flat.length);
        for (var i = 0; i < flat.length; i++) {
          final item = flat[i];
          buf[i] = item is bool ? (item ? 1 : 0) : (item as num).toInt();
        }
        return OrtTensor.uint8(buf, shape);
      case fort.OrtDataType.string:
      case fort.OrtDataType.complex64:
      case fort.OrtDataType.complex128:
        throw LocalRecognitionFailed(
          'Unsupported ONNX Runtime output tensor type: ${value.dataType}',
        );
    }
  }
}

/// Explicit fallback port when on-device ORT runtime is unavailable.
class UnavailableOrtSessionPort implements OrtSessionPort {
  const UnavailableOrtSessionPort([
    this.reason = 'On-device ONNX Runtime is unavailable',
  ]);

  final String reason;

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<OrtSession> openSession(String modelPath) async =>
      throw SourceUnavailable(reason);
}
