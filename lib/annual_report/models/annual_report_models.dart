import 'dart:convert';
import 'dart:math' as math;

/// 年度报告的数据源模式。
enum AnnualReportDataMode {
  /// 纯离线模式：仅使用本地浏览历史、阅读进度缓存、本地收藏、下载记录与阅读会话埋点。
  offline,

  /// 云端融合模式：在本地数据基础上融合增量同步后的云端收藏快照与收藏夹分布。
  cloudFused,
}

/// 年度报告生成配置。
class AnnualReportConfig {
  const AnnualReportConfig({
    this.year,
    this.mode = AnnualReportDataMode.offline,
    this.memberId,
    this.translateTags = true,
    this.includeLocalFavorites = true,
    this.includeDownloads = true,
    this.includeSessionTelemetry = true,
  });

  /// 目标年份；为 `null` 时统计全部时间。
  final int? year;

  /// 数据源模式（纯离线 vs 云端融合）。
  final AnnualReportDataMode mode;

  /// 当前登录账号 ID（云端融合模式需要）。
  final String? memberId;

  /// 是否使用本地标签库翻译为中文。
  final bool translateTags;

  /// 是否纳入本地收藏统计。
  final bool includeLocalFavorites;

  /// 是否纳入本地下载记录统计。
  final bool includeDownloads;

  /// 是否纳入 Phase 3 阅读会话埋点统计。
  final bool includeSessionTelemetry;

  bool get isAllTime => year == null;

  AnnualReportConfig copyWith({
    int? year,
    bool clearYear = false,
    AnnualReportDataMode? mode,
    String? memberId,
    bool clearMemberId = false,
    bool? translateTags,
    bool? includeLocalFavorites,
    bool? includeDownloads,
    bool? includeSessionTelemetry,
  }) {
    return AnnualReportConfig(
      year: clearYear ? null : (year ?? this.year),
      mode: mode ?? this.mode,
      memberId: clearMemberId ? null : (memberId ?? this.memberId),
      translateTags: translateTags ?? this.translateTags,
      includeLocalFavorites:
          includeLocalFavorites ?? this.includeLocalFavorites,
      includeDownloads: includeDownloads ?? this.includeDownloads,
      includeSessionTelemetry:
          includeSessionTelemetry ?? this.includeSessionTelemetry,
    );
  }
}

/// 画廊代表作的透明推选理由，确保 UI 准确表达依据而不虚标重刷数据。
enum RepresentativePickReason {
  /// Phase 3：同一画廊存在 >= 2 次阅读会话，重刷次数最多。
  mostReread,

  /// Phase 3：存在真实阅读会话记录，累计停留时长最长。
  longestDuration,

  /// 存量历史：既已完读又已收藏，投入度最高。
  completedFavorited,

  /// 存量历史：已完读或阅读页数最深。
  deepestRead,

  /// 存量历史：已收藏（含云端收藏或备注加成）。
  favorited,

  /// 存量历史：已下载到本地长期保存。
  downloaded,

  /// 存量历史：评分最高。
  highestRated,

  /// 存量历史：无更强交互信号，按最近浏览/收藏时间推选。
  recent,
}

/// 画廊亮点摘要（最厚、最高分、年初首本、年末收官本、画师/原作代表作等）。
class GalleryHighlight {
  const GalleryHighlight({
    required this.gid,
    this.token = '',
    required this.title,
    this.imgUrl = '',
    this.category = '',
    this.filecount = 0,
    this.rating,
    this.timestampMs,
    this.url,
    this.favcat,
    this.favNote,
    this.sessionCount = 0,
    this.totalDurationSec = 0,
    this.pagesRead = 0,
    this.completed = false,
    this.isFavorited = false,
    this.isDownloaded = false,
    this.pickReason,
  });

  final String gid;
  final String token;
  final String title;
  final String imgUrl;
  final String category;
  final int filecount;
  final double? rating;
  final int? timestampMs;
  final String? url;
  final String? favcat;
  final String? favNote;

  /// Phase 3 统计的当年阅读会话次数（无会话埋点时为 0）。
  final int sessionCount;

  /// Phase 3 统计的累计阅读时长秒数（无会话埋点时为 0）。
  final int totalDurationSec;

  /// 估算或实测累计阅读页数。
  final int pagesRead;

  /// 是否已完读。
  final bool completed;

