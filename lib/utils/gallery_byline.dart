import 'package:eros_fe/common/service/fav_rule_matcher.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/models/gallery_provider.dart';
import 'package:eros_fe/models/simple_tag.dart';
import 'package:eros_fe/models/tag_group.dart';
import 'package:eros_fe/store/db/entity/tag_translat.dart';
import 'package:eros_fe/utils/gallery_title.dart';
import 'package:eros_fe/utils/tag_search.dart';
import 'package:flutter/foundation.dart';

/// Semantic role of a creator shown in the gallery hero byline.
enum GalleryBylineRole {
  group,
  artist,
  cosplayer,
  unknown,
}

/// Resolution tier that produced a [GalleryBylineItem].
enum GalleryBylineSource {
  /// Authoritative detail-page `#taglist` (`provider.tagGroup`).
  tagGroup,

  /// `gdata` API tags (`provider.tagsFromApi`) when detail HTML has not loaded.
  apiTags,

  /// List-page `simpleTags` that preserved their `title="ns:tag"` namespace.
  simpleTags,

  /// Title-extracted candidate verified via local Isar `TagTranslat` hash index.
  localTagDb,

  /// Unverified title-extracted candidate safely downgraded to plain keyword.
  titleFallback,
}

/// Callback contract for async local tag-DB verification (L3b).
abstract class GalleryBylineTagLookup {
  Future<List<TagTranslat>> findCreatorTagsByKey(String rawKey);
  Future<List<TagTranslat>> findCreatorTagsByName(String displayName);
}

/// A single interactive creator segment rendered in the detail hero byline.
@immutable
class GalleryBylineItem {
  const GalleryBylineItem({
    required this.displayLabel,
    required this.primaryQuery,
    required this.keywordQuery,
    required this.copyName,
    required this.role,
    required this.source,
    this.namespace,
    this.canonicalTag,
    this.translatedLabel,
    this.tryTagQuery,
    this.englishHint,
    this.vote = 0,
  });

  /// Visible label shown in the hero byline and creator sheet.
  final String displayLabel;

  /// Query executed on default single tap.
  final String primaryQuery;

  /// Plain-text keyword fallback query (without namespace or `$` anchor).
  final String keywordQuery;

  /// Clean creator name placed on the clipboard by "Copy name".
  final String copyName;

  final GalleryBylineRole role;
  final GalleryBylineSource source;

  /// Canonical EH namespace (`artist`, `group`, `cosplayer`) when verified.
  final String? namespace;

  /// Canonical lowercase ASCII EH tag key when verified.
  final String? canonicalTag;

  /// Translated label (cleaned of markdown images) for `showTagInfoDialog`.
  final String? translatedLabel;

  /// Optional ASCII-only tag query offered as secondary override for untagged
  /// items (e.g. `artist:"x2rd$"`). Null for non-ASCII candidates because EH
  /// tag namespaces never accept non-ASCII characters.
  final String? tryTagQuery;

  /// Optional paired ASCII token from `englishTitle` used only during async L3b
  /// local DB enrichment when the displayed title is Japanese/CJK.
  final String? englishHint;

  final int vote;

  bool get isVerifiedTag =>
      namespace != null &&
      namespace!.isNotEmpty &&
      canonicalTag != null &&
      canonicalTag!.isNotEmpty;

  bool get canSearchKeywordSeparately =>
      keywordQuery.isNotEmpty && keywordQuery != primaryQuery;

  bool get canTryAsTag =>
      !isVerifiedTag && tryTagQuery != null && tryTagQuery!.isNotEmpty;

  String get preferredNamespaceForTry => switch (role) {
    GalleryBylineRole.group => 'group',
    GalleryBylineRole.cosplayer => 'cosplayer',
    GalleryBylineRole.artist || GalleryBylineRole.unknown => 'artist',
  };

  /// Preferred fallback keyword sent to the search page so a zero-result tag
  /// search can offer a one-tap keyword retry.
  String? get searchFallbackKeyword =>
      isVerifiedTag && keywordQuery.isNotEmpty ? copyName : null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GalleryBylineItem &&
          displayLabel == other.displayLabel &&
          primaryQuery == other.primaryQuery &&
          keywordQuery == other.keywordQuery &&
          copyName == other.copyName &&
          role == other.role &&
          source == other.source &&
          namespace == other.namespace &&
          canonicalTag == other.canonicalTag &&
          translatedLabel == other.translatedLabel &&
          tryTagQuery == other.tryTagQuery &&
          englishHint == other.englishHint &&
          vote == other.vote;

