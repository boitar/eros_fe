/// The title sections used by the detail page when the full-title setting is
/// enabled.
///
/// `(Event) [Circle (Artist)] Primary | Secondary (Parody) [Language]`
/// becomes four sections while keeping bracketed pipes inside their group.
class GalleryTitleDisplay {
  const GalleryTitleDisplay({
    required this.prefix,
    required this.primary,
    required this.secondary,
    required this.suffix,
  });

  /// Splits [raw] without changing [GalleryTitleParts.parse]'s behavior.
  ///
  /// Leading and trailing bracket groups are kept as display sections. The
  /// first pipe outside any bracket group separates the two title sections;
  /// later pipes remain in [secondary].
  factory GalleryTitleDisplay.split(String raw) {
    final all = raw.trim();
    if (all.isEmpty) {
      return const GalleryTitleDisplay(
        prefix: '',
        primary: '',
        secondary: null,
        suffix: '',
      );
    }

    var rest = all;
    var prefix = '';
    while (rest.isNotEmpty) {
      final group = GalleryTitleParts._leadingGroup(rest, _pairs);
      if (group == null) {
        break;
      }
      prefix += rest.substring(0, group.length);
      rest = rest.substring(group.length);
      final spacing = rest.length - rest.trimLeft().length;
      prefix += rest.substring(0, spacing);
      rest = rest.substring(spacing);
    }

    var suffix = '';
    while (rest.isNotEmpty) {
      final trimmed = rest.trimRight();
      final group = GalleryTitleParts._trailingGroup(trimmed, _pairs);
      if (group == null) {
        break;
      }
      final groupStart = trimmed.length - group.length;
      final beforeGroup = trimmed.substring(0, groupStart);
      final base = beforeGroup.trimRight();
      final spacing = beforeGroup.substring(base.length);
      suffix = '$spacing${trimmed.substring(groupStart)}$suffix';
      rest = base;
    }

    // A title made only of bracket groups should remain readable as a title,
    // rather than being split into display-only sections.
    if (rest.isEmpty) {
      return GalleryTitleDisplay(
        prefix: '',
        primary: all,
        secondary: null,
        suffix: '',
      );
    }

    rest = rest.trim();
    final pipe = _firstPipeOutsideGroups(rest);
    if (pipe >= 0) {
      final primary = rest.substring(0, pipe).trim();
      final secondary = rest.substring(pipe + 1).trim();
      if (primary.isNotEmpty && secondary.isNotEmpty) {
        return GalleryTitleDisplay(
          prefix: prefix,
          primary: primary,
          secondary: secondary,
          suffix: suffix,
        );
      }
    }

    return GalleryTitleDisplay(
      prefix: prefix,
      primary: rest,
      secondary: null,
      suffix: suffix,
    );
  }

  final String prefix;
  final String primary;
  final String? secondary;
  final String suffix;

  static const Map<String, String> _pairs = <String, String>{
    '(': ')',
    '[': ']',
    '{': '}',
    '（': '）',
    '【': '】',
    '［': '］',
    '｛': '｝',
  };

  bool get hasSecondary => secondary != null;

  /// The complete title spoken by accessibility services, without the pipe.
  String get accessibilityLabel {
    final first = '$prefix$primary'.trim();
    if (secondary == null) {
      return '$prefix$primary$suffix'.trim();
    }
    final second = '$secondary$suffix'.trim();
    return <String>[
      if (first.isNotEmpty) first,
      if (second.isNotEmpty) second,
    ].join('\n');
  }

  static int _firstPipeOutsideGroups(String text) {
    final stack = <String>[];
    for (var i = 0; i < text.length; i++) {
      final char = text[i];
      final close = _pairs[char];
      if (close != null) {
        stack.add(close);
      } else if (_pairs.containsValue(char)) {
        if (stack.isEmpty || stack.removeLast() != char) {
          return -1;
        }
      } else if (char == '|' && stack.isEmpty) {
        return i;
      }
    }
    if (stack.isNotEmpty) {
      return -1;
    }
    return -1;
  }
}

/// The parts of a conventionally named gallery title:
///
/// `(Event) [Circle (Artist)] Title (Parody) [Language] [Extras]`
///
/// Every part but [title] is optional; anything that does not fit the
/// convention stays in [title], so nothing a reader needs is ever dropped.
class GalleryTitleParts {
  const GalleryTitleParts({
    required this.title,
    this.event = '',
    this.circle = '',
    this.artist = '',
    this.parody = '',
    this.language = '',
    this.extras = const <String>[],
  });