  /// 是否已收藏（本地历史收藏标记或云端收藏命中）。
  final bool isFavorited;

  /// 是否命中本地下载任务。
  final bool isDownloaded;

  /// 代表作选作依据（仅作为代表作返回时填充）。
  final RepresentativePickReason? pickReason;

  GalleryHighlight copyWith({
    String? gid,
    String? token,
    String? title,
    String? imgUrl,
    String? category,
    int? filecount,
    double? rating,
    int? timestampMs,
    String? url,
    String? favcat,
    String? favNote,
    int? sessionCount,
    int? totalDurationSec,
    int? pagesRead,
    bool? completed,
    bool? isFavorited,
    bool? isDownloaded,
    RepresentativePickReason? pickReason,
  }) {
    return GalleryHighlight(
      gid: gid ?? this.gid,
      token: token ?? this.token,
      title: title ?? this.title,
      imgUrl: imgUrl ?? this.imgUrl,
      category: category ?? this.category,
      filecount: filecount ?? this.filecount,
      rating: rating ?? this.rating,
      timestampMs: timestampMs ?? this.timestampMs,
      url: url ?? this.url,
      favcat: favcat ?? this.favcat,
      favNote: favNote ?? this.favNote,
      sessionCount: sessionCount ?? this.sessionCount,
      totalDurationSec: totalDurationSec ?? this.totalDurationSec,
      pagesRead: pagesRead ?? this.pagesRead,
      completed: completed ?? this.completed,
      isFavorited: isFavorited ?? this.isFavorited,
      isDownloaded: isDownloaded ?? this.isDownloaded,
      pickReason: pickReason ?? this.pickReason,
    );
  }
}

/// 年度阅读总览指标。
class AnnualReportOverview {
  const AnnualReportOverview({
    required this.totalBrowsed,
    required this.actuallyOpened,
    required this.estimatedPagesRead,
    required this.completedCount,
    required this.completionRate,
    required this.averagePages,
    required this.totalFileSizeBytes,
    this.cloudOnlyFootprintCount = 0,
    this.thickestGallery,
    this.highestRatedGallery,
    this.firstGalleryOfYear,
    this.lastGalleryOfYear,
  });

  /// 浏览画廊本数（本机进入详情页/写入历史 + 跨设备云端收藏补齐足迹）。
  final int totalBrowsed;

  /// 仅通过云端收藏补齐的跨设备足迹本数（本机无历史记录但当年已收藏）。
  final int cloudOnlyFootprintCount;

  /// 本机浏览历史本数（不含云端补齐足迹）。
  int get localBrowsedCount =>
      math.max(0, totalBrowsed - cloudOnlyFootprintCount);

  /// 实际翻开阅读本数（命中阅读缓存或存在阅读会话事件）。
  final int actuallyOpened;

  /// 估算累计翻页数。
  final int estimatedPagesRead;

  /// 完读本数（读到最后一页或达到完读阈值）。
  final int completedCount;

  /// 完读率（0.0 ~ 1.0，分母为实际翻开且已知总页数的画廊数）。
  final double completionRate;

  /// 平均单本页数（基于已知页数的浏览画廊）。
  final double averagePages;

  /// 累计画廊体积（字节，来自已加载详情的 filesize）。
  final int totalFileSizeBytes;

  final GalleryHighlight? thickestGallery;
  final GalleryHighlight? highestRatedGallery;
  final GalleryHighlight? firstGalleryOfYear;
  final GalleryHighlight? lastGalleryOfYear;
}

/// 单月统计桶。
class MonthlyBucket {
  const MonthlyBucket({
    required this.month,
    required this.browsedCount,
    required this.cloudFavCount,
    required this.estimatedPages,
    this.cloudOnlyCount = 0,
  });

  /// 月份 1..12。
  final int month;
  final int browsedCount;
  final int cloudFavCount;
  final int estimatedPages;

  /// 该月仅通过云端收藏补齐的跨设备足迹数（与同月本机浏览按 gid 去重）。
  final int cloudOnlyCount;

  /// 该月融合后的年度足迹总数（本机浏览 + 云端补齐）。
  int get unifiedCount => browsedCount + cloudOnlyCount;
}

/// 单日阅读峰值。
class DailyPeak {
  const DailyPeak({
    required this.dateKey,
    required this.year,
    required this.month,
    required this.day,
    required this.count,
  });

