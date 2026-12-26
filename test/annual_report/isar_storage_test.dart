import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:eros_fe/annual_report/annual_report.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:eros_fe/store/db/entity/tag_translat.dart';
import 'package:eros_fe/store/db/isar.dart';
import 'package:eros_fe/store/db/isar_helper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';

String? _resolveIsarLibraryPath() {
  final packageConfigFile = File('.dart_tool/package_config.json');
  if (!packageConfigFile.existsSync()) {
    return null;
  }
  try {
    final jsonMap =
        jsonDecode(packageConfigFile.readAsStringSync()) as Map<String, dynamic>;
    final packages = jsonMap['packages'] as List<dynamic>? ?? const <dynamic>[];
    for (final raw in packages) {
      if (raw is! Map<String, dynamic>) {
        continue;
      }
      if (raw['name'] == 'isar_community_flutter_libs') {
        final rootUri = Uri.parse(raw['rootUri'] as String);
        final rootDir = Directory.fromUri(
          packageConfigFile.parent.uri.resolveUri(rootUri),
        );
        final candidates = <String>[
          if (Platform.isMacOS) '${rootDir.path}/macos/libisar.dylib',
          if (Platform.isLinux) '${rootDir.path}/linux/libisar.so',
          if (Platform.isWindows) '${rootDir.path}/windows/isar.dll',
        ];
        for (final path in candidates) {
          if (File(path).existsSync()) {
            return path;
          }
        }
      }
    }
  } catch (_) {}
  return null;
}