  /// Splits [raw]. Brackets are only taken from the two ends of the title;
  /// a bracket in the middle belongs to the title itself.
  factory GalleryTitleParts.parse(String raw) {
    var rest = raw.trim();
    var event = '';
    var circle = '';
    var artist = '';
    var parody = '';
    var language = '';
    final extras = <String>[];

    // Leading groups: (Event) then [Circle (Artist)].
    // Non-author prefix markers like [Pixiv], [FANBOX], [Anthology], [DL版],
    // or leading [Chinese] are routed into [extras] instead of misidentifying
    // them as an artist.
    var sawAuthor = false;
    while (rest.isNotEmpty) {
      final group = _leadingGroup(rest);
      if (group == null) {
        break;
      }
      final inner = group.inner.trim();
      if (_isRoundOpen(group.open) && !sawAuthor && event.isEmpty) {
        event = inner;
      } else if (_isSquareOpen(group.open) && !sawAuthor) {
        if (inner.isEmpty || isNonAuthorBracketMarker(inner)) {
          if (inner.isNotEmpty) {
            if (language.isEmpty && _isLanguage(inner)) {
              language = inner;
            } else {
              extras.add(inner);
            }
          }
        } else {
          sawAuthor = true;
          final parsedAuthor = _parseAuthorBracketInner(inner);
          circle = parsedAuthor.$1;
          artist = parsedAuthor.$2;
        }
      } else if (inner.isNotEmpty) {
        extras.add(inner);
      }
      rest = rest.substring(group.length).trim();
    }

    // Trailing groups, read from the end: [Language] [Extras] (Parody).
    final trailing = <String>[];
    while (rest.isNotEmpty) {
      final group = _trailingGroup(rest);
      if (group == null) {
        break;
      }
      final inner = group.inner.trim();
      if (_isSquareOpen(group.open) && language.isEmpty && _isLanguage(inner)) {
        language = inner;
      } else if (_isRoundOpen(group.open) && parody.isEmpty) {
        parody = inner;
      } else if (inner.isNotEmpty) {
        trailing.insert(0, inner);
      }
      rest = rest.substring(0, rest.length - group.length).trim();
    }
    extras.addAll(trailing);

    // "English title | Japanese title": the first half reads on its own.
    var title = rest.split('|').first.trim();
    if (title.isEmpty) {
      title = rest.isNotEmpty ? rest : raw.trim();
    }

    return GalleryTitleParts(
      title: title,
      event: event,
      circle: circle,
      artist: artist,
      parody: parody,
      language: language,
      extras: List<String>.unmodifiable(extras),
    );
  }

  final String title;
  final String event;
  final String circle;
  final String artist;
  final String parody;
  final String language;
  final List<String> extras;

  /// "Circle · Artist", or whichever of the two is present.
  String get byline =>
      <String>[circle, artist].where((part) => part.isNotEmpty).join(' · ');

  static const Map<String, String> _pairs = <String, String>{
    '(': ')',
    '[': ']',
    '{': '}',
    '（': '）',
    '【': '】',
    '［': '］',
    '｛': '｝',
  };

  static bool _isRoundOpen(String open) => open == '(' || open == '（';

  static bool _isSquareOpen(String open) =>
      open == '[' || open == '【' || open == '［';

  static final RegExp _languagePattern = RegExp(
    r'chinese|english|japanese|korean|spanish|french|german|russian|thai|'
    r'vietnamese|portuguese|italian|polish|indonesian|translated|'
    r'翻訳|翻译|翻譯|汉化|漢化|中国|中國|中文|英訳|英译|韓国|한국',
    caseSensitive: false,
  );

  static final RegExp _numericOnlyPattern = RegExp(r'^\d{4,}$');
  static final RegExp _multiCreatorSplitPattern =
      RegExp(r'\s*(?:,|，|、|&|＆|/|／|＋|\+)\s*');
  static final RegExp _multiSpacePattern = RegExp(r'\s+');

