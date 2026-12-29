import 'dart:async';

import 'package:dio/dio.dart';
import 'package:eros_fe/annual_report/annual_report.dart';
import 'package:eros_fe/const/const.dart';
import 'package:flutter_test/flutter_test.dart';

class _FavRowFixture {
  const _FavRowFixture({
    required this.gid,
    required this.favUtc,
    this.favcat = '1',
    this.favNote,
  });

  final String gid;
  final String favUtc;
  final String favcat;
  final String? favNote;
  String get token => 'tok1234567';
  String get title => 'Sample Gallery';
  String get category => 'Doujinshi';
  String get favTitle => '精选';
  int get pages => 32;
}

String _favPageHtml({
  required List<_FavRowFixture> rows,
  bool orderByFavorited = true,
  bool compactView = true,
  String? nextCursor,
  List<int>? favCounts,
}) {
  final counts = favCounts ?? List<int>.generate(10, (i) => i == 1 ? 10 : 0);
  final favcatDivs = List<String>.generate(
    10,
    (i) => '<div><div>${counts[i]}</div><div></div><div>Folder $i</div></div>',
  ).join();
  final rowsHtml = rows.map((r) {
    final borderColor = EHConst.favCat.entries
        .firstWhere(
          (e) => e.value == r.favcat,
          orElse: () => const MapEntry('#000', '0'),
        )
        .key;
    final noteHtml = r.favNote != null
        ? '<div class="glfnote">Note: ${r.favNote}</div>'
        : '';
    return '''
      <tr>
        <td class="gl1c glcat"><div>${r.category}</div></td>
        <td class="gl2c">
          <div><div><img src="https://ehgt.org/t/${r.gid}.jpg" style="height:240px;width:180px"></div></div>
          <div>
            <div id="posted_${r.gid}" title="${r.favTitle}" style="border-color:$borderColor">2025-01-01 00:00</div>
            <div class="ir" style="background-position:0px -1px">
              <div></div><div><div></div><div>${r.pages} pages</div></div>
            </div>
          </div>
        </td>
        <td class="gl3c glname">
          <a href="https://e-hentai.org/g/${r.gid}/${r.token}/">
            <div class="glink">${r.title}</div>
            <div><div class="gt" title="female:stockings">stockings</div></div>
          </a>
          $noteHtml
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
  <div class="nosel">$favcatDivs</div>
  <div class="searchnav">
    <div>
      <select>
        <option value="f" ${orderByFavorited ? 'selected="selected"' : ''}>Favorited</option>
        <option value="p" ${orderByFavorited ? '' : 'selected="selected"'}>Published</option>
      </select>
    </div>
    <div>$nextLink</div>
    <div><a id="ulast" href="#">Last</a></div>
    <div>
      <select>
        <option value="m" ${compactView ? '' : 'selected="selected"'}>Minimal</option>
        <option value="l" ${compactView ? 'selected="selected"' : ''}>Compact</option>
      </select>
    </div>
  </div>
  <table class="itg gltc"><tbody>$rowsHtml</tbody></table>
</div></body></html>
''';
}

typedef _FetchHandler = Future<FavoritePageResponse> Function(
  Map<String, dynamic> query,
  CancelToken? cancelToken,
);

class _MockFetcher implements FavoritePageFetcher {
  _MockFetcher(this.handler);

  final _FetchHandler handler;
  final List<Map<String, dynamic>> requests = <Map<String, dynamic>>[];

  @override
  Future<FavoritePageResponse> fetchFavoritesPage({
    required Map<String, dynamic> queryParameters,
    CancelToken? cancelToken,
  }) async {
    requests.add(Map<String, dynamic>.of(queryParameters));
    return handler(queryParameters, cancelToken);
  }
}

void main() {
  Future<void> noDelay(int _, CancelToken? _) async {}

  group('CloudFavoriteSyncService', () {
    test('switches from Published (fs_p) to Favorited (fs_f) and restores in finally', () async {
      final store = InMemoryAnnualReportStore();
      var remoteOrderIsFav = false;

      final fetcher = _MockFetcher((query, _) async {
        if (query['inline_set'] == EHConst.FAV_ORDER_FAV) {
          remoteOrderIsFav = true;
        } else if (query['inline_set'] == EHConst.FAV_ORDER_POSTED) {
          remoteOrderIsFav = false;
          return FavoritePageResponse(
            statusCode: 200,
            body: _favPageHtml(rows: const [], orderByFavorited: false),
          );
        }
        return FavoritePageResponse(
          statusCode: 200,
          body: _favPageHtml(
            orderByFavorited: remoteOrderIsFav,
            rows: const [
              _FavRowFixture(
                gid: '101',
                favUtc: '2026-06-15 10:00',
                favNote: 'very good',
              ),
              _FavRowFixture(gid: '100', favUtc: '2025-12-20 08:00'),
            ],
          ),
        );
      });

      final service = CloudFavoriteSyncService(
        store: store,
        fetcher: fetcher,
        clock: () => DateTime(2026, 12, 25),
        pageDelay: noDelay,
      );

      final result = await service.syncFavorites(memberId: 'u1', year: 2026);
      expect(result.status, CloudFavoriteSyncStatus.completed);
      expect(result.restoredPostedOrder, isTrue);
      expect(remoteOrderIsFav, isFalse);
      expect(result.pagesFetched, 1);
      expect(result.savedRecordsCount, 2);
      expect(result.targetYearMatchedCount, 1);
      expect(fetcher.requests.map((r) => r['inline_set']).toList(), [
        null,
        EHConst.FAV_ORDER_FAV,
        EHConst.FAV_ORDER_POSTED,
      ]);

      final saved = await store.getAllCloudFavorites('u1');
      expect(saved, hasLength(2));
      expect(saved.first.gid, '101');
      expect(saved.first.favNote, 'very good');
    });

    test('restores fs_p in finally even when 429 rate-limit aborts on page 2', () async {
      final store = InMemoryAnnualReportStore();
      var remoteOrderIsFav = false;

      final fetcher = _MockFetcher((query, _) async {
        if (query['inline_set'] == EHConst.FAV_ORDER_FAV) {
          remoteOrderIsFav = true;
        } else if (query['inline_set'] == EHConst.FAV_ORDER_POSTED) {
          remoteOrderIsFav = false;
          return const FavoritePageResponse(statusCode: 200, body: '<html></html>');
        }
        if (query['next'] == 'cursor-p2') {
          return const FavoritePageResponse(statusCode: 429, body: 'Too Many Requests');
        }
        return FavoritePageResponse(
          statusCode: 200,
          body: _favPageHtml(
            orderByFavorited: remoteOrderIsFav,
            nextCursor: 'cursor-p2',
            rows: const [
              _FavRowFixture(gid: '201', favUtc: '2026-09-01 12:00'),
            ],
          ),
        );
      });

      final service = CloudFavoriteSyncService(
        store: store,
        fetcher: fetcher,
        clock: () => DateTime(2026, 12, 25),
        pageDelay: noDelay,
      );

      final result = await service.syncFavorites(memberId: 'u1', year: 2026);
      expect(result.status, CloudFavoriteSyncStatus.rateLimited);
      expect(result.restoredPostedOrder, isTrue);
      expect(remoteOrderIsFav, isFalse);
      expect(result.resumeCursor, 'cursor-p2');
      expect(result.savedRecordsCount, 1);

      final meta = await store.getSyncMeta('u1', 2026);
      expect(meta?.resumeCursor, 'cursor-p2');
    });

    test('past year uses seek, seals year after crossing boundary, and short-circuits next run', () async {
      final store = InMemoryAnnualReportStore();
      final fetcher = _MockFetcher((query, _) async {
        return FavoritePageResponse(
          statusCode: 200,
          body: _favPageHtml(
            orderByFavorited: true,
            nextCursor: 'should-not-follow',
            rows: const [
              _FavRowFixture(gid: '302', favUtc: '2025-11-10 10:00'),
              _FavRowFixture(gid: '301', favUtc: '2024-12-25 10:00'),
            ],
          ),
        );
      });

      final service = CloudFavoriteSyncService(
        store: store,
        fetcher: fetcher,
        clock: () => DateTime(2026, 12, 25),
        pageDelay: noDelay,
      );

      final first = await service.syncFavorites(memberId: 'u1', year: 2025);
      expect(first.status, CloudFavoriteSyncStatus.completed);
      expect(first.yearSealed, isTrue);
      expect(first.restoredPostedOrder, isFalse);
      expect(fetcher.requests.single['seek'], '2026-01-02');
      expect(first.targetYearMatchedCount, 1);

      // 第二次同步已封存年份直接短路，不发任何请求。
      final second = await service.syncFavorites(memberId: 'u1', year: 2025);
      expect(second.status, CloudFavoriteSyncStatus.alreadySealed);
      expect(second.pagesFetched, 0);
      expect(fetcher.requests, hasLength(1));
    });

    test('past year seek falls back cleanly when seek returns empty page despite non-zero total', () async {
      final store = InMemoryAnnualReportStore();
      final fetcher = _MockFetcher((query, _) async {
        if (query.containsKey('seek')) {
          return FavoritePageResponse(
            statusCode: 200,
            body: _favPageHtml(
              rows: const [],
              favCounts: [5, 0, 0, 0, 0, 0, 0, 0, 0, 0],
            ),
          );
        }
        return FavoritePageResponse(
          statusCode: 200,
          body: _favPageHtml(
            rows: const [
              _FavRowFixture(gid: '401', favUtc: '2025-05-01 08:00'),
            ],
          ),
        );
      });

      final service = CloudFavoriteSyncService(
        store: store,
        fetcher: fetcher,
        clock: () => DateTime(2026, 12, 25),
        pageDelay: noDelay,
      );

      final result = await service.syncFavorites(memberId: 'u1', year: 2025);
      expect(result.status, CloudFavoriteSyncStatus.completed);
      expect(result.savedRecordsCount, 1);
      expect(fetcher.requests, hasLength(2));
      expect(fetcher.requests[0]['seek'], '2026-01-02');
      expect(fetcher.requests[1].containsKey('seek'), isFalse);
    });

    test('triggers incremental early stop when 5 consecutive unchanged records are below watermark', () async {
      final store = InMemoryAnnualReportStore();
      final watermarkMs = DateTime.utc(2026, 5, 10, 12, 0).millisecondsSinceEpoch;
      await store.putSyncMeta(
        AnnualReportSyncMeta(
          memberId: 'u1',
          year: 2026,
          headFavTime: watermarkMs,
          headGid: '505',
        ),
      );
      await store.upsertCloudFavorites([
        for (var i = 0; i < 5; i++)
          CloudFavoriteRecord(
            memberId: 'u1',
            gid: '${505 - i}',
            token: 'tok',
            title: 'Old $i',
            imgUrl: '',
            category: 'Doujinshi',
            filecount: 20,
            favcat: '1',
            favTitle: '精选',
            favTime: DateTime.utc(2026, 5, 10 - i, 12, 0).millisecondsSinceEpoch,
            favNote: 'note-$i',
            syncedAt: watermarkMs,
          ),
      ]);

      final fetcher = _MockFetcher((query, _) async {
        if (query['next'] == 'page-2') {
          fail('Should have stopped incrementally before fetching page 2');
        }
        return FavoritePageResponse(
          statusCode: 200,
          body: _favPageHtml(
            nextCursor: 'page-2',
            rows: [
              const _FavRowFixture(gid: '600', favUtc: '2026-06-01 10:00', favNote: 'new'),
              for (var i = 0; i < 5; i++)
                _FavRowFixture(
                  gid: '${505 - i}',
                  favUtc: '2026-05-${(10 - i).toString().padLeft(2, '0')} 12:00',
                  favNote: 'note-$i',
                ),
            ],
          ),
        );
      });

      final service = CloudFavoriteSyncService(
        store: store,
        fetcher: fetcher,
        clock: () => DateTime(2026, 12, 25),
        pageDelay: noDelay,
      );

      final result = await service.syncFavorites(memberId: 'u1', year: 2026);
      expect(result.status, CloudFavoriteSyncStatus.incrementalUpToDate);
      expect(result.pagesFetched, 1);
      final meta = await store.getSyncMeta('u1', 2026);
      expect(meta?.headGid, '600');
      expect(meta?.resumeCursor, isNull);
    });

    test('pauses at maxPages and resumes cleanly from saved resumeCursor', () async {
      final store = InMemoryAnnualReportStore();
      final fetcher = _MockFetcher((query, _) async {
        final next = query['next'] as String?;
        if (next == null) {
          return FavoritePageResponse(
            statusCode: 200,
            body: _favPageHtml(
              nextCursor: 'c2',
              rows: const [_FavRowFixture(gid: '701', favUtc: '2026-10-01 10:00')],
            ),
          );
        }
        if (next == 'c2') {
          return FavoritePageResponse(
            statusCode: 200,
            body: _favPageHtml(
              nextCursor: 'c3',
              rows: const [_FavRowFixture(gid: '702', favUtc: '2026-08-01 10:00')],
            ),
          );
        }
        return FavoritePageResponse(
          statusCode: 200,
          body: _favPageHtml(
            nextCursor: null,
            rows: const [_FavRowFixture(gid: '703', favUtc: '2026-04-01 10:00')],
          ),
        );
      });

      final service = CloudFavoriteSyncService(
        store: store,
        fetcher: fetcher,
        clock: () => DateTime(2026, 12, 25),
        pageDelay: noDelay,
      );

      final firstRun = await service.syncFavorites(
        memberId: 'u1',
        year: 2026,
        maxPages: 2,
      );
      expect(firstRun.status, CloudFavoriteSyncStatus.pausedByPageLimit);
      expect(firstRun.pagesFetched, 2);
      expect(firstRun.resumeCursor, 'c3');

      final secondRun = await service.syncFavorites(
        memberId: 'u1',
        year: 2026,
        maxPages: 2,
      );
      expect(secondRun.status, CloudFavoriteSyncStatus.completed);
      expect(secondRun.pagesFetched, 1);
      expect(secondRun.resumeCursor, isNull);
      expect(fetcher.requests.last['next'], 'c3');

      final all = await store.getAllCloudFavorites('u1');
      expect(all.map((e) => e.gid).toSet(), {'701', '702', '703'});
    });

    test('handles user cancellation, ban, and auth expiration with circuit breakers', () async {
      final store = InMemoryAnnualReportStore();
      final cancelToken = CancelToken();

      final cancelFetcher = _MockFetcher((query, token) async {
        if (query['next'] == 'p2') {
          cancelToken.cancel('user stopped');
          throw DioException(
            requestOptions: RequestOptions(path: '/favorites.php'),
            type: DioExceptionType.cancel,
          );
        }
        return FavoritePageResponse(
          statusCode: 200,
          body: _favPageHtml(
            nextCursor: 'p2',
            rows: const [_FavRowFixture(gid: '801', favUtc: '2026-07-01 10:00')],
          ),
        );
      });

      final cancelService = CloudFavoriteSyncService(
        store: store,
        fetcher: cancelFetcher,
        clock: () => DateTime(2026, 12, 25),
        pageDelay: noDelay,
      );
      final cancelRes = await cancelService.syncFavorites(
        memberId: 'u1',
        year: 2026,
        cancelToken: cancelToken,
      );
      expect(cancelRes.status, CloudFavoriteSyncStatus.cancelled);
      expect(cancelRes.savedRecordsCount, 1);
      expect(cancelRes.resumeCursor, 'p2');

      // IP 封禁熔断
      final banService = CloudFavoriteSyncService(
        store: InMemoryAnnualReportStore(),
        fetcher: _MockFetcher(
          (_, _) async => const FavoritePageResponse(
            statusCode: 200,
            body: 'Your IP address has been temporarily banned for excessive pageloads.',
          ),
        ),
        pageDelay: noDelay,
      );
      final banRes = await banService.syncFavorites(memberId: 'u1', year: 2026);
      expect(banRes.status, CloudFavoriteSyncStatus.banned);

      // 登录态失效熔断
      final authService = CloudFavoriteSyncService(
        store: InMemoryAnnualReportStore(),
        fetcher: _MockFetcher(
          (_, _) async => FavoritePageResponse(
            statusCode: 200,
            finalUri: Uri.parse('https://forums.e-hentai.org/index.php?act=Login'),
            body: '<html>This page requires you to log on.</html>',
          ),
        ),
        pageDelay: noDelay,
      );
      final authRes = await authService.syncFavorites(memberId: 'u1', year: 2026);
      expect(authRes.status, CloudFavoriteSyncStatus.authExpired);
    });

    test('does not early-stop when favNote or favcat changed, and switches non-dm_l view', () async {
      final store = InMemoryAnnualReportStore();
      final watermarkMs = DateTime.utc(2026, 5, 10, 12, 0).millisecondsSinceEpoch;
      await store.putSyncMeta(
        AnnualReportSyncMeta(
          memberId: 'u1',
          year: 2026,
          headFavTime: watermarkMs,
          headGid: '901',
        ),
      );
      await store.upsertCloudFavorites([
        CloudFavoriteRecord(
          memberId: 'u1',
          gid: '901',
          token: 'tok',
          title: 'Changed',
          imgUrl: '',
          category: 'Doujinshi',
          filecount: 20,
          favcat: '1',
          favTitle: '精选',
          favTime: watermarkMs,
          favNote: 'old-note',
          syncedAt: watermarkMs,
        ),
      ]);

      var isCompact = false;
      final fetcher = _MockFetcher((query, _) async {
        if (query['inline_set'] == 'dm_l') {
          isCompact = true;
        }
        if (query['next'] == 'page-2') {
          return FavoritePageResponse(
            statusCode: 200,
            body: _favPageHtml(
              compactView: isCompact,
              rows: const [
                _FavRowFixture(gid: '900', favUtc: '2026-04-01 10:00'),
              ],
            ),
          );
        }
        return FavoritePageResponse(
          statusCode: 200,
          body: _favPageHtml(
            compactView: isCompact,
            nextCursor: 'page-2',
            rows: const [
              _FavRowFixture(
                gid: '901',
                favUtc: '2026-05-10 12:00',
                favcat: '2',
                favNote: 'updated-note',
              ),
            ],
          ),
        );
      });

      final service = CloudFavoriteSyncService(
        store: store,
        fetcher: fetcher,
        clock: () => DateTime(2026, 12, 25),
        pageDelay: noDelay,
      );

      final result = await service.syncFavorites(memberId: 'u1', year: 2026);
      expect(result.status, CloudFavoriteSyncStatus.completed);
      expect(result.pagesFetched, 2);
      expect(fetcher.requests.any((r) => r['inline_set'] == 'dm_l'), isTrue);
      final updated = (await store.getCloudFavoritesByGids('u1', const ['901']))['901'];
      expect(updated?.favcat, '2');
      expect(updated?.favNote, 'updated-note');
    });

    test('serializes concurrent sync across separate CloudFavoriteSyncService instances for same account', () async {
      final store = InMemoryAnnualReportStore();
      final firstPageGate = Completer<void>();
      final events = <String>[];

      final fetcher1 = _MockFetcher((query, _) async {
        if (query['inline_set'] == 'fs_p') {
          events.add('s1:restore_fs_p');
          return FavoritePageResponse(statusCode: 200, body: _favPageHtml(orderByFavorited: false, rows: const []));
        }
        if (query['inline_set'] == 'fs_f') {
          events.add('s1:switch_fs_f');
          await firstPageGate.future;
          return FavoritePageResponse(
            statusCode: 200,
            body: _favPageHtml(
              orderByFavorited: true,
              rows: const [_FavRowFixture(gid: '1001', favUtc: '2026-07-01 10:00')],
            ),
          );
        }
        events.add('s1:first_page');
        return FavoritePageResponse(
          statusCode: 200,
          body: _favPageHtml(
            orderByFavorited: false,
            rows: const [_FavRowFixture(gid: '1001', favUtc: '2026-07-01 10:00')],
          ),
        );
      });

      final fetcher2 = _MockFetcher((query, _) async {
        events.add('s2:first_page');
        return FavoritePageResponse(
          statusCode: 200,
          body: _favPageHtml(
            orderByFavorited: true,
            rows: const [_FavRowFixture(gid: '1001', favUtc: '2026-07-01 10:00')],
          ),
        );
      });

      final s1 = CloudFavoriteSyncService(
        store: store,
        fetcher: fetcher1,
        clock: () => DateTime(2026, 12, 25),
        pageDelay: noDelay,
      );
      final s2 = CloudFavoriteSyncService(
        store: store,
        fetcher: fetcher2,
        clock: () => DateTime(2026, 12, 25),
        pageDelay: noDelay,
      );

      final f1 = s1.syncFavorites(memberId: 'u_lock_shared', year: 2026);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final f2 = s2.syncFavorites(memberId: 'u_lock_shared', year: 2026);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      // 在 s1 释放前，s2 绝不能发出首包请求
      expect(events, const ['s1:first_page', 's1:switch_fs_f']);

      firstPageGate.complete();
      await Future.wait([f1, f2]);

      expect(events.indexOf('s1:restore_fs_p'), lessThan(events.indexOf('s2:first_page')));
    });

    test('persists pendingRestorePostedOrder before fs_f and forces fs_p restore after simulated crash', () async {
      final store = InMemoryAnnualReportStore();

      // 模拟上次进程切到 fs_f 后崩溃（未及执行 finally 还原，但已落盘 pendingRestorePostedOrder = true）
      await store.putSyncMeta(
        AnnualReportSyncMeta(
          memberId: 'u_crash',
          year: 2026,
          pendingRestorePostedOrder: true,
        ),
      );

      final fetcher = _MockFetcher((query, _) async {
        if (query['inline_set'] == 'fs_p') {
          return FavoritePageResponse(
            statusCode: 200,
            body: _favPageHtml(orderByFavorited: false, rows: const []),
          );
        }
        // 重启后远端停留在 fs_f（orderByFavorited: true）
        return FavoritePageResponse(
          statusCode: 200,
          body: _favPageHtml(
            orderByFavorited: true,
            rows: const [_FavRowFixture(gid: '2001', favUtc: '2026-09-01 10:00')],
          ),
        );
      });

      final service = CloudFavoriteSyncService(
        store: store,
        fetcher: fetcher,
        clock: () => DateTime(2026, 12, 25),
        pageDelay: noDelay,
      );

      final result = await service.syncFavorites(memberId: 'u_crash', year: 2026);
      expect(result.status, CloudFavoriteSyncStatus.completed);
      expect(result.restoredPostedOrder, isTrue);
      expect(fetcher.requests.any((r) => r['inline_set'] == 'fs_p'), isTrue);
      final meta = await store.getSyncMeta('u_crash', 2026);
      expect(meta?.pendingRestorePostedOrder, isFalse);
    });

    test('does not seal past year when rows were parsed without any valid favTime', () async {
      final store = InMemoryAnnualReportStore();
      // 模拟 E-Hentai HTML 结构变更：能解析出画廊条目，但一条 Favorited 时间都没解析出来
      final brokenFavTimeHtml = _favPageHtml(
        orderByFavorited: true,
        rows: const [_FavRowFixture(gid: '3001', favUtc: 'invalid-date-format')],
      ).replaceAll('Favorited:', 'ChangedLayout:');
      final fetcher = _MockFetcher(
        (_, _) async => FavoritePageResponse(
          statusCode: 200,
          body: brokenFavTimeHtml,
        ),
      );
      final service = CloudFavoriteSyncService(
        store: store,
        fetcher: fetcher,
        clock: () => DateTime(2026, 12, 25),
        pageDelay: noDelay,
      );

      final result = await service.syncFavorites(memberId: 'u_broken', year: 2024);
      expect(result.status, CloudFavoriteSyncStatus.completed);
      expect(result.savedRecordsCount, 1);
      expect(result.yearSealed, isFalse);
      final meta = await store.getSyncMeta('u_broken', 2024);
      expect(meta?.yearSealed, isFalse);
    });

    test('self-heals stale 265 meta with headFavTime == null by rescanning and overwriting favTime == 0 records', () async {
      final store = InMemoryAnnualReportStore();
      await store.upsertCloudFavorites([
        CloudFavoriteRecord(
          memberId: 'u_heal',
          gid: '4001',
          token: 'tok4001',
          title: 'Stale Zero FavTime',
          imgUrl: 'https://ehgt.org/t/4001.jpg',
          category: 'Doujinshi',
          filecount: 32,
          favcat: '1',
          favTitle: 'Favorites 1',
          favTime: 0,
          syncedAt: DateTime(2026, 12, 26).millisecondsSinceEpoch,
        ),
      ]);
      await store.putSyncMeta(
        AnnualReportSyncMeta(
          memberId: 'u_heal',
          year: 2026,
          headFavTime: null,
          resumeCursor: 'stale-cursor',
          yearSealed: false,
        ),
      );

      final realGlfavHtml = _favPageHtml(
        orderByFavorited: true,
        rows: const [_FavRowFixture(gid: '4001', favUtc: '2026-12-20 15:32')],
      ).replaceAll(
        '<td class="gl4c glhide"><div>Favorited:</div><div>2026-12-20 15:32</div></td>',
        '<td class="glfav"><p>2026-12-20<br>15:32</p></td>',
      );

      final fetcher = _MockFetcher(
        (_, _) async => FavoritePageResponse(statusCode: 200, body: realGlfavHtml),
      );
      final service = CloudFavoriteSyncService(
        store: store,
        fetcher: fetcher,
        clock: () => DateTime(2026, 12, 27),
        pageDelay: noDelay,
      );

      final result = await service.syncYear(memberId: 'u_heal', year: 2026);
      expect(result.status, CloudFavoriteSyncStatus.completed);
      // 忽略脏 resumeCursor，从首页重扫
      expect(fetcher.requests.first.containsKey('next'), isFalse);
      expect(result.targetYearMatchedCount, 1);

      final healed = await store.getCloudFavoritesByGids('u_heal', ['4001']);
      final expectedMs =
          DateTime.utc(2026, 12, 20, 15, 32).millisecondsSinceEpoch;
      expect(healed['4001']?.favTime, expectedMs);

      final meta = await store.getSyncMeta('u_heal', 2026);
      expect(meta?.headFavTime, expectedMs);
    });
  });
}