  @override
  int get hashCode => Object.hash(
    displayLabel,
    primaryQuery,
    keywordQuery,
    copyName,
    role,
    source,
    namespace,
    canonicalTag,
    translatedLabel,
    tryTagQuery,
    englishHint,
    vote,
  );
}

/// Result of [GalleryBylineResolver.enrichWithLocalDbDetailed].
///
/// [items] is the deduplicated display list, while [itemBySourceIndex] keeps a
/// stable 1-to-1 positional mapping from each pre-enrichment input item to its
/// resolved item (even when earlier duplicate aliases collapse into one tag).
@immutable
class GalleryBylineEnrichmentResult {
  const GalleryBylineEnrichmentResult({
    required this.items,
    required this.itemBySourceIndex,
  });

  factory GalleryBylineEnrichmentResult.unchanged(
    List<GalleryBylineItem> items,
  ) {
    final unmodifiable = List<GalleryBylineItem>.unmodifiable(items);
    return GalleryBylineEnrichmentResult(
      items: unmodifiable,
      itemBySourceIndex: unmodifiable,
    );
  }

  final List<GalleryBylineItem> items;
  final List<GalleryBylineItem> itemBySourceIndex;

  GalleryBylineItem itemForSourceIndex(
    int index, {
    required GalleryBylineItem fallback,
  }) {
    if (index >= 0 && index < itemBySourceIndex.length) {
      return itemBySourceIndex[index];
    }
    return fallback;
  }
}

/// 4-tier gallery creator resolver powering the hero byline, long-press
/// inspection popover, and multi-author sheet.
///
/// Tier order:
/// 1. L1 — Detail `provider.tagGroup` (`group` -> `artist` -> `cosplayer`).
/// 2. L1.5 / L2 — Pre-detail `tagsFromApi` / namespaced `simpleTags`.
/// 3. L3a + L4 — Enhanced title parsing (filtering non-author prefixes,
///    cleaning nested/full-width parens, splitting multi-authors), safely
///    defaulting to plain keyword search.
/// 4. L3b (async, off UI thread) — Upgrades L4 candidates against local Isar
///    `TagTranslat` O(1) hash indexes when uniquely matched.
abstract final class GalleryBylineResolver {
  static const List<String> _creatorNamespaceOrder = <String>[
    'group',
    'artist',
    'cosplayer',
  ];

  static final RegExp _asciiTagCandidate = RegExp(
    r"^[A-Za-z0-9][A-Za-z0-9 .\-_'\u002B]*$",
  );

  /// Whether [raw] consists solely of ASCII characters valid in an EH tag.
  static bool isAsciiTagCandidate(String raw) {
    final trimmed = raw.trim();
    return trimmed.isNotEmpty && _asciiTagCandidate.hasMatch(trimmed);
  }

  static GalleryBylineRole _roleForNamespace(String ns) => switch (ns) {
    'group' => GalleryBylineRole.group,
    'artist' => GalleryBylineRole.artist,
    'cosplayer' => GalleryBylineRole.cosplayer,
    _ => GalleryBylineRole.unknown,
  };

  /// Synchronous, UI-thread-safe resolution (L1 -> L1.5 -> L2 -> L3a+L4).
  static List<GalleryBylineItem> resolveSync({
    required GalleryProvider? provider,
    required String displayTitle,
    required bool translateTags,
  }) {
    // L1: Authoritative detail-page tagGroup.
    final tagGroups = provider?.tagGroup;
    if (tagGroups != null) {
      final fromGroups = _fromTagGroups(tagGroups, translate: translateTags);
      if (fromGroups.isNotEmpty) {
        return fromGroups;
      }
      // Detail HTML has loaded and confirmed there are no creator tags on this
      // gallery — fall straight through to L3a+L4 title extraction.
      return _fromTitles(
        displayTitle: displayTitle,
        englishTitle: provider?.englishTitle ?? '',
      );
    }

    // L1.5: API metadata tags (e.g. opened from URL via gdata API).
    final fromApi = _fromApiTags(provider?.tagsFromApi);
    if (fromApi.isNotEmpty) {
      return fromApi;
    }

    // L2: List-page simpleTags with preserved `title="ns:tag"` namespace.
    final fromSimple = _fromSimpleTags(
      provider?.simpleTags,
      translate: translateTags,
    );
    if (fromSimple.isNotEmpty) {
      return fromSimple;
    }

    // L3a + L4: Enhanced title parsing with safe keyword fallback.
    return _fromTitles(
      displayTitle: displayTitle,
      englishTitle: provider?.englishTitle ?? '',
    );
  }

