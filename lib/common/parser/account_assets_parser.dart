import 'package:eros_fe/common/parser/user_profile_parser.dart';
import 'package:flutter/foundation.dart';
import 'package:html/parser.dart' show parse;

/// Parsed GP and Credits balances from `https://e-hentai.org/exchange.php?t=gp`.
@immutable
class ExchangeGpAssets {
  const ExchangeGpAssets({
    this.gpBalance,
    this.creditsBalance,
  });

  /// Total GP balance (`kGP * 1000` when parsed from `kGP`).
  final int? gpBalance;

  /// Available Credits balance.
  final int? creditsBalance;

  bool get hasAny => gpBalance != null || creditsBalance != null;

  bool get isComplete => gpBalance != null && creditsBalance != null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExchangeGpAssets &&
          gpBalance == other.gpBalance &&
          creditsBalance == other.creditsBalance;

  @override
  int get hashCode => Object.hash(gpBalance, creditsBalance);

  @override
  String toString() =>
      'ExchangeGpAssets(gpBalance: $gpBalance, creditsBalance: $creditsBalance)';
}

final RegExp _kExchangeCreditsPattern = RegExp(
  r'Available:\s*(\d[\d,]*)\s*Credits?\b',
  caseSensitive: false,
);
final RegExp _kExchangeKGpPattern = RegExp(
  r'Available:\s*(\d[\d,]*)\s*kGP\b',
  caseSensitive: false,
);
final RegExp _kExchangeGpFallbackPattern = RegExp(
  r'Available:\s*(\d[\d,]*)\s*GP\b',
  caseSensitive: false,
);

final RegExp _kHathPrimaryPattern = RegExp(
  r'You\s+currently\s+have\s+(\d[\d,]*)(?:\.\d+)?\s+Hath\b',
  caseSensitive: false,
);
final RegExp _kHathCurrentlyHaveFallback = RegExp(
  r'currently\s+have\s*:?\s*(\d[\d,]*)(?:\.\d+)?\s+Hath\b',
  caseSensitive: false,
);
final RegExp _kHathAvailablePattern = RegExp(
  r'Available:\s*(\d[\d,]*)(?:\.\d+)?\s+Hath\b',
  caseSensitive: false,
);
final RegExp _kHathAvailableAfterPattern = RegExp(
  r'\bHath\s+available\s*:?\s*(\d[\d,]*)(?:\.\d+)?\b',
  caseSensitive: false,
);

final RegExp _kValidGroupedNonNegativeInt = RegExp(
  r'^(?:\d+|\d{1,3}(?:,\d{3})+)$',
);

int? _parseNonNegativeInt(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty || !_kValidGroupedNonNegativeInt.hasMatch(trimmed)) {
    return null;
  }
  final parsed = int.tryParse(trimmed.replaceAll(',', ''));
  if (parsed == null || parsed < 0) {
    return null;
  }
  return parsed;
}

bool _isUnauthenticatedOrChallengeHtml(String html) {
  if (html.trim().isEmpty || isCloudflareChallenge(html)) {
    return true;
  }
  final lower = html.toLowerCase();
  if (lower.contains('this page requires you to log on') ||
      lower.contains('you are not logged in') ||
      lower.contains('act=login')) {
    return true;
  }
  return false;
}

/// Parses `https://e-hentai.org/exchange.php?t=gp` HTML and extracts both
/// `Available: ([\d,]+) Credits` and `Available: ([\d,]+) kGP`
/// (with `gpBalance = kGP * 1000`).
///
/// Returns `null` when [html] is empty, unauthenticated, a Cloudflare
/// challenge, or missing/malformed in either expected balance field.
ExchangeGpAssets? parseExchangeGpAssets(String html) {
  if (_isUnauthenticatedOrChallengeHtml(html)) {
    return null;
  }
  final document = parse(html);
  if (document.querySelector('input[type="password"]') != null) {
    return null;
  }
  final plainText =
      document.body?.text.replaceAll(RegExp(r'\s+'), ' ').trim() ?? '';
  if (plainText.isEmpty) {
    return null;
  }

  final creditsMatch = _kExchangeCreditsPattern.firstMatch(plainText);
  final credits = creditsMatch != null
      ? _parseNonNegativeInt(creditsMatch.group(1) ?? '')
      : null;

  int? gp;
  final kGpMatch = _kExchangeKGpPattern.firstMatch(plainText);
  if (kGpMatch != null) {
    final kGp = _parseNonNegativeInt(kGpMatch.group(1) ?? '');
    if (kGp != null) {
      gp = kGp * 1000;
    }
  } else {
    final gpMatch = _kExchangeGpFallbackPattern.firstMatch(plainText);
    if (gpMatch != null) {
      gp = _parseNonNegativeInt(gpMatch.group(1) ?? '');
    }
  }

  if (gp == null || credits == null) {
    return null;
  }
  return ExchangeGpAssets(gpBalance: gp, creditsBalance: credits);
}

/// Parses `https://e-hentai.org/hathperks.php` HTML and extracts the account's
/// current available Hath balance while ignoring perk cost cells in the perks
/// table.
///
/// Returns `null` when [html] is empty, unauthenticated, a Cloudflare
/// challenge, or does not contain a recognizable balance statement.
int? parseHathPerksBalance(String html) {
  if (_isUnauthenticatedOrChallengeHtml(html)) {
    return null;
  }
  final document = parse(html);
  if (document.querySelector('input[type="password"]') != null) {
    return null;
  }

  final scopes = <String>[
    if (document.querySelector('div.stuffbox') != null)
      document
          .querySelector('div.stuffbox')!
          .text
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim(),
    document.body?.text.replaceAll(RegExp(r'\s+'), ' ').trim() ?? '',
  ];

  final patterns = <RegExp>[
    _kHathPrimaryPattern,
    _kHathCurrentlyHaveFallback,
    _kHathAvailablePattern,
    _kHathAvailableAfterPattern,
  ];

  for (final scope in scopes) {
    if (scope.isEmpty) {
      continue;
    }
    for (final pattern in patterns) {
      final match = pattern.firstMatch(scope);
      if (match != null) {
        final parsed = _parseNonNegativeInt(match.group(1) ?? '');
        if (parsed != null) {
          return parsed;
        }
      }
    }
  }
  return null;
}
