import 'package:google_translator/translator.dart';

import '../contract/models.dart';
import '../contract/source.dart';

/// Text-only adapter function for Google Translate (injectable for unit tests).
typedef GoogleTranslateFn = Future<String> Function(
  String text, {
  required String from,
  required String to,
});

/// Built-in free online provider reusing `google_translator`.
///
/// Privacy rule: ONLY OCR text strings are sent; image bytes are never uploaded.
class GoogleProvider implements TranslateProvider {
  GoogleProvider({GoogleTranslateFn? translateFn})
    : _translateFn = translateFn ?? _defaultGoogleTranslate;

  static const TranslateSourceConfig defaultConfig = TranslateSourceConfig(
    id: 'google',
    kind: TranslateSourceKind.google,
    displayName: 'Google',
    builtin: true,
    cost: TranslateCostTier.free,
  );

  static const String _batchDelimiter = '\n<<<EROS_SEG>>>\n';

  final GoogleTranslateFn _translateFn;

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

    final fromCode = _mapGoogleCode(req.from, allowAuto: true);
    final toCode = _mapGoogleCode(req.to, allowAuto: false);

    // Attempt single batched request first to reduce rate-limit exposure.
    if (req.segments.length > 1) {
      final joined = req.segments.map((s) => s.text).join(_batchDelimiter);
      try {
        final raw = await _translateFn(joined, from: fromCode, to: toCode);
        if (cancel?.isCancelled == true) {
          throw const TranslateCancelled();
        }
        final parts = raw.split(RegExp(r'\s*<<<\s*EROS_SEG\s*>>>\s*'));
        if (parts.length == req.segments.length) {
          for (var i = 0; i < req.segments.length; i++) {
            yield TranslateChunk(req.segments[i].bubbleId, parts[i].trim());
          }
          return;
        }
      } catch (e) {
        throw _mapFailure(e);
      }
    }

    // Fallback: translate segment-by-segment streaming each bubble immediately.
    for (final segment in req.segments) {
      if (cancel?.isCancelled == true) {
        throw const TranslateCancelled();
      }
      try {
        final text = await _translateFn(
          segment.text,
          from: fromCode,
          to: toCode,
        );
        if (cancel?.isCancelled == true) {
          throw const TranslateCancelled();
        }
        yield TranslateChunk(segment.bubbleId, text.trim());
      } catch (e) {
        throw _mapFailure(e);
      }
    }
  }

  @override
  Future<double?> estimateCostCny(TranslatePageRequest req) async => 0.0;

  static Future<String> _defaultGoogleTranslate(
    String text, {
    required String from,
    required String to,
  }) async {
    final translator = GoogleTranslator();
    final res = await translator.translate(text, from: from, to: to);
    return res.text;
  }

  static String _mapGoogleCode(String tag, {required bool allowAuto}) {
    final lower = tag.trim().toLowerCase();
    if (lower.isEmpty || lower == 'auto' || lower == 'und') {
      return allowAuto ? 'auto' : 'zh-cn';
    }
    if (lower == 'zh-hans' || lower == 'zh-cn' || lower == 'zh') {
      return 'zh-cn';
    }
    if (lower == 'zh-hant' || lower == 'zh-tw' || lower == 'zh-hk') {
      return 'zh-tw';
    }
    if (lower.startsWith('ja') || lower == 'jp') {
      return 'ja';
    }
    if (lower.startsWith('en')) {
      return 'en';
    }
    if (lower.startsWith('ko')) {
      return 'ko';
    }
    return lower;
  }

  static TranslateFailure _mapFailure(Object error) {
    if (error is TranslateFailure) {
      return error;
    }
    final msg = error.toString().toLowerCase();
    if (msg.contains('429') ||
        msg.contains('too many requests') ||
        msg.contains('rate limit') ||
        msg.contains('quota')) {
      return const RateLimited(retryAfter: Duration(seconds: 30));
    }
    return const NetworkFailed();
  }
}