  final String dateKey;
  final int year;
  final int month;
  final int day;
  final int count;
}

/// 12 个月分布与单日峰值。
class MonthlyStats {
  const MonthlyStats({
    required this.months,
    this.mostActiveMonth,
    this.mostActiveMonthCount = 0,
    this.busiestDay,
  });

  final List<MonthlyBucket> months;
  final int? mostActiveMonth;
  final int mostActiveMonthCount;
  final DailyPeak? busiestDay;
}

/// 24 小时作息分布。
class HourlyStats {
  const HourlyStats({
    required this.hourCounts,
    this.peakHour,
    required this.peakPeriodLabel,
    required this.peakPeriodStartHour,
    required this.peakPeriodEndHour,
    required this.lateNightCount,
    required this.lateNightRatio,
  });

  /// 长度固定为 24，下标 0..23 对应本地小时。
  final List<int> hourCounts;

  /// 最活跃小时（0..23），无数据时为 `null`。
  final int? peakHour;

  /// 黄金阅读时段标签（例如 `深夜 (00:00-05:59)` / `晚间 (18:00-23:59)`）。
  final String peakPeriodLabel;

  final int peakPeriodStartHour;
  final int peakPeriodEndHour;

  /// 深夜（00:00 ~ 05:59）阅读本数。
  final int lateNightCount;

  /// 深夜阅读占比（0.0 ~ 1.0）。
  final double lateNightRatio;
}

/// 画廊分类占比（支持离线浏览与云端收藏双口径对比）。
class CategoryStat {
  const CategoryStat({
    required this.category,
    required this.readCount,
    required this.readRatio,
    required this.favCount,
    required this.favRatio,
  });

  final String category;
  final int readCount;
  final double readRatio;
  final int favCount;
  final double favRatio;
}

/// 语言占比与离线/收藏偏好差异。
class LanguageStat {
  const LanguageStat({
    required this.language,
    required this.displayName,
    required this.readCount,
    required this.readRatio,
    required this.favCount,
    required this.favRatio,
    required this.favReadDeltaRatio,
  });

  /// 标准化语言标识，如 `chinese` / `japanese` / `english` / `unknown`。
  final String language;
  final String displayName;
  final int readCount;
  final double readRatio;
  final int favCount;
  final double favRatio;

  /// `favRatio - readRatio`，正值表示相对更倾向于收藏该语言。
  final double favReadDeltaRatio;
}

/// 同步阶段与「弹射世界」等待台使用的轻量预览卡片数据。
class CloudFavoritePreviewItem {
  const CloudFavoritePreviewItem({
    required this.gid,
    required this.title,
    this.imgUrl,
    this.category,
    this.favcat,
    this.previewTags = const <String>[],
  });

  final String gid;
  final String title;
  final String? imgUrl;
  final String? category;
  final int? favcat;

  /// 过滤噪声标签后的最多 3 个短标签，用于弹射等待台生成 `#tag` 球。
  final List<String> previewTags;
}

/// Top 画师 / 社团 / Coser 榜单条目。
class CreatorRankItem {
  const CreatorRankItem({
    required this.name,
    required this.canonicalKey,
    required this.role,
    this.namespace,
    required this.readCount,
    required this.favCount,
    required this.totalCount,
    this.representative,
    this.intro,
    this.commentary,
    this.safeCommentary,
  });

  final String name;
  final String canonicalKey;

  /// `'artist'` / `'group'` / `'cosplayer'` / `'unknown'`。
  final String role;
  final String? namespace;
  final int readCount;
  final int favCount;

  /// 去重后的关联作品总数（浏览与收藏同一 gid 只计一次）。
  final int totalCount;

  final GalleryHighlight? representative;

  /// 清洗后的本地 EhTagTranslation 词条简介（无记录或过短时为 `null`）。
  final String? intro;

  /// 普通模式离线锐评。
  final String? commentary;

  /// 防社死模式中性克制点评。
  final String? safeCommentary;

