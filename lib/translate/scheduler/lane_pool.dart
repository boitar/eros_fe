import 'dart:async';

import '../contract/source.dart';

/// Handle returned when a task is submitted to a [LanePool].
class LaneTaskHandle<T> {
  LaneTaskHandle._(this._entry);

  final _QueuedTask<T> _entry;

  Future<T> get future => _entry.completer.future;

  bool get started => _entry.started;

  bool get completed => _entry.completed;

  bool get cancelled => _entry.cancelled;

  /// Cancels the task ONLY if it has not started running yet.
  ///
  /// Running tasks are intentionally allowed to finish so their work can be
  /// persisted into the cache instead of wasted.
  bool cancelIfQueued() => _entry.cancelIfQueued();
}

/// Priority-ordered concurrency-bounded worker lane.
class LanePool {
  LanePool({required this.name, required this.concurrency})
    : assert(concurrency > 0);

  final String name;
  final int concurrency;

  final List<_QueuedTask<dynamic>> _queue = [];
  int _running = 0;
  int _seq = 0;
  bool _disposed = false;

  int get runningCount => _running;

  int get queuedCount => _queue.length;

  /// Submits [action] with [priority] (lower value = higher priority).
  LaneTaskHandle<T> enqueue<T>({
    required int priority,
    required String tag,
    required Future<T> Function() action,
  }) {
    final entry = _QueuedTask<T>(
      priority: priority,
      seq: _seq++,
      tag: tag,
      action: action,
      pool: this,
    );
    if (_disposed) {
      entry.cancelled = true;
      entry.completed = true;
      entry.completer.completeError(const TranslateCancelled());
      return LaneTaskHandle<T>._(entry);
    }
    _queue.add(entry);
    _pump();
    return LaneTaskHandle<T>._(entry);
  }

  /// Cancels all queued (not-yet-started) tasks matching [predicate].
  /// Returns the number of cancelled tasks.
  int cancelQueuedWhere(bool Function(String tag) predicate) {
    var removed = 0;
    for (var i = _queue.length - 1; i >= 0; i--) {
      final task = _queue[i];
      if (!task.started && predicate(task.tag)) {
        _queue.removeAt(i);
        task.cancelled = true;
        task.completed = true;
        if (!task.completer.isCompleted) {
          task.completer.completeError(const TranslateCancelled());
        }
        removed++;
      }
    }
    return removed;
  }

  /// Updates priorities of queued tasks matching [predicate].
  void reprioritizeWhere(
    bool Function(String tag) predicate,
    int Function(String tag, int oldPriority) newPriority,
  ) {
    for (final task in _queue) {
      if (!task.started && predicate(task.tag)) {
        task.priority = newPriority(task.tag, task.priority);
      }
    }
  }

  void dispose() {
    _disposed = true;
    cancelQueuedWhere((_) => true);
  }

  void _pump() {
    while (!_disposed && _running < concurrency && _queue.isNotEmpty) {
      var bestIdx = 0;
      for (var i = 1; i < _queue.length; i++) {
        final a = _queue[i];
        final b = _queue[bestIdx];
        if (a.priority < b.priority ||
            (a.priority == b.priority && a.seq < b.seq)) {
          bestIdx = i;
        }
      }
      final next = _queue.removeAt(bestIdx);
      if (next.cancelled) {
        continue;
      }
      _running++;
      next.started = true;
      _runTask(next);
    }
  }

  void _runTask<T>(_QueuedTask<T> task) {
    Future<T>.sync(task.action)
        .then(
          (value) {
            task.completed = true;
            if (!task.completer.isCompleted) {
              task.completer.complete(value);
            }
          },
          onError: (Object error, StackTrace stack) {
            task.completed = true;
            if (!task.completer.isCompleted) {
              task.completer.completeError(error, stack);
            }
          },
        )
        .whenComplete(() {
          _running--;
          _pump();
        });
  }

  bool _removeIfQueued(_QueuedTask<dynamic> task) {
    if (task.started || task.completed) {
      return false;
    }
    final removed = _queue.remove(task);
    if (removed) {
      task.cancelled = true;
      task.completed = true;
      if (!task.completer.isCompleted) {
        task.completer.completeError(const TranslateCancelled());
      }
    }
    return removed;
  }
}

class _QueuedTask<T> {
  _QueuedTask({
    required this.priority,
    required this.seq,
    required this.tag,
    required this.action,
    required this.pool,
  });

  int priority;
  final int seq;
  final String tag;
  final Future<T> Function() action;
  final LanePool pool;
  final Completer<T> completer = Completer<T>();

  bool started = false;
  bool completed = false;
  bool cancelled = false;

  bool cancelIfQueued() => pool._removeIfQueued(this);
}

/// Three-lane execution pool:
/// - `model`: concurrency 1 (detection + OCR)
/// - `network`: concurrency 3 (translation providers)
/// - `render`: concurrency 1 (contour layout + PNG patch rendering)
class TranslateLanePool {
  TranslateLanePool({
    int modelConcurrency = 1,
    int networkConcurrency = 3,
    int renderConcurrency = 1,
  }) : model = LanePool(name: 'model', concurrency: modelConcurrency),
       network = LanePool(name: 'network', concurrency: networkConcurrency),
       render = LanePool(name: 'render', concurrency: renderConcurrency);

  final LanePool model;
  final LanePool network;
  final LanePool render;

  int cancelQueuedWhere(bool Function(String tag) predicate) =>
      model.cancelQueuedWhere(predicate) +
      network.cancelQueuedWhere(predicate) +
      render.cancelQueuedWhere(predicate);

  void dispose() {
    model.dispose();
    network.dispose();
    render.dispose();
  }
}
