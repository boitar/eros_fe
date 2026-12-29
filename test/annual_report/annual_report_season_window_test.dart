import 'package:eros_fe/annual_report/annual_report.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:eros_fe/widget/auth_expiry_top_banner.dart';
import 'package:eros_fe/widget/top_banner_queue.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _SeasonLocalSource implements LocalReportSource {
  _SeasonLocalSource({
    required this.bounds,
    required this.histories,
  });

  final (int?, int?) bounds;
  final List<GalleryProvider> histories;

  @override
  Future<(int?, int?)> getHistoryTimeBounds() async => bounds;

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
  List<GalleryProvider> getLocalFavorites() => const <GalleryProvider>[];

  @override
  Future<List<GalleryTask>> getDownloadTasksInRange(int? startMs, int? endMs) async =>
      const <GalleryTask>[];

  @override
  Future<Map<String, String>> findTagTranslationsBatch(
    Iterable<(String, String)> pairs,
  ) async =>
      const <String, String>{};

  @override
  Future<Map<String, ({String? name, String? intro})>> findTagInfoBatch(
    Iterable<(String, String)> pairs,
  ) async =>
      const <String, ({String? name, String? intro})>{};
}

void main() {
  group('Annual report season window (Dec 20 – Jan 31) & year locking', () {
    test('enforces exact season boundary dates and never switches to new year in January',
        () {
      final memory = <String, String>{};
      final store = AnnualReportDiscoveryStore(
        readString: (k) => memory[k],
        writeString: (k, v) async {
          memory[k] = v;
          return true;
        },
      );

      // 2026-12-19 23:59 -> 窗口外
      final dec19 = DateTime(2026, 12, 19, 23, 59);
      expect(store.isWithinSeason(dec19), isFalse);
      expect(store.resolveActiveSeasonYear(dec19), isNull);
      expect(store.shouldShowEntry(isSafeMode: false, now: dec19), isFalse);
      expect(
        store.shouldShowLaunchBanner(
          isSafeMode: false,
          targetYear: 2026,
          recordCount: 50,
          now: dec19,
        ),
        isFalse,
      );

      // 2026-12-20 00:00 -> 窗口开启，目标年 2026
      final dec20 = DateTime(2026, 12, 20, 0, 0);
      expect(store.isWithinSeason(dec20), isTrue);
      expect(store.resolveActiveSeasonYear(dec20), 2026);
      expect(store.shouldShowEntry(isSafeMode: false, now: dec20), isTrue);
      expect(store.shouldShowEntry(isSafeMode: true, now: dec20), isFalse);
      expect(
        store.shouldShowLaunchBanner(
          isSafeMode: false,
          targetYear: 2026,
          recordCount: 10,
          now: dec20,
        ),
        isTrue,
      );

      // 2026-12-31 23:59 -> 窗口内，目标年 2026
      final dec31 = DateTime(2026, 12, 31, 23, 59);
      expect(store.isWithinSeason(dec31), isTrue);
      expect(store.resolveActiveSeasonYear(dec31), 2026);

      // 2027-01-01 00:00 -> 跨年仍在窗口内，目标年依然锁定 2026（绝不切到 2027）
      final jan01 = DateTime(2027, 1, 1, 0, 0);
      expect(store.isWithinSeason(jan01), isTrue);
      expect(store.resolveActiveSeasonYear(jan01), 2026);
      expect(store.resolvePromptTargetYear(jan01), 2026);
      expect(
        store.shouldShowLaunchBanner(
          isSafeMode: false,
          targetYear: 2026,
          recordCount: 10,
          now: jan01,
        ),
        isTrue,
      );
      expect(
        store.shouldShowLaunchBanner(
          isSafeMode: false,
          targetYear: 2027,
          recordCount: 10,
          now: jan01,
        ),
        isFalse,
      );

      // 2027-01-31 23:59 -> 窗口最后一天，目标年依然 2026
      final jan31 = DateTime(2027, 1, 31, 23, 59);
      expect(store.isWithinSeason(jan31), isTrue);
      expect(store.resolveActiveSeasonYear(jan31), 2026);

      // 2027-02-01 00:00 -> 窗口关闭
      final feb01 = DateTime(2027, 2, 1, 0, 0);
      expect(store.isWithinSeason(feb01), isFalse);
      expect(store.resolveActiveSeasonYear(feb01), isNull);
      expect(store.shouldShowEntry(isSafeMode: false, now: feb01), isFalse);
      expect(
        store.shouldShowLaunchBanner(
          isSafeMode: false,
          targetYear: 2026,
          recordCount: 50,
          now: feb01,
        ),
        isFalse,
      );

      // 2027-12-19 窗口外；2027-12-20 ~ 2028-01-31 窗口内锁定 2027
      expect(
        store.resolveActiveSeasonYear(DateTime(2027, 12, 19, 23, 59)),
        isNull,
      );
      expect(
        store.resolveActiveSeasonYear(DateTime(2027, 12, 20, 0, 0)),
        2027,
      );
      expect(
        store.resolveActiveSeasonYear(DateTime(2028, 1, 15, 12, 0)),
        2027,
      );
      expect(
        store.resolveActiveSeasonYear(DateTime(2028, 1, 31, 23, 59)),
        2027,
      );
      expect(
        store.resolveActiveSeasonYear(DateTime(2028, 2, 1, 0, 0)),
        isNull,
      );
    });

    test(
        'AnnualReportController locks selectedYear to 2026 in Jan 2027 and filters out premature 2027',
        () async {
      final y2025 = DateTime(2025, 8, 10, 22, 0).millisecondsSinceEpoch;
      final y2026 = DateTime(2026, 11, 20, 2, 0).millisecondsSinceEpoch;
      final y2027 = DateTime(2027, 1, 5, 1, 30).millisecondsSinceEpoch;

      final repo = AnnualReportRepository(
        localSource: _SeasonLocalSource(
          bounds: (y2025, y2027),
          histories: <GalleryProvider>[
            GalleryProvider(gid: '2501', englishTitle: '2025 Work', lastViewTime: y2025),
            GalleryProvider(gid: '2601', englishTitle: '2026 Work', lastViewTime: y2026),
            GalleryProvider(gid: '2701', englishTitle: '2027 Early Work', lastViewTime: y2027),
          ],
        ),
        store: InMemoryAnnualReportStore(),
      );

      final ctrl = AnnualReportController(
        repository: repo,
        autoLoad: false,
        isLoggedInOverride: false,
        isSafeModeOverride: false,
        clock: () => DateTime(2027, 1, 15, 12, 0),
      );
      expect(ctrl.selectedYear.value, 2026);

      await ctrl.initialize();

      expect(ctrl.selectedYear.value, 2026);
      expect(ctrl.availableYears, containsAllInOrder(<int>[2026, 2025]));
      expect(ctrl.availableYears.contains(2027), isFalse);
      ctrl.onClose();
    });

    testWidgets(
        'AuthExpiryTopBannerHost skips lookup & banner outside season (Feb 1 / Dec 19) and shows 2026 banner on Jan 15, 2027',
        (tester) async {
      Get.testMode = true;

      // 1) 窗口外（2027-02-01）：不查库、不弹胶囊
      var counterCalls = 0;
      final outOfSeasonStore = AnnualReportDiscoveryStore(
        readString: (_) => null,
        writeString: (_, _) async => true,
        clock: () => DateTime(2027, 2, 1, 0, 0),
      );
      final outQueue = TopBannerQueue();

      await tester.pumpWidget(
        CupertinoApp(
          home: AuthExpiryTopBannerHost(
            key: const ValueKey<String>('host-out-of-season'),
            queue: outQueue,
            enableAutoUpdateCheck: false,
            enableAnnualReportPrompt: true,
            annualReportCheckDelay: Duration.zero,
            discoveryStore: outOfSeasonStore,
            annualReportRecordCounter: (_) async {
              counterCalls++;
              return 30;
            },
            child: const CupertinoPageScaffold(
              child: Center(child: Text('Out Of Season')),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(counterCalls, 0);
      expect(
        find.byKey(const ValueKey<String>('annual-report-invite-top-banner')),
        findsNothing,
      );

      // 2) 窗口内跨年（2027-01-15）：正常入队，且年份严格锁定为 2026
      int? queriedYear;
      final inSeasonStore = AnnualReportDiscoveryStore(
        readString: (_) => null,
        writeString: (_, _) async => true,
        clock: () => DateTime(2027, 1, 15, 21, 0),
      );
      final inQueue = TopBannerQueue();

      await tester.pumpWidget(
        CupertinoApp(
          home: AuthExpiryTopBannerHost(
            key: const ValueKey<String>('host-in-season'),
            queue: inQueue,
            enableAutoUpdateCheck: false,
            enableAnnualReportPrompt: true,
            annualReportCheckDelay: Duration.zero,
            discoveryStore: inSeasonStore,
            annualReportRecordCounter: (year) async {
              queriedYear = year;
              return 25;
            },
            child: const CupertinoPageScaffold(
              child: Center(child: Text('In Season')),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 600));

      expect(queriedYear, 2026);
      expect(
        find.byKey(const ValueKey<String>('annual-report-invite-top-banner')),
        findsOneWidget,
      );
      expect(find.text('2026 年度阅读特刊已出刊'), findsOneWidget);
    });
  });
}
