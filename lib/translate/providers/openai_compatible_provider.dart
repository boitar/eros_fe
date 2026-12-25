import 'dart:convert';
import 'dart:io' show InternetAddress, InternetAddressType;
import 'dart:math' as math;

import 'package:dio/dio.dart' as dio;

import '../contract/host.dart';
import '../contract/language_utils.dart';
import '../contract/models.dart';
import '../contract/settings.dart';
import '../contract/source.dart';
import '../store/secret_store.dart';

/// Paid OpenAI-compatible chat completions translator reusing `dio`.
///
/// Privacy & security rules:
/// - Sends ONLY extracted OCR text (never image bytes unless a user explicitly
///   enables cloud multimodal OCR separately).
/// - Reads API key lazily from [SecretStore] via `config.secretRef` and never
///   exposes the key in errors, exceptions, or persisted settings.
class OpenAiCompatibleProvider implements TranslateProvider {
  OpenAiCompatibleProvider({
    required this.config,
    required this.secretStore,
    dio.Dio? httpClient,
    this.ephemeralApiKey,
  }) : _http = httpClient ?? _defaultDio();

  static const String defaultPromptVersion = 'manga-v1';

  @override
  final TranslateSourceConfig config;

  final SecretStore secretStore;
  final dio.Dio _http;
  final String? ephemeralApiKey;

  @override
  ResultKey resultKeyFor(String to) {
    final modelPart = (config.model ?? 'default').replaceAll(':', '_');
    final promptPart = config.promptVersion ?? defaultPromptVersion;
    return '${config.id}:$modelPart:$promptPart:$to';
  }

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

  /// Returns `true` when [uri] targets a strictly verified local loopback or
  /// private LAN / link-local / CGNAT (Tailscale) HTTP(S) endpoint where an
  /// API key may be omitted (e.g. local Ollama / LM Studio / vLLM).
  ///
  /// Strictly avoids loose substring checks so spoofed public hostnames such
  /// as `localhost.evil.com` or `192.168.1.1.evil.com` always return `false`.
  static bool isLocalOrLanEndpoint(Uri? uri) {
    if (uri == null) {
      return false;
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      return false;
    }
    var host = uri.host.trim().toLowerCase();
    if (host.isEmpty) {
      return false;
    }
    if (host.startsWith('[') && host.endsWith(']')) {
      host = host.substring(1, host.length - 1);
    }
    if (host.isEmpty) {
      return false;
    }

    // Evaluate IP literals (including IPv6 with optional zone id) BEFORE any
    // DNS `.local` / `.localhost` suffix check so scoped public IPv6 literals
    // such as `[2001:4860:4860::8888%25eth0.local]` never match DNS suffixes.
    final zoneIdx = host.indexOf('%');
    if (zoneIdx >= 0) {
      if (zoneIdx == 0) {
        return false;
      }
      final ipCandidate = host.substring(0, zoneIdx);
      final zone = host.substring(zoneIdx + 1);
      if (zone.isEmpty) {
        return false;
      }
      final addr = InternetAddress.tryParse(ipCandidate);
      if (addr == null || addr.type != InternetAddressType.IPv6) {
        return false;
      }
      return _isLocalOrLanIpv6(addr);
    }

    if (host.contains(':')) {
      final addr = InternetAddress.tryParse(host);
      if (addr == null || addr.type != InternetAddressType.IPv6) {
        return false;
      }
      return _isLocalOrLanIpv6(addr);
    }

    var normalizedHost = host;
    while (normalizedHost.endsWith('.')) {
      normalizedHost = normalizedHost.substring(0, normalizedHost.length - 1);
    }
    if (normalizedHost.isEmpty) {
      return false;
    }

    final ipv4 = InternetAddress.tryParse(normalizedHost);
    if (ipv4 != null) {
      return ipv4.type == InternetAddressType.IPv4 &&
          _isLocalOrLanIpv4(ipv4.rawAddress);
    }

    final labels = normalizedHost.split('.');
    if (labels.any((label) => label.isEmpty)) {
      return false;
    }

    if (normalizedHost == 'localhost' ||
        normalizedHost.endsWith('.localhost') ||
        normalizedHost.endsWith('.local')) {
      return true;
    }

    return false;
  }

  static bool _isLocalOrLanIpv4(List<int> bytes) {
    if (bytes.length != 4) {
      return false;
    }
    final b0 = bytes[0];
    final b1 = bytes[1];
    // 127.0.0.0/8 (loopback)
    if (b0 == 127) {
      return true;
    }
    // 10.0.0.0/8 (RFC 1918)
    if (b0 == 10) {
      return true;
    }
    // 172.16.0.0/12 (RFC 1918)
    if (b0 == 172 && b1 >= 16 && b1 <= 31) {
      return true;
    }
    // 192.168.0.0/16 (RFC 1918)
    if (b0 == 192 && b1 == 168) {
      return true;
    }
    // 169.254.0.0/16 (IPv4 link-local)
    if (b0 == 169 && b1 == 254) {
      return true;
    }
    // 100.64.0.0/10 (RFC 6598 CGNAT / Tailscale)
    if (b0 == 100 && b1 >= 64 && b1 <= 127) {
      return true;
    }
    return false;
  }