  /// Whether [items] contain any unverified L4 fallback items eligible for
  /// async local Isar verification.
  static bool needsLocalDbEnrichment(List<GalleryBylineItem> items) =>
      items.any((item) => item.source == GalleryBylineSource.titleFallback);

  /// Async L3b enrichment returning both the deduplicated display [items] and
  /// a stable 1-to-1 mapping from every pre-enrichment source index to its
  /// resolved item.
  static Future<GalleryBylineEnrichmentResult> enrichWithLocalDbDetailed({
    required List<GalleryBylineItem> items,
    required GalleryBylineTagLookup lookup,
    required bool translateTags,
  }) async {
    if (!needsLocalDbEnrichment(items)) {
      return GalleryBylineEnrichmentResult.unchanged(items);
    }

    final enriched = <GalleryBylineItem>[];
    final mapped = <GalleryBylineItem>[];
    final seenVerified = <String, GalleryBylineItem>{};

    for (final item in items) {
      if (item.source != GalleryBylineSource.titleFallback) {
        if (item.isVerifiedTag) {
          seenVerified.putIfAbsent(
            '${item.namespace!.toLowerCase()}:${item.canonicalTag!.toLowerCase()}',
            () => item,
          );
        }
        enriched.add(item);
        mapped.add(item);
        continue;
      }

      final match = await _matchInLocalDb(item, lookup);
      if (match == null) {
        enriched.add(item);
        mapped.add(item);
        continue;
      }

      final canonicalNs = match.namespace.trim().toLowerCase();
      final canonicalKey = match.key.trim().toLowerCase();
      final dedupKey = '$canonicalNs:$canonicalKey';
      final existing = seenVerified[dedupKey];
      if (existing != null) {
        mapped.add(existing);
        continue;
      }

      final cleanedTrans = FavRuleMatcher.cleanTranslation(match.name ?? '');
      final label = translateTags && cleanedTrans.isNotEmpty
          ? cleanedTrans
          : (item.displayLabel.isNotEmpty ? item.displayLabel : canonicalKey);
      final keywordBase = item.copyName.isNotEmpty ? item.copyName : label;

      final upgraded = GalleryBylineItem(
        displayLabel: label,
        primaryQuery: formatSimpleSearch('$canonicalNs:$canonicalKey'),
        keywordQuery: formatKeywordSearch(keywordBase),
        copyName: label,
        role: _roleForNamespace(canonicalNs),
        source: GalleryBylineSource.localTagDb,
        namespace: canonicalNs,
        canonicalTag: canonicalKey,
        translatedLabel: cleanedTrans.isNotEmpty ? cleanedTrans : canonicalKey,
      );
      seenVerified[dedupKey] = upgraded;
      enriched.add(upgraded);
      mapped.add(upgraded);
    }

    return GalleryBylineEnrichmentResult(
      items: List<GalleryBylineItem>.unmodifiable(enriched),
      itemBySourceIndex: List<GalleryBylineItem>.unmodifiable(mapped),
    );
  }

  /// Async L3b enrichment convenience wrapper returning only the deduplicated
  /// display list.
  static Future<List<GalleryBylineItem>> enrichWithLocalDb({
    required List<GalleryBylineItem> items,
    required GalleryBylineTagLookup lookup,
    required bool translateTags,
  }) async {
    final result = await enrichWithLocalDbDetailed(
      items: items,
      lookup: lookup,
      translateTags: translateTags,
    );
    return result.items;
  }

  static Future<TagTranslat?> _matchInLocalDb(
    GalleryBylineItem item,
    GalleryBylineTagLookup lookup,
  ) async {
    final preferredNs = item.role == GalleryBylineRole.group
        ? 'group'
        : (item.role == GalleryBylineRole.cosplayer ? 'cosplayer' : 'artist');

    // 1) Try exact ASCII key lookup on the token itself (or paired englishHint).
    final asciiCandidates = <String>[
      if (isAsciiTagCandidate(item.copyName)) item.copyName,
      if (item.englishHint != null &&
          item.englishHint!.isNotEmpty &&
          isAsciiTagCandidate(item.englishHint!) &&
          item.englishHint!.toLowerCase() != item.copyName.toLowerCase())
        item.englishHint!,
    ];

    for (final ascii in asciiCandidates) {
      final hits = await lookup.findCreatorTagsByKey(ascii);
      final picked = _pickUnambiguousMatch(hits, preferredNs: preferredNs);
      if (picked != null) {
        return picked;
      }
    }

    // 2) Reverse display-name hash lookup (CJK/translated names).
    // Strictly require a unique unambiguous hit across creator namespaces so
    // duplicate names like "TwinBox" (both group & artist) never misroute.
    if (!isAsciiTagCandidate(item.copyName)) {
      final nameHits = await lookup.findCreatorTagsByName(item.copyName);
      final picked = _pickUnambiguousMatch(
        nameHits,
        preferredNs: item.role == GalleryBylineRole.group ? 'group' : null,
      );
      if (picked != null) {
        return picked;
      }
    }

    return null;
  }

