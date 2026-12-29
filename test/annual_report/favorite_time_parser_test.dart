import 'package:eros_fe/common/parser/gallery_list_parser.dart';
import 'package:eros_fe/models/gallery_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart' show parseFragment;

String _favoritesCompactHtml({
  required String favTimeCell,
  String favNoteHtml = '<div class="glfnote">Note: 经典必看</div>',
  String nextHref = 'https://e-hentai.org/favorites.php?next=1001-2026',
  bool orderByFavorited = true,
}) {
  final favSelected = orderByFavorited ? 'selected="selected"' : '';
  final pubSelected = orderByFavorited ? '' : 'selected="selected"';
  return '''
<!DOCTYPE html>
<html>
<body>
<div class="ido">
  <div class="nosel">
    <div><div>12</div><div></div><div>Favorites 0</div></div>
    <div><div>34</div><div></div><div>画师精选</div></div>
  </div>
  <div class="searchnav">
    <div>
      <select>
        <option value="f" $favSelected>Favorited</option>
        <option value="p" $pubSelected>Published</option>
      </select>
    </div>
    <div><a id="uprev" href="https://e-hentai.org/favorites.php?prev=2000">Prev</a></div>
    <div><a id="unext" href="$nextHref">Next</a></div>
    <div><a id="ulast" href="https://e-hentai.org/favorites.php?prev=1">Last</a></div>
    <div>
      <select>
        <option value="m">Minimal</option>
        <option value="l" selected="selected">Compact</option>
      </select>
    </div>
  </div>
  <table class="itg gltc">
    <tbody>
      <tr><th>Category</th><th>Published</th><th>Title</th><th>Favorited</th></tr>
      <tr>
        <td class="gl1c glcat"><div>Doujinshi</div></td>
        <td class="gl2c">
          <div><div><img data-src="https://ehgt.org/t/aa/bb/cover.jpg" style="height:300px;width:210px"></div></div>
          <div>
            <div id="posted_123456" title="画师精选" style="border-color:#f00">2026-07-01 08:30</div>
            <div class="ir" style="background-position:-16px -1px">
              <div></div><div><div></div><div>48 pages</div></div>
            </div>
          </div>
        </td>
        <td class="gl3c glname">
          <a href="https://e-hentai.org/g/123456/abcdef1234/">
            <div class="glink">[CircleX (ArtistY)] Sample Title [Chinese]</div>
            <div>
              <div class="gt" title="language:chinese">chinese</div>
              <div class="gt" title="artist:artisty">artisty</div>
              <div class="gt" title="female:stockings">stockings</div>
            </div>
          </a>
          $favNoteHtml
        </td>
        $favTimeCell
      </tr>
    </tbody>
  </table>
</div>
</body>
</html>
''';
}

