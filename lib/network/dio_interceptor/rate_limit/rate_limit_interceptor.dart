import 'dart:async';
import 'dart:collection';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

const String _kGlobalBucketKey = '__global__';

class _QueuedRequest {
  _QueuedRequest(this.options, this.handler);

  final RequestOptions options;
  final RequestInterceptorHandler handler;
}

class _RateLimitBucket {
  DateTime? lastDispatchTime;
  final Queue<_QueuedRequest> queue = Queue<_QueuedRequest>();
  Timer? timer;
}

class RateLimitInterceptor extends Interceptor {
  // 使用 factory 构造函数创建单例
  factory RateLimitInterceptor({
    required Duration rateLimitInterval,
    bool globalLimit = true,
  }) {
    return _instance ??= RateLimitInterceptor._internal(
      rateLimitInterval: rateLimitInterval,
      globalLimit: globalLimit,
    );
  }

  /// Creates an isolated interceptor instance for unit tests without touching
  /// the process-wide singleton.
  @visibleForTesting
  RateLimitInterceptor.forTest({
    required Duration rateLimitInterval,
    bool globalLimit = true,
    DateTime Function()? clock,
  }) : this._internal(
          rateLimitInterval: rateLimitInterval,
          globalLimit: globalLimit,
          clock: clock,
        );

  // 私有的命名构造函数
  RateLimitInterceptor._internal({
    required this.rateLimitInterval,
    this.globalLimit = true,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static RateLimitInterceptor? _instance;

  final Duration rateLimitInterval; // 请求间隔时间
  final bool globalLimit; // 是否为全局限频
  final DateTime Function() _clock;
  final Map<String, _RateLimitBucket> _buckets = <String, _RateLimitBucket>{};

  @visibleForTesting
  int get activeTimerCount =>
      _buckets.values.where((bucket) => bucket.timer != null).length;

  @visibleForTesting
  int get activeBucketCount => _buckets.length;

  @visibleForTesting
  static void resetInstance() {
    _instance?.dispose();
    _instance = null;
  }

  void dispose() {
    for (final bucket in _buckets.values) {
      bucket.timer?.cancel();
      bucket.timer = null;
      bucket.queue.clear();
    }
    _buckets.clear();
  }

  String _bucketKeyFor(RequestOptions options) {
    if (globalLimit) {
      return _kGlobalBucketKey;
    }
    return options.uri.host.toLowerCase();
  }

  void _pruneIdleExpiredBuckets(DateTime now) {
    if (_buckets.isEmpty) {
      return;
    }
    _buckets.removeWhere((_, bucket) {
      if (bucket.timer != null || bucket.queue.isNotEmpty) {
        return false;
      }
      final lastDispatch = bucket.lastDispatchTime;
      return lastDispatch == null ||
          now.difference(lastDispatch) >= rateLimitInterval;
    });
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (rateLimitInterval <= Duration.zero) {
      handler.next(options);
      return;
    }

    final now = _clock();
    _pruneIdleExpiredBuckets(now);

    final bucketKey = _bucketKeyFor(options);
    final bucket = _buckets.putIfAbsent(bucketKey, _RateLimitBucket.new);

    if (bucket.queue.isEmpty && bucket.timer == null) {
      final lastDispatch = bucket.lastDispatchTime;
      if (lastDispatch == null ||
          now.difference(lastDispatch) >= rateLimitInterval) {
        bucket.lastDispatchTime = now;
        handler.next(options);
        return;
      }

      final elapsed = now.difference(lastDispatch);
      final remaining =
          elapsed < rateLimitInterval ? rateLimitInterval - elapsed : Duration.zero;
      bucket.queue.add(_QueuedRequest(options, handler));
      _scheduleBucket(bucketKey, bucket, remaining);
      return;
    }

    bucket.queue.add(_QueuedRequest(options, handler));
    if (bucket.timer == null) {
      final lastDispatch = bucket.lastDispatchTime;
      final remaining = lastDispatch == null
          ? Duration.zero
          : rateLimitInterval - now.difference(lastDispatch);
      _scheduleBucket(
        bucketKey,
        bucket,
        remaining > Duration.zero ? remaining : Duration.zero,
      );
    }
  }

  void _scheduleBucket(
    String bucketKey,
    _RateLimitBucket bucket,
    Duration delay,
  ) {
    bucket.timer?.cancel();
    bucket.timer = Timer(delay, () => _drainBucket(bucketKey));
  }

  void _drainBucket(String bucketKey) {
    final bucket = _buckets[bucketKey];
    if (bucket == null) {
      return;
    }
    bucket.timer = null;

    while (bucket.queue.isNotEmpty) {
      final queued = bucket.queue.removeFirst();
      final cancelToken = queued.options.cancelToken;
      if (cancelToken != null && cancelToken.isCancelled) {
        queued.handler.reject(
          DioException.requestCancelled(
            requestOptions: queued.options,
            reason: cancelToken.cancelError,
          ),
        );
        continue;
      }

      bucket.lastDispatchTime = _clock();
      queued.handler.next(queued.options);

      if (bucket.queue.isNotEmpty) {
        _scheduleBucket(bucketKey, bucket, rateLimitInterval);
      }
      return;
    }

    final lastDispatch = bucket.lastDispatchTime;
    if (lastDispatch == null ||
        _clock().difference(lastDispatch) >= rateLimitInterval) {
      _buckets.remove(bucketKey);
    }
  }
}
