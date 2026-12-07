import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart' as dio;

import '../contract/language_utils.dart';
import '../contract/models.dart';
import '../contract/settings.dart';
import '../contract/source.dart';
import 'cancel_token_impl.dart';

/// Text-only adapter function for Google Translate (injectable for unit tests).
typedef GoogleTranslateFn = Future<String> Function(
  String text, {
  required String from,
  required String to,
});

typedef _CancelableGoogleTranslateFn = Future<String> Function(
  String text, {
  required String from,
  required String to,
  CancelToken? cancel,
  int requestTimeoutSeconds,
});

/// Built-in free online provider using Google Translate's `client=gtx` endpoint.
///
/// Uses `dio` (which automatically inherits `HttpOverrides.global` proxy
/// settings) instead of `google_translator`'s `client=t` default, which returns
/// HTTP 403 in production.
///
/// Privacy rule: ONLY OCR text strings are sent; image bytes are never uploaded.
class GoogleProvider implements TranslateProvider {
  GoogleProvider({GoogleTranslateFn? translateFn, dio.Dio? httpClient})
    : _translateFn = translateFn != null
          ? ((
              text, {
              required from,
              required to,
              cancel,
              requestTimeoutSeconds =
                  ImageTranslateSettings.defaultRequestTimeoutSeconds,
            }) => translateFn(text, from: from, to: to))
          : ((
              text, {
              required from,
              required to,
              cancel,
              requestTimeoutSeconds =
                  ImageTranslateSettings.defaultRequestTimeoutSeconds,
            }) => _defaultGoogleTranslate(
              text,
              from: from,
              to: to,
              httpClient: httpClient,
              cancel: cancel,
              requestTimeoutSeconds: requestTimeoutSeconds,
            ));

  static const TranslateSourceConfig defaultConfig = TranslateSourceConfig(
    id: 'google',
    kind: TranslateSourceKind.google,
    displayName: 'Google',
    builtin: true,
    cost: TranslateCostTier.free,
  );

  static const String _endpoint =
      'https://translate.googleapis.com/translate_a/single';
  static const String _batchDelimiter = '\n<<<EROS_SEG>>>\n';
  static const int _getQueryUtf8Limit = 1200;
  static const int _maxSingleChunkChars = 3500;

  static final RegExp _batchSplitPattern = RegExp(
    r'\s*(?:<{2,3}|《{2,3})\s*EROS[_\s-]*SEG\s*(?:>{2,3}|》{2,3})\s*',
    caseSensitive: false,
  );

  static const Set<String> _supportedGoogleCodes = {
    'auto',
    'zh-cn',
    'zh-tw',
    'ja',
    'en',
    'ko',
    'ru',
    'fr',
    'de',
    'es',
    'pt',
    'it',
    'th',
    'vi',
    'id',
    'ar',
    'hi',
    'nl',
    'pl',
    'tr',
    'uk',
  };

  final _CancelableGoogleTranslateFn _translateFn;

  @override
  TranslateSourceConfig get config => defaultConfig;

  @override
  ResultKey resultKeyFor(String to) => '${config.id}:v1:-:$to';

  @override
  Future<TranslateAvailability> availability({
    required String from,
    required String to,
  }) async => const TranslateAvailability(TranslateAvailabilityStatus.ready);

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

    final fromCode = mapGoogleCode(req.from, allowAuto: true);
    final toCode = mapGoogleCode(req.to, allowAuto: false);

    // Attempt single batched request first to reduce rate-limit exposure.
    if (req.segments.length > 1) {
      final joined = req.segments.map((s) => s.text).join(_batchDelimiter);
      try {
        if (req.shouldDispatch?.call() == false) {
          throw const TranslateCancelled();
        }
        req.onRequestDispatched?.call();
        final raw = await _translateFn(
          joined,
          from: fromCode,
          to: toCode,
          cancel: cancel,
          requestTimeoutSeconds: req.requestTimeoutSeconds,
        );
        if (cancel?.isCancelled == true) {
          throw const TranslateCancelled();
        }
        final parts = splitBatchedResponse(raw);
        var batchValid = parts.length == req.segments.length;
        if (batchValid) {
          for (var i = 0; i < req.segments.length; i++) {
            if (req.segments[i].text.trim().isNotEmpty &&
                parts[i].trim().isEmpty) {
              batchValid = false;
              break;
            }
          }
        }
        if (batchValid) {
          for (var i = 0; i < req.segments.length; i++) {
            yield TranslateChunk(req.segments[i].bubbleId, parts[i].trim());
          }
          return;
        }
      } on TranslateCancelled {
        rethrow;
      } catch (e) {
        final mapped = _mapFailure(
          e,
          requestTimeoutSeconds: req.requestTimeoutSeconds,
        );
        if (mapped is TranslateCancelled ||
            mapped is RateLimited ||
            mapped is RequestTimedOut) {
          throw mapped;
        }
        // For length / formatting / transient batch failures, fall back to
        // per-segment translation before surfacing an error.
      }
    }