void main() {
  final libPath = _resolveIsarLibraryPath();

  group(
    'Real Isar integration (IsarHelper & IsarAnnualReportStore)',
    skip: libPath == null ? 'Native Isar library not found in package cache' : null,
    () {
      late Directory tempDir;
      late Isar isar;
      late IsarHelper helper;
      late IsarAnnualReportStore store;

      setUpAll(() async {
        await Isar.initializeIsarCore(
          libraries: <Abi, String>{Abi.current(): libPath!},
        );
      });

      setUp(() async {
        tempDir = await Directory.systemTemp.createTemp('eros_annual_isar_');
        isar = await Isar.open(
          schemas,
          directory: tempDir.path,
          name: 'annual_test_${DateTime.now().microsecondsSinceEpoch}',
        );
        helper = IsarHelper()..isar = isar;
        store = IsarAnnualReportStore(isar);
      });

      tearDown(() async {
        await isar.close(deleteFromDisk: true);
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      test('IsarHelper range history, time bounds, download range, and batch tag translations', () async {
        final start2026 = DateTime(2026, 1, 1).millisecondsSinceEpoch;
        final mid2026 = DateTime(2026, 6, 15).millisecondsSinceEpoch;
        final end2026 = DateTime(2027, 1, 1).millisecondsSinceEpoch;
        final in2025 = DateTime(2025, 11, 20).millisecondsSinceEpoch;

        await helper.addHistoriesAsync([
          const GalleryProvider(gid: '1', englishTitle: 'Zero Time', lastViewTime: 0),
          GalleryProvider(gid: '2', englishTitle: '2025 Book', lastViewTime: in2025),
          GalleryProvider(gid: '3', englishTitle: 'Start Boundary', lastViewTime: start2026),
          GalleryProvider(gid: '4', englishTitle: 'Mid 2026', lastViewTime: mid2026),
          GalleryProvider(gid: '5', englishTitle: 'End Exclusive', lastViewTime: end2026),
        ]);

        // 闭开区间 [start2026, end2026) 包含 start2026、不包含 end2026
        final inRange = await helper.getHistoryInRange(start2026, end2026);
        expect(inRange.map((e) => e.gid).toList(), ['4', '3']);

        // 边界探测跳过 <= 0
        final bounds = await helper.getHistoryTimeBounds();
        expect(bounds.$1, in2025);
        expect(bounds.$2, end2026);

        // GalleryTask 按 addTime 范围查询
        await helper.putAllGalleryTasks([
          GalleryTask(
            gid: 10,
            token: 't10',
            title: 'DL 2025',
            dirPath: '/d/10',
            fileCount: 20,
            addTime: in2025,
          ),
          GalleryTask(
            gid: 11,
            token: 't11',
            title: 'DL 2026',
            dirPath: '/d/11',
            fileCount: 35,
            addTime: mid2026,
          ),
          GalleryTask(
            gid: 12,
            token: 't12',
            title: 'DL No Time',
            dirPath: '/d/12',
            fileCount: 15,
            addTime: null,
          ),
        ]);
        final tasks2026 = await helper.getGalleryTasksInRange(start2026, end2026);
        expect(tasks2026.map((e) => e.gid).toList(), [11]);

        // 批量 TagTranslat 查询并清理 markdown 图片
        await helper.putAllTagTranslate([
          TagTranslat(
            namespace: 'female',
            key: 'stockings',
            name: '长筒袜 ![img](https://example.com/a.png)',
            intro: '![preview](https://example.com/p.jpg) **长筒袜**是覆盖小腿与大腿的织物。',
          ),
          TagTranslat(
            namespace: 'parody',
            key: 'blue archive',
            name: '蔚蓝档案',
            intro: '<p>Nexon Games 开发的[校园战术RPG](https://example.com/ba)。</p>',
          ),
          TagTranslat(
            namespace: 'artist',
            key: 'alpha',
            name: 'Alpha',
            intro: '日本同人漫画家，以细腻的校园恋爱题材见长。',
          ),
        ]);
        final translated = await helper.findTagTranslationsBatch(const [
          ('female', 'stockings'),
          ('PARODY', 'Blue Archive'),
          ('female', 'missing'),
        ]);
        expect(translated, {
          'female:stockings': '长筒袜',
          'parody:blue archive': '蔚蓝档案',
        });

        // 批量一次查回 name 与 intro，且对空输入与未初始化 helper 安全兜底
        final infoMap = await helper.findTagInfoBatch(const [
          ('female', 'stockings'),
          ('PARODY', 'Blue Archive'),
          ('artist', 'alpha'),
          ('female', 'missing'),
        ]);
        expect(infoMap.keys.toSet(), {
          'female:stockings',
          'parody:blue archive',
          'artist:alpha',
        });
        expect(infoMap['female:stockings']?.name, '长筒袜');
        expect(infoMap['female:stockings']?.intro, contains('覆盖小腿与大腿'));
        expect(infoMap['parody:blue archive']?.intro, contains('校园战术RPG'));
        expect(infoMap['artist:alpha']?.intro, contains('日本同人漫画家'));

        expect(await helper.findTagInfoBatch(const []), isEmpty);
        final uninitialized = IsarHelper();
        expect(
          await uninitialized.findTagInfoBatch(const [('female', 'stockings')]),
          isEmpty,
        );
        expect(
          await uninitialized
              .findTagTranslationsBatch(const [('female', 'stockings')]),
          isEmpty,
        );
      });

      test('IsarAnnualReportStore persists CloudFavoriteRecord, SyncMeta, and ReadingSessionEvent', () async {
        final t1 = DateTime.utc(2026, 2, 1, 10, 0).millisecondsSinceEpoch;
        final t2 = DateTime.utc(2026, 9, 1, 10, 0).millisecondsSinceEpoch;
        final tPrev = DateTime.utc(2025, 8, 1, 10, 0).millisecondsSinceEpoch;

        await store.upsertCloudFavorites([
          CloudFavoriteRecord(
            memberId: 'u1',
            gid: '100',
            token: 'a',
            title: 'First',
            imgUrl: '',
            category: 'Doujinshi',
            filecount: 20,
            favcat: '1',
            favTitle: 'F1',
            favTime: t1,
            favNote: 'v1',
            syncedAt: t1,
          ),
          CloudFavoriteRecord(
            memberId: 'u1',
            gid: '101',
            token: 'b',
            title: 'Second',
            imgUrl: '',
            category: 'Manga',
            filecount: 30,
            favcat: '2',
            favTitle: 'F2',
            favTime: t2,
            syncedAt: t2,
          ),
          CloudFavoriteRecord(
            memberId: 'u1',
            gid: '99',
            token: 'c',
            title: 'Prev Year',
            imgUrl: '',
            category: 'Manga',
            filecount: 10,
            favcat: '0',
            favTitle: 'F0',
            favTime: tPrev,
            syncedAt: t2,
          ),
          CloudFavoriteRecord(
            memberId: 'u2',
            gid: '100',
            token: 'other',
            title: 'Other Member Same Gid',
            imgUrl: '',
            category: 'Manga',
            filecount: 10,
            favcat: '0',
            favTitle: 'F0',
            favTime: t1,
            syncedAt: t1,
          ),
        ]);

        // 复合唯一索引 (memberId, gid) 覆盖更新，不影响其他账号同 gid
        await store.upsertCloudFavorites([
          CloudFavoriteRecord(
            memberId: 'u1',
            gid: '100',
            token: 'a',
            title: 'First Updated',
            imgUrl: '',
            category: 'Doujinshi',
            filecount: 20,
            favcat: '3',
            favTitle: 'F3',
            favTime: t1,
            favNote: 'v2',
            syncedAt: t2,
          ),
        ]);

        final range2026 = await store.getCloudFavoritesInRange(
          'u1',
          DateTime.utc(2026, 1, 1).millisecondsSinceEpoch,
          DateTime.utc(2027, 1, 1).millisecondsSinceEpoch,
        );
        expect(range2026.map((e) => e.gid).toList(), ['101', '100']);
        expect(range2026.last.favcat, '3');
        expect(range2026.last.favNote, 'v2');

        final u2Records = await store.getAllCloudFavorites('u2');
        expect(u2Records, hasLength(1));
        expect(u2Records.single.title, 'Other Member Same Gid');

        // SyncMeta 复合唯一索引 (memberId, year)
        await store.putSyncMeta(
          AnnualReportSyncMeta(
            memberId: 'u1',
            year: 2026,
            headFavTime: t2,
            headGid: '101',
            resumeCursor: 'next-1',
            lastSyncedPages: 2,
          ),
        );
        await store.putSyncMeta(
          AnnualReportSyncMeta(
            memberId: 'u1',
            year: 2026,
            headFavTime: t2,
            headGid: '101',
            resumeCursor: null,
            yearSealed: false,
            lastSyncedPages: 3,
          ),
        );
        final meta = await store.getSyncMeta('u1', 2026);
        expect(meta?.lastSyncedPages, 3);
        expect(meta?.resumeCursor, isNull);

        // ReadingSessionEvent 读写与按区间查询/清理
        await store.recordReadingSession(
          ReadingSessionEvent(
            gid: '100',
            startTime: tPrev,
            endTime: tPrev + 60000,
            durationSec: 60,
            pagesRead: 10,
            maxPageIndex: 9,
            totalPages: 20,
            completed: false,
          ),
        );
        await store.recordReadingSession(
          ReadingSessionEvent(
            gid: '100',
            startTime: t1,
            endTime: t1 + 120000,
            durationSec: 120,
            pagesRead: 20,
            maxPageIndex: 19,
            totalPages: 20,
            completed: true,
          ),
        );

        final sessions2026 = await store.getReadingSessionsInRange(
          DateTime.utc(2026, 1, 1).millisecondsSinceEpoch,
          DateTime.utc(2027, 1, 1).millisecondsSinceEpoch,
        );
        expect(sessions2026, hasLength(1));
        expect(sessions2026.single.completed, isTrue);

        await store.clearReadingSessions(
          beforeMs: DateTime.utc(2026, 1, 1).millisecondsSinceEpoch,
        );
        final remaining = await store.getAllReadingSessions();
        expect(remaining, hasLength(1));
      });
    },
  );
}
