import 'dart:convert';
import 'dart:io';

import 'package:eros_fe/annual_report/annual_report.dart';
import 'package:eros_fe/common/controller/gallerycache_controller.dart';
import 'package:eros_fe/common/controller/localfav_controller.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/pages/image_view/common.dart';
import 'package:eros_fe/pages/image_view/controller/view_state.dart';
import 'package:eros_fe/pages/image_view/view/view_page.dart';
import 'package:eros_fe/store/hive/hive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';

mixin _InertLifecycle {
  final onStart = InternalFinalCallback<void>(callback: () {});
  final onDelete = InternalFinalCallback<void>(callback: () {});

  void onInit() {}
  void onReady() {}
  void onClose() {}
}

class _FakeGalleryCacheController extends Fake
    with _InertLifecycle
    implements GalleryCacheController {
  @override
  GalleryProvider? getGalleryProviderCache(String? gid) => null;

  @override
  Future<void> setIndex(
    String gid,
    int index, {
    bool saveToStore = false,
    bool onlyIfUnset = false,
  }) async {}
}

class _FakeEhSettings extends Fake
    with _InertLifecycle
    implements EhSettingService {}

class _TestLocalFavController extends LocalFavController {
  _TestLocalFavController({
    required this.initialItems,
    required super.nowMs,
  });

  final List<GalleryProvider> initialItems;
  List<GalleryProvider>? lastPersisted;

  @override
  List<GalleryProvider> readPersistedLocalFavs() => initialItems;

  @override
  void persistLocalFavsSnapshot(List<GalleryProvider> items) {
    lastPersisted = items;
  }
}

