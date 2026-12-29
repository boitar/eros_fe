import 'package:isar_community/isar.dart';

import 'entities/annual_report_entities.dart';

/// 年度报告专属持久化契约（云端收藏快照、同步元数据、Phase 3 阅读会话埋点）。
abstract class AnnualReportStore {
  Future<void> upsertCloudFavorites(List<CloudFavoriteRecord> records);

  Future<List<CloudFavoriteRecord>> getCloudFavoritesInRange(
    String memberId,
    int startMs,
    int endMs,
  );

  Future<List<CloudFavoriteRecord>> getAllCloudFavorites(String memberId);

  Future<Map<String, CloudFavoriteRecord>> getCloudFavoritesByGids(
    String memberId,
    Iterable<String> gids,
  );

  Future<void> clearCloudFavorites(String memberId);

  Future<AnnualReportSyncMeta?> getSyncMeta(String memberId, int year);

  Future<List<AnnualReportSyncMeta>> getAllSyncMetas(String memberId);

  Future<void> putSyncMeta(AnnualReportSyncMeta meta);

  Future<void> clearSyncMeta(String memberId, {int? year});

  Future<void> recordReadingSession(ReadingSessionEvent event);

  Future<List<ReadingSessionEvent>> getReadingSessionsInRange(
    int startMs,
    int endMs,
  );

  Future<List<ReadingSessionEvent>> getAllReadingSessions();

  Future<void> clearReadingSessions({int? beforeMs});
}

/// 基于 Isar 的年度报告持久化实现。
class IsarAnnualReportStore implements AnnualReportStore {
  IsarAnnualReportStore(this.isar);

  final Isar isar;

  @override
  Future<void> upsertCloudFavorites(List<CloudFavoriteRecord> records) async {
    if (records.isEmpty) {
      return;
    }
    await isar.writeTxn(() async {
      await isar.cloudFavoriteRecords.putAllByMemberIdGid(records);
    });
  }

  @override
  Future<List<CloudFavoriteRecord>> getCloudFavoritesInRange(
    String memberId,
    int startMs,
    int endMs,
  ) async {
    if (memberId.isEmpty || startMs >= endMs) {
      return const <CloudFavoriteRecord>[];
    }
    return isar.cloudFavoriteRecords
        .where(sort: Sort.desc)
        .memberIdEqualToFavTimeBetween(
          memberId,
          startMs,
          endMs,
          includeLower: true,
          includeUpper: false,
        )
        .findAll();
  }

  @override
  Future<List<CloudFavoriteRecord>> getAllCloudFavorites(
    String memberId,
  ) async {
    if (memberId.isEmpty) {
      return const <CloudFavoriteRecord>[];
    }
    return isar.cloudFavoriteRecords
        .where(sort: Sort.desc)
        .memberIdEqualToAnyFavTime(memberId)
        .findAll();
  }

  @override
  Future<Map<String, CloudFavoriteRecord>> getCloudFavoritesByGids(
    String memberId,
    Iterable<String> gids,
  ) async {
    if (memberId.isEmpty) {
      return const <String, CloudFavoriteRecord>{};
    }
    final uniqueGids = gids
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (uniqueGids.isEmpty) {
      return const <String, CloudFavoriteRecord>{};
    }
    final memberIds = List<String>.filled(uniqueGids.length, memberId);
    final rows = await isar.cloudFavoriteRecords.getAllByMemberIdGid(
      memberIds,
      uniqueGids,
    );
    final map = <String, CloudFavoriteRecord>{};
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      if (row != null) {
        map[uniqueGids[i]] = row;
      }
    }
    return map;
  }

  @override
  Future<void> clearCloudFavorites(String memberId) async {
    if (memberId.isEmpty) {
      return;
    }
    await isar.writeTxn(() async {
      await isar.cloudFavoriteRecords
          .where()
          .memberIdEqualToAnyGid(memberId)
          .deleteAll();
    });
  }

  @override
  Future<AnnualReportSyncMeta?> getSyncMeta(String memberId, int year) async {
    if (memberId.isEmpty) {
      return null;
    }
    return isar.annualReportSyncMetas.getByMemberIdYear(memberId, year);
  }

  @override
  Future<List<AnnualReportSyncMeta>> getAllSyncMetas(String memberId) async {
    if (memberId.isEmpty) {
      return const <AnnualReportSyncMeta>[];
    }
    return isar.annualReportSyncMetas
        .where(sort: Sort.desc)
        .memberIdEqualToAnyYear(memberId)
        .findAll();
  }

  @override
  Future<void> putSyncMeta(AnnualReportSyncMeta meta) async {
    await isar.writeTxn(() async {
      await isar.annualReportSyncMetas.putByMemberIdYear(meta);
    });
  }

  @override
  Future<void> clearSyncMeta(String memberId, {int? year}) async {
    if (memberId.isEmpty) {
      return;
    }
    await isar.writeTxn(() async {
      if (year != null) {
        await isar.annualReportSyncMetas.deleteByMemberIdYear(memberId, year);
      } else {
        await isar.annualReportSyncMetas
            .where()
            .memberIdEqualToAnyYear(memberId)
            .deleteAll();
      }
    });
  }

  @override
  Future<void> recordReadingSession(ReadingSessionEvent event) async {
    await isar.writeTxn(() async {
      await isar.readingSessionEvents.put(event);
    });
  }

  @override
  Future<List<ReadingSessionEvent>> getReadingSessionsInRange(
    int startMs,
    int endMs,
  ) async {
    if (startMs >= endMs) {
      return const <ReadingSessionEvent>[];
    }
    return isar.readingSessionEvents
        .where(sort: Sort.asc)
        .startTimeBetween(
          startMs,
          endMs,
          includeLower: true,
          includeUpper: false,
        )
        .findAll();
  }

  @override
  Future<List<ReadingSessionEvent>> getAllReadingSessions() async {
    return isar.readingSessionEvents.where(sort: Sort.asc).anyStartTime().findAll();
  }

  @override
  Future<void> clearReadingSessions({int? beforeMs}) async {
    await isar.writeTxn(() async {
      if (beforeMs != null) {
        await isar.readingSessionEvents
            .where()
            .startTimeLessThan(beforeMs)
            .deleteAll();
      } else {
        await isar.readingSessionEvents.where().deleteAll();
      }
    });
  }
}

