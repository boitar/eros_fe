import 'dart:async';
import 'dart:convert' show ByteConversionSink;
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:eros_fe/network/dio_interceptor/eh_cookie_interceptor/eh_cookie_interceptor.dart';
import 'package:flutter/foundation.dart';
// `http` is a direct runtime dependency of `native_dio_adapter` / `cupertino_http` / `cronet_http`.
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
import 'package:native_dio_adapter/native_dio_adapter.dart';

/// Matches comma separators between folded `Set-Cookie` headers while ignoring
/// commas inside cookie attributes such as `Expires=Sun, 19 Feb 3000 ...`.
final RegExp _setCookieSplitPattern = RegExp('(?<=)(,)(?=[^;]+?=)');

/// Dio [HttpClientAdapter] that bridges an `http.Client` (such as
/// `CupertinoClient` or `CronetClient`) while preserving the final post-redirect
/// [Uri] reported by [http.BaseResponseWithUrl].
///
/// Unlike raw `native_dio_adapter`'s `ConversionLayerAdapter`, this adapter
/// populates both [ResponseBody.redirects] and
/// [kVerifiedFinalResponseUriExtraKey] when the client exposes
/// [http.BaseResponseWithUrl], and marks responses with
/// [kUnverifiedFinalResponseUriExtraKey] when the final URI cannot be verified
/// so cookie interceptors can fail closed.
class RedirectAwareHttpClientAdapter implements HttpClientAdapter {
  RedirectAwareHttpClientAdapter(this.client);

  final http.Client client;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<dynamic>? cancelFuture,
  ) async {
    final request = await _fromOptionsAndStream(options, requestStream);
    final response = await client.send(request);
    return _toDioResponseBody(response, options);
  }

  @override
  void close({bool force = false}) => client.close();

  Future<http.BaseRequest> _fromOptionsAndStream(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
  ) async {
    final request = http.Request(options.method, options.uri);
    request.headers.addAll(
      Map.fromEntries(
        options.headers.entries.map(
          (entry) => MapEntry(
            options.preserveHeaderCase ? entry.key : entry.key.toLowerCase(),
            entry.value.toString(),
          ),
        ),
      ),
    );
    request.followRedirects = options.followRedirects;
    request.maxRedirects = options.maxRedirects;

    if (requestStream != null) {
      final completer = Completer<Uint8List>();
      final sink = ByteConversionSink.withCallback(
        (bytes) => completer.complete(
          bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
        ),
      );
      requestStream.listen(
        sink.add,
        onError: completer.completeError,
        onDone: sink.close,
        cancelOnError: true,
      );
      request.bodyBytes = await completer.future;
    }
    return request;
  }

  ResponseBody _toDioResponseBody(
    http.StreamedResponse response,
    RequestOptions options,
  ) {
    final splitSetCookies =
        response.headersSplitValues[HttpHeaders.setCookieHeader];
    final dioHeaders = <String, List<String>>{};
    response.headers.forEach((key, value) {
      final headerKey = options.preserveHeaderCase ? key : key.toLowerCase();
      if (key.toLowerCase() == HttpHeaders.setCookieHeader &&
          splitSetCookies != null &&
          splitSetCookies.isNotEmpty) {
        dioHeaders[headerKey] = splitSetCookies;
      } else {
        dioHeaders[headerKey] = <String>[value];
      }
    });

    Uri? finalUrl;
    if (response case final http.BaseResponseWithUrl withUrl) {
      if (withUrl.url.toString().isNotEmpty) {
        finalUrl = options.uri.resolveUri(withUrl.url);
      }
    }
    final redirects = <RedirectRecord>[
      if (finalUrl != null && finalUrl != options.uri)
        RedirectRecord(response.statusCode, options.method, finalUrl),
    ];
    final extra = <String, dynamic>{
      if (finalUrl != null)
        kVerifiedFinalResponseUriExtraKey: finalUrl
      else
        kUnverifiedFinalResponseUriExtraKey: true,
    };

    return ResponseBody(
      response.stream.cast<Uint8List>(),
      response.statusCode,
      headers: dioHeaders,
      isRedirect: response.isRedirect,
      redirects: redirects,
      statusMessage: response.reasonPhrase,
    )..extra = extra;
  }
}

