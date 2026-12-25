import 'dart:math' as math;

import 'package:dio/dio.dart' as dio;

import '../contract/host.dart';
import '../contract/language_utils.dart';
import '../contract/models.dart';
import '../contract/settings.dart';
import '../contract/source.dart';
import '../store/secret_store.dart';

/// Paid DeepL API translator reusing `dio`.
class DeepLProvider implements TranslateProvider {
  DeepLProvider({
    required this.config,
    required this.secretStore,
    dio.Dio? httpClient,
    this.ephemeralApiKey,
  }) : _http = httpClient ?? _defaultDio();

  @override
  final TranslateSourceConfig config;

  final SecretStore secretStore;
  final dio.Dio _http;
  final String? ephemeralApiKey;

  @override
  ResultKey resultKeyFor(String to) => '${config.id}:v2:-:$to';

  Future<String?> _resolveApiKey() async {
    if (ephemeralApiKey != null && ephemeralApiKey!.isNotEmpty) {
      return ephemeralApiKey;
    }
    final ref = config.secretRef;
    if (ref == null || ref.isEmpty) {
      return null;
    }
    return secretStore.read(ref);
  }

  @override
  Future<TranslateAvailability> availability({
    required String from,
    required String to,
  }) async {
    if (config.endpoint == null) {
      return const TranslateAvailability(
        TranslateAvailabilityStatus.unavailable,
      );
    }
    final key = await _resolveApiKey();
    if (key == null || key.isEmpty) {
      return const TranslateAvailability(TranslateAvailabilityStatus.needsKey);
    }
    return const TranslateAvailability(TranslateAvailabilityStatus.ready);
  }

  @override
  Future<double?> estimateCostCny(TranslatePageRequest req) async {
    final pricePer1k = config.priceCnyPer1kTokens;
    if (pricePer1k == null || pricePer1k < 0) {
      return null;
    }
    final totalChars = req.segments.fold<int>(
      0,
      (sum, seg) => sum + seg.text.length,
    );
    return (totalChars / 1000.0) * pricePer1k;
  }

  @override
  Stream<TranslateChunk> translatePage(
    TranslatePageRequest req, {
    CancelToken? cancel,
  }) async* {
    if (req.segments.isEmpty) {
      return;
    }
    if (cancel?.isCancelled == true) {
      throw const TranslateCancelled();
    }
    final endpoint = config.endpoint;
    if (endpoint == null) {
      throw const SourceUnavailable('Missing DeepL endpoint');
    }
    final apiKey = await _resolveApiKey();
    if (apiKey == null || apiKey.isEmpty) {
      throw const AuthFailed();
    }

    final url = _translateUri(endpoint);
    final sourceLang = _mapSourceLang(req.from);
    final targetLang = _mapTargetLang(req.to);

    final timeouts = resolveTimeouts(req.requestTimeoutSeconds);

    try {
      if (req.shouldDispatch?.call() == false) {
        throw const TranslateCancelled();
      }
      req.onRequestDispatched?.call();
      final response = await _http.postUri<Object?>(
        url,
        data: <String, Object?>{
          'text': [for (final s in req.segments) s.text],
          'target_lang': targetLang,
          if (sourceLang != null) 'source_lang': sourceLang,
          if (req.context.isNotEmpty) 'context': req.context.take(4).join(' '),
        },
        options: dio.Options(
          receiveTimeout: timeouts.receiveTimeout,
          sendTimeout: timeouts.sendTimeout,
          headers: <String, String>{
            'Authorization': 'DeepL-Auth-Key $apiKey',
            'Content-Type': 'application/json',
          },
        ),
      );

      if (cancel?.isCancelled == true) {
        throw const TranslateCancelled();
      }

      final body = response.data;
      if (body is! Map<Object?, Object?>) {
        throw const SourceUnavailable('Unexpected DeepL response');
      }
      final translations = body['translations'];
      if (translations is! List<Object?> ||
          translations.length != req.segments.length) {
        throw const SourceUnavailable('Mismatched DeepL translations count');
      }

      for (var i = 0; i < req.segments.length; i++) {
        if (cancel?.isCancelled == true) {
          throw const TranslateCancelled();
        }
        final item = translations[i];
        if (item is Map<Object?, Object?> && item['text'] is String) {
          yield TranslateChunk(
            req.segments[i].bubbleId,
            (item['text']! as String).trim(),
          );
        }
      }
    } on dio.DioException catch (e) {
      throw _mapDioError(
        e,
        apiKey: apiKey,
        requestTimeoutSeconds: req.requestTimeoutSeconds,
      );
    } on TranslateFailure {
      rethrow;
    } catch (e) {
      throw SourceUnavailable(redactSecrets(e.toString(), [apiKey]));
    }
  }

