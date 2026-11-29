import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' show parse;

import '../../models/base/eh_models.dart';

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

EhHome parserEhHome(String response) {
  final Document document = parse(response);

  final homeboxEml =
      document.querySelector('body > div.stuffbox > div.homebox');
  logger.d('homeboxEml: ${homeboxEml?.text}');
  if (homeboxEml == null) {
    throw EhError(
      type: EhErrorType.parse,
      error: 'Unable to locate image limits section in home.php',
    );
  }

  final bool highResolutionLimited =
      homeboxEml.text.contains('high-resolution images can be limited');

  final limitTextElms = homeboxEml.querySelectorAll('p > strong');
  logger.d('limitTextElms len: ${limitTextElms.length}');
  logger.d('limitTextElms: ${limitTextElms.map((e) => e.text).toList()}');

  if (limitTextElms.isEmpty) {
    throw EhError(
      type: EhErrorType.parse,
      error: 'Unable to parse image limits from home.php',
    );
  }

  if (highResolutionLimited && limitTextElms.length < 3) {
    final unlockCost = _parseNonNegativeInt(limitTextElms[0].text);
    if (unlockCost == null) {
      throw EhError(
        type: EhErrorType.parse,
        error: 'Invalid unlockCost in home.php',
      );
    }
    logger.d('unlockCost: $unlockCost');
    return EhHome(
      highResolutionLimited: true,
      unlockCost: unlockCost,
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
    highResolutionLimited: highResolutionLimited,
  );
}