  static TagTranslat? _pickUnambiguousMatch(
    List<TagTranslat> hits, {
    String? preferredNs,
  }) {
    if (hits.isEmpty) {
      return null;
    }
    if (hits.length == 1) {
      return hits.single;
    }
    if (preferredNs != null) {
      final preferred = hits
          .where((h) => h.namespace.trim().toLowerCase() == preferredNs)
          .toList(growable: false);
      if (preferred.length == 1) {
        return preferred.single;
      }
    }
    return null;
  }

  static List<GalleryBylineItem> _fromTagGroups(
    List<TagGroup> groups, {
    required bool translate,
  }) {
    final result = <GalleryBylineItem>[];
    final seen = <String>{};

    for (final wantNs in _creatorNamespaceOrder) {
      for (final group in groups) {
        final groupNs = (group.tagType ?? '').trim().toLowerCase();
        for (final tag in group.galleryTags) {
          final ns = tag.type.trim().isNotEmpty
              ? tag.type.trim().toLowerCase()
              : groupNs;
          if (ns != wantNs) {
            continue;
          }
          final canonical = tag.title.trim();
          if (canonical.isEmpty) {
            continue;
          }
          final dedupKey = '$ns:${canonical.toLowerCase()}';
          if (!seen.add(dedupKey)) {
            continue;
          }
          final cleanedTrans = FavRuleMatcher.cleanTranslation(tag.tagTranslat);
          final label = translate && cleanedTrans.isNotEmpty
              ? cleanedTrans
              : canonical;
          result.add(
            GalleryBylineItem(
              displayLabel: label,
              primaryQuery: formatSimpleSearch('$ns:$canonical'),
              keywordQuery: formatKeywordSearch(label),
              copyName: label,
              role: _roleForNamespace(ns),
              source: GalleryBylineSource.tagGroup,
              namespace: ns,
              canonicalTag: canonical,
              translatedLabel: cleanedTrans.isNotEmpty ? cleanedTrans : canonical,
              vote: tag.vote ?? 0,
            ),
          );
        }
      }
    }

    return List<GalleryBylineItem>.unmodifiable(result);
  }

  static List<GalleryBylineItem> _fromApiTags(List<dynamic>? apiTags) {
    if (apiTags == null || apiTags.isEmpty) {
      return const <GalleryBylineItem>[];
    }
    final byNs = <String, List<String>>{
      for (final ns in _creatorNamespaceOrder) ns: <String>[],
    };
    final seen = <String>{};
    for (final raw in apiTags) {
      final str = raw?.toString().trim() ?? '';
      final idx = str.indexOf(':');
      if (idx <= 0) {
        continue;
      }
      final ns = str.substring(0, idx).trim().toLowerCase();
      if (!byNs.containsKey(ns)) {
        continue;
      }
      final key = str.substring(idx + 1).trim();
      if (key.isEmpty || !seen.add('$ns:${key.toLowerCase()}')) {
        continue;
      }
      byNs[ns]!.add(key);
    }

    final result = <GalleryBylineItem>[];
    for (final ns in _creatorNamespaceOrder) {
      for (final key in byNs[ns]!) {
        result.add(
          GalleryBylineItem(
            displayLabel: key,
            primaryQuery: formatSimpleSearch('$ns:$key'),
            keywordQuery: formatKeywordSearch(key),
            copyName: key,
            role: _roleForNamespace(ns),
            source: GalleryBylineSource.apiTags,
            namespace: ns,
            canonicalTag: key,
            translatedLabel: key,
          ),
        );
      }
    }
    return List<GalleryBylineItem>.unmodifiable(result);
  }

