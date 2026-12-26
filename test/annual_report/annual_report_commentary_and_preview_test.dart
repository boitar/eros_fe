import 'package:dio/dio.dart';
import 'package:eros_fe/annual_report/annual_report.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:flutter_test/flutter_test.dart';

class _SpyLocalSource implements LocalReportSource {
  _SpyLocalSource({
    this.histories = const <GalleryProvider>[],
    this.localFavorites = const <GalleryProvider>[],
    this.tagInfos = const <String, ({String? name, String? intro})>{},
  });

  final List<GalleryProvider> histories;
  final List<GalleryProvider> localFavorites;
  final Map<String, ({String? name, String? intro})> tagInfos;

  int findTagInfoBatchCalls = 0;
  final List<Set<String>> queriedInfoKeys = <Set<String>>[];

  @override
  Future<(int?, int?)> getHistoryTimeBounds() async {
    final times = histories
        .map((e) => e.lastViewTime)
        .whereType<int>()
        .where((t) => t > 0)
        .toList()
      ..sort();
    if (times.isEmpty) {
      return (null, null);
    }
    return (times.first, times.last);
  }

  @override
  Future<List<GalleryProvider>> getHistoryInRange(int? startMs, int? endMs) async {
    if (startMs == null || endMs == null) {
      return histories;
    }
    return histories
        .where(
          (e) =>
              e.lastViewTime != null &&
              e.lastViewTime! >= startMs &&
              e.lastViewTime! < endMs,
        )
        .toList();
  }

  @override
  Future<GalleryProvider?> getHistoryByGid(String gid) async => null;

  @override
  Map<String, GalleryCache> getAllCaches() => const <String, GalleryCache>{};

  @override
  List<GalleryProvider> getLocalFavorites() => localFavorites;

  @override
  Future<List<GalleryTask>> getDownloadTasksInRange(int? startMs, int? endMs) async =>
      const <GalleryTask>[];

  @override
  Future<Map<String, String>> findTagTranslationsBatch(
    Iterable<(String, String)> pairs,
  ) async {
    final map = <String, String>{};
    for (final p in pairs) {
      final k = '${p.$1.toLowerCase()}:${p.$2.toLowerCase()}';
      final name = tagInfos[k]?.name;
      if (name != null && name.isNotEmpty) {
        map[k] = name;
      }
    }
    return map;
  }

  @override
  Future<Map<String, ({String? name, String? intro})>> findTagInfoBatch(
    Iterable<(String, String)> pairs,
  ) async {
    findTagInfoBatchCalls += 1;
    final keys = <String>{};
    final result = <String, ({String? name, String? intro})>{};
    for (final p in pairs) {
      final k = '${p.$1.toLowerCase()}:${p.$2.toLowerCase()}';
      keys.add(k);
      final hit = tagInfos[k];
      if (hit != null) {
        result[k] = hit;
      }
    }
    queriedInfoKeys.add(keys);
    return result;
  }
}

String _favPageHtml({
  required List<({String gid, String title, String favUtc, String favcat, List<String> tags})> rows,
  String? nextCursor,
}) {
  final rowsHtml = rows.map((r) {
    final borderColor = EHConst.favCat.entries
        .firstWhere(
          (e) => e.value == r.favcat,
          orElse: () => const MapEntry('#000', '0'),
        )
        .key;
    final tagsHtml = r.tags.map((full) {
      final idx = full.indexOf(':');
      final text = idx > 0 ? full.substring(idx + 1) : full;
      return '<div class="gt" title="$full">$text</div>';
    }).join();
    return '''
      <tr>
        <td class="gl1c glcat"><div>Doujinshi</div></td>
        <td class="gl2c">
          <div><div><img src="https://ehgt.org/t/${r.gid}.jpg" style="height:240px;width:180px"></div></div>
          <div>
            <div id="posted_${r.gid}" title="收藏夹 ${r.favcat}" style="border-color:$borderColor">2025-01-01 00:00</div>
            <div class="ir" style="background-position:0px -1px">
              <div></div><div><div></div><div>24 pages</div></div>
            </div>
          </div>
        </td>
        <td class="gl3c glname">
          <a href="https://e-hentai.org/g/${r.gid}/tok1234567/">
            <div class="glink">${r.title}</div>
            <div>$tagsHtml</div>
          </a>
        </td>
        <td class="gl4c glhide"><div>Favorited:</div><div>${r.favUtc}</div></td>
      </tr>
    ''';
  }).join();

  final nextLink = nextCursor == null
      ? ''
      : '<a id="unext" href="https://e-hentai.org/favorites.php?next=$nextCursor">Next</a>';

  return '''
<!DOCTYPE html>
<html><body><div class="ido">
  <div class="nosel">
    <div><div>20</div><div></div><div>Folder 0</div></div>
  </div>
  <div class="searchnav">
    <div><select><option value="f" selected="selected">Favorited</option></select></div>
    <div>$nextLink</div>
    <div><a id="ulast" href="#">Last</a></div>
    <div><select><option value="l" selected="selected">Compact</option></select></div>
  </div>
  <table class="itg gltc"><tbody>$rowsHtml</tbody></table>
</div></body></html>
''';
}

