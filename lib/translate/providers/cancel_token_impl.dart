import 'dart:async';

import '../contract/source.dart';

/// Concrete [CancelToken] with optional cancellation callbacks and a lazy
/// [whenCancelled] future.
class SimpleCancelToken implements CancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];
  Completer<void>? _cancelCompleter;

  @override
  bool get isCancelled => _cancelled;

  /// Completes immediately if already cancelled, or as soon as [cancel] runs.
  Future<void> get whenCancelled {
    if (_cancelled) {
      return Future<void>.value();
    }
    return (_cancelCompleter ??= Completer<void>()).future;
  }

  void addListener(void Function() listener) {
    if (_cancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  @override
  void cancel() {
    if (_cancelled) {
      return;
    }
    _cancelled = true;
    final completer = _cancelCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
    final snapshot = List<void Function()>.of(_listeners);
    _listeners.clear();
    for (final listener in snapshot) {
      listener();
    }
  }
}