/// Platform-native Dio adapter that preserves final redirect URLs on Android
/// (Cronet) and iOS/macOS (NSURLSession), falling back to Dart's
/// [HttpClientAdapter] on other platforms.
class RedirectAwareNativeAdapter implements HttpClientAdapter {
  RedirectAwareNativeAdapter({
    CronetEngine Function()? createCronetEngine,
    URLSessionConfiguration Function()? createCupertinoConfiguration,
  }) {
    final testClientFactory = debugClientFactory;
    if (testClientFactory != null) {
      _adapter = RedirectAwareHttpClientAdapter(testClientFactory());
    } else if (Platform.isAndroid) {
      final engine = createCronetEngine?.call();
      _adapter = RedirectAwareHttpClientAdapter(
        engine == null
            ? CronetClient.defaultCronetEngine()
            : CronetClient.fromCronetEngine(engine),
      );
    } else if (Platform.isIOS || Platform.isMacOS) {
      final configuration =
          createCupertinoConfiguration?.call() ??
          URLSessionConfiguration.defaultSessionConfiguration();
      _adapter = RedirectAwareHttpClientAdapter(
        CupertinoClient.fromSessionConfiguration(configuration),
      );
    } else {
      _adapter = HttpClientAdapter();
    }
  }

  /// Optional test hook to supply a mock `http.Client` when running headless
  /// `flutter test` where platform FFI frameworks (`objective_c` / Cronet) are
  /// unavailable.
  @visibleForTesting
  static http.Client Function()? debugClientFactory;

  late final HttpClientAdapter _adapter;

  HttpClientAdapter get adapter => _adapter;

  @override
  void close({bool force = false}) => _adapter.close(force: force);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<dynamic>? cancelFuture,
  ) =>
      _adapter.fetch(options, requestStream, cancelFuture);
}

/// [CookieManager] subclass that validates both the final post-redirect URI and
/// every cookie's RFC 6265 `Domain` attribute before persisting response
/// `Set-Cookie` headers, failing closed whenever the final host cannot be
/// verified, the response is a cache replay, or a domain crosses host/trust
/// boundaries.
class RedirectSafeCookieManager extends CookieManager {
  const RedirectSafeCookieManager(super.cookieJar);

  @override
  Future<void> saveCookies(Response response) async {
    final finalUri = EhCookieInterceptor.resolveVerifiedFinalResponseUri(
      response,
    );
    if (finalUri == null) {
      // Fail closed: final host after redirects (or cache origin) cannot be
      // verified.
      return;
    }

    final requestIsEh = EhCookieInterceptor.isEhCredentialHost(
      response.requestOptions.uri.host,
    );
    final finalIsEh = EhCookieInterceptor.isEhCredentialHost(finalUri.host);
    if (requestIsEh != finalIsEh) {
      // Never allow cross-boundary redirects between E-Hentai/ExHentai and
      // third-party hosts to pollute the cookie jar.
      return;
    }

    final setCookies = response.headers[HttpHeaders.setCookieHeader];
    if (setCookies == null || setCookies.isEmpty) {
      return;
    }

    final allowedCookies = setCookies
        .map((str) => str.split(_setCookieSplitPattern))
        .expand((cookie) => cookie)
        .where((cookie) => cookie.isNotEmpty)
        .map(Cookie.fromSetCookieValue)
        .where(
          (cookie) => EhCookieInterceptor.isCookieDomainAllowedForHost(
            cookie.domain,
            finalUri.host,
          ),
        )
        .toList(growable: false);
    if (allowedCookies.isEmpty) {
      return;
    }

    await cookieJar.saveFromResponse(finalUri, allowedCookies);

    // When `followRedirects` is false on a 3xx response, only mirror cookies to
    // same-host `Location` targets where each cookie's `Domain` remains valid.
    final statusCode = response.statusCode ?? 0;
    final locations = response.headers[HttpHeaders.locationHeader] ?? const [];
    final is3xx = statusCode >= 300 && statusCode < 400;
    if (is3xx && locations.isNotEmpty) {
      final finalHost = finalUri.host.toLowerCase();
      for (final location in locations) {
        final target = finalUri.resolve(location);
        if (target.host.toLowerCase() != finalHost) {
          continue;
        }
        final targetAllowed = allowedCookies
            .where(
              (cookie) => EhCookieInterceptor.isCookieDomainAllowedForHost(
                cookie.domain,
                target.host,
              ),
            )
            .toList(growable: false);
        if (targetAllowed.isNotEmpty) {
          await cookieJar.saveFromResponse(target, targetAllowed);
        }
      }
    }
  }
}