  CreatorRankItem copyWith({
    String? name,
    String? canonicalKey,
    String? role,
    String? namespace,
    int? readCount,
    int? favCount,
    int? totalCount,
    GalleryHighlight? representative,
    String? intro,
    bool clearIntro = false,
    String? commentary,
    String? safeCommentary,
  }) {
    return CreatorRankItem(
      name: name ?? this.name,
      canonicalKey: canonicalKey ?? this.canonicalKey,
      role: role ?? this.role,
      namespace: namespace ?? this.namespace,
      readCount: readCount ?? this.readCount,
      favCount: favCount ?? this.favCount,
      totalCount: totalCount ?? this.totalCount,
      representative: representative ?? this.representative,
      intro: clearIntro ? null : (intro ?? this.intro),
      commentary: commentary ?? this.commentary,
      safeCommentary: safeCommentary ?? this.safeCommentary,
    );
  }
}

/// Top 原作 / 角色 / 核心 XP 标签榜单条目。
class TagRankItem {
  const TagRankItem({
    required this.namespace,
    required this.key,
    required this.translatedName,
    required this.readCount,
    required this.favCount,
    required this.totalCount,
    required this.favConversionRate,
    this.representative,
    this.intro,
    this.commentary,
    this.safeCommentary,
  });

  final String namespace;
  final String key;
  final String translatedName;
  final int readCount;
  final int favCount;
  final int totalCount;

  /// 收藏转化率（0.0 ~ 1.0）。
  final double favConversionRate;

  /// 最能代表该原作/角色/标签的作品摘要（含智能选作依据）。
  final GalleryHighlight? representative;

  /// 清洗后的本地 EhTagTranslation 词条简介（无记录或过短时为 `null`）。
  final String? intro;

  /// 普通模式离线锐评。
  final String? commentary;

  /// 防社死模式中性克制点评。
  final String? safeCommentary;

  TagRankItem copyWith({
    String? namespace,
    String? key,
    String? translatedName,
    int? readCount,
    int? favCount,
    int? totalCount,
    double? favConversionRate,
    GalleryHighlight? representative,
    String? intro,
    bool clearIntro = false,
    String? commentary,
    String? safeCommentary,
  }) {
    return TagRankItem(
      namespace: namespace ?? this.namespace,
      key: key ?? this.key,
      translatedName: translatedName ?? this.translatedName,
      readCount: readCount ?? this.readCount,
      favCount: favCount ?? this.favCount,
      totalCount: totalCount ?? this.totalCount,
      favConversionRate: favConversionRate ?? this.favConversionRate,
      representative: representative ?? this.representative,
      intro: clearIntro ? null : (intro ?? this.intro),
      commentary: commentary ?? this.commentary,
      safeCommentary: safeCommentary ?? this.safeCommentary,
    );
  }
}

/// 「身体很诚实」XP 对比洞察：致命开关 Top 5 vs 嘴上不收偷偷在刷 Top 3 与综合多维锐评。
class XpContrastInsights {
  const XpContrastInsights({
    this.fatalSwitchTag,
    this.secretCravingTag,
    this.topFatalSwitches = const <TagRankItem>[],
    this.topSecretCravings = const <TagRankItem>[],
    this.compositeCommentary = '',
    this.safeCompositeCommentary = '',
  });

  static const empty = XpContrastInsights();

  /// 致命开关榜首（向后兼容单字段）：高频浏览且贝叶斯平滑置信收藏率最高的非噪声 XP 标签。
  final TagRankItem? fatalSwitchTag;

  /// 嘴上不收、偷偷在刷榜首（向后兼容单字段）：高频浏览但收藏转化率极低的非噪声 XP 标签。
  final TagRankItem? secretCravingTag;

  /// 致命开关 Top 5（按贝叶斯平滑置信收藏率排序）。
  final List<TagRankItem> topFatalSwitches;

  /// 嘴上不收、偷偷在刷 Top 3（与致命开关互斥、高浏览低收藏）。
  final List<TagRankItem> topSecretCravings;

  /// 综合前五 XP + 致命开关 Top 5 + 偷刷 Top 3 生成的直白多维锐评。
  final String compositeCommentary;

  /// 社死防护模式下的干净脱敏综合点评。
  final String safeCompositeCommentary;

  bool get hasAny =>
      fatalSwitchTag != null ||
      secretCravingTag != null ||
      topFatalSwitches.isNotEmpty ||
      topSecretCravings.isNotEmpty;

