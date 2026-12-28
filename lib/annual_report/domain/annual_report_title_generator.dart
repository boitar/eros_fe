import '../models/annual_report_models.dart';

/// 纯 Dart 年度称号生成器：独立输出「正常露骨版」与「社死防护脱敏版」两套文案。
///
/// - `normal` 版直接玩看本子/绅士社区梗，结合具体深夜时段、Top XP 标签、致命开关、
///   嘴上不收标签与本命画师动态拼接高记忆点称号；
/// - `safe` 版完全体面、不含敏感词、XP 词或画师名，截图外发零社死风险。
abstract final class AnnualReportTitleGenerator {
  static AnnualTitlePair generate({
    required AnnualReportOverview overview,
    required HourlyStats hourlyStats,
    required List<CategoryStat> categories,
    required List<CreatorRankItem> topCreators,
    required List<TagRankItem> topXpTags,
    XpContrastInsights xpContrastInsights = XpContrastInsights.empty,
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
    final fatalSwitch = xpContrastInsights.fatalSwitchTag;
    final secretCraving = xpContrastInsights.secretCravingTag;

    final xpLabel = _formatTagLabel(fatalSwitch ?? topXp);
    final xpComboLabel = _buildXpComboLabel(
      topFatalSwitches: xpContrastInsights.topFatalSwitches,
      topXpTags: topXpTags,
    );
    final headlineXp = xpComboLabel.isNotEmpty ? xpComboLabel : xpLabel;
    final fatalLabel = _formatTagLabel(fatalSwitch);
    final secretLabel = _formatTagLabel(secretCraving);

    final normalBadges = <String>[];
    final safeBadges = <String>[];

    if (hourlyStats.lateNightRatio >= 0.35 && hourlyStats.lateNightCount >= 3) {
      normalBadges.add('午夜施法党');
      safeBadges.add('夜读常客');
    }
    if (fatalSwitch != null && fatalSwitch.favConversionRate >= 0.6) {
      normalBadges.add('见「$fatalLabel」必收');
      safeBadges.add('偏好极鲜明');
    }
    if (secretCraving != null) {
      normalBadges.add('嘴硬狂刷「$secretLabel」');
      safeBadges.add('好奇心旺盛');
    }
    if (overview.actuallyOpened >= 5 && overview.completionRate >= 0.75) {
      normalBadges.add('从头品到尾不跳页');
      safeBadges.add('高完读率');
    }
    if (totalFav >= 30 ||
        (totalBrowsed >= 10 &&
            collectionRecap.historyFavConversionRate >= 0.45)) {
      normalBadges.add('藏经阁囤本狂');
      safeBadges.add('深度馆藏家');
    }
    if (sessionTelemetry.hasSessionTelemetry &&
        sessionTelemetry.longestStreakDays >= 7) {
      normalBadges.add('连刷 ${sessionTelemetry.longestStreakDays} 天不断档');
      safeBadges.add('连续阅读 ${sessionTelemetry.longestStreakDays} 天');
    }
    if (sessionTelemetry.hasSessionTelemetry &&
        sessionTelemetry.topRereads.isNotEmpty &&
        sessionTelemetry.topRereads.first.sessionCount >= 3) {
      normalBadges.add('老本反复回味');
      safeBadges.add('偏爱重温');
    }
    if (topCreator != null && topCreator.totalCount >= 5) {
      normalBadges.add('画师铁粉');
      safeBadges.add('作者专粉');
    }
    if (normalBadges.isEmpty && (totalBrowsed > 0 || totalFav > 0)) {
      normalBadges.add('随缘逛本');
      safeBadges.add('轻松阅览');
    }

    // 1) 数据极少 / 刚启程
    if (totalBrowsed == 0 && totalFav == 0) {
      return const AnnualTitlePair(
        normal: AnnualTitle(
          personaKey: 'quiet_start',
          title: '尚未开荤的秘境新人',
          subtitle: '这一年还没留下翻本记录，你的 XP 档案正等着第一本神作来解锁。',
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

    // 2) 重度深夜鉴赏家（结合具体深夜小时 + 核心 XP 动态成梗）
    if (hourlyStats.lateNightRatio >= 0.45 && hourlyStats.lateNightCount >= 5) {
      final lateHourText = _lateNightHourLabel(hourlyStats.peakHour);
      final lateRatioPct = (hourlyStats.lateNightRatio * 100).round();
      final normalTitle = headlineXp.isNotEmpty
          ? '$lateHourText专狙「$headlineXp」的老司机'
          : '$lateHourText的深夜鉴赏家';
      final xpTail = fatalLabel.isNotEmpty
          ? '，一碰上「$fatalLabel」更是直接按进收藏夹'
          : (xpLabel.isNotEmpty ? '，刷最多的还是「$xpLabel」这一口' : '');
      return AnnualTitlePair(
        normal: AnnualTitle(
          personaKey: 'midnight_connoisseur',
          title: normalTitle,
          subtitle:
              '$lateRatioPct% 的看本记录都在午夜之后，关灯掏手机才是你的正式施法档$xpTail。',
          badges: normalBadges.take(4).toList(growable: false),
        ),
        safe: AnnualTitle(
          personaKey: 'midnight_connoisseur',
          title: '守夜书灯的夜读者',
          subtitle:
              '$lateRatioPct% 的阅读发生在深夜，你在静谧的夜色中享受独处时光。',
          badges: safeBadges.take(4).toList(growable: false),
        ),
      );
    }

    // 3) 致命开关极强（见一本收一本的 XP 精准狙击）
    if (fatalSwitch != null &&
        fatalSwitch.favConversionRate >= 0.75 &&
        fatalSwitch.favCount >= 3) {
      final fatalPct = (fatalSwitch.favConversionRate * 100).round();
      final contrastTail = secretLabel.isNotEmpty
          ? '；反观「$secretLabel」嘴上不收却偷偷刷了 ${secretCraving!.readCount} 本，身体相当诚实。'
          : '，堪称命中即秒收的头号 XP 开关。';
      return AnnualTitlePair(
        normal: AnnualTitle(
          personaKey: 'fatal_xp_hunter',
          title: '见「$fatalLabel」就走不动道的绅士收藏狂',
          subtitle:
              '刷到「$fatalLabel」的收藏转化率飙到 $fatalPct%（看 ${fatalSwitch.readCount} 本收 ${fatalSwitch.favCount} 本）$contrastTail',
          badges: normalBadges.take(4).toList(growable: false),
        ),
        safe: AnnualTitle(
          personaKey: 'fatal_xp_hunter',
          title: '审美极度笃定的精选收藏家',
          subtitle:
              '对心仪题材的收藏命中率高达 $fatalPct%，总能一眼锁定最合心意的佳作。',
          badges: safeBadges.take(4).toList(growable: false),
        ),
      );
    }

    // 4) 极致囤积 / 收藏大户
    if (totalFav >= 80 ||
        (collectionRecap.hasCloudFavorites &&
            totalFav > totalBrowsed &&
            totalFav >= 20)) {
      final xpTail = xpLabel.isNotEmpty ? '，「$xpLabel」直接占领你的重点货架' : '';
      return AnnualTitlePair(
        normal: AnnualTitle(
          personaKey: 'hoarder_archivist',
          title: '赛博仓鼠囤本大师',
          subtitle: '今年往夹子里猛塞了 $totalFav 本好货$xpTail——先屯着备用，施法时绝不手忙脚乱。',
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

    // 5) 单推专情厨（某画师/社团占比极高且数量足够）
    if (topCreator != null &&
        topCreator.totalCount >= 6 &&
        totalBrowsed >= 10 &&
        topCreator.totalCount / totalBrowsed >= 0.25) {
      final xpTail = xpLabel.isNotEmpty ? '，顺带把「$xpLabel」也焊死在了偏好榜上' : '';
      return AnnualTitlePair(
        normal: AnnualTitle(
          personaKey: 'devoted_creator_fan',
          title: '「${topCreator.name}」的铁血单推绅士',
          subtitle:
              '一年连追 ${topCreator.totalCount} 本「${topCreator.name}」，封面扫一眼就能认出本命画风$xpTail。',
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

    // 6) 高完读沉浸党
    if (overview.actuallyOpened >= 8 && overview.completionRate >= 0.75) {
      final compPct = (overview.completionRate * 100).round();
      final normalTitle = xpLabel.isNotEmpty
          ? '绝不快进的「$xpLabel」完读考据狂魔'
          : '绝不跳页的绅士完读考据党';
      return AnnualTitlePair(
        normal: AnnualTitle(
          personaKey: 'completionist_reader',
          title: normalTitle,
          subtitle: '完读率飙到 $compPct%，连剧情带画工一页不落品鉴到尾声，这才是对好本子的最高敬意。',
          badges: normalBadges.take(4).toList(growable: false),
        ),
        safe: AnnualTitle(
          personaKey: 'completionist_reader',
          title: '专注沉浸的完读型读者',
          subtitle: '高达 $compPct% 的完读率，习惯把每部作品完整读到最后一页。',
          badges: safeBadges.take(4).toList(growable: false),
        ),
      );
    }

    // 7) 嘴上不收、身体很诚实（高频低收藏反差鲜明）
    if (secretCraving != null && secretCraving.readCount >= 4) {
      final secretPct = (secretCraving.favConversionRate * 100).round();
      return AnnualTitlePair(
        normal: AnnualTitle(
          personaKey: 'secret_craving_honest',
          title: '嘴上不收「$secretLabel」身体却很诚实的鉴赏家',
          subtitle:
              '「$secretLabel」偷偷刷了 ${secretCraving.readCount} 本，收藏率却只有 $secretPct%——嘴再硬，浏览记录都帮你记着呢。',
          badges: normalBadges.take(4).toList(growable: false),
        ),
        safe: AnnualTitle(
          personaKey: 'secret_craving_honest',
          title: '广泛涉猎的随性探索者',
          subtitle: '今年翻阅了大量不同风格的题材，享受浏览与发现本身胜过刻意归档。',
          badges: safeBadges.take(4).toList(growable: false),
        ),
      );
    }

    // 8) 超大阅览量 / 资深老司机
    if (totalBrowsed >= 150 || overview.estimatedPagesRead >= 5000) {
      final normalTitle = headlineXp.isNotEmpty
          ? '阅本无数的「$headlineXp」秘境大贤者'
          : '阅本无数的秘境大贤者';
      final creatorTail =
          topCreator != null ? '，头号常驻画师是「${topCreator.name}」' : '';
      return AnnualTitlePair(
        normal: AnnualTitle(
          personaKey: 'veteran_explorer',
          title: normalTitle,
          subtitle:
              '全年狂刷 $totalBrowsed 本、翻烂 ${overview.estimatedPagesRead} 页$creatorTail，阅历已经炉火纯青。',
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

    // 9) 分类/画集倾向明显的读者
    if (topCategory != null &&
        topCategory.readRatio >= 0.55 &&
        totalBrowsed >= 5) {
      final catName = topCategory.category;
      final xpTail = xpLabel.isNotEmpty ? '，尤其偏爱「$xpLabel」风味' : '';
      return AnnualTitlePair(
        normal: AnnualTitle(
          personaKey: 'category_specialist',
          title: '$catName 赛道专精老饕',
          subtitle:
              '超过 ${(topCategory.readRatio * 100).round()}% 的看本足迹都砸在了 $catName$xpTail，口味稳得像雷达。',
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

    // 10) 默认均衡型
    final normalTitle = headlineXp.isNotEmpty
        ? '专挑「$headlineXp」品鉴的绅士旅人'
        : '随心逛本的绅士旅人';
    final xpSuffix = xpLabel.isNotEmpty ? '，最常点开的关键词是「$xpLabel」' : '';
    return AnnualTitlePair(
      normal: AnnualTitle(
        personaKey: 'balanced_wanderer',
        title: normalTitle,
        subtitle: '这一年逛了 $totalBrowsed 本作品$xpSuffix，有缘就收、不挑时间自在翻本。',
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

  static String _buildXpComboLabel({
    required List<TagRankItem> topFatalSwitches,
    required List<TagRankItem> topXpTags,
  }) {
    final labels = <String>[];
    final seen = <String>{};
    void collect(List<TagRankItem> source) {
      for (final item in source) {
        final label = _formatTagLabel(item);
        if (label.isNotEmpty && seen.add(label)) {
          labels.add(label);
          if (labels.length >= 3) {
            return;
          }
        }
      }
    }

    collect(topFatalSwitches);
    if (labels.length < 3) {
      collect(topXpTags);
    }
    if (labels.length <= 1) {
      return labels.firstOrNull ?? '';
    }
    final picked = labels.take(labels.length >= 3 && labels.take(3).join(' × ').length <= 16 ? 3 : 2);
    return picked.join(' × ');
  }

  static String _formatTagLabel(TagRankItem? item) {
    if (item == null) {
      return '';
    }
    final label = item.translatedName.trim().isNotEmpty
        ? item.translatedName.trim()
        : item.key.trim();
    if (label.length <= 10) {
      return label;
    }
    return label.substring(0, 10);
  }

  static String _lateNightHourLabel(int? peakHour) {
    return switch (peakHour) {
      0 => '午夜零点',
      1 => '凌晨一点',
      2 => '凌晨两点',
      3 => '凌晨三点',
      4 => '凌晨四点',
      5 => '凌晨五点',
      _ => '凌晨三点',
    };
  }
}