/// [DioCacheInterceptor] subclass that prevents HTTP cache storage or replay
/// from re-applying `Set-Cookie` headers or bypassing redirect host checks.
///
/// - Refuses to cache responses whose final redirect host cannot be verified or
///   crossed the E-Hentai/ExHentai trust boundary.
/// - Strips `Set-Cookie` headers from the copy stored in the cache while
///   forwarding the original verified network response to downstream cookie
///   interceptors.
/// - Marks every cache-hit / 304-replayed / error-fallback response with
///   [kCacheReplayedResponseExtraKey] and strips any legacy cached `Set-Cookie`
///   headers before handing off to downstream interceptors.
class CookieSafeCacheInterceptor extends DioCacheInterceptor {
  CookieSafeCacheInterceptor({required super.options});

  static Response<dynamic> _stripSetCookieHeadersCopy(
    Response<dynamic> source,
  ) {
    final sanitizedMap = <String, List<String>>{};
    source.headers.forEach((name, values) {
      if (name.toLowerCase() != HttpHeaders.setCookieHeader) {
        sanitizedMap[name] = List<String>.from(values);
      }
    });
    return Response<dynamic>(
      data: source.data,
      headers: Headers.fromMap(sanitizedMap),
      requestOptions: source.requestOptions,
      isRedirect: source.isRedirect,
      statusCode: source.statusCode,
      statusMessage: source.statusMessage,
      redirects: source.redirects,
      extra: Map<String, dynamic>.from(source.extra),
    );
  }

  static void _markCacheReplayAndStripCookies(Response<dynamic> response) {
    response.extra[kCacheReplayedResponseExtraKey] = true;
    final keysToRemove = response.headers.map.keys
        .where((key) => key.toLowerCase() == HttpHeaders.setCookieHeader)
        .toList(growable: false);
    keysToRemove.forEach(response.headers.removeAll);
  }

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) {
    super.onRequest(options, _CacheReplayRequestHandler(handler));
  }

  @override
  void onResponse(
    Response response,
    ResponseInterceptorHandler handler,
  ) {
    final finalUri = EhCookieInterceptor.resolveVerifiedFinalResponseUri(
      response,
    );
    final requestIsEh = EhCookieInterceptor.isEhCredentialHost(
      response.requestOptions.uri.host,
    );
    final finalIsEh =
        finalUri != null && EhCookieInterceptor.isEhCredentialHost(finalUri.host);

    // Never store cross-boundary or unverified redirect responses in the cache.
    if (finalUri == null || requestIsEh != finalIsEh) {
      handler.next(response);
      return;
    }

    if (response.statusCode == 304) {
      super.onResponse(
        response,
        _CacheReplayResponseHandler(
          handler,
          originalResponse: response,
        ),
      );
      return;
    }

    final cacheCandidate = _stripSetCookieHeadersCopy(response);
    super.onResponse(
      cacheCandidate,
      _ForwardOriginalResponseHandler(
        handler,
        originalResponse: response,
      ),
    );
  }

  @override
  void onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) {
    super.onError(err, _CacheReplayErrorHandler(handler));
  }
}