  XpContrastInsights copyWith({
    TagRankItem? fatalSwitchTag,
    TagRankItem? secretCravingTag,
    List<TagRankItem>? topFatalSwitches,
    List<TagRankItem>? topSecretCravings,
    String? compositeCommentary,
    String? safeCompositeCommentary,
  }) {
    return XpContrastInsights(
      fatalSwitchTag: fatalSwitchTag ?? this.fatalSwitchTag,
      secretCravingTag: secretCravingTag ?? this.secretCravingTag,
      topFatalSwitches: topFatalSwitches ?? this.topFatalSwitches,
      topSecretCravings: topSecretCravings ?? this.topSecretCravings,
      compositeCommentary: compositeCommentary ?? this.compositeCommentary,
      safeCompositeCommentary:
          safeCompositeCommentary ?? this.safeCompositeCommentary,
    );
  }
}

/// 单套年度称号文案。
class AnnualTitle {
  const AnnualTitle({
    required this.personaKey,
    required this.title,
    required this.subtitle,
    required this.badges,
  });

  final String personaKey;
  final String title;
  final String subtitle;
  final List<String> badges;
}

/// 正常版与社死防护脱敏版两套年度称号。
class AnnualTitlePair {
  const AnnualTitlePair({
    required this.normal,
    required this.safe,
  });

  final AnnualTitle normal;
  final AnnualTitle safe;
}

/// 单个云端收藏夹分布项（0..9）。
class FavcatDistributionItem {
  const FavcatDistributionItem({
    required this.favcat,
    required this.title,
    required this.colorValue,
    required this.yearAddedCount,
    this.totalSnapshotCount,
    required this.ratio,
  });

  final String favcat;
  final String title;

  /// ARGB 32 位颜色值，与 `ThemeColors.favColor` 一致。
  final int colorValue;

  /// 当前报告范围内新增的云端收藏数。
  final int yearAddedCount;

  /// `favorites.php` 顶栏快照记录的该收藏夹累计总本数。
  final int? totalSnapshotCount;

  /// 占本年度云端新增收藏总数的比例（0.0 ~ 1.0）。
  final double ratio;
}

/// 精选收藏备注条目。
class FavNoteHighlight {
  const FavNoteHighlight({
    required this.gid,
    required this.token,
    required this.title,
    required this.imgUrl,
    required this.favcat,
    required this.favTitle,
    required this.note,
    this.favTime,
  });

  final String gid;
  final String token;
  final String title;
  final String imgUrl;
  final String favcat;
  final String favTitle;
  final String note;
  final int? favTime;
}

/// 收藏与囤积回顾（离线口径 + 云端融合口径）。
class CollectionRecap {
  const CollectionRecap({
    required this.historyFavoritedCount,
    required this.historyFavConversionRate,
    required this.localFavTotalCount,
    required this.localFavYearAddedCount,
    required this.localFavTimestampedCount,
    required this.downloadGalleryCount,
    required this.downloadTotalPages,
    required this.hasCloudFavorites,
    required this.cloudFavYearAddedCount,
    required this.favcatDistribution,
    required this.noteHighlights,
  });

  final int historyFavoritedCount;
  final double historyFavConversionRate;
  final int localFavTotalCount;
  final int localFavYearAddedCount;
  final int localFavTimestampedCount;
  final int downloadGalleryCount;
  final int downloadTotalPages;

  final bool hasCloudFavorites;
  final int cloudFavYearAddedCount;
  final List<FavcatDistributionItem> favcatDistribution;
  final List<FavNoteHighlight> noteHighlights;
}

/// Phase 3 重刷 Top 画廊条目。
class RereadRankItem {
  const RereadRankItem({
    required this.gid,
    required this.title,
    required this.imgUrl,
    this.token = '',
    required this.sessionCount,
    required this.totalDurationSec,
    required this.totalPagesRead,
  });

  final String gid;
  final String title;
  final String imgUrl;
  final String token;
  final int sessionCount;
  final int totalDurationSec;
  final int totalPagesRead;
}

/// Phase 3 轻量阅读会话增强统计（有事件数据才启用，同一画廊 30 分钟内自动合并为单次完整阅读）。
class SessionTelemetryStats {
  const SessionTelemetryStats({
    required this.hasSessionTelemetry,
    this.sessionCount = 0,
    this.totalDurationSec = 0,
    this.averageDurationSec = 0,
    this.totalSessionPagesRead = 0,
    this.topRereads = const <RereadRankItem>[],
    this.longestStreakDays = 0,
    this.longestStreakStartDate,
    this.longestStreakEndDate,
    this.earliestSessionTimeMs,
    this.mostRereadGallery,
  });

