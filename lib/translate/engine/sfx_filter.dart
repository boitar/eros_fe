/// Classifies whether an out-of-bubble (`text_free`) OCR string is likely a
/// Japanese/manga sound effect (SFX / onomatopoeia) or low-confidence background
/// artifact that should be hidden under `FreeTextPolicy.dialogueOnly`.
///
/// Designed to run AFTER OCR so printed out-of-bubble dialogue/narration such as
/// `麗日さん！`, `…とファンの人かな`, `そうか 良いな`, `きをつけてね〜`, `いや…！？`
/// is reliably preserved while SFX like `バタバタ`, `クッ`, `てくてく`, `ソワ`,
/// `グィ`, `つつっ`, `ゴゴゴ`, `ドキドキ` is cleanly filtered out.
bool isLikelySfxText(String raw, {double confidence = 1.0}) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return true;
  }
  if (confidence < 0.25) {
    return true;
  }

  // Any CJK ideograph (kanji) strongly indicates real dialogue or narration.
  if (_kanjiPattern.hasMatch(trimmed)) {
    return false;
  }

  // Dialogue punctuation (question mark, period, comma, or ellipsis + ?! )
  // strongly indicates spoken dialogue rather than a sound effect.
  if (trimmed.contains('？') ||
      trimmed.contains('?') ||
      trimmed.contains('。') ||
      trimmed.contains('、') ||
      ((trimmed.contains('…') || trimmed.contains('...')) &&
          (trimmed.contains('！') || trimmed.contains('!')))) {
    return false;
  }

  // Strip whitespace, punctuation, wave/elongation dashes to inspect core kana.
  final core = trimmed.replaceAll(_punctAndSpacePattern, '');
  if (core.isEmpty) {
    return true;
  }
  final runes = core.runes.map(String.fromCharCode).toList();

  // Single kana or single symbol without dialogue punctuation (e.g. `ッ`, `ド`, `ハ`).
  if (runes.length == 1) {
    return true;
  }

  // Short sokuon-terminated exclamatory SFX (e.g. `クッ`, `ハッ`, `グィ`, `ギュ`,
  // `ドッ`, `ザッ`, `ぴくっ`, `はっ`).
  if (runes.length <= 2 &&
      (_sokuonOrSmallKana.contains(runes.last) ||
          _katakanaOnlyPattern.hasMatch(core))) {
    return true;
  }

  // Pure repeated single character (e.g. `ゴゴゴ`, `ザザザ`, `つつっ`, `おおお`).
  final nonSokuon = runes.where((c) => c != 'っ' && c != 'ッ').toList();
  if (nonSokuon.isEmpty || nonSokuon.toSet().length == 1) {
    return true;
  }

  // Pure katakana short SFX (no kanji, no hiragana, no `?`/`。`, len <= 6):
  // e.g. `バタバタ`, `ソワ`, `ウキ`, `ドキドキ`, `ピカッ`, `ドン`, `ザワザワ`.
  if (_katakanaOnlyPattern.hasMatch(core) && runes.length <= 6) {
    return true;
  }

  // Pure hiragana reduplicated SFX (`ABAB` or `ABABっ` / `ABABん`, e.g.
  // `てくてく`, `わくわく`, `どきどき`, `ざわざわ`, `うきうき`, `そわそわ`),
  // excluding phrases ending with natural Japanese sentence particles.
  if (_hiraganaOnlyPattern.hasMatch(core)) {
    if (_isReduplicatedKana(nonSokuon) && !_endsWithDialogueParticle(core)) {
      return true;
    }
    // Short hiragana sokuon SFX like `ぴくっ`, `どきっ`, `ざわっ` (len <= 4).
    if (runes.length <= 4 &&
        runes.last == 'っ' &&
        !_endsWithDialogueParticle(core)) {
      return true;
    }
  }

  return false;
}

final RegExp _kanjiPattern = RegExp(r'[\u4E00-\u9FFF\u3400-\u4DBF々]');
final RegExp _katakanaOnlyPattern = RegExp(r'^[\u30A0-\u30FF]+$');
final RegExp _hiraganaOnlyPattern = RegExp(r'^[\u3040-\u309F]+$');
final RegExp _punctAndSpacePattern = RegExp(
  r'[\s\u3000ー〜～\-—―…\.\,\!\?！？。、・「」『』（）\(\)\[\]♪♥♡★☆]+',
);
const Set<String> _sokuonOrSmallKana = {
  'っ',
  'ッ',
  'ぁ',
  'ぃ',
  'ぅ',
  'ぇ',
  'ぉ',
  'ゃ',
  'ゅ',
  'ょ',
  'ァ',
  'ィ',
  'ゥ',
  'ェ',
  'ォ',
  'ャ',
  'ュ',
  'ョ',
};

bool _isReduplicatedKana(List<String> chars) {
  final n = chars.length;
  if (n < 4) {
    return false;
  }
  // Exact ABAB (4 chars) or ABCABC (6 chars) or ABABAB (6 chars).
  if (n.isEven) {
    final half = n ~/ 2;
    var same = true;
    for (var i = 0; i < half; i++) {
      if (chars[i] != chars[half + i]) {
        same = false;
        break;
      }
    }
    if (same) {
      return true;
    }
  }
  if (n == 6 &&
      chars[0] == chars[2] &&
      chars[2] == chars[4] &&
      chars[1] == chars[3] &&
      chars[3] == chars[5]) {
    return true;
  }
  return false;
}

bool _endsWithDialogueParticle(String core) {
  const endings = [
    'かな',
    'って',
    'よね',
    'だね',
    'なの',
    'だよ',
    'です',
    'ます',
    'ない',
    'ねえ',
    'ね',
    'よ',
    'な',
    'か',
    'ぞ',
    'ぜ',
    'さ',
    'の',
  ];
  for (final suffix in endings) {
    if (core.length > suffix.length + 1 && core.endsWith(suffix)) {
      return true;
    }
  }
  return false;
}
