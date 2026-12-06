import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart' as dio;

import '../contract/host.dart';
import '../contract/language_utils.dart';
import '../contract/models.dart';
import '../contract/settings.dart';
import '../contract/source.dart';
import 'cancel_token_impl.dart';

/// Built-in free cloud manga translator backed by Bilibili's public
/// `Index-Translate` OpenAI-compatible API (`https://index-translate.bilibili.com/v1`).
///
/// Privacy & protocol rules:
/// - Sends ONLY extracted OCR text strings (NEVER uploads image bytes or `image_url`).
/// - Uses the official `instTrans` prompt with a `[0]..[n]` numbered-line
///   protocol (`temperature: 0`, `chat_template_kwargs: {enable_thinking: false}`)
///   and sends `User-Agent: Index-Translate-Client/1.0` without an
///   `Authorization` header.
/// - On batch alignment/parsing mismatch, falls back to per-bubble translation;
///   NEVER falls back on cancellation, rate limits (429), timeouts, network
///   failures, or HTTP 412/500/502/503/504 errors.
class BiliIndexProvider implements TranslateProvider {
  BiliIndexProvider({String? model, Uri? endpoint, dio.Dio? httpClient})
    : config = TranslateSourceConfig(
        id: sourceId,
        kind: TranslateSourceKind.biliIndex,
        displayName: 'Bilibili Index',
        builtin: true,
        cost: TranslateCostTier.free,
        endpoint: endpoint ?? Uri.parse(defaultBaseUrl),
        model: normalizeModel(model),
      ),
      _http = httpClient ?? _defaultDio();

  static const String sourceId = 'bili';
  static const String defaultBaseUrl =
      'https://index-translate.bilibili.com/v1';
  static const String defaultModel = 'Index-Translate-9B';
  static const String largeModel = 'Index-Translate-35B-A3B';
  static const List<String> supportedModels = <String>[
    defaultModel,
    largeModel,
  ];
  static const String userAgent = 'Index-Translate-Client/1.0';
  static const String defaultPromptVersion = 'inst-line-v1';
  static const String defaultTestSample = '今日はいい天気ですね';

  static final RegExp _thinkBlockPattern = RegExp(
    r'<think\b[^>]*>[\s\S]*?</think>',
    caseSensitive: false,
  );
  static final RegExp _openThinkPattern = RegExp(
    r'<think\b[^>]*>',
    caseSensitive: false,
  );
  static final RegExp _closeThinkPattern = RegExp(
    r'</think>',
    caseSensitive: false,
  );
  static final RegExp _numberedLinePattern = RegExp(
    r'^\s*(?:\[(\d+)\]|【(\d+)】)\s*(.*)$',
  );
  static final RegExp _newlineCollapsePattern = RegExp(r'\s*[\r\n]+\s*');

  static const Map<String, String> _languageDisplayNames = <String, String>{
    'zh-Hans': '简体中文',
    'zh-Hant': '繁体中文',
    'ja': '日语',
    'en': '英语',
    'ko': '韩语',
    'ru': '俄语',
    'fr': '法语',
    'de': '德语',
    'es': '西班牙语',
    'pt': '葡萄牙语',
    'it': '意大利语',
    'th': '泰语',
    'vi': '越南语',
    'id': '印度尼西亚语',
    'ar': '阿拉伯语',
  };

  @override
  final TranslateSourceConfig config;

  final dio.Dio _http;

  /// Returns a provider configured for [model], reusing the same underlying
  /// HTTP client without transferring ownership.
  BiliIndexProvider withModel(String model) {
    final normalized = normalizeModel(model);
    if (config.model == normalized) {
      return this;
    }
    return BiliIndexProvider(
      model: normalized,
      endpoint: config.endpoint,
      httpClient: _http,
    );
  }

  /// Normalizes a model name against [supportedModels], falling back to
  /// [defaultModel].
  static String normalizeModel(String? model) {
    if (model != null && supportedModels.contains(model)) {
      return model;
    }
    return defaultModel;
  }