void main() {
  group('ReadingSessionTracker (Phase 3 telemetry)', () {
    test('filters out sessions with no presented page or duration < 3s', () {
      var now = DateTime(2026, 12, 25, 10, 0, 0);
      final persisted = <ReadingSessionEvent>[];
      final tracker = ReadingSessionTracker(
        gid: '42',
        initialTotalPages: 10,
        clock: () => now,
        onPersist: (e) async => persisted.add(e),
      );

      // 从未呈现过页面，flush 不落盘
      expect(tracker.flush(), isNull);
      expect(persisted, isEmpty);

      // 呈现一页但只停留 2 秒（误触），不落盘
      tracker.onPagePresented(0);
      now = now.add(const Duration(seconds: 2));
      expect(tracker.flush(), isNull);
      expect(persisted, isEmpty);
    });

    test('records deduplicated pages, completion status, and prevents duplicate submission', () async {
      var now = DateTime(2026, 12, 25, 10, 0, 0);
      final persisted = <ReadingSessionEvent>[];
      final tracker = ReadingSessionTracker(
        gid: '777',
        initialTotalPages: 5,
        clock: () => now,
        onPersist: (e) async => persisted.add(e),
      );

      tracker.onPagePresented(0);
      now = now.add(const Duration(seconds: 5));
      tracker.onPagePresented(1);
      tracker.onPagePresented(0); // 回翻应去重
      now = now.add(const Duration(seconds: 10));
      tracker.onPagePresented(4); // 到达最后一页

      final event = tracker.flush();
      expect(event, isNotNull);
      expect(event!.gid, '777');
      expect(event.durationSec, 15);
      expect(event.pagesRead, 3);
      expect(event.maxPageIndex, 4);
      expect(event.totalPages, 5);
      expect(event.completed, isTrue);

      // 再次 flush 不重复提交
      expect(tracker.flush(), isNull);
      await Future<void>.delayed(Duration.zero);
      expect(persisted, hasLength(1));

      // 切回前台继续阅读可开启新段，直到 finalize 锁定
      now = now.add(const Duration(seconds: 30));
      tracker.onPagePresented(2);
      now = now.add(const Duration(seconds: 6));
      final second = tracker.flush(finalize: true);
      expect(second, isNotNull);
      expect(second!.durationSec, 6);
      expect(second.completed, isFalse);

      // finalize 后不再接收新页
      tracker.onPagePresented(3);
      now = now.add(const Duration(seconds: 10));
      expect(tracker.flush(), isNull);
      await Future<void>.delayed(Duration.zero);
      expect(persisted, hasLength(2));
    });

    test('swallows persistence errors without disrupting caller', () {
      var now = DateTime(2026, 12, 25, 10, 0, 0);
      final tracker = ReadingSessionTracker(
        gid: '888',
        initialTotalPages: 3,
        clock: () => now,
        onPersist: (_) async => throw StateError('db busy'),
      );
      tracker.onPagePresented(0);
      now = now.add(const Duration(seconds: 5));
      expect(() => tracker.flush(finalize: true), returnsNormally);
    });

    test('ViewExtState records presented pages and flushes on dispose', () async {
      Get.testMode = true;
      Get.put<EhSettingService>(_FakeEhSettings());
      Get.put<GalleryCacheController>(_FakeGalleryCacheController());
      addTearDown(Get.reset);

      var now = DateTime(2026, 12, 25, 12, 0, 0);
      final persisted = <ReadingSessionEvent>[];
      final tracker = ReadingSessionTracker(
        gid: 'g-view',
        initialTotalPages: 3,
        clock: () => now,
        onPersist: (e) async => persisted.add(e),
      );

      final state = ViewExtState(
        repository: ViewRepository(
          gid: 'g-view',
          index: 0,
          loadType: LoadFrom.download,
          files: const ['/a/1.jpg', '/a/2.jpg', '/a/3.jpg'],
        ),
        sessionTracker: tracker,
      );

      state.loadCompleMap[1] = true;
      state.recordPresentedPage();
      now = now.add(const Duration(seconds: 4));
      state.loadCompleMap[3] = true;
      state.currentItemIndex = 2;
      now = now.add(const Duration(seconds: 4));
      state.dispose();

      await Future<void>.delayed(Duration.zero);
      expect(persisted, hasLength(1));
      expect(persisted.single.gid, 'g-view');
      expect(persisted.single.pagesRead, 2);
      expect(persisted.single.completed, isTrue);
    });
  });

  group('LocalFavController localFavTime compatibility', () {
    setUp(() {
      Get.testMode = true;
    });

    tearDown(Get.reset);

    test('assigns localFavTime on addLocalFav while preserving legacy and existing timestamps', () {
      var fakeNow = 1760000000000;
      final controller = _TestLocalFavController(
        initialItems: const [
          GalleryProvider(gid: 'legacy-1', englishTitle: 'Legacy', localFav: true),
          GalleryProvider(
            gid: 'dated-1',
            englishTitle: 'Dated',
            localFav: true,
            localFavTime: 1750000000000,
          ),
        ],
        nowMs: () => fakeNow,
      );

      // 手动加载并校验 normalizeAndDedupe 保留既有 localFavTime，旧条目维持 null
      final sanitized = LocalFavController.normalizeAndDedupe(
        controller.readPersistedLocalFavs(),
      );
      controller.loacalFavs.assignAll(sanitized.items);
      expect(
        controller.loacalFavs.firstWhere((e) => e.gid == 'legacy-1').localFavTime,
        isNull,
      );
      expect(
        controller.loacalFavs.firstWhere((e) => e.gid == 'dated-1').localFavTime,
        1750000000000,
      );

      // 新增条目自动补写 localFavTime
      controller.addLocalFav(
        const GalleryProvider(gid: 'new-1', englishTitle: 'New'),
      );
      expect(
        controller.loacalFavs.firstWhere((e) => e.gid == 'new-1').localFavTime,
        1760000000000,
      );

      // 重复 addLocalFav 更新已有条目且新对象未带 localFavTime 时，保留原时间戳不被覆盖
      fakeNow = 1770000000000;
      controller.addLocalFav(
        const GalleryProvider(gid: 'dated-1', englishTitle: 'Dated Updated'),
      );
      expect(
        controller.loacalFavs.firstWhere((e) => e.gid == 'dated-1').localFavTime,
        1750000000000,
      );
    });
  });

  group('HiveHelper.getAllCaches', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('hive_all_caches_test_');
      Hive.init(tempDir.path);
      await Hive.openBox<String>(galleryCacheBox);
    });

    tearDown(() async {
      await Hive.close();
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('reads valid entries and skips corrupted JSON without throwing', () async {
      final box = Hive.box<String>(galleryCacheBox);
      await box.put(
        '1001',
        jsonEncode(const GalleryCache(gid: '1001', lastIndex: 12, time: 1000).toJson()),
      );
      await box.put('bad-json', '{not valid json');
      await box.put('bad-type', '["array_instead_of_object"]');
      await box.put(
        '1002',
        jsonEncode(const GalleryCache(gid: '1002', lastIndex: 5, time: 2000).toJson()),
      );

      final helper = HiveHelper();
      final caches = helper.getAllCaches();
      expect(caches.keys.toSet(), {'1001', '1002'});
      expect(caches['1001']?.lastIndex, 12);
      expect(caches['1002']?.lastIndex, 5);
    });
  });
}
