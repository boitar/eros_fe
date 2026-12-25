import '../models/annual_report_models.dart';

/// 纯 Dart 年度称号生成器：独立输出「正常版」与「社死防护脱敏版」两套文案。
abstract final class AnnualReportTitleGenerator {
  static AnnualTitlePair generate({
    required AnnualReportOverview overview,
    required HourlyStats hourlyStats,
    required List<CategoryStat> categories,
    required List<CreatorRankItem> topCreators,
    required List<TagRankItem> topXpTags,
    required CollectionRecap collectionRecap,
    required SessionTelemetryStats sessionTelemetry,
  }) {
    final totalBrowsed = overview.totalBrowsed;
    final totalFav = collectionRecap.hasCloudFavorites
        ? collectionRecap.cloudFavYearAddedCount
        : collectionRecap.historyFavoritedCount;
    final topCategory = categories.isNotEmpty ? categories.first : null;
    final topCreator = topCreators.isNotEmpty ? topCreators.first : null;
    final topXp = topXpTags.isNotEmpty ? topXpTags.first : null;

    final normalBadges = <String>[];
    final safeBadges = <String>[];

    if (hourlyStats.lateNightRatio >= 0.35 && hourlyStats.lateNightCount >= 3) {
      normalBadges.add('深夜修仙党');
      safeBadges.add('夜读常客');
    }
    if (overview.actuallyOpened >= 5 && overview.completionRate >= 0.75) {
      normalBadges.add('从头品到尾');
      safeBadges.add('高完读率');
    }
    if (totalFav >= 30 ||
        (totalBrowsed >= 10 &&
            collectionRecap.historyFavConversionRate >= 0.45)) {
      normalBadges.add('松鼠囤本王');
      safeBadges.add('深度馆藏家');
    }
    if (sessionTelemetry.hasSessionTelemetry &&
        sessionTelemetry.longestStreakDays >= 7) {
      normalBadges.add('连续打卡 ${sessionTelemetry.longestStreakDays} 天');
      safeBadges.add('连续阅读 ${sessionTelemetry.longestStreakDays} 天');
    }
    if (sessionTelemetry.hasSessionTelemetry &&
        sessionTelemetry.topRereads.isNotEmpty &&
        sessionTelemetry.topRereads.first.sessionCount >= 3) {
      normalBadges.add('经典常刷');
      safeBadges.add('偏爱重温');
    }
    if (topCreator != null && topCreator.totalCount >= 5) {
      normalBadges.add('画师铁粉');
      safeBadges.add('作者专粉');
    }
    if (normalBadges.isEmpty && (totalBrowsed > 0 || totalFav > 0)) {
      normalBadges.add('随缘漫游');
      safeBadges.add('轻松阅览');
    }

    // 1) 数据极少 / 刚启程
    if (totalBrowsed == 0 && totalFav == 0) {
      return const AnnualTitlePair(
        normal: AnnualTitle(
          personaKey: 'quiet_start',
          title: '待启封的书签',
          subtitle: '这一年还没留下足迹，下一次翻页就是新篇章。',
          badges: <String>['蓄势待发'],
        ),
        safe: AnnualTitle(
          personaKey: 'quiet_start',
          title: '留白的阅读志',
          subtitle: '今年暂未记录阅读足迹，期待下一段书页旅程。',
          badges: <String>['全新开始'],
        ),
      );
    }

    // 2) 重度深夜鉴赏家
    if (hourlyStats.lateNightRatio >= 0.45 && hourlyStats.lateNightCount >= 5) {
      return AnnualTitlePair(
        normal: AnnualTitle(
          personaKey: 'midnight_connoisseur',
          title: '凌晨三点的绅士鉴赏家',
          subtitle:
              '${(hourlyStats.lateNightRatio * 100).round()}% 的翻阅都在午夜之后，夜深人静才是你的黄金鉴赏档。',
          badges: normalBadges.take(4).toList(growable: false),
        ),
        safe: AnnualTitle(
          personaKey: 'midnight_connoisseur',
          title: '守夜书灯的夜读者',
          subtitle:
              '${(hourlyStats.lateNightRatio * 100).round()}% 的阅读发生在深夜，你在静谧的夜色中享受独处时光。',
          badges: safeBadges.take(4).toList(growable: false),
        ),
      );
    }

    // 3) 极致囤积 / 收藏大户
    if (totalFav >= 80 ||
        (collectionRecap.hasCloudFavorites &&
            totalFav > totalBrowsed &&
            totalFav >= 20)) {
      return AnnualTitlePair(
        normal: AnnualTitle(
          personaKey: 'hoarder_archivist',
          title: '赛博仓鼠囤本大师',
          subtitle: '今年收下 $totalFav 本心头好，先收藏进夹子再慢慢施法才是终极优雅。',
          badges: normalBadges.take(4).toList(growable: false),
        ),
        safe: AnnualTitle(
          personaKey: 'hoarder_archivist',
          title: '私人数字馆藏主理人',
          subtitle: '今年精心归档了 $totalFav 部作品，用心打理着自己的灵感书库。',
          badges: safeBadges.take(4).toList(growable: false),
        ),
      );
    }

    // 4) 单推专情厨（某画师/社团占比极高且数量足够）
    if (topCreator != null &&
        topCreator.totalCount >= 6 &&
        totalBrowsed >= 10 &&
        topCreator.totalCount / totalBrowsed >= 0.25) {
      return AnnualTitlePair(
        normal: AnnualTitle(
          personaKey: 'devoted_creator_fan',
          title: '铁血单推收藏家',
          subtitle:
              '对「${topCreator.name}」格外偏爱（${topCreator.totalCount} 本），一眼认出画风就是真爱证明。',
          badges: normalBadges.take(4).toList(growable: false),
        ),
        safe: AnnualTitle(
          personaKey: 'devoted_creator_fan',
          title: '忠实的专栏追更者',
          subtitle:
              '最常回访同一位创作者的作品（${topCreator.totalCount} 部），对钟爱的艺术风格始终如一。',
          badges: safeBadges.take(4).toList(growable: false),
        ),
      );
    }

    // 5) 高完读沉浸党
    if (overview.actuallyOpened >= 8 && overview.completionRate >= 0.75) {
      return AnnualTitlePair(
        normal: AnnualTitle(
          personaKey: 'completionist_reader',
          title: '绝不跳页的完读考据党',
          subtitle:
              '完读率高达 ${(overview.completionRate * 100).round()}%，每一本翻开的作品都被认真品鉴到尾声。',
          badges: normalBadges.take(4).toList(growable: false),
        ),
        safe: AnnualTitle(
          personaKey: 'completionist_reader',
          title: '专注沉浸的完读型读者',
          subtitle:
              '高达 ${(overview.completionRate * 100).round()}% 的完读率，习惯把每部作品完整读到最后一页。',
          badges: safeBadges.take(4).toList(growable: false),
        ),
      );
    }

    // 6) 超大阅览量 / 资深老司机
    if (totalBrowsed >= 150 || overview.estimatedPagesRead >= 5000) {
      final xpHint =
          topXp != null ? '，「${topXp.translatedName}」稳居你的年度关键词' : '';
      return AnnualTitlePair(
        normal: AnnualTitle(
          personaKey: 'veteran_explorer',
          title: '阅本无数的秘境大贤者',
          subtitle:
              '全年浏览 $totalBrowsed 本、累计翻过 ${overview.estimatedPagesRead} 页$xpHint。',
          badges: normalBadges.take(4).toList(growable: false),
        ),
        safe: AnnualTitle(
          personaKey: 'veteran_explorer',
          title: '全年高能的资深图文读者',
          subtitle:
              '今年共阅览 $totalBrowsed 部画集与漫画、累计翻阅 ${overview.estimatedPagesRead} 页，涉猎广泛。',
          badges: safeBadges.take(4).toList(growable: false),
        ),
      );
    }

    // 7) 分类/画集倾向明显的读者
    if (topCategory != null &&
        topCategory.readRatio >= 0.55 &&
        totalBrowsed >= 5) {
      final catName = topCategory.category;
      return AnnualTitlePair(
        normal: AnnualTitle(
          personaKey: 'category_specialist',
          title: '$catName 赛道专精鉴赏家',
          subtitle:
              '超过 ${(topCategory.readRatio * 100).round()}% 的足迹都留在了 $catName，审美坐标非常明确。',
          badges: normalBadges.take(4).toList(growable: false),
        ),
        safe: AnnualTitle(
          personaKey: 'category_specialist',
          title: '品味笃定的垂直题材读者',
          subtitle:
              '超过 ${(topCategory.readRatio * 100).round()}% 的阅览集中在固定分类，偏好清晰而稳定。',
          badges: safeBadges.take(4).toList(growable: false),
        ),
      );
    }

    // 8) 默认均衡型
    final xpSuffix =
        topXp != null ? '，最常邂逅的标签是「${topXp.translatedName}」' : '';
    return AnnualTitlePair(
      normal: AnnualTitle(
        personaKey: 'balanced_wanderer',
        title: '随心漫游的绅士旅人',
        subtitle: '这一年翻阅了 $totalBrowsed 本作品$xpSuffix，在自己的节奏里慢慢探索。',
        badges: normalBadges.take(4).toList(growable: false),
      ),
      safe: AnnualTitle(
        personaKey: 'balanced_wanderer',
        title: '从容探索的年度读者',
        subtitle: '这一年共记录了 $totalBrowsed 部画集与漫画阅览足迹，在闲暇时光里自在翻阅。',
        badges: safeBadges.take(4).toList(growable: false),
      ),
    );
  }
}