/// 纯内存实现，便于单测和隔离环境验证。
class InMemoryAnnualReportStore implements AnnualReportStore {
  final Map<String, Map<String, CloudFavoriteRecord>> _cloudFavorites =
      <String, Map<String, CloudFavoriteRecord>>{};
  final Map<String, Map<int, AnnualReportSyncMeta>> _syncMetas =
      <String, Map<int, AnnualReportSyncMeta>>{};
  final List<ReadingSessionEvent> _sessions = <ReadingSessionEvent>[];

  @override
  Future<void> upsertCloudFavorites(List<CloudFavoriteRecord> records) async {
    for (final record in records) {
      final bucket = _cloudFavorites.putIfAbsent(
        record.memberId,
        () => <String, CloudFavoriteRecord>{},
      );
      bucket[record.gid] = record;
    }
  }

  @override
  Future<List<CloudFavoriteRecord>> getCloudFavoritesInRange(
    String memberId,
    int startMs,
    int endMs,
  ) async {
    if (memberId.isEmpty || startMs >= endMs) {
      return const <CloudFavoriteRecord>[];
    }
    final items = (_cloudFavorites[memberId]?.values ?? const [])
        .where((e) => e.favTime >= startMs && e.favTime < endMs)
        .toList()
      ..sort((a, b) => b.favTime.compareTo(a.favTime));
    return items;
  }

  @override
  Future<List<CloudFavoriteRecord>> getAllCloudFavorites(
    String memberId,
  ) async {
    final items = (_cloudFavorites[memberId]?.values ?? const []).toList()
      ..sort((a, b) => b.favTime.compareTo(a.favTime));
    return items;
  }

  @override
  Future<Map<String, CloudFavoriteRecord>> getCloudFavoritesByGids(
    String memberId,
    Iterable<String> gids,
  ) async {
    final bucket = _cloudFavorites[memberId];
    if (bucket == null) {
      return const <String, CloudFavoriteRecord>{};
    }
    final result = <String, CloudFavoriteRecord>{};
    for (final gid in gids) {
      final record = bucket[gid];
      if (record != null) {
        result[gid] = record;
      }
    }
    return result;
  }

  @override
  Future<void> clearCloudFavorites(String memberId) async {
    _cloudFavorites.remove(memberId);
  }

  @override
  Future<AnnualReportSyncMeta?> getSyncMeta(String memberId, int year) async {
    return _syncMetas[memberId]?[year];
  }

  @override
  Future<List<AnnualReportSyncMeta>> getAllSyncMetas(String memberId) async {
    final items = (_syncMetas[memberId]?.values ?? const []).toList()
      ..sort((a, b) => b.year.compareTo(a.year));
    return items;
  }

  @override
  Future<void> putSyncMeta(AnnualReportSyncMeta meta) async {
    _syncMetas.putIfAbsent(
      meta.memberId,
      () => <int, AnnualReportSyncMeta>{},
    )[meta.year] = meta;
  }

  @override
  Future<void> clearSyncMeta(String memberId, {int? year}) async {
    if (year != null) {
      _syncMetas[memberId]?.remove(year);
    } else {
      _syncMetas.remove(memberId);
    }
  }

  @override
  Future<void> recordReadingSession(ReadingSessionEvent event) async {
    _sessions.add(event);
  }

  @override
  Future<List<ReadingSessionEvent>> getReadingSessionsInRange(
    int startMs,
    int endMs,
  ) async {
    if (startMs >= endMs) {
      return const <ReadingSessionEvent>[];
    }
    final items = _sessions
        .where((e) => e.startTime >= startMs && e.startTime < endMs)
        .toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    return items;
  }

  @override
  Future<List<ReadingSessionEvent>> getAllReadingSessions() async {
    final items = List<ReadingSessionEvent>.of(_sessions)
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    return items;
  }

  @override
  Future<void> clearReadingSessions({int? beforeMs}) async {
    if (beforeMs != null) {
      _sessions.removeWhere((e) => e.startTime < beforeMs);
    } else {
      _sessions.clear();
    }
  }
}