class _CacheReplayRequestHandler extends RequestInterceptorHandler {
  _CacheReplayRequestHandler(this._delegate);

  final RequestInterceptorHandler _delegate;

  @override
  bool get isCompleted => _delegate.isCompleted;

  @override
  void next(RequestOptions requestOptions) => _delegate.next(requestOptions);

  @override
  void resolve(
    Response response, [
    bool callFollowingResponseInterceptor = false,
  ]) {
    CookieSafeCacheInterceptor._markCacheReplayAndStripCookies(response);
    _delegate.resolve(response, callFollowingResponseInterceptor);
  }

  @override
  void reject(
    DioException error, [
    bool callFollowingErrorInterceptor = false,
  ]) =>
      _delegate.reject(error, callFollowingErrorInterceptor);
}

class _ForwardOriginalResponseHandler extends ResponseInterceptorHandler {
  _ForwardOriginalResponseHandler(
    this._delegate, {
    required this.originalResponse,
  });

  final ResponseInterceptorHandler _delegate;
  final Response<dynamic> originalResponse;

  void _syncCacheMetadata(Response<dynamic> cachedCandidate) {
    if (cachedCandidate.extra.containsKey(CacheResponse.cacheKey)) {
      originalResponse.extra[CacheResponse.cacheKey] =
          cachedCandidate.extra[CacheResponse.cacheKey];
    }
    if (cachedCandidate.extra.containsKey(CacheResponse.fromNetwork)) {
      originalResponse.extra[CacheResponse.fromNetwork] =
          cachedCandidate.extra[CacheResponse.fromNetwork];
    }
  }

  @override
  bool get isCompleted => _delegate.isCompleted;

  @override
  void next(Response response) {
    _syncCacheMetadata(response);
    _delegate.next(originalResponse);
  }

  @override
  void resolve(Response response) {
    _syncCacheMetadata(response);
    _delegate.resolve(originalResponse);
  }

  @override
  void reject(
    DioException error, [
    bool callFollowingErrorInterceptor = false,
  ]) =>
      _delegate.reject(error, callFollowingErrorInterceptor);
}

class _CacheReplayResponseHandler extends ResponseInterceptorHandler {
  _CacheReplayResponseHandler(
    this._delegate, {
    required this.originalResponse,
  });

  final ResponseInterceptorHandler _delegate;
  final Response<dynamic> originalResponse;

  @override
  bool get isCompleted => _delegate.isCompleted;

  @override
  void next(Response response) {
    if (!identical(response, originalResponse)) {
      CookieSafeCacheInterceptor._markCacheReplayAndStripCookies(response);
    }
    _delegate.next(response);
  }

  @override
  void resolve(Response response) {
    if (!identical(response, originalResponse)) {
      CookieSafeCacheInterceptor._markCacheReplayAndStripCookies(response);
    }
    _delegate.resolve(response);
  }

  @override
  void reject(
    DioException error, [
    bool callFollowingErrorInterceptor = false,
  ]) =>
      _delegate.reject(error, callFollowingErrorInterceptor);
}

class _CacheReplayErrorHandler extends ErrorInterceptorHandler {
  _CacheReplayErrorHandler(this._delegate);

  final ErrorInterceptorHandler _delegate;

  @override
  bool get isCompleted => _delegate.isCompleted;

  @override
  void next(DioException error) => _delegate.next(error);

  @override
  void resolve(Response response) {
    CookieSafeCacheInterceptor._markCacheReplayAndStripCookies(response);
    _delegate.resolve(response);
  }

  @override
  void reject(DioException error) => _delegate.reject(error);
}
