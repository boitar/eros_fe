/// Language tag normalization and script-based source language inference for
/// comic image translation.
///
/// Handles E-Hentai gallery language metadata (English names, localized CJK
/// names, and sentinel values like `"N/A"`, `"speechless"`, `"other"`,
/// `"translated"`, `"rewritten"`) so invalid metadata is never forwarded raw to
/// Apple `Locale.Language` or Google Translate.
String? normalizeTranslateLanguageTag(String? raw) {
  final trimmed = raw?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return null;
  }
  var lower = trimmed.toLowerCase().replaceAll('_', '-');
  if (lower.startsWith('language:')) {
    lower = lower.substring('language:'.length).trim();
    if (lower.isEmpty) {
      return null;
    }
  }

  // Sentinel / non-language metadata tags that must never be passed as BCP-47.
  switch (lower) {
    case 'n/a':
    case 'na':
    case 'none':
    case 'unknown':
    case 'other':
    case 'speechless':
    case 'text cleaned':
    case 'translated':
    case 'rewritten':
    case 'auto':
    case 'und':
    case '无字':
    case '其他':
    case '未知':
      return null;
  }

  // Strip trailing annotations like "English TR" or "Japanese (raw)".
  final primary = lower.split(RegExp(r'[\s(/|,]+')).first;

  // Chinese variants (Traditional vs Simplified).
  if (lower == 'zh-hant' ||
      lower == 'zh-tw' ||
      lower == 'zh-hk' ||
      lower == 'zh-mo' ||
      lower.contains('traditional') ||
      lower.contains('hant') ||
      trimmed.contains('繁體') ||
      trimmed.contains('繁体') ||
      trimmed.contains('正體')) {
    return 'zh-Hant';
  }
  if (primary == 'zh' ||
      lower.startsWith('zh-') ||
      lower.contains('chinese') ||
      trimmed.contains('中文') ||
      trimmed.contains('汉语') ||
      trimmed.contains('漢語') ||
      trimmed.contains('简体') ||
      trimmed.contains('簡體')) {
    return 'zh-Hans';
  }

  // Japanese.
  if (primary == 'ja' ||
      primary == 'jp' ||
      primary == 'jpn' ||
      lower.startsWith('ja-') ||
      lower.contains('japanese') ||
      trimmed.contains('日语') ||
      trimmed.contains('日語') ||
      trimmed.contains('日文') ||
      trimmed.contains('日本')) {
    return 'ja';
  }

  // English.
  if (primary == 'en' ||
      primary == 'eng' ||
      lower.startsWith('en-') ||
      lower.contains('english') ||
      trimmed.contains('英语') ||
      trimmed.contains('英語') ||
      trimmed.contains('英文')) {
    return 'en';
  }

  // Korean.
  if (primary == 'ko' ||
      primary == 'kr' ||
      primary == 'kor' ||
      lower.startsWith('ko-') ||
      lower.contains('korean') ||
      trimmed.contains('韩语') ||
      trimmed.contains('韓語') ||
      trimmed.contains('韩文') ||
      trimmed.contains('韓文') ||
      trimmed.contains('朝鲜语') ||
      trimmed.contains('朝鮮語') ||
      trimmed.contains('한국')) {
    return 'ko';
  }

  // Common secondary E-Hentai gallery languages.
  if (primary == 'ru' || lower.contains('russian') || trimmed.contains('俄')) {
    return 'ru';
  }
  if (primary == 'fr' ||
      lower.contains('french') ||
      trimmed.contains('法语') ||
      trimmed.contains('法文')) {
    return 'fr';
  }
  if (primary == 'de' ||
      lower.contains('german') ||
      trimmed.contains('德语') ||
      trimmed.contains('德文')) {
    return 'de';
  }
  if (primary == 'es' || lower.contains('spanish') || trimmed.contains('西班牙')) {
    return 'es';
  }
  if (primary == 'pt' ||
      lower.contains('portuguese') ||
      trimmed.contains('葡萄牙')) {
    return 'pt';
  }
  if (primary == 'it' || lower.contains('italian') || trimmed.contains('意大利')) {
    return 'it';
  }
  if (primary == 'th' ||
      lower.contains('thai') ||
      trimmed.contains('泰语') ||
      trimmed.contains('泰文')) {
    return 'th';
  }
  if (primary == 'vi' ||
      lower.contains('vietnamese') ||
      trimmed.contains('越南')) {
    return 'vi';
  }
  if (primary == 'id' ||
      lower.contains('indonesian') ||
      trimmed.contains('印尼')) {
    return 'id';
  }

  // Accept well-formed ISO 639-1 codes only; drop unrecognized metadata safely.
  if (RegExp(r'^[a-z]{2}(-[a-z0-9]{2,8})?$').hasMatch(lower)) {
    return lower;
  }
  return null;
}

/// Returns `true` when [galleryLanguage] already matches [targetLang]
/// (for example, a Korean gallery when `targetLang == 'ko'`, or any Chinese
/// gallery when `targetLang` is `'zh-Hans'` / `'zh-Hant'`).
bool matchesTranslateTargetLanguage(
  String? galleryLanguage,
  String targetLang,
) {
  final normalizedGallery = normalizeTranslateLanguageTag(galleryLanguage);
  final normalizedTarget = normalizeTranslateLanguageTag(targetLang);
  if (normalizedGallery == null || normalizedTarget == null) {
    final g = (galleryLanguage ?? '').trim().toLowerCase().replaceAll('_', '-');
    final t = targetLang.trim().toLowerCase().replaceAll('_', '-');
    if (g.isEmpty || t.isEmpty) {
      return false;
    }
    return g == t;
  }
  if (normalizedTarget.startsWith('zh') && normalizedGallery.startsWith('zh')) {
    return true;
  }
  return normalizedGallery.toLowerCase() == normalizedTarget.toLowerCase();
}

/// Infers source language from OCR texts based on dominant script when gallery
/// metadata is missing or unrecognized.
String inferSourceLanguageFromTexts(
  Iterable<String> texts, {
  String fallback = 'ja',
}) {
  var kanaCount = 0;
  var hangulCount = 0;
  var latinCount = 0;
  var cjkCount = 0;

  for (final text in texts) {
    for (final rune in text.runes) {
      if ((rune >= 0x3040 && rune <= 0x309F) ||
          (rune >= 0x30A0 && rune <= 0x30FF) ||
          (rune >= 0xFF66 && rune <= 0xFF9F)) {
        kanaCount++;
      } else if ((rune >= 0xAC00 && rune <= 0xD7AF) ||
          (rune >= 0x1100 && rune <= 0x11FF) ||
          (rune >= 0x3130 && rune <= 0x318F)) {
        hangulCount++;
      } else if ((rune >= 0x0041 && rune <= 0x005A) ||
          (rune >= 0x0061 && rune <= 0x007A)) {
        latinCount++;
      } else if (rune >= 0x4E00 && rune <= 0x9FFF) {
        cjkCount++;
      }
    }
  }

  if (kanaCount > 0) {
    return 'ja';
  }
  if (hangulCount > 0 && hangulCount >= latinCount) {
    return 'ko';
  }
  if (latinCount >= 4 && latinCount > cjkCount * 2) {
    return 'en';
  }
  return fallback;
}