  static const empty = SessionTelemetryStats(hasSessionTelemetry: false);

  final bool hasSessionTelemetry;
  final int sessionCount;
  final int totalDurationSec;
  final double averageDurationSec;
  final int totalSessionPagesRead;
  final List<RereadRankItem> topRereads;
  final int longestStreakDays;
  final String? longestStreakStartDate;
  final String? longestStreakEndDate;

  /// 最早一条阅读计时记录的起始时间戳（毫秒），用于在 UI 展示「自 MM/DD 启用」。
  final int? earliestSessionTimeMs;

  /// 经 30 分钟合并后仍存在跨时段真重刷（`sessionCount >= 2`）的榜首代表作。
  final GalleryHighlight? mostRereadGallery;
}

/// 透明数据口径说明，让 UI 准确展示当前报告的数据来源与统计边界。
class DataCoverageInfo {
  const DataCoverageInfo({
    required this.mode,
    this.year,
    this.rangeStartMs,
    this.rangeEndMs,
    this.earliestHistoryMs,
    this.latestHistoryMs,
    required this.hasCloudFavorites,
    required this.cloudRecordCount,
    required this.cloudYearSealed,
    required this.cloudPartialSync,
    this.cloudLastSyncTimeMs,
    required this.localFavTotalCount,
    required this.localFavTimestampedCount,
    required this.hasSessionTelemetry,
    required this.notes,
  });

  final AnnualReportDataMode mode;
  final int? year;
  final int? rangeStartMs;
  final int? rangeEndMs;
  final int? earliestHistoryMs;
  final int? latestHistoryMs;
  final bool hasCloudFavorites;
  final int cloudRecordCount;
  final bool cloudYearSealed;
  final bool cloudPartialSync;
  final int? cloudLastSyncTimeMs;
  final int localFavTotalCount;
  final int localFavTimestampedCount;
  final bool hasSessionTelemetry;
  final List<String> notes;
}

/// 年度报告完整聚合结果。
class AnnualReportData {
  const AnnualReportData({
    required this.config,
    required this.generatedAtMs,
    required this.overview,
    required this.monthlyStats,
    required this.hourlyStats,
    required this.categories,
    required this.languages,
    required this.topCreators,
    required this.topParodies,
    required this.topCharacters,
    required this.topXpTags,
    this.xpContrastInsights = XpContrastInsights.empty,
    required this.titles,
    required this.collectionRecap,
    required this.sessionTelemetry,
    required this.coverage,
  });

  final AnnualReportConfig config;
  final int generatedAtMs;
  final AnnualReportOverview overview;
  final MonthlyStats monthlyStats;
  final HourlyStats hourlyStats;
  final List<CategoryStat> categories;
  final List<LanguageStat> languages;
  final List<CreatorRankItem> topCreators;
  final List<TagRankItem> topParodies;
  final List<TagRankItem> topCharacters;
  final List<TagRankItem> topXpTags;
  final XpContrastInsights xpContrastInsights;
  final AnnualTitlePair titles;
  final CollectionRecap collectionRecap;
  final SessionTelemetryStats sessionTelemetry;
  final DataCoverageInfo coverage;

  bool get isEmpty =>
      overview.totalBrowsed == 0 &&
      collectionRecap.cloudFavYearAddedCount == 0 &&
      !sessionTelemetry.hasSessionTelemetry;

  AnnualReportData copyWith({
    AnnualReportConfig? config,
    int? generatedAtMs,
    AnnualReportOverview? overview,
    MonthlyStats? monthlyStats,
    HourlyStats? hourlyStats,
    List<CategoryStat>? categories,
    List<LanguageStat>? languages,
    List<CreatorRankItem>? topCreators,
    List<TagRankItem>? topParodies,
    List<TagRankItem>? topCharacters,
    List<TagRankItem>? topXpTags,
    XpContrastInsights? xpContrastInsights,
    AnnualTitlePair? titles,
    CollectionRecap? collectionRecap,
    SessionTelemetryStats? sessionTelemetry,
    DataCoverageInfo? coverage,
  }) {
    return AnnualReportData(
      config: config ?? this.config,
      generatedAtMs: generatedAtMs ?? this.generatedAtMs,
      overview: overview ?? this.overview,
      monthlyStats: monthlyStats ?? this.monthlyStats,
      hourlyStats: hourlyStats ?? this.hourlyStats,
      categories: categories ?? this.categories,
      languages: languages ?? this.languages,
      topCreators: topCreators ?? this.topCreators,
      topParodies: topParodies ?? this.topParodies,
      topCharacters: topCharacters ?? this.topCharacters,
      topXpTags: topXpTags ?? this.topXpTags,
      xpContrastInsights: xpContrastInsights ?? this.xpContrastInsights,
      titles: titles ?? this.titles,
      collectionRecap: collectionRecap ?? this.collectionRecap,
      sessionTelemetry: sessionTelemetry ?? this.sessionTelemetry,
      coverage: coverage ?? this.coverage,
    );
  }
}

