import 'dart:async';

import 'package:flutter/services.dart';

import '../contract/engine_ports.dart';

/// Platform implementation of [DeviceConditionProbe] backed by EventChannel
/// `eros/device-condition` and MethodChannel `eros/device-condition/control`.
class PlatformDeviceConditionProbe implements DeviceConditionProbe {
  PlatformDeviceConditionProbe({
    EventChannel? eventChannel,
    MethodChannel? controlChannel,
  }) : _eventChannel = eventChannel ?? const EventChannel(eventChannelName),
       _controlChannel =
           controlChannel ?? const MethodChannel(controlChannelName) {
    _startListening();
  }

  static const String eventChannelName = 'eros/device-condition';
  static const String controlChannelName = 'eros/device-condition/control';

  final EventChannel _eventChannel;
  final MethodChannel _controlChannel;
  final StreamController<DeviceCondition> _controller =
      StreamController<DeviceCondition>.broadcast();

  StreamSubscription<Object?>? _subscription;
  DeviceCondition _current = const DeviceCondition(
    DeviceThermal.nominal,
    false,
    true,
    false,
  );

  @override
  DeviceCondition get current => _current;

  @override
  Stream<DeviceCondition> get changes => _controller.stream;

  void _startListening() {
    try {
      _subscription = _eventChannel.receiveBroadcastStream().listen(
        (event) {
          if (event is Map<Object?, Object?>) {
            _current = parseCondition(event);
            if (!_controller.isClosed) {
              _controller.add(_current);
            }
          }
        },
        onError: (_) {
          // Missing plugin / unsupported platform: keep nominal defaults.
        },
      );
    } catch (_) {}
  }

  Future<void> refreshCurrent() async {
    try {
      final raw = await _controlChannel.invokeMapMethod<String, Object?>(
        'getCurrent',
      );
      if (raw != null) {
        _current = parseCondition(raw);
        if (!_controller.isClosed) {
          _controller.add(_current);
        }
      }
    } catch (_) {}
  }

  @override
  Future<void> excludeFromBackup(String path) async {
    try {
      await _controlChannel.invokeMethod<void>('excludeFromBackup', {
        'path': path,
      });
    } on MissingPluginException {
      // Non-Apple / test environments do not need iCloud backup exclusion.
    } on PlatformException {
      // Best effort.
    }
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
    await _controller.close();
  }

  static DeviceCondition parseCondition(Map<Object?, Object?> map) {
    final thermalName = map['thermal'] as String? ?? 'nominal';
    final thermal =
        DeviceThermal.values.asNameMap()[thermalName] ?? DeviceThermal.nominal;
    final lowPower = map['lowPower'] as bool? ?? false;
    final wifi = map['wifi'] as bool? ?? true;
    final metered = map['metered'] as bool? ?? false;
    return DeviceCondition(thermal, lowPower, wifi, metered);
  }
}

/// Deterministic in-memory [DeviceConditionProbe] for tests.
class FakeDeviceConditionProbe implements DeviceConditionProbe {
  FakeDeviceConditionProbe([
    this._current = const DeviceCondition(
      DeviceThermal.nominal,
      false,
      true,
      false,
    ),
  ]);

  DeviceCondition _current;
  final List<String> excludedPaths = [];
  final StreamController<DeviceCondition> _controller =
      StreamController<DeviceCondition>.broadcast();

  @override
  DeviceCondition get current => _current;

  @override
  Stream<DeviceCondition> get changes => _controller.stream;

  void emit(DeviceCondition condition) {
    _current = condition;
    if (!_controller.isClosed) {
      _controller.add(condition);
    }
  }

  @override
  Future<void> excludeFromBackup(String path) async {
    excludedPaths.add(path);
  }

  Future<void> dispose() => _controller.close();
}