  /// Resolves a normalized or raw language tag to a Chinese language name used
  /// in the official `instTrans` prompt template.
  static String? languageDisplayName(String tag) {
    final normalized = normalizeTranslateLanguageTag(tag);
    if (normalized == null) {
      return null;
    }
    final direct = _languageDisplayNames[normalized];
    if (direct != null) {
      return direct;
    }
    final lower = normalized.toLowerCase();
    for (final entry in _languageDisplayNames.entries) {
      if (entry.key.toLowerCase() == lower) {
        return entry.value;
      }
    }
    return null;
  }

  @override
  ResultKey resultKeyFor(String to) {
    final modelPart = (config.model ?? defaultModel).replaceAll(':', '_');
    return '$sourceId:$modelPart:$defaultPromptVersion:$to';
  }

  @override
  Future<TranslateAvailability> availability({
    required String from,
    required String to,
  }) async => const TranslateAvailability(TranslateAvailabilityStatus.ready);

  @override
  Future<double?> estimateCostCny(TranslatePageRequest req) async => 0.0;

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
    final endpoint = config.endpoint ?? Uri.parse(defaultBaseUrl);
    final url = _chatCompletionsUri(endpoint);

    // Short-circuit pages where every bubble is whitespace.
    if (req.segments.every((s) => s.text.trim().isEmpty)) {
      for (final seg in req.segments) {
        yield TranslateChunk(seg.bubbleId, '');
      }
      return;
    }

    final timeouts = resolveTimeouts(req.requestTimeoutSeconds);

    // 1. Single-bubble fast path (no numbered-line overhead needed).
    if (req.segments.length == 1) {
      final seg = req.segments.first;
      final translated = await _translateSingleBubble(
        url: url,
        req: req,
        segment: seg,
        timeouts: timeouts,
        cancel: cancel,
      );
      yield TranslateChunk(seg.bubbleId, translated);
      return;
    }

    // 2. Multi-bubble batch path using strict `[0]..[n-1]` numbered lines.
    final batchPrompt = buildBatchPrompt(
      segments: req.segments,
      from: req.from,
      to: req.to,
      context: req.context,
    );
    try {
      final raw = await _postPrompt(
        url: url,
        req: req,
        prompt: batchPrompt,
        timeouts: timeouts,
        cancel: cancel,
      );
      final parsed = parseNumberedLines(raw, req.segments);
      if (parsed != null) {
        for (var i = 0; i < req.segments.length; i++) {
          if (cancel?.isCancelled == true) {
            throw const TranslateCancelled();
          }
          yield TranslateChunk(req.segments[i].bubbleId, parsed[i]);
        }
        return;
      }
    } on _BatchContentFormatException {
      // Response was HTTP 200 but malformed/unparseable; fall back to
      // per-bubble requests below.
    } on TranslateFailure {
      // Never fall back on cancellation, rate limits (429), timeouts,
      // network errors, or HTTP 412/500/502/503/504 errors.
      rethrow;
    }