class _QueueFetcher implements FavoritePageFetcher {
  _QueueFetcher(this.pages);

  final Map<String?, String> pages;

  @override
  Future<FavoritePageResponse> fetchFavoritesPage({
    required Map<String, dynamic> queryParameters,
    CancelToken? cancelToken,
  }) async {
    final next = queryParameters['next'] as String?;
    return FavoritePageResponse(
      statusCode: 200,
      body: pages[next] ?? _favPageHtml(rows: const []),
    );
  }
}

void main() {
  group('cleanTagIntro', () {
    test('strips markdown images, HTML, bare URLs, formatting and preserves link text', () {
      const raw = '''
![cover](https://ehgt.org/demo.jpg)
### 简介
<p>**长筒袜**（_stockings_）是一种覆盖至大腿的[传统服饰](https://example.com/wiki)，
常搭配 `garter belt` 出现。<br/>详情见 https://example.com/more &amp; 补充说明。</p>
''';
      final cleaned = cleanTagIntro(raw, maxLength: 120);
      expect(cleaned, isNotNull);
      expect(cleaned, isNot(contains('![')));
      expect(cleaned, isNot(contains('http')));
      expect(cleaned, isNot(contains('<p>')));
      expect(cleaned, isNot(contains('**')));
      expect(cleaned, isNot(contains('`')));
      expect(cleaned, contains('长筒袜'));
      expect(cleaned, contains('stockings'));
      expect(cleaned, contains('传统服饰'));
      expect(cleaned, contains('garter belt'));
      expect(cleaned, contains('& 补充说明'));
    });

    test('truncates at natural sentence boundary with ellipsis', () {
      const raw =
          '这是一段非常完整的词条背景说明，用于测试自然断句截断效果。第二句话补充了更多延伸的历史渊源和风格细节，远远超过了长度上限限制。';
      final cleaned = cleanTagIntro(raw, maxLength: 36);
      expect(cleaned, isNotNull);
      expect(cleaned!.length, lessThanOrEqualTo(36));
      expect(cleaned.endsWith('…'), isTrue);
      expect(cleaned, '这是一段非常完整的词条背景说明，用于测试自然断句截断效果…');
    });

    test('returns null for empty, too-short, or media-only strings', () {
      expect(cleanTagIntro(null), isNull);
      expect(cleanTagIntro('   '), isNull);
      expect(cleanTagIntro('![only_img](https://a.b/c.png)'), isNull);
      expect(cleanTagIntro('https://example.com/only-url'), isNull);
      expect(cleanTagIntro('短词'), isNull);
      expect(cleanTagIntro('...!!!'), isNull);
    });
  });

  group('buildCreatorCommentary & buildTagCommentary', () {
    test('creator commentary adapts to reread, high fav, completion, intro, and keeps safe clean', () {
      final reread = buildCreatorCommentary(
        name: 'AlphaSensei',
        role: 'artist',
        readCount: 4,
        favCount: 2,
        totalCount: 4,
        representativeSessionCount: 3,
        representativeDurationSec: 420,
        intro: '擅长细腻恋爱题材的日本画师。',
      );
      expect(reread.commentary, contains('AlphaSensei'));
      expect(reread.commentary, contains('3'));
      expect(reread.safeCommentary, isNot(contains('AlphaSensei')));
      expect(reread.safeCommentary, isNot(contains('绅士')));
      expect(reread.safeCommentary, isNot(contains('施法')));

      final highFavNoIntro = buildCreatorCommentary(
        name: 'BlueArchive',
        role: 'parody',
        readCount: 5,
        favCount: 4,
        totalCount: 5,
        intro: null,
      );
      expect(highFavNoIntro.commentary, contains('80%'));
      expect(highFavNoIntro.commentary, isNot(contains('词条档案')));
      expect(highFavNoIntro.safeCommentary, contains('该作品系列'));

      final highComp = buildCreatorCommentary(
        name: 'CircleBeta',
        role: 'group',
        readCount: 4,
        favCount: 1,
        totalCount: 4,
        completionRate: 0.9,
      );
      expect(highComp.commentary, contains('90%'));
      expect(highComp.safeCommentary, contains('90%'));

      // 确定性：相同输入返回一致文案
      final again = buildCreatorCommentary(
        name: 'CircleBeta',
        role: 'group',
        readCount: 4,
        favCount: 1,
        totalCount: 4,
        completionRate: 0.9,
      );
      expect(again, highComp);
    });

    test('tag commentary differentiates fatalSwitch, secretCraving, and safe mode', () {
      final fatal = buildTagCommentary(
        label: '黑丝',
        namespace: 'female',
        readCount: 6,
        favCount: 6,
        favConversionRate: 1.0,
        isFatalSwitch: true,
        intro: '贴合腿部线条的长筒袜。',
      );
      expect(fatal.commentary, contains('黑丝'));
      expect(fatal.commentary, contains('100%'));
      expect(fatal.safeCommentary, isNot(contains('黑丝')));
      expect(fatal.safeCommentary, isNot(contains('XP')));
      expect(fatal.safeCommentary, isNot(contains('绅士')));

      final secret = buildTagCommentary(
        label: '触手',
        namespace: 'female',
        readCount: 8,
        favCount: 0,
        favConversionRate: 0.0,
        isSecretCraving: true,
        intro: null,
      );
      expect(secret.commentary, contains('触手'));
      expect(secret.commentary, contains('8'));
      expect(secret.safeCommentary, isNot(contains('触手')));
      expect(secret.safeCommentary, isNot(contains('身体')));
      expect(secret.safeCommentary, contains('8'));
    });
  });

  group('CloudFavoriteSyncProgress.newlyDiscoveredPreviews & loadPinballSeedPreviews', () {
    test('emits up to 6 deduplicated target-year previews per page with filtered previewTags', () async {
      final page1Rows = List.generate(
        8,
        (i) => (
          gid: '${1000 + i}',
          title: 'Book $i',
          favUtc: '2026-08-${(20 - i).toString().padLeft(2, '0')} 10:00',
          favcat: '${i % 3}',
          tags: const [
            'language:chinese',
            'language:translated',
            'female:sole female',
            'other:uncensored',
            'female:stockings',
            'female:maid',
            'parody:touhou project',
            'female:glasses',
          ],
        ),
      );
      // 第 2 页重复包含 gid=1000 且新增 1 条 2025 越界条目（不计入 2026 预览）
      final page2Rows = [
        (
          gid: '1000',
          title: 'Duplicate Book 0',
          favUtc: '2026-08-20 10:00',
          favcat: '0',
          tags: const ['female:stockings'],
        ),
        (
          gid: '999',
          title: 'Old 2025 Book',
          favUtc: '2025-11-01 10:00',
          favcat: '1',
          tags: const ['female:maid'],
        ),
      ];

      final service = CloudFavoriteSyncService(
        store: InMemoryAnnualReportStore(),
        fetcher: _QueueFetcher({
          null: _favPageHtml(rows: page1Rows, nextCursor: 'p2'),
          'p2': _favPageHtml(rows: page2Rows),
        }),
        clock: () => DateTime(2026, 12, 26),
        pageDelay: (_, _) async {},
      );

      final pageProgresses = <CloudFavoriteSyncProgress>[];
      final res = await service.syncYear(
        memberId: 'u1',
        year: 2026,
        onProgress: (p) {
          if (p.phase == CloudFavoriteSyncPhase.fetching &&
              p.pagesFetched > 0 &&
              (p.message?.startsWith('已同步') ?? false)) {
            pageProgresses.add(p);
          }
        },
      );

      expect(res.status, CloudFavoriteSyncStatus.completed);
      expect(pageProgresses, hasLength(2));

      // 第 1 页最多吐出 6 条，且过滤了噪声标签，最多保留 3 个非噪声短标签
      final firstBatch = pageProgresses[0].newlyDiscoveredPreviews;
      expect(firstBatch, hasLength(6));
      expect(firstBatch.first.gid, '1000');
      expect(firstBatch.first.favcat, 0);
      expect(firstBatch.first.imgUrl, 'https://ehgt.org/t/1000.jpg');
      expect(firstBatch.first.previewTags, hasLength(3));
      expect(firstBatch.first.previewTags, ['stockings', 'maid', 'touhou project']);
      expect(firstBatch.first.previewTags, isNot(contains('chinese')));
      expect(firstBatch.first.previewTags, isNot(contains('sole female')));

      // 第 2 页仅有跨页重复项与往年项，无当年新命中 -> 吐出空列表
      expect(pageProgresses[1].newlyDiscoveredPreviews, isEmpty);
    });

    test('loadPinballSeedPreviews samples covered & tagged local items quickly with translations', () async {
      final ts2026 = DateTime(2026, 5, 10).millisecondsSinceEpoch;
      final localSource = _SpyLocalSource(
        histories: [
          // 无封面，应跳过
          GalleryProvider(
            gid: 'no-cover',
            englishTitle: 'No Cover Book',
            imgUrl: '',
            lastViewTime: ts2026,
          ),
          // 有封面无有效标签，优先级低于有标签的
          GalleryProvider(
            gid: 'cover-only',
            englishTitle: 'Cover Only Book',
            imgUrl: 'https://ehgt.org/cover-only.jpg',
            category: 'Manga',
            lastViewTime: ts2026,
            simpleTags: const [
              SimpleTag(text: 'chinese', namespace: 'language'),
            ],
          ),
          // 有封面且有非噪声标签，优先入选
          GalleryProvider(
            gid: 'tagged-1',
            japaneseTitle: '日文优先标题',
            englishTitle: 'English Title',
            imgUrl: 'https://ehgt.org/tagged-1.jpg',
            category: 'Doujinshi',
            favcat: '2',
            lastViewTime: ts2026,
            simpleTags: const [
              SimpleTag(text: 'translated', namespace: 'language'),
              SimpleTag(text: 'stockings', namespace: 'female'),
              SimpleTag(text: 'maid', namespace: 'female'),
            ],
          ),
        ],
        localFavorites: const [
          GalleryProvider(
            gid: 'tagged-1', // 与历史重复，应去重
            englishTitle: 'Dup',
            imgUrl: 'https://ehgt.org/tagged-1.jpg',
          ),
          GalleryProvider(
            gid: 'local-2',
            englishTitle: 'Local Fav Seed',
            imgUrl: 'https://ehgt.org/local-2.jpg',
            category: 'Artist CG',
            simpleTags: [
              SimpleTag(text: 'glasses', namespace: 'female'),
            ],
          ),
        ],
        tagInfos: const {
          'female:stockings': (name: '长筒袜', intro: null),
          'female:maid': (name: '女仆', intro: null),
          'female:glasses': (name: '眼镜', intro: null),
        },
      );

      final repo = AnnualReportRepository(
        localSource: localSource,
        store: InMemoryAnnualReportStore(),
        runInIsolate: false,
      );

      final seeds = await repo.loadPinballSeedPreviews(2026, limit: 3);
      expect(seeds, hasLength(3));
      expect(seeds[0].gid, 'tagged-1');
      expect(seeds[0].title, '日文优先标题');
      expect(seeds[0].favcat, 2);
      expect(seeds[0].previewTags, ['长筒袜', '女仆']);
      expect(seeds[1].gid, 'local-2');
      expect(seeds[1].previewTags, ['眼镜']);
      expect(seeds[2].gid, 'cover-only');
      expect(seeds[2].previewTags, isEmpty);
    });
  });

  group('AnnualReportRepository end-to-end intro & commentary enrichment', () {
    test('queries findTagInfoBatch once for ranked items and populates intro, commentary, safeCommentary', () async {
      final baseTs = DateTime(2026, 7, 1, 14, 0).millisecondsSinceEpoch;
      final histories = <GalleryProvider>[
        for (var i = 0; i < 4; i++)
          GalleryProvider(
            gid: 'fav-$i',
            englishTitle: '[CircleZ (ArtistA)] Fatal Book $i',
            imgUrl: 'https://ehgt.org/fav-$i.jpg',
            category: 'Doujinshi',
            filecount: '30',
            favcat: '1',
            favTitle: '精选',
            lastViewTime: baseTs + i * 60000,
            tagGroup: const [
              TagGroup(
                tagType: 'artist',
                galleryTags: [
                  GalleryTag(title: 'artista', type: 'artist', tagTranslat: '画师A'),
                ],
              ),
              TagGroup(
                tagType: 'parody',
                galleryTags: [
                  GalleryTag(
                    title: 'blue archive',
                    type: 'parody',
                    tagTranslat: '蔚蓝档案',
                  ),
                ],
              ),
              TagGroup(
                tagType: 'female',
                galleryTags: [
                  GalleryTag(title: 'stockings', type: 'female', tagTranslat: '黑丝'),
                ],
              ),
            ],
          ),
        for (var i = 0; i < 4; i++)
          GalleryProvider(
            gid: 'sec-$i',
            englishTitle: 'Secret Book $i',
            imgUrl: 'https://ehgt.org/sec-$i.jpg',
            category: 'Doujinshi',
            filecount: '24',
            lastViewTime: baseTs + (10 + i) * 60000,
            tagGroup: const [
              TagGroup(
                tagType: 'female',
                galleryTags: [
                  GalleryTag(title: 'tentacles', type: 'female', tagTranslat: '触手'),
                ],
              ),
            ],
          ),
      ];

      final spySource = _SpyLocalSource(
        histories: histories,
        tagInfos: const {
          'artist:artista': (
            name: '画师A',
            intro: '![img](https://e.com/a.jpg) **日本同人画师**，作品节奏明快。',
          ),
          'parody:blue archive': (
            name: '蔚蓝档案',
            intro: '<p>青春战术RPG作品，角色设定鲜明。</p>',
          ),
          'female:stockings': (
            name: '黑丝',
            intro: '覆盖腿部的[长筒袜](https://e.com/s)元素。',
          ),
          'female:tentacles': (
            name: '触手',
            intro: '![only](https://e.com/x.png)', // 清洗后为空，应优雅降级为 null
          ),
        },
      );

      final repo = AnnualReportRepository(
        localSource: spySource,
        store: InMemoryAnnualReportStore(),
        runInIsolate: true,
      );

      final report = await repo.generateReport(
        const AnnualReportConfig(year: 2026),
      );

      // 仅调用一次批量查表，避免 N+1
      expect(spySource.findTagInfoBatchCalls, 1);

      final creator = report.topCreators.firstWhere((c) => c.canonicalKey == 'artista');
      expect(creator.intro, '日本同人画师，作品节奏明快。');
      expect(creator.commentary, isNotNull);
      expect(creator.commentary, contains('画师A'));
      expect(creator.safeCommentary, isNotNull);
      expect(creator.safeCommentary, isNot(contains('画师A')));

      final parody = report.topParodies.single;
      expect(parody.intro, '青春战术RPG作品，角色设定鲜明。');
      expect(parody.commentary, isNotNull);
      expect(parody.safeCommentary, isNotNull);

      final fatal = report.xpContrastInsights.fatalSwitchTag;
      expect(fatal?.key, 'stockings');
      expect(fatal?.intro, '覆盖腿部的长筒袜元素。');
      expect(fatal?.commentary, contains('黑丝'));
      expect(fatal?.safeCommentary, isNot(contains('黑丝')));

      final secret = report.xpContrastInsights.secretCravingTag;
      expect(secret?.key, 'tentacles');
      expect(secret?.intro, isNull); // 仅图片的 intro 清洗后为 null，仍正常产出锐评
      expect(secret?.commentary, contains('触手'));
      expect(secret?.safeCommentary, isNot(contains('触手')));
    });
  });
}