// ---------------------------------------------------------------------------
// 纯 Dart 聚合引擎输入 DTO（可直接通过 Isolate.run 传递，零 Flutter/GetX 依赖）
// ---------------------------------------------------------------------------

/// 标准化标签输入条目。
class AnnualReportTagInput {
  const AnnualReportTagInput({
    required this.namespace,
    required this.key,
    this.translatedName,
  });

  final String namespace;
  final String key;
  final String? translatedName;
}

/// 画廊元数据纯 Dart 输入条目（可由 `GalleryProvider` 映射）。
class AnnualReportGalleryItem {
  const AnnualReportGalleryItem({
    required this.gid,
    this.token = '',
    this.englishTitle = '',
    this.japaneseTitle = '',
    this.imgUrl = '',
    this.url,
    this.category = '',
    this.language = '',
    this.translated = '',
    this.filecount = 0,
    this.filesize = 0,
    this.rating,
    this.lastViewTime,
    this.favcat = '',
    this.favTitle = '',
    this.favNote,
    this.favTime,
    this.localFav = false,
    this.localFavTime,
    this.hasFullDetailTags = false,
    this.tags = const <AnnualReportTagInput>[],
  });

  final String gid;
  final String token;
  final String englishTitle;
  final String japaneseTitle;
  final String imgUrl;
  final String? url;
  final String category;
  final String language;
  final String translated;
  final int filecount;
  final int filesize;
  final double? rating;
  final int? lastViewTime;
  final String favcat;
  final String favTitle;
  final String? favNote;
  final int? favTime;
  final bool localFav;
  final int? localFavTime;

  /// 是否拥有详情页完整 `tagGroup`。
  final bool hasFullDetailTags;
  final List<AnnualReportTagInput> tags;

  String get displayTitle =>
      japaneseTitle.trim().isNotEmpty ? japaneseTitle.trim() : englishTitle.trim();
}

/// 阅读进度缓存纯 Dart 输入条目（来自 Hive `GalleryCache`）。
class AnnualReportCacheItem {
  const AnnualReportCacheItem({
    required this.gid,
    this.lastIndex,
    this.time,
  });

  final String gid;
  final int? lastIndex;
  final int? time;
}

/// 下载任务纯 Dart 输入条目（来自 Isar `GalleryTask`）。
class AnnualReportDownloadItem {
  const AnnualReportDownloadItem({
    required this.gid,
    required this.title,
    required this.fileCount,
    this.addTime,
    this.category,
  });

  final String gid;
  final String title;
  final int fileCount;
  final int? addTime;
  final String? category;
}

/// 云端收藏快照纯 Dart 输入条目（来自 Isar `CloudFavoriteRecord`）。
class AnnualReportCloudFavItem {
  const AnnualReportCloudFavItem({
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
    this.tags = const <AnnualReportTagInput>[],
  });

  final String gid;
  final String token;
  final String title;
  final String imgUrl;
  final String category;
  final int filecount;
  final double? rating;
  final String favcat;
  final String favTitle;
  final int favTime;
  final String? favNote;
  final String? postTime;
  final List<AnnualReportTagInput> tags;
}

/// 收藏夹顶栏快照项（用于 `favcatSummaryJson` 序列化与展示）。
class AnnualReportFavcatSummary {
  const AnnualReportFavcatSummary({
    required this.favId,
    required this.favTitle,
    this.totNum,
  });

  factory AnnualReportFavcatSummary.fromJson(Map<String, dynamic> json) {
    return AnnualReportFavcatSummary(
      favId: (json['favId'] ?? '').toString(),
      favTitle: (json['favTitle'] ?? '').toString(),
      totNum: json['totNum'] == null ? null : int.tryParse('${json['totNum']}'),
    );
  }

