import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:eros_fe/network/dio_interceptor/rate_limit/rate_limit_interceptor.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter(this.now);

  final DateTime Function() now;
  final List<({String host, String path, DateTime dispatchedAt})> dispatched =
      <({String host, String path, DateTime dispatchedAt})>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    dispatched.add((
      host: options.uri.host,
      path: options.uri.path,
      dispatchedAt: now(),
    ));
    return ResponseBody.fromString('ok', 200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  tearDown(RateLimitInterceptor.resetInstance);

  testWidgets(
      'per-host mode isolates queues so forums.e-hentai.org backlog never blocks e-hentai.org',
      (tester) async {
    DateTime clock() => tester.binding.clock.now();
    final start = clock();

    final interceptor = RateLimitInterceptor.forTest(
      rateLimitInterval: const Duration(milliseconds: 200),
      globalLimit: false,
      clock: clock,
    );
    addTearDown(interceptor.dispose);

    final adapter = _RecordingAdapter(clock);
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..interceptors.add(interceptor);

    // Flood forums.e-hentai.org with 25 concurrent requests (5s of backlog).
    final forumFutures = <Future<Response<dynamic>>>[
      for (var i = 0; i < 25; i++)
        dio.get<String>('https://forums.e-hentai.org/index.php?showuser=$i'),
    ];

    // Immediately issue e-hentai.org and exhentai.org requests right behind them.
    final ehFuture1 =
        dio.post<String>('https://e-hentai.org/g/42/abcdef1234/');
    final ehFuture2 =
        dio.get<String>('https://e-hentai.org/g/42/abcdef1234/');
    final exFuture =
        dio.get<String>('https://exhentai.org/g/99/1234567890/');

    // Advance 0ms: first request for each host fires immediately without waiting
    // on any other host's queue.
    await tester.idle();
    await tester.pump();
    expect(
      adapter.dispatched.where((e) => e.host == 'e-hentai.org').length,
      1,
    );
    expect(
      adapter.dispatched.where((e) => e.host == 'exhentai.org').length,
      1,
    );
    expect(
      adapter.dispatched.where((e) => e.host == 'forums.e-hentai.org').length,
      1,
    );

    // Advance 200ms (single interval, not 2x): second e-hentai.org request fires
    // despite 23 forums requests still waiting.
    await tester.pump(const Duration(milliseconds: 200));
    await tester.idle();
    final ehEvents =
        adapter.dispatched.where((e) => e.host == 'e-hentai.org').toList();
    expect(ehEvents, hasLength(2));
    expect(ehEvents[0].dispatchedAt.difference(start), Duration.zero);
    expect(
      ehEvents[1].dispatchedAt.difference(start),
      const Duration(milliseconds: 200),
    );

    // Drain remaining forum requests cleanly.
    await tester.pump(const Duration(seconds: 6));
    expect(adapter.dispatched, hasLength(28));
    expect(interceptor.activeTimerCount, 0);

    await Future.wait<dynamic>([
      ...forumFutures,
      ehFuture1,
      ehFuture2,
      exFuture,
    ]);
  });

  testWidgets(
      'same-host queued requests dispatch at single rateLimitInterval without 2x delay',
      (tester) async {
    DateTime clock() => tester.binding.clock.now();
    final start = clock();

    final interceptor = RateLimitInterceptor.forTest(
      rateLimitInterval: const Duration(milliseconds: 200),
      globalLimit: false,
      clock: clock,
    );
    addTearDown(interceptor.dispose);

    final adapter = _RecordingAdapter(clock);
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..interceptors.add(interceptor);

    final futures = <Future<Response<dynamic>>>[
      for (var i = 0; i < 4; i++) dio.get<String>('https://e-hentai.org/req/$i'),
    ];

    await tester.pump(const Duration(milliseconds: 650));

    expect(adapter.dispatched, hasLength(4));
    final offsets = adapter.dispatched
        .map((e) => e.dispatchedAt.difference(start).inMilliseconds)
        .toList();
    expect(offsets, <int>[0, 200, 400, 600]);
    expect(interceptor.activeTimerCount, 0);
    await Future.wait<dynamic>(futures);
  });

  testWidgets('sub-interval follow-up waits only the remaining interval',
      (tester) async {
    DateTime clock() => tester.binding.clock.now();
    final start = clock();

    final interceptor = RateLimitInterceptor.forTest(
      rateLimitInterval: const Duration(milliseconds: 200),
      globalLimit: false,
      clock: clock,
    );
    addTearDown(interceptor.dispose);

    final adapter = _RecordingAdapter(clock);
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..interceptors.add(interceptor);

    final first = dio.get<String>('https://e-hentai.org/first');
    await tester.pump(const Duration(milliseconds: 80));

    final second = dio.get<String>('https://e-hentai.org/second');
    await tester.pump(const Duration(milliseconds: 119));
    expect(adapter.dispatched, hasLength(1));

    await tester.pump(const Duration(milliseconds: 1));
    expect(adapter.dispatched, hasLength(2));
    expect(
      adapter.dispatched[1].dispatchedAt.difference(start),
      const Duration(milliseconds: 200),
    );
    expect(interceptor.activeTimerCount, 0);
    await Future.wait<dynamic>([first, second]);
  });

  testWidgets(
      'cancelled queued requests are skipped and idle expired buckets are pruned',
      (tester) async {
    DateTime clock() => tester.binding.clock.now();

    final interceptor = RateLimitInterceptor.forTest(
      rateLimitInterval: const Duration(milliseconds: 200),
      globalLimit: false,
      clock: clock,
    );
    addTearDown(interceptor.dispose);

    final adapter = _RecordingAdapter(clock);
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..interceptors.add(interceptor);

    final cancelToken = CancelToken();
    final f1 = dio.get<String>('https://host-a.example/1');
    final cancelledFuture = dio
        .get<String>('https://host-a.example/2', cancelToken: cancelToken)
        .then<Object?>((_) => null, onError: (Object e) => e);
    final f3 = dio.get<String>('https://host-a.example/3');

    cancelToken.cancel('user left page');
    await tester.pump(const Duration(milliseconds: 200));

    // Request /2 was cancelled so /3 takes the 200ms slot immediately.
    expect(
      adapter.dispatched.map((e) => e.path).toList(),
      <String>['/1', '/3'],
    );
    expect(interceptor.activeTimerCount, 0);
    expect(await cancelledFuture, isA<DioException>());
    await Future.wait<dynamic>([f1, f3]);

    // Once interval passes and a new host arrives, expired host-a bucket is pruned.
    await tester.pump(const Duration(milliseconds: 300));
    final fb = dio.get<String>('https://host-b.example/1');
    await tester.idle();
    await tester.pump();
    expect(interceptor.activeBucketCount, 1);
    await fb;
  });

  testWidgets('globalLimit: true serializes across hosts at single interval',
      (tester) async {
    DateTime clock() => tester.binding.clock.now();
    final start = clock();

    final interceptor = RateLimitInterceptor.forTest(
      rateLimitInterval: const Duration(milliseconds: 200),
      globalLimit: true,
      clock: clock,
    );
    addTearDown(interceptor.dispose);

    final adapter = _RecordingAdapter(clock);
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..interceptors.add(interceptor);

    final fa = dio.get<String>('https://forums.e-hentai.org/a');
    final fb = dio.get<String>('https://e-hentai.org/b');
    await tester.pump(const Duration(milliseconds: 250));

    expect(adapter.dispatched, hasLength(2));
    expect(
      adapter.dispatched[0].dispatchedAt.difference(start),
      Duration.zero,
    );
    expect(
      adapter.dispatched[1].dispatchedAt.difference(start),
      const Duration(milliseconds: 200),
    );
    expect(interceptor.activeTimerCount, 0);
    await Future.wait<dynamic>([fa, fb]);
  });
}
