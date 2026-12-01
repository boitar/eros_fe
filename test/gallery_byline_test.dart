import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:eros_fe/common/controller/quicksearch_controller.dart';
import 'package:eros_fe/common/controller/tag_trans_controller.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/parser/gallery_list_parser.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/base/eh_models.dart';
import 'package:eros_fe/pages/gallery/view/sliver/gallery_byline_sheet.dart';
import 'package:eros_fe/pages/gallery/view/sliver/gallery_hero.dart';
import 'package:eros_fe/pages/tab/controller/search_page_controller.dart';
import 'package:eros_fe/pages/tab/view/list/tab_base.dart';
import 'package:eros_fe/pages/tab/view/search_page.dart';
import 'package:eros_fe/store/db/entity/tag_translat.dart';
import 'package:eros_fe/utils/gallery_byline.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:isar_community/isar.dart';

import 'support/waterfall_fixture.dart';

class _FakeLookup implements GalleryBylineTagLookup {
  _FakeLookup({
    this.byKey = const <String, List<TagTranslat>>{},
    this.byName = const <String, List<TagTranslat>>{},
    this.delay,
  });

  final Map<String, List<TagTranslat>> byKey;
  final Map<String, List<TagTranslat>> byName;
  final Completer<void>? delay;

  @override
  Future<List<TagTranslat>> findCreatorTagsByKey(String rawKey) async {
    if (delay != null) {
      await delay!.future;
    }
    return byKey[rawKey.trim().toLowerCase()] ?? const <TagTranslat>[];
  }

  @override
  Future<List<TagTranslat>> findCreatorTagsByName(String displayName) async {
    if (delay != null) {
      await delay!.future;
    }
    return byName[displayName.trim()] ?? const <TagTranslat>[];
  }
}

Widget _host(Widget child, {Locale locale = const Locale('zh', 'CN')}) =>
    CupertinoApp(
      locale: locale,
      supportedLocales: L10n.delegate.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        L10n.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      home: CupertinoPageScaffold(
        child: SafeArea(
          child: Center(
            child: SizedBox(width: 360, child: child),
          ),
        ),
      ),
    );

File? _findMacOsIsarDylib() {
  final cfgFile = File('.dart_tool/package_config.json');
  if (!Platform.isMacOS || !cfgFile.existsSync()) {
    return null;
  }
  final cfg = jsonDecode(cfgFile.readAsStringSync()) as Map<String, dynamic>;
  final packages = (cfg['packages'] as List<dynamic>?) ?? const <dynamic>[];
  for (final entry in packages) {
    final map = entry as Map<String, dynamic>;
    if (map['name'] == 'isar_community_flutter_libs') {
      var rawRoot = map['rootUri'] as String;
      if (!rawRoot.endsWith('/')) {
        rawRoot = '$rawRoot/';
      }
      final rootUri = cfgFile.uri.resolve(rawRoot);
      final candidate = File.fromUri(rootUri.resolve('macos/libisar.dylib'));
      if (candidate.existsSync()) {
        return candidate;
      }
    }
  }
  return null;
}