  final String favId;
  final String favTitle;
  final int? totNum;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'favId': favId,
        'favTitle': favTitle,
        if (totNum != null) 'totNum': totNum,
      };

  static List<AnnualReportFavcatSummary> decodeList(String? rawJson) {
    if (rawJson == null || rawJson.isEmpty) {
      return const <AnnualReportFavcatSummary>[];
    }
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! List) {
        return const <AnnualReportFavcatSummary>[];
      }
      return decoded
          .whereType<Map>()
          .map(
            (e) => AnnualReportFavcatSummary.fromJson(
              Map<String, dynamic>.from(e),
            ),
          )
          .toList(growable: false);
    } catch (_) {
      return const <AnnualReportFavcatSummary>[];
    }
  }

  static String encodeList(List<AnnualReportFavcatSummary> items) {
    return jsonEncode(items.map((e) => e.toJson()).toList(growable: false));
  }
}

/// 云端同步元信息快照（纯 Dart）。
class AnnualReportSyncMetaSnapshot {
  const AnnualReportSyncMetaSnapshot({
    required this.year,
    this.headFavTime,
    this.headGid,
    this.resumeCursor,
    this.yearSealed = false,
    this.lastSyncTime,
    this.lastSyncedPages = 0,
    this.favcatSummaries = const <AnnualReportFavcatSummary>[],
  });

  final int year;
  final int? headFavTime;
  final String? headGid;
  final String? resumeCursor;
  final bool yearSealed;
  final int? lastSyncTime;
  final int lastSyncedPages;
  final List<AnnualReportFavcatSummary> favcatSummaries;
}

/// Phase 3 阅读会话纯 Dart 输入条目（来自 Isar `ReadingSessionEvent`）。
class AnnualReportSessionItem {
  const AnnualReportSessionItem({
    required this.gid,
    required this.startTime,
    required this.endTime,
    required this.durationSec,
    required this.pagesRead,
    required this.maxPageIndex,
    required this.totalPages,
    required this.completed,
  });

  final String gid;
  final int startTime;
  final int endTime;
  final int durationSec;
  final int pagesRead;
  final int maxPageIndex;
  final int totalPages;
  final bool completed;
}

/// 聚合引擎全量输入快照。
class AnnualReportAggregateInput {
  const AnnualReportAggregateInput({
    required this.config,
    this.rangeStartMs,
    this.rangeEndMs,
    this.earliestHistoryMs,
    this.latestHistoryMs,
    this.historyItems = const <AnnualReportGalleryItem>[],
    this.enrichmentGalleries = const <String, AnnualReportGalleryItem>{},
    this.galleryCaches = const <String, AnnualReportCacheItem>{},
    this.localFavorites = const <AnnualReportGalleryItem>[],
    this.downloadTasks = const <AnnualReportDownloadItem>[],
    this.cloudFavorites = const <AnnualReportCloudFavItem>[],
    this.cloudFavcatSummaries = const <AnnualReportFavcatSummary>[],
    this.syncMeta,
    this.readingSessions = const <AnnualReportSessionItem>[],
    this.tagTranslations = const <String, String>{},
    required this.generatedAtMs,
  });

  final AnnualReportConfig config;
  final int? rangeStartMs;
  final int? rangeEndMs;
  final int? earliestHistoryMs;
  final int? latestHistoryMs;
  final List<AnnualReportGalleryItem> historyItems;

  /// 仅用于云端收藏左连接补齐详情元数据的历史画廊索引（不计入当年阅读数）。
  final Map<String, AnnualReportGalleryItem> enrichmentGalleries;

  final Map<String, AnnualReportCacheItem> galleryCaches;
  final List<AnnualReportGalleryItem> localFavorites;
  final List<AnnualReportDownloadItem> downloadTasks;
  final List<AnnualReportCloudFavItem> cloudFavorites;
  final List<AnnualReportFavcatSummary> cloudFavcatSummaries;
  final AnnualReportSyncMetaSnapshot? syncMeta;
  final List<AnnualReportSessionItem> readingSessions;

  /// `'$namespace:$key'`（小写） -> 清洗后的中文翻译名。
  final Map<String, String> tagTranslations;

  final int generatedAtMs;
}