  static const Set<String> _nonAuthorExactMarkers = <String>{
    // Platforms & publishing sources
    'pixiv',
    'fanbox',
    'pixiv fanbox',
    'patreon',
    'fantia',
    'twitter',
    'twitter/x',
    'onlyfans',
    'gumroad',
    'subscribestar',
    'skeb',
    'booth',
    'dlsite',
    'fanza',
    'melonbooks',
    'toranoana',
    'ci-en',
    'afdian',
    '爱发电',
    'weibo',
    '微博',
    // Generic / anthology / category markers
    'anthology',
    'アンソロジー',
    'various',
    'various artists',
    'unknown',
    'unknown artist',
    'anonymous',
    'cosplay',
    'doujinshi',
    'manga',
    'artist cg',
    'game cg',
    'image set',
    'imageset',
    'webtoon',
    'ongoing',
    'complete',
    'completed',
    // Edition / scan / AI / censor markers
    'dl版',
    'dl',
    'digital',
    'ai',
    'ai generated',
    'not ai generated',
    'decensored',
    'uncensored',
    'censored',
    'mosaic censorship',
    '无修正',
    '無修正',
    '去码',
    '去碼',
    '修正',
    '无码',
    '無碼',
    '全彩',
    'full color',
    'colorized',
    'wip',
    'sample',
    'preview',
    'raw',
    'scan',
    'rewritten',
    'repack',
    '机翻',
    '機翻',
  };

  static bool _isLanguage(String text) => _languagePattern.hasMatch(text);

  /// Returns whether [raw] inside a bracket is a platform, edition, language,
  /// anthology, numeric ID, or other non-author marker rather than a creator.
  static bool isNonAuthorBracketMarker(String raw) {
    final normalized = raw.trim().replaceAll(_multiSpacePattern, ' ').toLowerCase();
    if (normalized.isEmpty) {
      return true;
    }
    if (_nonAuthorExactMarkers.contains(normalized)) {
      return true;
    }
    if (_numericOnlyPattern.hasMatch(normalized)) {
      return true;
    }
    if (_isLanguage(normalized)) {
      return true;
    }
    // Common translation/machine-TL credit brackets like "牢大机翻", "个人汉化"
    if (normalized.contains('机翻') ||
        normalized.contains('機翻') ||
        normalized.contains('ai generated')) {
      return true;
    }
    return false;
  }