void main() {
  setUp(registerWaterfallFixture);
  tearDown(Get.reset);

  group('GalleryBylineResolver unit tests', () {
    test('L1 tagGroup resolves recording case with translated display and canonical query', () {
      const provider = GalleryProvider(
        gid: '4367975',
        englishTitle: '[無名老圖]ドラコ・マルフォイと巨〇の屋敷しもべ妖精 [Chinese]',
        tagGroup: <TagGroup>[
          TagGroup(
            tagType: 'artist',
            galleryTags: <GalleryTag>[
              GalleryTag(
                title: 'miwerjooggetser',
                type: 'artist',
                tagTranslat: '無名老圖',
              ),
            ],
          ),
        ],
      );

      final translated = GalleryBylineResolver.resolveSync(
        provider: provider,
        displayTitle: provider.englishTitle!,
        translateTags: true,
      );
      expect(translated, hasLength(1));
      expect(translated.single.displayLabel, '無名老圖');
      expect(translated.single.primaryQuery, 'artist:"miwerjooggetser\$"');
      expect(translated.single.keywordQuery, '無名老圖');
      expect(translated.single.isVerifiedTag, isTrue);

      final raw = GalleryBylineResolver.resolveSync(
        provider: provider,
        displayTitle: provider.englishTitle!,
        translateTags: false,
      );
      expect(raw.single.displayLabel, 'miwerjooggetser');
      expect(raw.single.primaryQuery, 'artist:"miwerjooggetser\$"');
    });

    test('L1 tagGroup preserves group, artist, and cosplayer independently', () {
      const groupAndArtist = GalleryProvider(
        gid: '1',
        englishTitle: '[Melon no Hoshiboshi (Hoshiduki Melon)] Title',
        japaneseTitle: '[めろんの星々 (星月めろん)] タイトル',
        tagGroup: <TagGroup>[
          TagGroup(
            tagType: 'group',
            galleryTags: <GalleryTag>[
              GalleryTag(
                title: 'melon no hoshiboshi',
                type: 'group',
                tagTranslat: 'めろんの星々',
              ),
            ],
          ),
          TagGroup(
            tagType: 'artist',
            galleryTags: <GalleryTag>[
              GalleryTag(
                title: 'hoshiduki melon',
                type: 'artist',
                tagTranslat: '星月めろん',
              ),
            ],
          ),
        ],
      );
      final items = GalleryBylineResolver.resolveSync(
        provider: groupAndArtist,
        displayTitle: groupAndArtist.japaneseTitle!,
        translateTags: true,
      );
      expect(items.map((e) => e.displayLabel), ['めろんの星々', '星月めろん']);
      expect(
        items.map((e) => e.primaryQuery),
        ['group:"melon no hoshiboshi\$"', 'artist:"hoshiduki melon\$"'],
      );

      // Group-only single bracket gallery: must search group:, NOT artist:
      const groupOnly = GalleryProvider(
        gid: '4369626',
        englishTitle: '[Hachihachihachi] Title',
        tagGroup: <TagGroup>[
          TagGroup(
            tagType: 'group',
            galleryTags: <GalleryTag>[
              GalleryTag(
                title: 'hachihachihachi',
                type: 'group',
                tagTranslat: '蜂蜂蜂',
              ),
            ],
          ),
        ],
      );
      final gItems = GalleryBylineResolver.resolveSync(
        provider: groupOnly,
        displayTitle: groupOnly.englishTitle!,
        translateTags: true,
      );
      expect(gItems.single.primaryQuery, 'group:"hachihachihachi\$"');

      // Cosplay gallery without leading [...] still produces cosplayer byline
      const cosplay = GalleryProvider(
        gid: '4369560',
        englishTitle: 'Kouun - Mayoi',
        tagGroup: <TagGroup>[
          TagGroup(
            tagType: 'cosplayer',
            galleryTags: <GalleryTag>[
              GalleryTag(
                title: 'kouun',
                type: 'cosplayer',
                tagTranslat: 'Kouun',
              ),
            ],
          ),
        ],
      );
      final cItems = GalleryBylineResolver.resolveSync(
        provider: cosplay,
        displayTitle: cosplay.englishTitle!,
        translateTags: true,
      );
      expect(cItems, hasLength(1));
      expect(cItems.single.primaryQuery, 'cosplayer:"kouun\$"');
      expect(cItems.single.role, GalleryBylineRole.cosplayer);
    });

    test('L2 simpleTags uses preserved namespace before detail HTML arrives', () {
      const provider = GalleryProvider(
        gid: '4369000',
        englishTitle: '[ririy] サウナイオリ',
        simpleTags: <SimpleTag>[
          SimpleTag(
            text: 'lilil',
            translat: 'ririy',
            namespace: 'artist',
          ),
          SimpleTag(
            text: 'blue archive',
            translat: '蔚蓝档案',
            namespace: 'parody',
          ),
        ],
      );

      final items = GalleryBylineResolver.resolveSync(
        provider: provider,
        displayTitle: provider.englishTitle!,
        translateTags: true,
      );
      expect(items, hasLength(1));
      expect(items.single.source, GalleryBylineSource.simpleTags);
      expect(items.single.primaryQuery, 'artist:"lilil\$"');
      expect(items.single.displayLabel, 'ririy');
    });

    test('parseGalleryList preserves div.gt title namespace on SimpleTag', () {
      const html = '''
<html><body><table><tbody>
<tr>
  <td class="gl1c glcat"><div>Artist CG</div></td>
  <td class="gl2c">
    <div>
      <div><img src="https://ehgt.org/t/a.jpg" style="height:300px;width:210px"></div>
      <div id="posted_4369000">2026-11-30 12:00</div>
      <div class="ir" style="background-position:0px -1px"></div>
    </div>
  </td>
  <td class="gl3c glname">
    <a href="https://e-hentai.org/g/4369000/abcdef1234/">
      <div class="glink">[ririy] サウナイオリ</div>
      <div>
        <div class="gt" title="artist:lilil">lilil</div>
        <div class="gt" title="group:tetsukazuno ao.">tetsukazuno ao.</div>
        <div class="gt" title="female:sole female">f:sole female</div>
      </div>
    </a>
  </td>
  <td class="gl4c glhide"><div>uploader1</div><div>12 pages</div></td>
</tr>
</tbody></table></body></html>
''';
      final parsed = parseGalleryList(html);
      expect(parsed.gallerys, hasLength(1));
      final tags = parsed.gallerys!.single.simpleTags!;
      expect(tags[0].text, 'lilil');
      expect(tags[0].namespace, 'artist');
      expect(tags[1].text, 'tetsukazuno ao.');
      expect(tags[1].namespace, 'group');
      expect(tags[2].text, 'f:sole female');
      expect(tags[2].namespace, 'female');
    });

    test('L4 untagged titles safely downgrade to plain keyword and gate tryTagQuery to ASCII only', () {
      // CJK untagged gallery (recording history case: 駄ネギ)
      const cjkUntagged = GalleryProvider(
        gid: '4367573',
        englishTitle: '[駄ネギ] 牛鬼絞り 差分',
        tagGroup: <TagGroup>[],
      );
      final cjkItems = GalleryBylineResolver.resolveSync(
        provider: cjkUntagged,
        displayTitle: cjkUntagged.englishTitle!,
        translateTags: true,
      );
      expect(cjkItems, hasLength(1));
      expect(cjkItems.single.primaryQuery, '駄ネギ');
      expect(cjkItems.single.isVerifiedTag, isFalse);
      expect(cjkItems.single.canTryAsTag, isFalse);

      // ASCII untagged bracket gallery ([BBYG(x2rd)])
      const asciiUntagged = GalleryProvider(
        gid: '4369454',
        englishTitle: '[BBYG(x2rd)] SEEDBED苗床(CN) 01-02 【72P】',
        tagGroup: <TagGroup>[],
      );
      final asciiItems = GalleryBylineResolver.resolveSync(
        provider: asciiUntagged,
        displayTitle: asciiUntagged.englishTitle!,
        translateTags: true,
      );
      expect(asciiItems.map((e) => e.displayLabel), ['BBYG', 'x2rd']);
      expect(asciiItems.map((e) => e.primaryQuery), ['BBYG', 'x2rd']);
      expect(asciiItems[0].tryTagQuery, 'group:"BBYG\$"');
      expect(asciiItems[1].tryTagQuery, 'artist:"x2rd\$"');

      // Non-author prefix without tags ([PIXIV] ...) -> no fake byline!
      const pixivUntagged = GalleryProvider(
        gid: '4369052',
        englishTitle: '[PIXIV] 凩秋QaQ (112349563) 2026.11 [AI Generated]',
        tagGroup: <TagGroup>[],
      );
      expect(
        GalleryBylineResolver.resolveSync(
          provider: pixivUntagged,
          displayTitle: pixivUntagged.englishTitle!,
          translateTags: true,
        ),
        isEmpty,
      );
    });

    test('L3b async enrichment upgrades unique matches and refuses ambiguous names', () async {
      const provider = GalleryProvider(
        gid: '4369523',
        englishTitle: '[BYUK CHANG-HO & UREC] Title [Chinese]',
        tagGroup: <TagGroup>[],
      );
      final syncItems = GalleryBylineResolver.resolveSync(
        provider: provider,
        displayTitle: provider.englishTitle!,
        translateTags: true,
      );
      final lookup = _FakeLookup(
        byKey: <String, List<TagTranslat>>{
          'urec': <TagTranslat>[
            TagTranslat(namespace: 'artist', key: 'urec', name: 'UREC'),
          ],
        },
      );
      final enriched = await GalleryBylineResolver.enrichWithLocalDb(
        items: syncItems,
        lookup: lookup,
        translateTags: true,
      );
      expect(enriched, hasLength(2));
      expect(enriched[0].primaryQuery, '"BYUK CHANG-HO"');
      expect(enriched[0].isVerifiedTag, isFalse);
      expect(enriched[1].primaryQuery, 'artist:"urec\$"');
      expect(enriched[1].isVerifiedTag, isTrue);

      // Ambiguous CJK display name present in both artist and group stays safe keyword.
      const dupProvider = GalleryProvider(
        gid: '99',
        englishTitle: '[一本杭] Title',
        tagGroup: <TagGroup>[],
      );
      final dupSync = GalleryBylineResolver.resolveSync(
        provider: dupProvider,
        displayTitle: dupProvider.englishTitle!,
        translateTags: true,
      );
      final dupEnriched = await GalleryBylineResolver.enrichWithLocalDb(
        items: dupSync,
        lookup: _FakeLookup(
          byName: <String, List<TagTranslat>>{
            '一本杭': <TagTranslat>[
              TagTranslat(namespace: 'group', key: 'ippongui', name: '一本杭'),
              TagTranslat(namespace: 'artist', key: 'ippongui', name: '一本杭'),
            ],
          },
        ),
        translateTags: true,
      );
      expect(dupEnriched.single.isVerifiedTag, isFalse);
      expect(dupEnriched.single.primaryQuery, '一本杭');
    });

    test('real Isar creator lookup & search history translation filter work accurately', () async {
      final dylib = _findMacOsIsarDylib();
      if (dylib == null) {
        return;
      }
      await Isar.initializeIsarCore(
        libraries: <Abi, String>{Abi.current(): dylib.path},
      );
      final tempDir = await Directory.systemTemp.createTemp('byline_isar_test_');
      final isar = await Isar.open(
        <CollectionSchema<dynamic>>[TagTranslatSchema],
        directory: tempDir.path,
        name: 'byline_test',
      );
      addTearDown(() async {
        if (isar.isOpen) {
          await isar.close(deleteFromDisk: true);
        }
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      await isar.writeTxn(() async {
        await isar.tagTranslats.putAllByKeyNamespace(<TagTranslat>[
          TagTranslat(
            namespace: 'artist',
            key: 'miwerjooggetser',
            name: '無名老圖',
          ),
          TagTranslat(
            namespace: 'group',
            key: 'hachihachihachi',
            name: '蜂蜂蜂',
          ),
          TagTranslat(namespace: 'artist', key: 'twinbox', name: 'TwinBox'),
          TagTranslat(namespace: 'group', key: 'twinbox', name: 'TwinBox'),
        ]);
      });

      isarHelper.isar = isar;
      final tagTransCtrl = TagTransController();

      // Exact hash lookups
      final byKey = await isarHelper.findCreatorTagsByKey('Hachihachihachi');
      expect(byKey.single.namespace, 'group');
      expect(byKey.single.key, 'hachihachihachi');

      final byName = await isarHelper.findCreatorTagsByName('無名老圖');
      expect(byName.single.namespace, 'artist');
      expect(byName.single.key, 'miwerjooggetser');

      // Search history translation must NOT fake "作者:無名老圖" or "作者:pixiv"
      expect(
        await tagTransCtrl.getTranTagWithNameSpaseAuto(
          'artist:"miwerjooggetser\$"',
        ),
        '作者:無名老圖',
      );
      expect(
        await tagTransCtrl.getTranTagWithNameSpaseAuto('artist:"無名老圖\$"'),
        isNull,
      );
      expect(
        await tagTransCtrl.getTranTagWithNameSpaseAuto('artist:"PIXIV\$"'),
        isNull,
      );
      expect(
        await tagTransCtrl.getTranTagWithNameSpaseAuto('uploader:"米凯拉的卫兵"'),
        '上传者:米凯拉的卫兵',
      );
    });
  });

  group('GalleryHeroByline & Option C widget tests', () {
    testWidgets('circle and artist segments are independently clickable and long-press opens State A popover', (tester) async {
      final searches = <(String, String?)>[];
      var openedTagInfo = 0;

      const provider = GalleryProvider(
        gid: '100',
        englishTitle: '[Melon no Hoshiboshi (Hoshiduki Melon)] Title',
        tagGroup: <TagGroup>[
          TagGroup(
            tagType: 'group',
            galleryTags: <GalleryTag>[
              GalleryTag(
                title: 'melon no hoshiboshi',
                type: 'group',
                tagTranslat: 'めろんの星々',
              ),
            ],
          ),
          TagGroup(
            tagType: 'artist',
            galleryTags: <GalleryTag>[
              GalleryTag(
                title: 'hoshiduki melon',
                type: 'artist',
                tagTranslat: '星月めろん',
              ),
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        _host(
          GalleryHeroByline(
            provider: provider,
            displayTitle: provider.englishTitle!,
            translateTags: true,
            onSearch: (q, {fallbackKeyword}) =>
                searches.add((q, fallbackKeyword)),
            onOpenTagInfo: (_, _) => openedTagInfo++,
          ),
        ),
      );

      // Tap circle
      await tester.tap(find.text('めろんの星々'));
      await tester.pump();
      expect(searches.last, ('group:"melon no hoshiboshi\$"', 'めろんの星々'));

      // Tap artist
      await tester.tap(find.text('星月めろん'));
      await tester.pump();
      expect(searches.last, ('artist:"hoshiduki melon\$"', '星月めろん'));

      // Long-press artist -> State A popover
      await tester.longPress(find.text('星月めろん'));
      await tester.pumpAndSettle();
      expect(find.byKey(kBylinePopoverSurfaceKey), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('byline-popover-primary')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('byline-popover-keyword')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('byline-popover-tag-info')), findsOneWidget);

      // Tap keyword fallback inside popover
      await tester.tap(find.byKey(const ValueKey<String>('byline-popover-keyword')));
      await tester.pumpAndSettle();
      expect(searches.last, ('星月めろん', null));

      // Reopen popover and tap Tag details
      await tester.longPress(find.text('星月めろん'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('byline-popover-tag-info')));
      await tester.pumpAndSettle();
      expect(openedTagInfo, 1);
    });

    testWidgets('State B long-press hides try-tag row for CJK untagged and shows it for ASCII untagged', (tester) async {
      final searches = <(String, String?)>[];

      // 1) CJK untagged: 駄ネギ -> NO try-tag row
      const cjkProvider = GalleryProvider(
        gid: '4367573',
        englishTitle: '[駄ネギ] 牛鬼絞り 差分',
        tagGroup: <TagGroup>[],
      );
      await tester.pumpWidget(
        _host(
          GalleryHeroByline(
            provider: cjkProvider,
            displayTitle: cjkProvider.englishTitle!,
            translateTags: true,
            onSearch: (q, {fallbackKeyword}) =>
                searches.add((q, fallbackKeyword)),
          ),
        ),
      );

      await tester.longPress(find.text('駄ネギ'));
      await tester.pumpAndSettle();
      expect(find.byKey(kBylinePopoverSurfaceKey), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('byline-popover-primary')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('byline-popover-try-tag')), findsNothing);
      expect(find.byKey(const ValueKey<String>('byline-popover-tag-info')), findsNothing);

      // Dismiss popover
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      // 2) ASCII untagged: [BBYG(x2rd)] -> shows try-tag row
      const asciiProvider = GalleryProvider(
        gid: '4369454',
        englishTitle: '[BBYG(x2rd)] SEEDBED苗床(CN)',
        tagGroup: <TagGroup>[],
      );
      await tester.pumpWidget(
        _host(
          GalleryHeroByline(
            provider: asciiProvider,
            displayTitle: asciiProvider.englishTitle!,
            translateTags: true,
            onSearch: (q, {fallbackKeyword}) =>
                searches.add((q, fallbackKeyword)),
          ),
        ),
      );

      await tester.longPress(find.text('x2rd'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('byline-popover-try-tag')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('byline-popover-try-tag')));
      await tester.pumpAndSettle();
      expect(searches.last, ('artist:"x2rd\$"', 'x2rd'));
    });

    testWidgets('3+ creators show inline 2 + more button opening grouped creators sheet', (tester) async {
      final searches = <(String, String?)>[];
      const anthology = GalleryProvider(
        gid: '4353929',
        englishTitle: '[Anthology] Title',
        tagGroup: <TagGroup>[
          TagGroup(
            tagType: 'artist',
            galleryTags: <GalleryTag>[
              GalleryTag(title: 'pochitaro', type: 'artist', tagTranslat: 'ぽちたろ'),
              GalleryTag(title: 'tou', type: 'artist', tagTranslat: 'トウ'),
              GalleryTag(title: 'muro', type: 'artist', tagTranslat: 'MURO'),
              GalleryTag(title: 'momokumo', type: 'artist', tagTranslat: '桃雲'),
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        _host(
          GalleryHeroByline(
            provider: anthology,
            displayTitle: anthology.englishTitle!,
            translateTags: true,
            onSearch: (q, {fallbackKeyword}) =>
                searches.add((q, fallbackKeyword)),
          ),
        ),
      );

      expect(find.text('ぽちたろ'), findsOneWidget);
      expect(find.text('トウ'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('gallery-byline-more')), findsOneWidget);
      expect(find.text('全部 4 位'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('gallery-byline-more')));
      await tester.pumpAndSettle();
      expect(find.byKey(kBylineCreatorsSheetKey), findsOneWidget);
      expect(find.text('桃雲'), findsOneWidget);

      await tester.tap(find.text('桃雲'));
      await tester.pumpAndSettle();
      expect(searches.last, ('artist:"momokumo\$"', '桃雲'));
    });

    testWidgets('instant tap awaits in-flight async Isar enrichment before searching', (tester) async {
      final gate = Completer<void>();
      final searches = <(String, String?)>[];
      const provider = GalleryProvider(
        gid: '777',
        englishTitle: '[urec] Title',
        tagGroup: <TagGroup>[],
      );

      await tester.pumpWidget(
        _host(
          GalleryHeroByline(
            provider: provider,
            displayTitle: provider.englishTitle!,
            translateTags: true,
            tagLookup: _FakeLookup(
              delay: gate,
              byKey: <String, List<TagTranslat>>{
                'urec': <TagTranslat>[
                  TagTranslat(namespace: 'artist', key: 'urec', name: 'UREC'),
                ],
              },
            ),
            onSearch: (q, {fallbackKeyword}) =>
                searches.add((q, fallbackKeyword)),
          ),
        ),
      );

      // Tap while async DB check is still pending
      await tester.tap(find.text('urec'));
      await tester.pump();
      expect(searches, isEmpty);

      gate.complete();
      await tester.pumpAndSettle();
      expect(searches, [('artist:"urec\$"', 'UREC')]);
    });

    test('enrichWithLocalDbDetailed preserves source-index mapping across deduplication', () async {
      const provider = GalleryProvider(
        gid: '778',
        englishTitle: '[AliasA, AliasB, SecondArtist, UntrackedArtist] Title',
        tagGroup: <TagGroup>[],
      );
      final syncItems = GalleryBylineResolver.resolveSync(
        provider: provider,
        displayTitle: provider.englishTitle!,
        translateTags: true,
      );
      expect(syncItems.map((e) => e.displayLabel), [
        'AliasA',
        'AliasB',
        'SecondArtist',
        'UntrackedArtist',
      ]);

      final result = await GalleryBylineResolver.enrichWithLocalDbDetailed(
        items: syncItems,
        translateTags: true,
        lookup: _FakeLookup(
          byKey: <String, List<TagTranslat>>{
            'aliasa': <TagTranslat>[
              TagTranslat(namespace: 'artist', key: 'canonical_a', name: '甲老师'),
            ],
            'aliasb': <TagTranslat>[
              TagTranslat(namespace: 'artist', key: 'canonical_a', name: '甲老师'),
            ],
            'secondartist': <TagTranslat>[
              TagTranslat(namespace: 'artist', key: 'canonical_b', name: '乙老师'),
            ],
          },
        ),
      );

      // Deduplicated display list collapses AliasA + AliasB -> length 3.
      expect(result.items.map((e) => e.displayLabel), [
        '甲老师',
        '乙老师',
        'UntrackedArtist',
      ]);

      // Stable source-index mapping never shifts index 2 to UntrackedArtist.
      expect(
        result.itemForSourceIndex(0, fallback: syncItems[0]).primaryQuery,
        'artist:"canonical_a\$"',
      );
      expect(
        result.itemForSourceIndex(1, fallback: syncItems[1]).primaryQuery,
        'artist:"canonical_a\$"',
      );
      expect(
        result.itemForSourceIndex(2, fallback: syncItems[2]).primaryQuery,
        'artist:"canonical_b\$"',
      );
      expect(
        result.itemForSourceIndex(3, fallback: syncItems[3]).primaryQuery,
        'UntrackedArtist',
      );
    });

    testWidgets('tap on deduplicated second segment during pending enrichment searches its canonical tag without index shift', (tester) async {
      final gate = Completer<void>();
      final searches = <(String, String?)>[];
      const provider = GalleryProvider(
        gid: '779',
        englishTitle: '[AliasA, AliasB, ThirdArtist] Title',
        tagGroup: <TagGroup>[],
      );

      await tester.pumpWidget(
        _host(
          GalleryHeroByline(
            provider: provider,
            displayTitle: provider.englishTitle!,
            translateTags: true,
            tagLookup: _FakeLookup(
              delay: gate,
              byKey: <String, List<TagTranslat>>{
                'aliasa': <TagTranslat>[
                  TagTranslat(namespace: 'artist', key: 'canonical_a', name: '甲老师'),
                ],
                'aliasb': <TagTranslat>[
                  TagTranslat(namespace: 'artist', key: 'canonical_a', name: '甲老师'),
                ],
                'thirdartist': <TagTranslat>[
                  TagTranslat(namespace: 'artist', key: 'canonical_c', name: '丙老师'),
                ],
              },
            ),
            onSearch: (q, {fallbackKeyword}) =>
                searches.add((q, fallbackKeyword)),
          ),
        ),
      );

      // Tap index 1 (AliasB) before enrichment finishes. After dedup, display
      // index 1 becomes ThirdArtist (丙老师), so indexing resolved[1] would have
      // searched canonical_c by mistake!
      await tester.tap(find.text('AliasB'));
      await tester.pump();
      expect(searches, isEmpty);

      gate.complete();
      await tester.pumpAndSettle();
      expect(searches, [('artist:"canonical_a\$"', '甲老师')]);
    });

    testWidgets('stale pre-enrichment button callback in the 1-frame window after enrichment still maps without index shift', (tester) async {
      final gate = Completer<void>();
      final searches = <(String, String?)>[];
      const provider = GalleryProvider(
        gid: '780',
        englishTitle: '[AliasA, AliasB, ThirdArtist] Title',
        tagGroup: <TagGroup>[],
      );

      await tester.pumpWidget(
        _host(
          GalleryHeroByline(
            provider: provider,
            displayTitle: provider.englishTitle!,
            translateTags: true,
            tagLookup: _FakeLookup(
              delay: gate,
              byKey: <String, List<TagTranslat>>{
                'aliasa': <TagTranslat>[
                  TagTranslat(namespace: 'artist', key: 'canonical_a', name: '甲老师'),
                ],
                'aliasb': <TagTranslat>[
                  TagTranslat(namespace: 'artist', key: 'canonical_a', name: '甲老师'),
                ],
                'thirdartist': <TagTranslat>[
                  TagTranslat(namespace: 'artist', key: 'canonical_c', name: '丙老师'),
                ],
              },
            ),
            onSearch: (q, {fallbackKeyword}) =>
                searches.add((q, fallbackKeyword)),
          ),
        ),
      );

      // Capture the stale button callback from the pre-enrichment build.
      final staleGesture = tester.widget<GestureDetector>(
        find.ancestor(
          of: find.text('AliasB'),
          matching: find.byType(GestureDetector),
        ),
      );

      // Resolve enrichment and flush microtasks WITHOUT pumping the next frame:
      // `_pendingEnrichment` is now null and `_items` is deduplicated to
      // `[甲老师, 丙老师]`, while the rendered tree still holds the old button.
      gate.complete();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));

      staleGesture.onTap!();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(searches, [('artist:"canonical_a\$"', '甲老师')]);

      await tester.pumpAndSettle();
      expect(find.text('甲老师'), findsOneWidget);
      expect(find.text('丙老师'), findsOneWidget);
    });

    testWidgets('TagSearchEmptyFallback renders and triggers on-demand keyword search', (tester) async {
      var tapped = 0;
      await tester.pumpWidget(
        _host(
          TagSearchEmptyFallback(
            query: 'artist:"ririy\$"',
            fallbackKeyword: 'ririy',
            onFallbackSearch: () => tapped++,
          ),
        ),
      );

      expect(find.text('未找到匹配的标签结果'), findsOneWidget);
      expect(find.textContaining('ririy'), findsWidgets);
      await tester.tap(
        find.byKey(const ValueKey<String>('search.tagFallbackKeywordButton')),
      );
      await tester.pump();
      expect(tapped, 1);
    });

    test('SearchPageController.resolveTagFallback activates only for single tag searches in gallery mode', () {
      final active = SearchPageController.resolveTagFallback(
        isFavoriteSearch: false,
        listType: ListType.gallery,
        searchText: 'artist:"ririy\$"',
        initialFallbackForQuery: 'artist:"ririy\$"',
        initialFallbackKeyword: 'Ririy',
      );
      expect(active, isNotNull);
      expect(active!.fallbackKeyword, 'Ririy');
      expect(active.formattedKeywordQuery, 'Ririy');

      // Parsed fallback works even without repository fallbackKeyword
      final parsed = SearchPageController.resolveTagFallback(
        isFavoriteSearch: false,
        listType: ListType.gallery,
        searchText: 'group:"melon no hoshiboshi\$"',
      );
      expect(parsed, isNotNull);
      expect(parsed!.fallbackKeyword, 'melon no hoshiboshi');
      expect(parsed.formattedKeywordQuery, '"melon no hoshiboshi"');

      // Favorite search or non-gallery listType must not activate
      expect(
        SearchPageController.resolveTagFallback(
          isFavoriteSearch: true,
          listType: ListType.gallery,
          searchText: 'artist:"ririy\$"',
        ),
        isNull,
      );
      expect(
        SearchPageController.resolveTagFallback(
          isFavoriteSearch: false,
          listType: ListType.init,
          searchText: 'artist:"ririy\$"',
        ),
        isNull,
      );

      // Multi-term, plain keyword, and uploader queries must not activate
      expect(
        SearchPageController.resolveTagFallback(
          isFavoriteSearch: false,
          listType: ListType.gallery,
          searchText: 'artist:"ririy\$" female:"big breasts\$"',
        ),
        isNull,
      );
      expect(
        SearchPageController.resolveTagFallback(
          isFavoriteSearch: false,
          listType: ListType.gallery,
          searchText: 'ririy',
          initialFallbackForQuery: 'ririy',
          initialFallbackKeyword: 'other',
        ),
        isNull,
      );
      expect(
        SearchPageController.resolveTagFallback(
          isFavoriteSearch: false,
          listType: ListType.gallery,
          searchText: 'uploader:"TakaradaC"',
        ),
        isNull,
      );
    });

    test('SearchPageController.applyKeywordFallback stays in ListType.gallery after 500ms debounce', () async {
      Get.delete<TagTransController>(force: true);
      Get.delete<QuickSearchController>(force: true);
      Get.delete<LocaleService>(force: true);
      Get.put<TagTransController>(_StubTagTransController());
      Get.put<QuickSearchController>(_StubQuickSearchController());
      Get.put<LocaleService>(_StubLocaleService());

      final controller = _DebounceTestSearchController(
        repository: SearchRepository(
          searchText: 'artist:"ririy\$"',
          fallbackKeyword: 'ririy',
        ),
      );
      controller.onReady();
      // Simulate post-initial-search state where original tag query yielded 0 results.
      controller.lastSearchText = 'artist:"ririy\$"';
      controller.searchText = 'artist:"ririy\$"';
      controller.searchTextController.text = 'artist:"ririy\$"';
      controller.listType = ListType.gallery;

      await controller.applyKeywordFallback('ririy');
      expect(controller.submittedQueries, ['ririy']);
      expect(controller.listType, ListType.gallery);
      expect(controller.activeTagFallback, isNull);

      // Wait past the 500ms `_delayedSearch` debounce window; listType MUST
      // remain `ListType.gallery` and never flip back to `ListType.tag`.
      await Future<void>.delayed(const Duration(milliseconds: 620));
      expect(controller.listType, ListType.gallery);
      expect(controller.lastSearchText, 'ririy');

      // Subsequent user typing should still trigger suggestion mode normally.
      controller.searchTextController.text = 'ririy2';
      await Future<void>.delayed(const Duration(milliseconds: 620));
      expect(controller.listType, ListType.tag);

      controller.onClose();
    });
  });
}

class _StubTagTransController extends GetxController
    implements TagTransController {
  @override
  Future<List<TagTranslat>> getTagTranslatesLike({
    String text = '',
    int limit = 100,
  }) async =>
      const <TagTranslat>[];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubQuickSearchController extends GetxController
    implements QuickSearchController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubLocaleService extends GetxController implements LocaleService {
  @override
  bool get isLanguageCodeZh => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DebounceTestSearchController extends SearchPageController {
  _DebounceTestSearchController({super.repository})
      : super(controllerTag: 'fallback_debounce_test');

  final List<String> submittedQueries = <String>[];

  @override
  Future<void> firstLoad() async {}

  @override
  Future<void> onEditingComplete({bool clear = true}) async {
    listType = ListType.gallery;
    submittedQueries.add(searchTextController.text.trim());
  }
}
