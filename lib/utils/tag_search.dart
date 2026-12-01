import 'package:eros_fe/const/const.dart';

final RegExp _unescapedQuote = RegExp(r'(?<!\\)"');
final RegExp _multiWhitespace = RegExp(r'\s+');
final RegExp _singleNamespacedQuery = RegExp(
  r'^([a-zA-Z]+)\s*:\s*(?:"((?:\\.|[^"\\])+)"|(\S+))$',
);

/// Parsed representation of a single-clause namespaced tag search query
/// (for example `artist:"ririy$"` or `g:"circle$"`).
class ParsedTagSearch {
  const ParsedTagSearch({
    required this.namespace,
    required this.rawTag,
    required this.fallbackKeyword,
  });

  /// Canonical EH namespace (`artist`, `group`, `cosplayer`, etc.).
  final String namespace;

  /// Unquoted tag value without a trailing `$` exact-match anchor.
  final String rawTag;

  /// Cleaned plain keyword suitable for fallback search when the tag yields
  /// zero results.
  final String fallbackKeyword;
}

String _escapeInnerQuotes(String value) {
  return value.replaceAll(_unescapedQuote, r'\"');
}

String _stripOuterQuotes(String raw) {
  var value = raw.trim();
  while (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
    value = value.substring(1, value.length - 1).trim();
  }
  return value;
}

String formatSimpleSearch(String simpleSearch) {
  final separator = simpleSearch.indexOf(':');
  if (separator < 0 ||
      !EHConst.translateTagType.containsKey(
        simpleSearch.substring(0, separator).trim(),
      )) {
    return simpleSearch;
  }

  final namespace = simpleSearch.substring(0, separator).trim();
  var name = _stripOuterQuotes(simpleSearch.substring(separator + 1));
  if (name.isEmpty) {
    return simpleSearch;
  }
  final hasExactAnchor = name.endsWith(r'$');
  if (hasExactAnchor && namespace != 'uploader') {
    name = name.substring(0, name.length - 1).trim();
    if (name.isEmpty) {
      return simpleSearch;
    }
  }
  name = _escapeInnerQuotes(name);
  final end = namespace == 'uploader' ? '' : r'$';
  return '$namespace:"$name$end"';
}

/// Formats a plain keyword search without tag namespace or `$` anchor.
///
/// Strips stray quotes and trailing `$`, collapses whitespace, and wraps in
/// quotes only when spaces or colons would alter E-Hentai query tokenization.
String formatKeywordSearch(String rawKeyword) {
  var cleaned = _stripOuterQuotes(rawKeyword)
      .replaceAll(r'\"', ' ')
      .replaceAll('"', ' ')
      .replaceAll(_multiWhitespace, ' ')
      .trim();
  while (cleaned.endsWith(r'$')) {
    cleaned = cleaned.substring(0, cleaned.length - 1).trim();
  }
  if (cleaned.isEmpty) {
    return '';
  }
  if (cleaned.contains(' ') || cleaned.contains(':')) {
    return '"$cleaned"';
  }
  return cleaned;
}

/// Returns a [ParsedTagSearch] when [query] is a single tag-namespace search
/// (excluding `uploader`), or `null` for multi-term / plain / uploader queries.
ParsedTagSearch? parseNamespacedTagSearch(String query) {
  final trimmed = query.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  final match = _singleNamespacedQuery.firstMatch(trimmed);
  if (match == null) {
    return null;
  }
  var namespace = match.group(1)!.toLowerCase();
  if (!EHConst.translateTagType.containsKey(namespace)) {
    namespace = EHConst.prefixToNameSpaceMap[namespace] ?? '';
  }
  if (namespace.isEmpty ||
      namespace == 'uploader' ||
      !EHConst.translateTagType.containsKey(namespace)) {
    return null;
  }

  var rawTag = (match.group(2) ?? match.group(3) ?? '').trim();
  rawTag = rawTag.replaceAll(r'\"', '"');
  if (rawTag.endsWith(r'$')) {
    rawTag = rawTag.substring(0, rawTag.length - 1).trim();
  }
  if (rawTag.isEmpty) {
    return null;
  }

  // Strip enclosing parentheses like "(x2rd)" or "（作者）" for the keyword fallback.
  var fallback = rawTag;
  while (fallback.length >= 2 &&
      ((fallback.startsWith('(') && fallback.endsWith(')')) ||
          (fallback.startsWith('（') && fallback.endsWith('）')))) {
    fallback = fallback.substring(1, fallback.length - 1).trim();
  }
  fallback = fallback
      .replaceAll('"', ' ')
      .replaceAll(_multiWhitespace, ' ')
      .trim();
  if (fallback.isEmpty) {
    return null;
  }

  return ParsedTagSearch(
    namespace: namespace,
    rawTag: rawTag,
    fallbackKeyword: fallback,
  );
}