  /// Splits a title-extracted creator segment into clean individual creator
  /// tokens (handling `,` / `、` / `&` / `/` / `+`, bilingual `A | B` aliases,
  /// nested/stray parentheses, and non-author markers).
  static List<String> splitCreatorTokens(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return const <String>[];
    }
    final results = <String>[];
    final seen = <String>{};
    for (final chunk in trimmed.split(_multiCreatorSplitPattern)) {
      // Handle bilingual alias inside a single token such as "白纸 | 白紙"
      var candidate = chunk.split('|').first.trim();
      candidate = _stripBalancedTrailingParensIfNote(candidate);
      candidate = _stripEnclosingParens(candidate);
      candidate = candidate.replaceAll(_multiSpacePattern, ' ').trim();
      if (candidate.isEmpty || isNonAuthorBracketMarker(candidate)) {
        continue;
      }
      if (seen.add(candidate.toLowerCase())) {
        results.add(candidate);
      }
    }
    return results;
  }

  /// Parses the content of a leading `[...]` author bracket into
  /// `(circle, artist)`, handling ASCII `(...)` and full-width `（...）`,
  /// nested parentheses, trailing text after parentheses, `[(Artist)]`,
  /// numeric IDs like `[Name (14409210)]`, and `[Circle (Various)]`.
  static (String, String) _parseAuthorBracketInner(String inner) {
    final trimmed = inner.trim();
    if (trimmed.isEmpty) {
      return ('', '');
    }

    // Collect top-level parenthetical groups and outside text spans.
    final groups = <({int start, int end, String inner})>[];
    final stack = <String>[];
    var groupStart = -1;
    var malformed = false;
    for (var i = 0; i < trimmed.length; i++) {
      final ch = trimmed[i];
      if (ch == '(' || ch == '（') {
        if (stack.isEmpty) {
          groupStart = i;
        }
        stack.add(ch == '(' ? ')' : '）');
      } else if (ch == ')' || ch == '）') {
        if (stack.isEmpty || stack.last != ch) {
          malformed = true;
          break;
        }
        stack.removeLast();
        if (stack.isEmpty && groupStart >= 0) {
          groups.add((
            start: groupStart,
            end: i + 1,
            inner: trimmed.substring(groupStart + 1, i).trim(),
          ));
          groupStart = -1;
        }
      }
    }
    if (malformed || stack.isNotEmpty || groups.isEmpty) {
      return ('', trimmed);
    }

    // Case 1: entire bracket is parenthesized, e.g. `[(Artist)]` -> strip outer parens.
    if (groups.length == 1 &&
        groups.first.start == 0 &&
        groups.first.end == trimmed.length) {
      final unwrapped = _cleanNestedParenCandidate(groups.first.inner);
      if (unwrapped.isEmpty || isNonAuthorBracketMarker(unwrapped)) {
        return ('', '');
      }
      return ('', unwrapped);
    }

    // Standard trailing parenthetical group(s): `[Circle (Artist)]`,
    // `[社团（作者）]`, `[Circle (Artist (Note))]`, `[Circle (A) (Note)]`.
    final last = groups.last;
    if (last.end == trimmed.length) {
      // Peel any trailing note/ID/non-author parenthetical groups from the end.
      var usableEnd = groups.length - 1;
      while (usableEnd >= 0 &&
          groups[usableEnd].start > 0 &&
          isNonAuthorBracketMarker(
            _cleanNestedParenCandidate(groups[usableEnd].inner),
          )) {
        // Keep only the part before this discarded trailing group.
        final before = trimmed.substring(0, groups[usableEnd].start).trim();
        if (usableEnd == 0) {
          // E.g. `[Dokutoku no M (Various)]` or `[Name (14409210)]`
          final cleanBefore = _cleanNestedParenCandidate(before);
          if (cleanBefore.isEmpty || isNonAuthorBracketMarker(cleanBefore)) {
            return ('', '');
          }
          // When inner was `Various` / `Anthology`, the outer text is a circle.
          final innerLower = groups[0].inner.trim().toLowerCase();
          if (innerLower == 'various' ||
              innerLower == 'various artists' ||
              innerLower == 'anthology' ||
              innerLower == 'アンソロジー') {
            return (cleanBefore, '');
          }
          return ('', cleanBefore);
        }
        usableEnd--;
      }

      final chosen = groups[usableEnd];
      final beforeText = trimmed.substring(0, chosen.start).trim();
      final artistText = _cleanNestedParenCandidate(chosen.inner);
      final circleText = _cleanNestedParenCandidate(beforeText);

      if (circleText.isNotEmpty && !isNonAuthorBracketMarker(circleText)) {
        if (artistText.isEmpty || isNonAuthorBracketMarker(artistText)) {
          return (circleText, '');
        }
        return (circleText, artistText);
      }
      if (artistText.isNotEmpty && !isNonAuthorBracketMarker(artistText)) {
        return ('', artistText);
      }
      return ('', '');
    }

    // Trailing text after a parenthetical group, e.g. `[Circle (Artist) Extra]`
    // or `[Name (Alias) / Other]`: take clean outside text as circle and first
    // valid parenthetical group as artist so raw parentheses never leak into a
    // `artist:"...(...)..."$` query.
    final outsideBuf = StringBuffer();
    var cursor = 0;
    for (final g in groups) {
      if (g.start > cursor) {
        if (outsideBuf.isNotEmpty) {
          outsideBuf.write(' ');
        }
        outsideBuf.write(trimmed.substring(cursor, g.start).trim());
      }
      cursor = g.end;
    }
    if (cursor < trimmed.length) {
      final tail = trimmed.substring(cursor).trim();
      if (tail.isNotEmpty && !isNonAuthorBracketMarker(tail)) {
        if (outsideBuf.isNotEmpty) {
          outsideBuf.write(' ');
        }
        outsideBuf.write(tail);
      }
    }
    final outsideClean =
        outsideBuf.toString().replaceAll(_multiSpacePattern, ' ').trim();
    String insideClean = '';
    for (final g in groups) {
      final cand = _cleanNestedParenCandidate(g.inner);
      if (cand.isNotEmpty && !isNonAuthorBracketMarker(cand)) {
        insideClean = cand;
        break;
      }
    }
    if (outsideClean.isNotEmpty &&
        !isNonAuthorBracketMarker(outsideClean) &&
        insideClean.isNotEmpty) {
      return (outsideClean, insideClean);
    }
    if (insideClean.isNotEmpty) {
      return ('', insideClean);
    }
    if (outsideClean.isNotEmpty && !isNonAuthorBracketMarker(outsideClean)) {
      return ('', outsideClean);
    }
    return ('', '');
  }

  static String _stripEnclosingParens(String text) {
    var value = text.trim();
    while (value.length >= 2 &&
        ((value.startsWith('(') && value.endsWith(')')) ||
            (value.startsWith('（') && value.endsWith('）')))) {
      value = value.substring(1, value.length - 1).trim();
    }
    return value;
  }

  /// Cleans nested trailing parenthetical notes like `Artist (Note)` -> `Artist`
  /// while keeping multi-artist lists intact.
  static String _cleanNestedParenCandidate(String raw) {
    var value = _stripEnclosingParens(raw);
    value = _stripBalancedTrailingParensIfNote(value);
    return value.replaceAll(_multiSpacePattern, ' ').trim();
  }

  static String _stripBalancedTrailingParensIfNote(String raw) {
    var value = raw.trim();
    while (value.isNotEmpty && (value.endsWith(')') || value.endsWith('）'))) {
      final close = value[value.length - 1];
      final open = close == ')' ? '(' : '（';
      var depth = 0;
      var openIdx = -1;
      for (var i = value.length - 1; i >= 0; i--) {
        final ch = value[i];
        if (ch == close) {
          depth++;
        } else if (ch == open) {
          depth--;
          if (depth == 0) {
            openIdx = i;
            break;
          }
        }
      }
      if (openIdx <= 0) {
        break;
      }
      final before = value.substring(0, openIdx).trim();
      if (before.isEmpty) {
        break;
      }
      value = before;
    }
    return value;
  }

  static _Group? _leadingGroup(
    String text, [
    Map<String, String>? pairs,
  ]) {
    final open = text[0];
    if (pairs == null) {
      final close = _pairs[open];
      if (close == null) {
        return null;
      }
      var depth = 0;
      for (var i = 0; i < text.length; i++) {
        final char = text[i];
        if (char == open) {
          depth++;
        } else if (char == close) {
          depth--;
          if (depth == 0) {
            return _Group(open, text.substring(1, i), i + 1);
          }
        }
      }
      return null;
    }

    final bracketPairs = pairs;
    final close = bracketPairs[open];
    if (close == null) {
      return null;
    }
    final stack = <String>[close];
    for (var i = 1; i < text.length; i++) {
      final char = text[i];
      final nestedClose = bracketPairs[char];
      if (nestedClose != null) {
        stack.add(nestedClose);
      } else if (bracketPairs.containsValue(char)) {
        if (stack.isEmpty || stack.removeLast() != char) {
          return null;
        }
        if (stack.isEmpty) {
          return _Group(open, text.substring(1, i), i + 1);
        }
      }
    }
    return null;
  }

  static _Group? _trailingGroup(
    String text, [
    Map<String, String>? pairs,
  ]) {
    final close = text[text.length - 1];
    if (pairs == null) {
      final open = _pairs.entries
          .where((pair) => pair.value == close)
          .map((pair) => pair.key)
          .firstOrNull;
      if (open == null) {
        return null;
      }
      var depth = 0;
      for (var i = text.length - 1; i >= 0; i--) {
        final char = text[i];
        if (char == close) {
          depth++;
        } else if (char == open) {
          depth--;
          if (depth == 0) {
            // A group spanning the whole title is the title, not a suffix.
            if (i == 0) {
              return null;
            }
            return _Group(
                open, text.substring(i + 1, text.length - 1), text.length - i);
          }
        }
      }
      return null;
    }

    final bracketPairs = pairs;
    final openingForClose = <String, String>{
      for (final pair in bracketPairs.entries) pair.value: pair.key,
    };
    final open = openingForClose[close];
    if (open == null) {
      return null;
    }
    final stack = <String>[];
    for (var i = text.length - 1; i >= 0; i--) {
      final char = text[i];
      final nestedOpen = openingForClose[char];
      if (nestedOpen != null) {
        stack.add(nestedOpen);
      } else if (bracketPairs.containsKey(char)) {
        if (stack.isEmpty || stack.removeLast() != char) {
          return null;
        }
        if (stack.isEmpty) {
          // A group spanning the whole title is the title, not a suffix.
          if (i == 0) {
            return null;
          }
          return _Group(
              open, text.substring(i + 1, text.length - 1), text.length - i);
        }
      }
    }
    return null;
  }
}

class _Group {
  const _Group(this.open, this.inner, this.length);

  final String open;
  final String inner;
  final int length;
}
