/// 年度报告标签、语言与收藏夹纯 Dart 规则集（零 Flutter/GetX 依赖）。
abstract final class AnnualReportTagRules {
  /// 10 个云端收藏夹对应的 ARGB 颜色值（与 `ThemeColors.favColor` 保持一致）。
  static const Map<String, int> favcatColorValues = <String, int>{
    '0': 0xff5F5F5F,
    '1': 0xffDE1C31,
    '2': 0xffF97D1C,
    '3': 0xffF8B500,
    '4': 0xff2BAE85,
    '5': 0xff5BAE23,
    '6': 0xff22A2C3,
    '7': 0xff1661AB,
    '8': 0xff9F3EF9,
    '9': 0xffEC2D7A,
  };

  /// 参与核心 XP 标签统计的命名空间集合。
  static const Set<String> xpNamespaces = <String>{
    'female',
    'male',
    'mixed',
    'other',
  };

  /// 泛用元信息 / 格式 / 翻译 / 审查类噪声标签过滤白名单（小写标准化）。
  ///
  /// 这些标签描述载体、语言、连载状态或码制而非核心内容偏好，不进入 XP 榜单。
  static const Set<String> noiseXpTags = <String>{
    // 语言与翻译修饰
    'translated',
    'chinese',
    'japanese',
    'english',
    'korean',
    'spanish',
    'french',
    'german',
    'russian',
    'thai',
    'vietnamese',
    'portuguese',
    'italian',
    'polish',
    'indonesian',
    'rewrite',
    'rewritten',
    'speechless',
    'text cleaned',
    'rough grammar',
    'poor grammar',
    'machine translated',
    'mtl',
    // 审查与画质/载体元标签
    'uncensored',
    'decensored',
    'mosaic censorship',
    'full censorship',
    'censored',
    'full color',
    'colorized',
    'digital',
    'watermarked',
    'sample',
    'raw',
    'scan',
    'scanned',
    // 作品结构/形式元标签
    'multi-work series',
    'ongoing',
    'incomplete',
    'out of order',
    'missing cover',
    'anthology',
    'tankoubon',
    'webtoon',
    'variant set',
    'artbook',
    'compilation',
    'non-h imageset',
    'already uploaded',
    'replaced',
    'story arc',
    'oneshot',
    'doujinshi',
    'manga',
    // 过于宽泛的占位性人口/性别标签
    'sole female',
    'sole male',
  };

  /// 短前缀到规范命名空间的映射（与 `EHConst.prefixToNameSpaceMap` 一致）。
  static const Map<String, String> prefixToNamespace = <String, String>{
    'a': 'artist',
    'c': 'character',
    'f': 'female',
    'g': 'group',
    'l': 'language',
    'm': 'male',
    'p': 'parody',
    'r': 'reclass',
    'o': 'other',
    'x': 'mixed',
    'cos': 'cosplayer',
    'misc': 'misc',
  };

  /// 判断一个标签是否属于应从核心 XP 榜单过滤的噪声标签。
  static bool isNoiseXpTag(String namespace, String rawKey) {
    final ns = normalizeNamespace(namespace);
    final key = normalizeTagKey(rawKey);
    if (key.isEmpty || !xpNamespaces.contains(ns)) {
      return true;
    }
    return noiseXpTags.contains(key);
  }

  static String normalizeNamespace(String raw) {
    final lower = raw.trim().toLowerCase();
    return prefixToNamespace[lower] ?? lower;
  }

  static String normalizeTagKey(String raw) {
    return raw
        .trim()
        .toLowerCase()
        .replaceAll('_', ' ')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  /// 清理 `TagTranslat.name` 中可能残留的 markdown 图片/链接语法。
  static String cleanTranslation(String raw) {
    if (raw.isEmpty) {
      return '';
    }
    var text = raw.replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), '');
    text = text.replaceAll(RegExp(r'\[([^\]]+)\]\([^)]*\)'), r'$1');
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static const Map<String, String> _isoAliasToLanguage = <String, String>{
    'zh': 'chinese',
    'cn': 'chinese',
    'jp': 'japanese',
    'ja': 'japanese',
    'en': 'english',
    'kr': 'korean',
    'ko': 'korean',
    'es': 'spanish',
    'fr': 'french',
    'de': 'german',
    'ru': 'russian',
    'th': 'thai',
    'vi': 'vietnamese',
    'pt': 'portuguese',
    'it': 'italian',
    'pl': 'polish',
    'nl': 'dutch',
    'hu': 'hungarian',
    'id': 'indonesian',
  };

  static const Set<String> _knownLanguages = <String>{
    'chinese',
    'japanese',
    'english',
    'korean',
    'spanish',
    'french',
    'german',
    'russian',
    'thai',
    'vietnamese',
    'portuguese',
    'italian',
    'polish',
    'dutch',
    'hungarian',
    'indonesian',
    'speechless',
  };

  static const Set<String> _languageModifiers = <String>{
    'translated',
    'rewrite',
    'rewritten',
    'tr',
  };

  static const Map<String, String> _languageDisplayNames = <String, String>{
    'chinese': '中文',
    'japanese': '日语',
    'english': '英语',
    'korean': '韩语',
    'spanish': '西班牙语',
    'french': '法语',
    'german': '德语',
    'russian': '俄语',
    'thai': '泰语',
    'vietnamese': '越南语',
    'portuguese': '葡萄牙语',
    'italian': '意大利语',
    'polish': '波兰语',
    'dutch': '荷兰语',
    'hungarian': '匈牙利语',
    'indonesian': '印尼语',
    'speechless': '无字',
    'unknown': '未知',
  };

  /// 将画廊详情语言字符串、列表 ISO 缩写或 `language:*` 标签统一为标准小写语言名。
  static String normalizeLanguage(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return 'unknown';
    }
    final cleaned = raw.trim().toLowerCase();
    if (_isoAliasToLanguage.containsKey(cleaned)) {
      return _isoAliasToLanguage[cleaned]!;
    }
    if (_knownLanguages.contains(cleaned)) {
      return cleaned;
    }
    // 兼容 "Chinese TR"、"Japanese (translated)" 等带修饰词的值
    final tokens = cleaned.split(RegExp(r'[^a-z]+')).where((e) => e.isNotEmpty);
    for (final token in tokens) {
      if (_languageModifiers.contains(token)) {
        continue;
      }
      if (_isoAliasToLanguage.containsKey(token)) {
        return _isoAliasToLanguage[token]!;
      }
      if (_knownLanguages.contains(token)) {
        return token;
      }
    }
    return 'unknown';
  }

  static String languageDisplayName(String canonicalLanguage) {
    return _languageDisplayNames[canonicalLanguage] ??
        (canonicalLanguage.isEmpty ? '未知' : canonicalLanguage);
  }
}
