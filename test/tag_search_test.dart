import 'package:eros_fe/utils/tag_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formats header and tag list artist names identically', () {
    for (final name in ['artist name', '"artist name"', '""artist name""']) {
      expect(formatSimpleSearch('artist:$name'), 'artist:"artist name\$"');
    }
  });

  test('does not wrap an already formatted search twice', () {
    expect(
      formatSimpleSearch('artist:"artist name\$"'),
      'artist:"artist name\$"',
    );
  });

  test('escapes internal quotes and preserves colons inside a name', () {
    expect(
      formatSimpleSearch('artist:an "artist": name'),
      r'artist:"an \"artist\": name$"',
    );
    expect(
      formatSimpleSearch(r'artist:"an \"artist\": name$"'),
      r'artist:"an \"artist\": name$"',
    );
  });

  test('formats group and uploader searches', () {
    expect(formatSimpleSearch('group:circle name'), 'group:"circle name\$"');
    expect(formatSimpleSearch('cosplayer:chizu'), 'cosplayer:"chizu\$"');
    expect(formatSimpleSearch('uploader:"user name"'), 'uploader:"user name"');
    expect(
      formatSimpleSearch('uploader:user "alias" name'),
      r'uploader:"user \"alias\" name"',
    );
  });

  test('leaves empty and unrecognised searches unchanged', () {
    for (final query in ['', 'artist:', 'artist:""', 'plain search', 'unknown:"name"']) {
      expect(formatSimpleSearch(query), query);
    }
  });

  group('formatKeywordSearch', () {
    test('leaves single tokens unquoted and strips trailing dollar and quotes', () {
      expect(formatKeywordSearch('駄ネギ'), '駄ネギ');
      expect(formatKeywordSearch(r'  "x2rd$"  '), 'x2rd');
      expect(formatKeywordSearch('fearx'), 'fearx');
    });

    test('quotes multi-word or colon-containing keywords safely', () {
      expect(formatKeywordSearch('BYUK CHANG-HO'), '"BYUK CHANG-HO"');
      expect(formatKeywordSearch('foo:bar'), '"foo:bar"');
      expect(formatKeywordSearch('  "bad"   name  '), '"bad name"');
    });
  });

  group('parseNamespacedTagSearch', () {
    test('parses single tag queries including short prefixes and strips outer parens', () {
      final artist = parseNamespacedTagSearch('artist:"ririy\$"');
      expect(artist, isNotNull);
      expect(artist!.namespace, 'artist');
      expect(artist.rawTag, 'ririy');
      expect(artist.fallbackKeyword, 'ririy');

      final shortGroup = parseNamespacedTagSearch('g:"melon no hoshiboshi\$"');
      expect(shortGroup, isNotNull);
      expect(shortGroup!.namespace, 'group');
      expect(shortGroup.fallbackKeyword, 'melon no hoshiboshi');

      final parenWrapped = parseNamespacedTagSearch('artist:"(x2rd)\$"');
      expect(parenWrapped, isNotNull);
      expect(parenWrapped!.fallbackKeyword, 'x2rd');
    });

    test('returns null for multi-term, uploader, or plain keyword queries', () {
      expect(
        parseNamespacedTagSearch('artist:"a\$" female:"big breasts\$"'),
        isNull,
      );
      expect(parseNamespacedTagSearch('uploader:"TakaradaC"'), isNull);
      expect(parseNamespacedTagSearch('plain keyword'), isNull);
    });
  });
}