  static bool _isLocalOrLanIpv6(InternetAddress addr) {
    if (addr.isLoopback) {
      return true;
    }
    final bytes = addr.rawAddress;
    if (bytes.length != 16) {
      return false;
    }
    // fc00::/7 (Unique Local Address)
    if ((bytes[0] & 0xfe) == 0xfc) {
      return true;
    }
    // fe80::/10 (Link-Local)
    if (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80) {
      return true;
    }
    // IPv4-mapped IPv6 ::ffff:a.b.c.d
    var isIpv4Mapped = bytes[10] == 0xff && bytes[11] == 0xff;
    if (isIpv4Mapped) {
      for (var i = 0; i < 10; i++) {
        if (bytes[i] != 0) {
          isIpv4Mapped = false;
          break;
        }
      }
    }
    if (isIpv4Mapped) {
      return _isLocalOrLanIpv4(bytes.sublist(12, 16));
    }
    return false;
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
      if (isLocalOrLanEndpoint(config.endpoint)) {
        return const TranslateAvailability(TranslateAvailabilityStatus.ready);
      }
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
    final inputChars = req.segments.fold<int>(
      0,
      (sum, seg) => sum + seg.text.length,
    );
    final contextChars = req.context.fold<int>(0, (sum, c) => sum + c.length);
    // Conservative token estimate: prompt (~140 tokens) + input + output (~1.3x).
    final estimatedTokens =
        140.0 + ((inputChars + contextChars) / 1.5) + (inputChars / 1.2);
    return (estimatedTokens / 1000.0) * pricePer1k;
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
      throw const SourceUnavailable('Missing OpenAI-compatible endpoint');
    }
    final apiKey = await _resolveApiKey();
    final hasApiKey = apiKey != null && apiKey.isNotEmpty;
    if (!hasApiKey && !isLocalOrLanEndpoint(endpoint)) {
      throw const AuthFailed();
    }
    final secretsToRedact = hasApiKey ? <String>[apiKey] : const <String>[];

    final url = _chatCompletionsUri(endpoint);
    final payloadMap = <String, String>{
      for (final seg in req.segments) seg.bubbleId: seg.text,
    };
    final systemPrompt = _buildSystemPrompt(
      from: req.from,
      to: req.to,
      context: req.context,
    );