void main() {
  group('favorites.php favTime parser', () {
    test('parses sibling div Favorited UTC timestamp in Compact view', () {
      final html = _favoritesCompactHtml(
        favTimeCell:
            '<td class="gl4c glhide"><div>Favorited:</div><div>2026-08-15 14:32</div></td>',
      );
      final list = parseGalleryListOfFav(html);
      expect(list.gallerys, hasLength(1));
      final item = list.gallerys!.single;
      expect(item.gid, '123456');
      expect(item.token, 'abcdef1234');
      expect(item.favcat, '1');
      expect(item.favTitle, '画师精选');
      expect(item.favNote, '经典必看');
      expect(item.filecount, '48');
      expect(
        item.favTime,
        DateTime.utc(2026, 8, 15, 14, 32).millisecondsSinceEpoch,
      );
      expect(item.simpleTags, hasLength(3));
      expect(item.simpleTags![1].namespace, 'artist');
      expect(item.simpleTags![2].namespace, 'female');
      expect(list.favList, hasLength(2));
      expect(list.favList![1].totNum, 34);
      expect(list.nextGid, '1001-2026');
    });

    test('parses inline Favorited text and br-separated variants', () {
      final variants = <String>[
        '<td class="gl4c"><div>Favorited: 2025-12-31 23:59</div></td>',
        '<td class="gl4c"><span>FAVORITED:<br>2025-12-31 23:59</span></td>',
        '<td><div><div>Favorited:</div><div>2025-12-31 23:59</div></div></td>',
      ];
      final expected = DateTime.utc(2025, 12, 31, 23, 59).millisecondsSinceEpoch;
      for (final cell in variants) {
        final list = parseGalleryListOfFav(_favoritesCompactHtml(favTimeCell: cell));
        expect(list.gallerys!.single.favTime, expected);
      }
    });

    test('returns null on malformed or missing Favorited time without throwing', () {
      final badCells = <String>[
        '<td class="gl4c"><div>Favorited:</div><div>2026-99-99 25:61</div></td>',
        '<td class="gl4c"><div>Favorited:</div><div>not-a-date</div></td>',
        '<td class="gl4c"><div>uploader_name</div><div>48 pages</div></td>',
      ];
      for (final cell in badCells) {
        final list = parseGalleryListOfFav(_favoritesCompactHtml(favTimeCell: cell));
        expect(list.gallerys, hasLength(1));
        expect(list.gallerys!.single.favTime, isNull);
        expect(list.gallerys!.single.gid, '123456');
      }
    });

    test('does not populate favTime when isFavorite is false', () {
      final html = _favoritesCompactHtml(
        favTimeCell:
            '<td class="gl4c glhide"><div>uploader</div><div>48 pages</div></td>',
      );
      final list = parseGalleryList(html, isFavorite: false);
      expect(list.gallerys!.single.favTime, isNull);
    });

    test('parseFavoriteTimeMs ignores posted timestamp in earlier cells', () {
      final row = parseFragment('''
<table><tbody><tr>
  <td class="gl2c"><div id="posted_1">2020-01-01 00:00</div></td>
  <td class="gl4c"><div>Favorited:</div><div>2026-03-04 05:06</div></td>
</tr></tbody></table>
''').querySelector('tr')!;
      expect(
        parseFavoriteTimeMs(row),
        DateTime.utc(2026, 3, 4, 5, 6).millisecondsSinceEpoch,
      );
    });

    test('parses real E-Hentai/ExHentai glfav <p>date<br>time</p> and br/no-space variants', () {
      final expected =
          DateTime.utc(2026, 12, 20, 15, 32).millisecondsSinceEpoch;
      final realVariants = <String>[
        '<td class="glfav"><p>2026-12-20<br>15:32</p></td>',
        '<td class="glfav">2026-12-20<br/>15:32</td>',
        '<td class="glfav"><div>2026-12-20</div><div>15:32</div></td>',
        '<td class="glfav">2026-12-2015:32</td>',
        '<td class="glfc"><p>2026-12-20<br />15:32</p></td>',
        '<td class="glf2c">2026-12-20 15:32</td>',
        '<td><p>2026-12-20<br>15:32</p></td>',
      ];
      for (final cell in realVariants) {
        final list = parseGalleryListOfFav(
          _favoritesCompactHtml(favTimeCell: cell),
        );
        expect(list.gallerys, hasLength(1), reason: 'cell=$cell');
        expect(list.gallerys!.single.favTime, expected, reason: 'cell=$cell');
      }
    });

    test('extracts next cursor from multi-query URL and supports HTML5 boolean selected', () {
      final html = _favoritesCompactHtml(
        favTimeCell: '<td class="glfav"><p>2026-12-20<br>15:32</p></td>',
        nextHref:
            'https://exhentai.org/favorites.php?next=1001-2026&inline_set=fs_f',
      ).replaceAll('selected="selected"', 'selected');

      expect(isFavoriteOrder(html), isTrue);
      final list = parseGalleryListOfFav(html);
      expect(list.nextGid, '1001-2026');
    });
  });

  group('GalleryProvider favTime & localFavTime backwards compatibility', () {
    test('deserializes legacy JSON without favTime/localFavTime as null', () {
      final legacy = <String, dynamic>{
        'gid': '999',
        'token': 'tok',
        'englishTitle': 'Legacy Gallery',
        'lastViewTime': 1700000000000,
      };
      final parsed = GalleryProvider.fromJson(legacy);
      expect(parsed.gid, '999');
      expect(parsed.favTime, isNull);
      expect(parsed.localFavTime, isNull);
      expect(parsed.toJson().containsKey('favTime'), isFalse);
      expect(parsed.toJson().containsKey('localFavTime'), isFalse);
    });

    test('round-trips favTime and localFavTime through JSON and clone', () {
      const provider = GalleryProvider(
        gid: '1000',
        favTime: 1750000000000,
        localFavTime: 1755000000000,
      );
      final encoded = provider.toJson();
      expect(encoded['favTime'], 1750000000000);
      expect(encoded['localFavTime'], 1755000000000);
      final restored = GalleryProvider.fromJson(encoded);
      expect(restored, provider);
      expect(restored.clone(), provider);
    });
  });
}