    // Fallback: translate segment-by-segment streaming each bubble immediately.
    for (final segment in req.segments) {
      if (cancel?.isCancelled == true) {
        throw const TranslateCancelled();
      }
      try {
        if (req.shouldDispatch?.call() == false) {
          throw const TranslateCancelled();
        }
        req.onRequestDispatched?.call();
        final text = await _translateFn(
          segment.text,
          from: fromCode,
          to: toCode,
          cancel: cancel,
          requestTimeoutSeconds: req.requestTimeoutSeconds,
        );
        if (cancel?.isCancelled == true) {
          throw const TranslateCancelled();
        }
        final trimmed = text.trim();
        if (segment.text.trim().isNotEmpty && trimmed.isEmpty) {
          throw const SourceUnavailable(
            'Google Translate returned empty translation',
          );
        }
        yield TranslateChunk(segment.bubbleId, trimmed);
      } catch (e) {
        throw _mapFailure(e, requestTimeoutSeconds: req.requestTimeoutSeconds);
      }
    }
  }

  @override
  Future<double?> estimateCostCny(TranslatePageRequest req) async => 0.0;

  /// Splits a batched response tolerating ASCII/fullwidth brackets and spaces.
  static List<String> splitBatchedResponse(String raw) =>
      raw.split(_batchSplitPattern);

  /// Parses `translate.googleapis.com/translate_a/single?client=gtx&dt=t` JSON
  /// response by concatenating every translated fragment in `jsonData[0]`.
  static String parseGtxResponse(Object? data) {
    final Object? decoded = data is String ? jsonDecode(data) : data;
    if (decoded is! List || decoded.isEmpty) {
      throw const SourceUnavailable('Google Translate returned empty response');
    }
    final sentences = decoded.first;
    if (sentences is! List) {
      throw const SourceUnavailable('Unexpected Google Translate payload');
    }
    final buffer = StringBuffer();
    for (final item in sentences) {
      if (item is List && item.isNotEmpty && item.first is String) {
        buffer.write(item.first as String);
      }
    }
    final parsed = buffer.toString();
    if (parsed.trim().isEmpty) {
      throw const SourceUnavailable(
        'Google Translate returned empty translation',
      );
    }
    return parsed;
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

  static Future<String> _defaultGoogleTranslate(
    String text, {
    required String from,
    required String to,
    dio.Dio? httpClient,
    CancelToken? cancel,
    int requestTimeoutSeconds =
        ImageTranslateSettings.defaultRequestTimeoutSeconds,
  }) async {
    if (cancel?.isCancelled == true) {
      throw const TranslateCancelled();
    }
    if (text.trim().isEmpty) {
      return '';
    }
    final timeouts = resolveTimeouts(requestTimeoutSeconds);
    final ownsClient = httpClient == null;
    final client =
        httpClient ??
        dio.Dio(
          dio.BaseOptions(
            connectTimeout: const Duration(seconds: 30),
            receiveTimeout: timeouts.receiveTimeout,
            sendTimeout: timeouts.sendTimeout,
            headers: const {
              'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15',
            },
          ),
        );

    final dioCancel = dio.CancelToken();
    Timer? pollTimer;
    if (cancel != null) {
      void triggerCancel() {
        if (!dioCancel.isCancelled) {
          dioCancel.cancel('TranslateCancelled');
        }
      }

      if (cancel is SimpleCancelToken) {
        cancel.addListener(triggerCancel);
      } else {
        pollTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
          if (cancel.isCancelled) {
            triggerCancel();
            pollTimer?.cancel();
          }
        });
      }
    }

    try {
      final chunks = _splitLongText(text, _maxSingleChunkChars);
      final results = <String>[];
      for (final chunk in chunks) {
        if (cancel?.isCancelled == true || dioCancel.isCancelled) {
          throw const TranslateCancelled();
        }
        results.add(
          await _requestGtxSingle(
            client,
            chunk,
            from: from,
            to: to,
            cancelToken: dioCancel,
            receiveTimeout: timeouts.receiveTimeout,
            sendTimeout: timeouts.sendTimeout,
          ),
        );
      }
      return results.join('\n');
    } finally {
      pollTimer?.cancel();
      if (ownsClient) {
        client.close(force: true);
      }
    }
  }

  static Future<String> _requestGtxSingle(
    dio.Dio client,
    String text, {
    required String from,
    required String to,
    dio.CancelToken? cancelToken,
    Duration? receiveTimeout,
    Duration? sendTimeout,
  }) async {
    final queryBytes = utf8.encode(text).length;
    final dio.Response<Object?> response;
    if (queryBytes > _getQueryUtf8Limit) {
      response = await client.post<Object?>(
        _endpoint,
        queryParameters: <String, Object?>{
          'client': 'gtx',
          'sl': from,
          'tl': to,
          'dt': 't',
        },
        data: <String, String>{'q': text},
        cancelToken: cancelToken,
        options: dio.Options(
          receiveTimeout: receiveTimeout,
          sendTimeout: sendTimeout,
          contentType: dio.Headers.formUrlEncodedContentType,
          responseType: dio.ResponseType.plain,
        ),
      );
    } else {
      response = await client.get<Object?>(
        _endpoint,
        queryParameters: <String, Object?>{
          'client': 'gtx',
          'sl': from,
          'tl': to,
          'dt': 't',
          'q': text,
        },
        cancelToken: cancelToken,
        options: dio.Options(
          receiveTimeout: receiveTimeout,
          sendTimeout: sendTimeout,
          responseType: dio.ResponseType.plain,
        ),
      );
    }

    final status = response.statusCode ?? 0;
    if (status == 429) {
      throw const RateLimited(
        retryAfter: Duration(seconds: 30),
        reason: 'HTTP 429 Too Many Requests',
      );
    }
    if (status < 200 || status >= 300) {
      throw NetworkFailed('HTTP $status');
    }
    return parseGtxResponse(response.data);
  }

  static List<String> _splitLongText(String text, int maxChars) {
    if (text.length <= maxChars) {
      return [text];
    }
    final chunks = <String>[];
    final lines = text.split('\n');
    final current = StringBuffer();
    for (final line in lines) {
      if (current.isNotEmpty && current.length + line.length + 1 > maxChars) {
        chunks.add(current.toString());
        current.clear();
      }
      if (line.length > maxChars) {
        if (current.isNotEmpty) {
          chunks.add(current.toString());
          current.clear();
        }
        for (var i = 0; i < line.length; i += maxChars) {
          final end = i + maxChars > line.length ? line.length : i + maxChars;
          chunks.add(line.substring(i, end));
        }
      } else {
        if (current.isNotEmpty) {
          current.write('\n');
        }
        current.write(line);
      }
    }
    if (current.isNotEmpty) {
      chunks.add(current.toString());
    }
    return chunks;
  }

  /// Maps normalized or raw language metadata to Google Translate's `sl`/`tl`
  /// code. Unknown or non-standard `from` values always map to `'auto'`.
  static String mapGoogleCode(String tag, {required bool allowAuto}) {
    final normalized = normalizeTranslateLanguageTag(tag);
    if (normalized == null) {
      return allowAuto ? 'auto' : 'zh-cn';
    }
    final lower = normalized.toLowerCase();
    if (lower == 'zh-hans' || lower == 'zh-cn' || lower == 'zh') {
      return 'zh-cn';
    }
    if (lower == 'zh-hant' || lower == 'zh-tw' || lower == 'zh-hk') {
      return 'zh-tw';
    }
    final base = lower.split('-').first;
    if (_supportedGoogleCodes.contains(lower)) {
      return lower;
    }
    if (_supportedGoogleCodes.contains(base)) {
      return base;
    }
    return allowAuto ? 'auto' : 'zh-cn';
  }

  static TranslateFailure _mapFailure(
    Object error, {
    int? requestTimeoutSeconds,
  }) {
    if (error is TranslateFailure) {
      return error;
    }
    if (error is dio.DioException) {
      if (error.type == dio.DioExceptionType.cancel) {
        return const TranslateCancelled();
      }
      if (error.type == dio.DioExceptionType.connectionTimeout ||
          error.type == dio.DioExceptionType.receiveTimeout ||
          error.type == dio.DioExceptionType.sendTimeout) {
        final reportedSec = switch (error.type) {
          dio.DioExceptionType.connectionTimeout =>
            error.requestOptions.connectTimeout?.inSeconds ??
                requestTimeoutSeconds,
          dio.DioExceptionType.sendTimeout =>
            error.requestOptions.sendTimeout?.inSeconds ??
                requestTimeoutSeconds,
          _ =>
            (requestTimeoutSeconds != null && requestTimeoutSeconds > 0)
                ? requestTimeoutSeconds
                : error.requestOptions.receiveTimeout?.inSeconds,
        };
        return RequestTimedOut(
          timeoutSeconds: (reportedSec != null && reportedSec > 0)
              ? reportedSec
              : null,
        );
      }
      final status = error.response?.statusCode;
      if (status == 429) {
        return const RateLimited(
          retryAfter: Duration(seconds: 30),
          reason: 'HTTP 429 Too Many Requests',
        );
      }
      if (status != null) {
        final statusMsg = error.response?.statusMessage;
        final detail = (statusMsg != null && statusMsg.isNotEmpty)
            ? 'HTTP $status $statusMsg'
            : 'HTTP $status';
        return NetworkFailed(detail);
      }
      final detail = error.message ?? error.type.name;
      return NetworkFailed(detail);
    }
    final rawMsg = error.toString();
    final lower = rawMsg.toLowerCase();
    if (lower.contains('429') ||
        lower.contains('too many requests') ||
        lower.contains('rate limit') ||
        lower.contains('quota')) {
      return RateLimited(
        retryAfter: const Duration(seconds: 30),
        reason: rawMsg,
      );
    }
    return NetworkFailed(rawMsg);
  }
}