    final timeouts = resolveTimeouts(req.requestTimeoutSeconds);
    final dioCancel = dio.CancelToken();
    try {
      if (req.shouldDispatch?.call() == false) {
        throw const TranslateCancelled();
      }
      req.onRequestDispatched?.call();
      final requestOptions =
          dio.Options(
            method: 'POST',
            receiveTimeout: timeouts.receiveTimeout,
            sendTimeout: timeouts.sendTimeout,
            headers: <String, String>{
              if (hasApiKey) 'Authorization': 'Bearer $apiKey',
              'Content-Type': 'application/json',
            },
          ).compose(
            _http.options,
            url.toString(),
            data: <String, Object?>{
              'model': config.model ?? 'gpt-4o-mini',
              'temperature': 0.2,
              'messages': [
                {'role': 'system', 'content': systemPrompt},
                {'role': 'user', 'content': jsonEncode(payloadMap)},
              ],
            },
            cancelToken: dioCancel,
            sourceStackTrace: StackTrace.current,
          );
      if (!hasApiKey) {
        requestOptions.headers.removeWhere(
          (key, _) => key.toLowerCase() == 'authorization',
        );
      }
      final response = await _http.fetch<Object?>(requestOptions);

      if (cancel?.isCancelled == true) {
        throw const TranslateCancelled();
      }

      final content = _extractContent(response.data);
      final parsed = _parseTranslationJson(content, req.segments);
      for (final seg in req.segments) {
        if (cancel?.isCancelled == true) {
          throw const TranslateCancelled();
        }
        final translated = parsed[seg.bubbleId];
        if (translated != null) {
          yield TranslateChunk(seg.bubbleId, translated.trim());
        }
      }
    } on dio.DioException catch (e) {
      throw _mapDioError(
        e,
        secretsToRedact: secretsToRedact,
        requestTimeoutSeconds: req.requestTimeoutSeconds,
      );
    } on TranslateFailure {
      rethrow;
    } catch (e) {
      throw SourceUnavailable(redactSecrets(e.toString(), secretsToRedact));
    }
  }

  /// Runs a lightweight single-sentence connectivity & auth probe.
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
        failure: const SourceUnavailable('Connection test failed'),
      );
    }
  }

  static Uri _chatCompletionsUri(Uri base) {
    final path = base.path;
    if (path.endsWith('/chat/completions')) {
      return base;
    }
    final normalized = path.endsWith('/')
        ? '${path}chat/completions'
        : path.endsWith('/v1')
        ? '$path/chat/completions'
        : '$path/v1/chat/completions';
    return base.replace(path: normalized);
  }

  static const Map<String, String> _promptLanguageNames = <String, String>{
    'zh-Hans': 'Simplified Chinese',
    'zh-Hant': 'Traditional Chinese',
    'en': 'English',
    'ja': 'Japanese',
    'ko': 'Korean',
    'ru': 'Russian',
    'fr': 'French',
    'de': 'German',
    'es': 'Spanish',
    'pt': 'Portuguese',
    'it': 'Italian',
    'th': 'Thai',
    'vi': 'Vietnamese',
    'id': 'Indonesian',
    'ar': 'Arabic',
  };

  /// Formats a language tag into an unambiguous human-readable label for LLM
  /// prompts (e.g. `ko` -> `Korean (ko)`), never defaulting unknown codes to
  /// Chinese or English.
  static String describeLanguageForPrompt(String tag) {
    final normalized = normalizeTranslateLanguageTag(tag);
    if (normalized != null) {
      final name = _promptLanguageNames[normalized];
      if (name != null) {
        return '$name ($normalized)';
      }
      return normalized;
    }
    final trimmed = tag.trim();
    return trimmed.isEmpty ? tag : trimmed;
  }

  static String buildSystemPrompt({
    required String from,
    required String to,
    required List<String> context,
  }) {
    final fromLabel = describeLanguageForPrompt(from);
    final toLabel = describeLanguageForPrompt(to);
    final buffer = StringBuffer()
      ..write('You are a manga translator. Translate each JSON string value ')
      ..write('from $fromLabel to $toLabel concisely for speech bubbles. ')
      ..write('Return ONLY a valid JSON object mapping the exact same keys ')
      ..write('to their translated strings.');
    if (context.isNotEmpty) {
      buffer
        ..write(' Previous page context: ')
        ..write(context.take(6).join(' | '));
    }
    return buffer.toString();
  }

  static String _buildSystemPrompt({
    required String from,
    required String to,
    required List<String> context,
  }) => buildSystemPrompt(from: from, to: to, context: context);

  static String _extractContent(Object? data) {
    if (data is! Map<Object?, Object?>) {
      throw const SourceUnavailable('Unexpected OpenAI response body');
    }
    final choices = data['choices'];
    if (choices is! List<Object?> || choices.isEmpty) {
      throw const SourceUnavailable('Empty choices in OpenAI response');
    }
    final first = choices.first;
    if (first is! Map<Object?, Object?>) {
      throw const SourceUnavailable('Malformed OpenAI choice');
    }
    final message = first['message'];
    if (message is! Map<Object?, Object?>) {
      throw const SourceUnavailable('Missing message in OpenAI choice');
    }
    final content = message['content'];
    if (content is! String || content.trim().isEmpty) {
      throw const SourceUnavailable('Empty message content in OpenAI response');
    }
    return content.trim();
  }

  static Map<String, String> _parseTranslationJson(
    String raw,
    List<SourceSegment> segments,
  ) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('```')) {
      final firstNewline = cleaned.indexOf('\n');
      final lastFence = cleaned.lastIndexOf('```');
      if (firstNewline > 0 && lastFence > firstNewline) {
        cleaned = cleaned.substring(firstNewline + 1, lastFence).trim();
      }
    }
    try {
      final decoded = jsonDecode(cleaned);
      if (decoded is Map<Object?, Object?>) {
        return {
          for (final entry in decoded.entries)
            if (entry.key is String && entry.value != null)
              entry.key! as String: entry.value.toString(),
        };
      }
    } catch (_) {}

    // Single-segment fallback if model returned plain translated text.
    if (segments.length == 1) {
      return {segments.first.bubbleId: cleaned};
    }
    throw const SourceUnavailable('Could not parse JSON translations');
  }

  /// Resolves per-request `dio.Options` timeouts from [requestTimeoutSeconds].
  /// In dio 5.9.0, `Duration.zero` disables receive/send timeouts while
  /// overriding any non-zero `BaseOptions` timeout during `Options.compose`.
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
    required List<String> secretsToRedact,
    int? requestTimeoutSeconds,
  }) {
    if (e.type == dio.DioExceptionType.cancel) {
      return const TranslateCancelled();
    }
    final status = e.response?.statusCode;
    if (status == 401 || status == 403) {
      return const AuthFailed();
    }
    if (status == 429) {
      final retryHeader = e.response?.headers.value('retry-after');
      final secs = int.tryParse(retryHeader ?? '');
      return RateLimited(
        retryAfter: secs == null ? null : Duration(seconds: secs),
      );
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
    final sanitized = redactSecrets(
      e.message ?? 'HTTP ${status ?? 'error'}',
      secretsToRedact,
    );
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