  static List<GalleryBylineItem> _fromSimpleTags(
    List<SimpleTag>? simpleTags, {
    required bool translate,
  }) {
    if (simpleTags == null || simpleTags.isEmpty) {
      return const <GalleryBylineItem>[];
    }
    final byNs = <String, List<GalleryBylineItem>>{
      for (final ns in _creatorNamespaceOrder) ns: <GalleryBylineItem>[],
    };
    final seen = <String>{};

    for (final tag in simpleTags) {
      final rawText = tag.text?.trim() ?? '';
      if (rawText.isEmpty) {
        continue;
      }
      var ns = tag.namespace?.trim().toLowerCase() ?? '';
      var key = rawText;

      final colonIdx = rawText.indexOf(':');
      if (colonIdx > 0) {
        final rawPrefix = rawText.substring(0, colonIdx).trim().toLowerCase();
        final resolvedPrefix = EHConst.prefixToNameSpaceMap[rawPrefix] ?? rawPrefix;
        if (ns.isEmpty) {
          ns = resolvedPrefix;
        }
        key = rawText.substring(colonIdx + 1).trim();
      }

      if (!byNs.containsKey(ns) || key.isEmpty) {
        continue;
      }
      if (!seen.add('$ns:${key.toLowerCase()}')) {
        continue;
      }

      var rawTrans = FavRuleMatcher.cleanTranslation(tag.translat ?? '');
      final transColon = rawTrans.indexOf(':');
      if (transColon > 0 && transColon <= 3) {
        rawTrans = rawTrans.substring(transColon + 1).trim();
      }
      final label = translate && rawTrans.isNotEmpty ? rawTrans : key;

      byNs[ns]!.add(
        GalleryBylineItem(
          displayLabel: label,
          primaryQuery: formatSimpleSearch('$ns:$key'),
          keywordQuery: formatKeywordSearch(label),
          copyName: label,
          role: _roleForNamespace(ns),
          source: GalleryBylineSource.simpleTags,
          namespace: ns,
          canonicalTag: key,
          translatedLabel: rawTrans.isNotEmpty ? rawTrans : key,
        ),
      );
    }

    final result = <GalleryBylineItem>[
      for (final ns in _creatorNamespaceOrder) ...byNs[ns]!,
    ];
    return List<GalleryBylineItem>.unmodifiable(result);
  }

  static List<GalleryBylineItem> _fromTitles({
    required String displayTitle,
    required String englishTitle,
  }) {
    final displayParts = GalleryTitleParts.parse(displayTitle);
    final hasSeparateEnglish =
        englishTitle.trim().isNotEmpty && englishTitle.trim() != displayTitle.trim();
    final englishParts =
        hasSeparateEnglish ? GalleryTitleParts.parse(englishTitle) : null;

    var circleTokens = GalleryTitleParts.splitCreatorTokens(displayParts.circle);
    var artistTokens = GalleryTitleParts.splitCreatorTokens(displayParts.artist);
    final enCircleTokens = englishParts != null
        ? GalleryTitleParts.splitCreatorTokens(englishParts.circle)
        : const <String>[];
    final enArtistTokens = englishParts != null
        ? GalleryTitleParts.splitCreatorTokens(englishParts.artist)
        : const <String>[];

    // If displayTitle yielded nothing (e.g. non-standard JP title) but
    // englishTitle has conventional `[Circle (Artist)]`, fall back to English.
    if (circleTokens.isEmpty && artistTokens.isEmpty) {
      circleTokens = enCircleTokens;
      artistTokens = enArtistTokens;
    }

    final items = <GalleryBylineItem>[];
    final seen = <String>{};

    void addTokens(
      List<String> tokens,
      List<String> enHints,
      GalleryBylineRole role,
    ) {
      final tryNs = role == GalleryBylineRole.group ? 'group' : 'artist';
      for (var i = 0; i < tokens.length; i++) {
        final token = tokens[i];
        if (!seen.add(token.toLowerCase())) {
          continue;
        }
        final keyword = formatKeywordSearch(token);
        if (keyword.isEmpty) {
          continue;
        }
        final pairedHint = i < enHints.length ? enHints[i] : null;
        final tryQuery = isAsciiTagCandidate(token)
            ? formatSimpleSearch('$tryNs:$token')
            : null;
        items.add(
          GalleryBylineItem(
            displayLabel: token,
            primaryQuery: keyword,
            keywordQuery: keyword,
            copyName: token,
            role: role,
            source: GalleryBylineSource.titleFallback,
            tryTagQuery: tryQuery,
            englishHint: pairedHint,
          ),
        );
      }
    }

    addTokens(circleTokens, enCircleTokens, GalleryBylineRole.group);
    addTokens(artistTokens, enArtistTokens, GalleryBylineRole.artist);
    return List<GalleryBylineItem>.unmodifiable(items);
  }
}
