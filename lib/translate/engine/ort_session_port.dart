import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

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
/// (MethodChannel, native FFI, or test fakes).
abstract interface class OrtSessionPort {
  Future<bool> isAvailable();

  Future<OrtSession> openSession(String modelPath);
}

/// MethodChannel-backed [OrtSessionPort] (`eros/ort-session`).
///
/// Gracefully reports unavailable when no native ORT runtime plugin is linked.
class MethodChannelOrtSessionPort implements OrtSessionPort {
  MethodChannelOrtSessionPort({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'eros/ort-session';

  final MethodChannel _channel;

  @override
  Future<bool> isAvailable() async {
    try {
      final ok = await _channel.invokeMethod<bool>('isAvailable');
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<OrtSession> openSession(String modelPath) async {
    try {
      final sessionId = await _channel.invokeMethod<String>('openSession', {
        'modelPath': modelPath,
      });
      if (sessionId == null || sessionId.isEmpty) {
        throw const SourceUnavailable('ORT session creation returned null');
      }
      return _MethodChannelOrtSession(_channel, sessionId);
    } on MissingPluginException {
      throw const SourceUnavailable(
        'On-device ONNX Runtime bridge is not linked on this build',
      );
    } on PlatformException catch (e) {
      throw SourceUnavailable(e.message ?? 'Failed to open ORT session');
    }
  }
}

class _MethodChannelOrtSession implements OrtSession {
  _MethodChannelOrtSession(this._channel, this._sessionId);

  final MethodChannel _channel;
  final String _sessionId;
  bool _closed = false;

  @override
  Future<Map<String, OrtTensor>> run(Map<String, OrtTensor> inputs) async {
    if (_closed) {
      throw StateError('ORT session already closed');
    }
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>('run', {
        'sessionId': _sessionId,
        'inputs': {
          for (final entry in inputs.entries)
            entry.key: entry.value.toChannelMap(),
        },
      });
      if (raw == null) {
        return const {};
      }
      return {
        for (final entry in raw.entries)
          entry.key: OrtTensor.fromChannelMap(
            entry.value as Map<Object?, Object?>,
          ),
      };
    } on PlatformException catch (e) {
      throw SourceUnavailable(e.message ?? 'ORT inference failed');
    }
  }

  @override
  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    try {
      await _channel.invokeMethod<void>('closeSession', {
        'sessionId': _sessionId,
      });
    } catch (_) {}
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