  Future<SourceTestResult> testConnection({
    String sample = 'こんにちは',
    String from = 'ja',
    String to = 'zh-Hans',
    int requestTimeoutSeconds =
        ImageTranslateSettings.defaultRequestTimeoutSeconds,
  }) async {
    final sw = Stopwatch()..start();
    try {
      final req = TranslatePageRequest(
        gid: 'test',
        ser: 1,
        from: from,
        to: to,
        segments: [SourceSegment('sample', sample, BubbleKind.dialogue)],
        requestTimeoutSeconds: requestTimeoutSeconds,
      );
      final chunks = await translatePage(req).toList();
      sw.stop();
      final translated = chunks.isEmpty ? null : chunks.first.text;
      return SourceTestResult(
        ok: translated != null && translated.isNotEmpty,
        sample: sample,
        translated: translated,
        latency: sw.elapsed,
      );
    } on TranslateFailure catch (failure) {
      sw.stop();
      return SourceTestResult(
        ok: false,
        sample: sample,
        latency: sw.elapsed,
        failure: failure,
      );
    } catch (_) {
      sw.stop();
      return SourceTestResult(
        ok: false,
        sample: sample,
        latency: sw.elapsed,
        failure: const SourceUnavailable('DeepL connection test failed'),
      );
    }
  }

  static Uri _translateUri(Uri base) {
    final path = base.path;
    if (path.endsWith('/v2/translate') || path.endsWith('/translate')) {
      return base;
    }
    final normalized = path.endsWith('/')
        ? '${path}v2/translate'
        : '$path/v2/translate';
    return base.replace(path: normalized);
  }

  static String? _mapSourceLang(String tag) {
    final normalized = normalizeTranslateLanguageTag(tag);
    final lower = (normalized ?? tag).trim().toLowerCase();
    if (lower.isEmpty || lower == 'auto' || lower == 'und') {
      return null;
    }
    if (lower.startsWith('ja') || lower == 'jp') {
      return 'JA';
    }
    if (lower.startsWith('en')) {
      return 'EN';
    }
    if (lower.startsWith('ko')) {
      return 'KO';
    }
    if (lower.startsWith('zh')) {
      return 'ZH';
    }
    return lower.split('-').first.toUpperCase();
  }

  static String _mapTargetLang(String tag) {
    final normalized = normalizeTranslateLanguageTag(tag);
    final lower = (normalized ?? tag).trim().toLowerCase();
    if (lower == 'zh-hans' || lower == 'zh-cn' || lower == 'zh') {
      return 'ZH-HANS';
    }
    if (lower == 'zh-hant' || lower == 'zh-tw' || lower == 'zh-hk') {
      return 'ZH-HANT';
    }
    if (lower == 'en') {
      return 'EN-US';
    }
    if (lower == 'ko' || lower.startsWith('ko-')) {
      return 'KO';
    }
    return lower.toUpperCase();
  }

  static ({Duration receiveTimeout, Duration sendTimeout}) resolveTimeouts(
    int requestTimeoutSeconds,
  ) {
    if (requestTimeoutSeconds <= 0) {
      return (receiveTimeout: Duration.zero, sendTimeout: Duration.zero);
    }
    return (
      receiveTimeout: Duration(seconds: requestTimeoutSeconds),
      sendTimeout: Duration(seconds: math.max(15, requestTimeoutSeconds)),
    );
  }

  static TranslateFailure _mapDioError(
    dio.DioException e, {
    required String apiKey,
    int? requestTimeoutSeconds,
  }) {
    if (e.type == dio.DioExceptionType.cancel) {
      return const TranslateCancelled();
    }
    final status = e.response?.statusCode;
    if (status == 401 || status == 403) {
      return const AuthFailed();
    }
    if (status == 429 || status == 456) {
      return const RateLimited(retryAfter: Duration(seconds: 60));
    }
    if (e.type == dio.DioExceptionType.connectionTimeout ||
        e.type == dio.DioExceptionType.receiveTimeout ||
        e.type == dio.DioExceptionType.sendTimeout) {
      final reportedSec = switch (e.type) {
        dio.DioExceptionType.connectionTimeout =>
          e.requestOptions.connectTimeout?.inSeconds ?? requestTimeoutSeconds,
        dio.DioExceptionType.sendTimeout =>
          e.requestOptions.sendTimeout?.inSeconds ?? requestTimeoutSeconds,
        _ =>
          (requestTimeoutSeconds != null && requestTimeoutSeconds > 0)
              ? requestTimeoutSeconds
              : e.requestOptions.receiveTimeout?.inSeconds,
      };
      return RequestTimedOut(
        timeoutSeconds: (reportedSec != null && reportedSec > 0)
            ? reportedSec
            : null,
      );
    }
    if (e.type == dio.DioExceptionType.connectionError) {
      return const NetworkFailed();
    }
    final sanitized = redactSecrets(e.message ?? 'HTTP ${status ?? 'error'}', [
      apiKey,
    ]);
    return SourceUnavailable(sanitized);
  }

  static dio.Dio _defaultDio() => dio.Dio(
    dio.BaseOptions(
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(
        seconds: ImageTranslateSettings.defaultRequestTimeoutSeconds,
      ),
    ),
  );
}
