import '../contract/source.dart';

/// Concrete [CancelToken] with optional cancellation callbacks.
class SimpleCancelToken implements CancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];

  @override
  bool get isCancelled => _cancelled;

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
    final snapshot = List<void Function()>.of(_listeners);
    _listeners.clear();
    for (final listener in snapshot) {
      listener();
    }
  }
}
