import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' show parse;

import '../../models/base/eh_models.dart';

final RegExp _kGpAmountPattern = RegExp(r'(\d[\d,]*)\s*gp\b', caseSensitive: false);
final RegExp _kCurrentModPowerPattern = RegExp(
  r'current\s+moderation\s+power\s*:?\s*(\d[\d,]*)(?!\s*%)\b',
  caseSensitive: false,
);
final RegExp _kFallbackModPowerPattern = RegExp(
  r'\bmoderation\s+power\s*:?\s*(\d[\d,]*)(?!\s*%)\b',
  caseSensitive: false,
);

int? _parseNonNegativeInt(String raw) {
  final normalized = raw.replaceAll(',', '').trim();
  if (normalized.isEmpty) {
    return null;
  }
  final parsed = int.tryParse(normalized);
  if (parsed == null || parsed < 0) {
    return null;
  }
  return parsed;
}

int? _extractModerationPower(Document document) {
  for (final box in document.querySelectorAll('div.homebox')) {
    final text = box.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isEmpty) {
      continue;
    }
    final primary = _kCurrentModPowerPattern.firstMatch(text);
    if (primary != null) {
      return _parseNonNegativeInt(primary.group(1) ?? '');
    }
    if (text.toLowerCase().contains('moderation power')) {
      final fallback = _kFallbackModPowerPattern.firstMatch(text);
      if (fallback != null) {
        return _parseNonNegativeInt(fallback.group(1) ?? '');
      }
    }
  }
  final bodyText =
      document.body?.text.replaceAll(RegExp(r'\s+'), ' ').trim() ?? '';
  if (bodyText.isNotEmpty) {
    final primary = _kCurrentModPowerPattern.firstMatch(bodyText);
    if (primary != null) {
      return _parseNonNegativeInt(primary.group(1) ?? '');
    }
  }
  return null;
}

int? _extractOptionalUnlockCost(
  List<Element> strongElms,
  String homeboxText,
) {
  for (final elm in strongElms) {
    final parsed = _parseNonNegativeInt(elm.text);
    if (parsed != null) {
      return parsed;
    }
  }
  final match = _kGpAmountPattern.firstMatch(homeboxText);
  if (match != null) {
    return _parseNonNegativeInt(match.group(1) ?? '');
  }
  return null;
}

EhHome parserEhHome(String response) {
  final Document document = parse(response);

  final homeboxEml =
      document.querySelector('body > div.stuffbox > div.homebox');
  if (homeboxEml == null) {
    throw EhError(
      type: EhErrorType.parse,
      error: 'Unable to locate image limits section in home.php',
    );
  }

  final String homeboxPlainText =
      homeboxEml.text.replaceAll(RegExp(r'\s+'), ' ').trim();
  // Log only the image-limits homebox plain text (contains no user IDs,
  // cookies, or account balances) so future IP-restricted wording samples can
  // be verified from logs.
  logger.d('homeboxEml: $homeboxPlainText');

  final String lowerText = homeboxPlainText.toLowerCase();
  final List<Element> limitTextElms = homeboxEml.querySelectorAll('p > strong');
  final int? moderationPower = _extractModerationPower(document);
  logger.d('limitTextElms len: ${limitTextElms.length}');
  logger.d('limitTextElms: ${limitTextElms.map((e) => e.text).toList()}');

  // 1. IP-based limits (2024-08-26+ E-Hentai home.php layout):
  // Distinguish by explicit wording rather than <strong> count, because the
  // opening sentence "high-resolution images can be limited" appears for all
  // users and "20,000 GP" is always shown as an optional 24h account unlock.
  if (lowerText.contains('ip-based limits') ||
      lowerText.contains('your ip is currently restricted')) {
    final bool noRestrictions =
        lowerText.contains('no restrictions are currently in effect');
    final bool hdRestricted = !noRestrictions;
    final int? unlockCost =
        _extractOptionalUnlockCost(limitTextElms, homeboxPlainText);
    logger.d(
      'IP-based image limits: hdRestricted=$hdRestricted, unlockCost=$unlockCost',
    );
    return EhHome(
      ipBasedLimits: true,
      hdRestricted: hdRestricted,
      highResolutionLimited: hdRestricted,
      unlockCost: unlockCost,
      moderationPower: moderationPower,
    );
  }

  // 2. Account-based limits: require 3 numeric <strong> fields
  // (currentLimit, totLimit > 0, resetCost).
  if (limitTextElms.isEmpty) {
    throw EhError(
      type: EhErrorType.parse,
      error: 'Unable to parse image limits from home.php',
    );
  }

  if (limitTextElms.length < 3) {
    throw EhError(
      type: EhErrorType.parse,
      error: 'Incomplete image limit fields in home.php',
    );
  }

  final currentLimit = _parseNonNegativeInt(limitTextElms[0].text);
  final totLimit = _parseNonNegativeInt(limitTextElms[1].text);
  final resetCost = _parseNonNegativeInt(limitTextElms[2].text);

  if (currentLimit == null ||
      totLimit == null ||
      totLimit <= 0 ||
      resetCost == null) {
    throw EhError(
      type: EhErrorType.parse,
      error: 'Malformed numeric image limit fields in home.php',
    );
  }

  return EhHome(
    resetCost: resetCost,
    currentLimit: currentLimit,
    totLimit: totLimit,
    ipBasedLimits: false,
    hdRestricted: false,
    highResolutionLimited: false,
    moderationPower: moderationPower,
  );
}
