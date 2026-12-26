import 'package:isar_community/isar.dart';

part 'annual_report_entities.g.dart';

/// 云端收藏快照记录（Phase 2 增量同步持久化实体）。
@Collection()
class CloudFavoriteRecord {
  CloudFavoriteRecord({
    this.id = Isar.autoIncrement,
    required this.memberId,
    required this.gid,
    required this.token,
    required this.title,
    required this.imgUrl,
    required this.category,
    required this.filecount,
    this.rating,
    required this.favcat,
    required this.favTitle,
    required this.favTime,
    this.favNote,
    this.postTime,
    this.simpleTagsJson = '[]',
    required this.syncedAt,
  });

  Id id;

  @Index(composite: [CompositeIndex('gid')], unique: true, replace: true)
  @Index(composite: [CompositeIndex('favTime')])
  String memberId;

  String gid;

  String token;

  String title;

  String imgUrl;

  String category;

  int filecount;

  double? rating;

  String favcat;

  String favTitle;

  @Index()
  int favTime;

  String? favNote;

  String? postTime;

  /// 保留带 `namespace` 的 `SimpleTag` JSON 数组文本。
  String simpleTagsJson;

  int syncedAt;
}

/// 年度报告云端收藏同步元数据与断点（按账号与年份维度存储）。
@Collection()
class AnnualReportSyncMeta {
  AnnualReportSyncMeta({
    this.id = Isar.autoIncrement,
    required this.memberId,
    required this.year,
    this.headFavTime,
    this.headGid,
    this.resumeCursor,
    this.yearSealed = false,
    this.pendingRestorePostedOrder = false,
    this.lastSyncTime,
    this.lastSyncedPages = 0,
    this.favcatSummaryJson,
  });

  Id id;

  @Index(composite: [CompositeIndex('year')], unique: true, replace: true)
  String memberId;

  int year;

  int? headFavTime;

  String? headGid;

  String? resumeCursor;

  /// 往年拉取越过年初边界或到达末尾后置为 `true`，后续不再全量重扫。
  bool yearSealed;

  /// 临时切为 `inline_set=fs_f` 前置为 `true`，成功还原 `fs_p` 后清回 `false`；
  /// 即使进程中途被强杀，下次启动同步也能强制把远端排序还原为 `fs_p`。
  bool pendingRestorePostedOrder;

  int? lastSyncTime;

  int lastSyncedPages;

  /// 10 个收藏夹名称与 `totNum` 快照 JSON。
  String? favcatSummaryJson;
}

/// Phase 3 轻量阅读会话埋点事件。
@Collection()
class ReadingSessionEvent {
  ReadingSessionEvent({
    this.id = Isar.autoIncrement,
    required this.gid,
    required this.startTime,
    required this.endTime,
    required this.durationSec,
    required this.pagesRead,
    required this.maxPageIndex,
    required this.totalPages,
    required this.completed,
  });

  Id id;

  @Index()
  String gid;

  @Index()
  int startTime;

  int endTime;

  int durationSec;

  int pagesRead;

  int maxPageIndex;

  int totalPages;

  bool completed;
}