    // 3. Per-bubble fallback when batch alignment/parsing failed.
    for (final seg in req.segments) {
      if (cancel?.isCancelled == true) {
        throw const TranslateCancelled();
      }
      if (seg.text.trim().isEmpty) {
        yield TranslateChunk(seg.bubbleId, '');
        continue;
      }
      final translated = await _translateSingleBubble(
        url: url,
        req: req,
        segment: seg,
        timeouts: timeouts,
        cancel: cancel,
      );
      yield TranslateChunk(seg.bubbleId, translated);
    }
  }

  /// Runs a lightweight single-sentence connectivity probe for settings UI.
  Future<SourceTestResult> testConnection({
    String sample = defaultTestSample,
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
        segments: <SourceSegment>[
          SourceSegment('sample', sample, BubbleKind.dialogue),
        ],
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

  Future<String> _translateSingleBubble({
    required Uri url,
    required TranslatePageRequest req,
    required SourceSegment segment,
    required ({Duration receiveTimeout, Duration sendTimeout}) timeouts,
    required CancelToken? cancel,
  }) async {
    if (segment.text.trim().isEmpty) {
      return '';
    }
    final prompt = buildSinglePrompt(
      text: normalizeBubbleTextForBatch(segment.text),
      from: req.from,
      to: req.to,
      context: req.context,
    );
    try {
      final raw = await _postPrompt(
        url: url,
        req: req,
        prompt: prompt,
        timeouts: timeouts,
        cancel: cancel,
      );
      final cleaned = cleanSingleTranslation(raw);
      if (cleaned.isEmpty) {
        throw const SourceUnavailable(
          'Bilibili Index returned empty translation',
        );
      }
      return cleaned;
    } on _BatchContentFormatException catch (e) {
      throw SourceUnavailable(e.message);
    }
  }

  Future<String> _postPrompt({
    required Uri url,
    required TranslatePageRequest req,
    required String prompt,
    required ({Duration receiveTimeout, Duration sendTimeout}) timeouts,
    required CancelToken? cancel,
  }) async {
    if (cancel?.isCancelled == true) {
      throw const TranslateCancelled();
    }

    final dioCancel = dio.CancelToken();
    void Function()? detachCancel;
    if (cancel != null) {
      void triggerCancel() {
        if (!dioCancel.isCancelled) {
          dioCancel.cancel('TranslateCancelled');
        }
      }

      if (cancel is SimpleCancelToken) {
        cancel.addListener(triggerCancel);
        detachCancel = () => cancel.removeListener(triggerCancel);
      } else {
        final timer = Timer.periodic(const Duration(milliseconds: 50), (t) {
          if (cancel.isCancelled) {
            triggerCancel();
            t.cancel();
          }
        });
        detachCancel = timer.cancel;
      }
    }

    try {
      if (cancel?.isCancelled == true) {
        throw const TranslateCancelled();
      }
      if (req.shouldDispatch?.call() == false) {
        throw const TranslateCancelled();
      }
      req.onRequestDispatched?.call();

      if (dioCancel.isCancelled) {
        throw const TranslateCancelled();
      }

      // Compose an isolated RequestOptions copy (matching DioMixin.postUri)
      // and strip any inherited Authorization header (case-insensitively)
      // without mutating shared `_http.options.headers`.
      final requestOptions =
          dio.Options(
            method: 'POST',
            receiveTimeout: timeouts.receiveTimeout,
            sendTimeout: timeouts.sendTimeout,
            responseType: dio.ResponseType.plain,
            headers: const <String, String>{
              'User-Agent': userAgent,
              'Content-Type': 'application/json',
            },
          ).compose(
            _http.options,
            url.toString(),
            data: <String, Object?>{
              'model': config.model ?? defaultModel,
              'temperature': 0,
              'max_tokens': 2048,
              'chat_template_kwargs': const <String, Object?>{
                'enable_thinking': false,
              },
              'messages': <Map<String, String>>[
                <String, String>{'role': 'user', 'content': prompt},
              ],
            },
            cancelToken: dioCancel,
            sourceStackTrace: StackTrace.current,
          );
      requestOptions.headers.removeWhere(
        (key, _) => key.toLowerCase() == 'authorization',
      );

      // Use `fetch<dynamic>` so dio 5.9.0 preserves `ResponseType.plain`
      // (non-dynamic/non-String type args overwrite `responseType` to `json`).
      final response = await _http.fetch<dynamic>(requestOptions);

      if (cancel?.isCancelled == true) {
        throw const TranslateCancelled();
      }

      final status = response.statusCode;
      if (status != null && (status < 200 || status >= 300)) {
        throw _mapHttpStatus(status, headers: response.headers);
      }

      return _extractContent(response.data);
    } on dio.DioException catch (e) {
      throw _mapDioError(e, requestTimeoutSeconds: req.requestTimeoutSeconds);
    } on TranslateFailure {
      rethrow;
    } on _BatchContentFormatException {
      rethrow;
    } catch (e) {
      throw SourceUnavailable(e.toString());
    } finally {
      detachCancel?.call();
    }
  }

  /// Normalizes embedded newlines in a bubble to single spaces so `[i]` line
  /// numbering stays intact.
  static String normalizeBubbleTextForBatch(String text) =>
      text.replaceAll(_newlineCollapsePattern, ' ').trim();

  /// Builds the official `instTrans` prompt for multi-bubble `[0]..[n-1]`
  /// numbered-line batch translation.
  static String buildBatchPrompt({
    required List<SourceSegment> segments,
    required String from,
    required String to,
    List<String> context = const <String>[],
  }) {
    final fromName = languageDisplayName(from) ?? '';
    final toName = languageDisplayName(to) ?? to;
    final lines = <String>[
      for (var i = 0; i < segments.length; i++)
        '[$i] ${normalizeBubbleTextForBatch(segments[i].text)}',
    ];
    final buf = StringBuffer()
      ..writeln('请将以下$fromName漫画台词翻译成$toName，并且严格遵循所有约束要求。')
      ..writeln('【源文】')
      ..writeln(lines.join('\n'))
      ..writeln('【约束要求】')
      ..writeln(
        '1. 【硬性要求】必须严格保留每行开头的 [0]、[1]、... 编号前缀，输出行数与编号必须与源文一一对应，不得合并、拆分、遗漏或新增编号。',
      )
      ..writeln('2. 【硬性要求】不要输出任何解释、注释、思考过程或 Markdown 代码块，仅输出译文。')
      ..writeln('3. 【注意】译文应符合漫画对话口语风格，自然简洁。');
    if (context.isNotEmpty) {
      final ctxSnippet = context
          .take(4)
          .map(normalizeBubbleTextForBatch)
          .where((s) => s.isNotEmpty)
          .join(' | ');
      if (ctxSnippet.isNotEmpty) {
        buf.writeln('4. 【注意】前页剧情参考（无需翻译）：$ctxSnippet');
      }
    }
    buf.write('只输出译文，不要有任何额外说明。');
    return buf.toString();
  }

  /// Builds the official `instTrans` prompt for single-bubble translation.
  static String buildSinglePrompt({
    required String text,
    required String from,
    required String to,
    List<String> context = const <String>[],
  }) {
    final fromName = languageDisplayName(from) ?? '';
    final toName = languageDisplayName(to) ?? to;
    final buf = StringBuffer()
      ..writeln('请将以下$fromName漫画台词翻译成$toName，并且严格遵循所有约束要求。')
      ..writeln('【源文】')
      ..writeln(text)
      ..writeln('【约束要求】')
      ..writeln('1. 【硬性要求】不要输出任何解释、注释、思考过程或 Markdown 代码块，仅输出译文。')
      ..writeln('2. 【注意】译文应符合漫画对话口语风格，自然简洁。');
    if (context.isNotEmpty) {
      final ctxSnippet = context
          .take(4)
          .map(normalizeBubbleTextForBatch)
          .where((s) => s.isNotEmpty)
          .join(' | ');
      if (ctxSnippet.isNotEmpty) {
        buf.writeln('3. 【注意】前页剧情参考（无需翻译）：$ctxSnippet');
      }
    }
    buf.write('只输出译文，不要有任何额外说明。');
    return buf.toString();
  }

  /// Defensively strips `<think>...</think>` blocks (including unclosed
  /// `<think>` tails or stray leading `</think>`) and outer Markdown fences.
  static String stripThinkingAndFences(String raw) {
    var text = raw.replaceAll(_thinkBlockPattern, '');

    final openMatch = _openThinkPattern.firstMatch(text);
    if (openMatch != null) {
      text = text.substring(0, openMatch.start);
    }

    final closeMatches = _closeThinkPattern.allMatches(text).toList();
    if (closeMatches.isNotEmpty) {
      text = text.substring(closeMatches.last.end);
    }

    text = text.trim();
    if (text.startsWith('```')) {
      final firstNewline = text.indexOf('\n');
      final lastFence = text.lastIndexOf('```');
      if (firstNewline > 0 && lastFence > firstNewline) {
        text = text.substring(firstNewline + 1, lastFence).trim();
      } else if (firstNewline > 0) {
        text = text.substring(firstNewline + 1).trim();
      }
    }
    return text.trim();
  }

  /// Strictly parses numbered `[0] ...`..`[n-1] ...` (or fullwidth `【i】`)
  /// translation lines. Returns `null` on duplicate, out-of-range, missing,
  /// unnumbered non-empty lines, or empty translations for non-empty sources.
  static List<String>? parseNumberedLines(
    String raw,
    List<SourceSegment> segments,
  ) {
    final cleaned = stripThinkingAndFences(raw);
    if (cleaned.isEmpty) {
      return null;
    }

    final byIndex = <int, String>{};
    for (final line in cleaned.split(RegExp(r'\r?\n'))) {
      if (line.trim().isEmpty) {
        continue;
      }
      final match = _numberedLinePattern.firstMatch(line);
      if (match == null) {
        return null;
      }
      final idxStr = match.group(1) ?? match.group(2);
      final idx = idxStr == null ? null : int.tryParse(idxStr);
      if (idx == null || idx < 0 || idx >= segments.length) {
        return null;
      }
      if (byIndex.containsKey(idx)) {
        return null;
      }
      final translated = (match.group(3) ?? '').trim();
      if (segments[idx].text.trim().isNotEmpty && translated.isEmpty) {
        return null;
      }
      byIndex[idx] = translated;
    }

    if (byIndex.length != segments.length) {
      return null;
    }
    return List<String>.generate(segments.length, (i) => byIndex[i]!);
  }

  /// Cleans a single-bubble translation response, stripping any thinking tags
  /// and outer Markdown fences while preserving literal leading text such as
  /// `[0]` or `【0】`.
  static String cleanSingleTranslation(String raw) =>
      stripThinkingAndFences(raw);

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

  static String _extractContent(Object? data) {
    Object? decoded = data;
    if (decoded is String) {
      try {
        decoded = jsonDecode(decoded);
      } on FormatException catch (e) {
        throw _BatchContentFormatException(
          'Malformed JSON in Bilibili Index response: ${e.message}',
        );
      }
    }
    if (decoded is! Map<Object?, Object?>) {
      throw const _BatchContentFormatException(
        'Unexpected Bilibili Index response body',
      );
    }
    final choices = decoded['choices'];
    if (choices is! List<Object?> || choices.isEmpty) {
      throw const _BatchContentFormatException(
        'Empty choices in Bilibili Index response',
      );
    }
    final first = choices.first;
    if (first is! Map<Object?, Object?>) {
      throw const _BatchContentFormatException(
        'Malformed Bilibili Index choice',
      );
    }
    final message = first['message'];
    if (message is! Map<Object?, Object?>) {
      throw const _BatchContentFormatException(
        'Missing message in Bilibili Index choice',
      );
    }
    final content = message['content'];
    if (content is! String || content.trim().isEmpty) {
      throw const _BatchContentFormatException(
        'Empty message content in Bilibili Index response',
      );
    }
    return content;
  }

  static TranslateFailure _mapHttpStatus(
    int status, {
    dio.Headers? headers,
    String? statusMessage,
  }) {
    if (status == 429) {
      final retryHeader = headers?.value('retry-after');
      final secs = int.tryParse(retryHeader ?? '');
      return RateLimited(
        retryAfter: secs == null
            ? const Duration(seconds: 30)
            : Duration(seconds: secs),
        reason: 'HTTP 429 Too Many Requests',
      );
    }
    final suffix = (statusMessage != null && statusMessage.isNotEmpty)
        ? ' $statusMessage'
        : '';
    return SourceUnavailable('HTTP $status$suffix');
  }

  static TranslateFailure _mapDioError(
    dio.DioException e, {
    int? requestTimeoutSeconds,
  }) {
    if (e.type == dio.DioExceptionType.cancel) {
      return const TranslateCancelled();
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
    final status = e.response?.statusCode;
    if (status != null) {
      return _mapHttpStatus(
        status,
        headers: e.response?.headers,
        statusMessage: e.response?.statusMessage,
      );
    }
    if (e.type == dio.DioExceptionType.connectionError) {
      return NetworkFailed(e.message);
    }
    return NetworkFailed(e.message ?? e.type.name);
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

class _BatchContentFormatException implements Exception {
  const _BatchContentFormatException(this.message);

  final String message;
}
