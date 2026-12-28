/// 纯 Dart 离线词条简介清洗与锐评生成模块（零 Flutter / Isar / GetX 依赖）。
///
/// 供年度报告第 5 页（画师/社团/原作）与第 6 页（核心 XP 标签）使用，
/// 可直接在单元测试与 `Isolate.run` 中执行。
library;

final RegExp _mdImageRegex = RegExp(r'!\[[^\]]*\]\([^)]*\)');
final RegExp _mdRefImageRegex = RegExp(r'!\[[^\]]*\]\[[^\]]*\]');
final RegExp _mdLinkRegex = RegExp(r'\[([^\]]+)\]\([^)]*\)');
final RegExp _htmlBreakRegex = RegExp(
  r'<\s*(?:br\s*/?|/?\s*(?:p|div|li|tr|h[1-6]))[^>]*>',
  caseSensitive: false,
);
final RegExp _htmlTagRegex = RegExp(r'<[^>]+>');
final RegExp _bareUrlRegex = RegExp(
  r'https?://[^\s<>()]+',
  caseSensitive: false,
);
final RegExp _headingOrQuoteRegex = RegExp(
  r'^\s*(?:#{1,6}\s+|>\s*|[-*+]\s+)',
  multiLine: true,
);
final RegExp _codeSpanRegex = RegExp(r'`+([^`]*)`+');
final RegExp _boldAsteriskRegex = RegExp(r'\*\*([^*]+)\*\*');
final RegExp _boldUnderscoreRegex = RegExp(r'__([^_]+)__');
final RegExp _strikeRegex = RegExp(r'~~([^~]+)~~');
final RegExp _italicAsteriskRegex = RegExp(r'(?<!\*)\*([^*\n]+)\*(?!\*)');
final RegExp _italicUnderscoreRegex = RegExp(
  r'(?<![A-Za-z0-9_])_([^_\n]+)_(?![A-Za-z0-9_])',
);
final RegExp _emptyParensRegex = RegExp(r'(?:\(\s*\)|（\s*）)');
final RegExp _multiWhitespaceRegex = RegExp(r'\s+');
final RegExp _effectiveCharRegex = RegExp(r'[^\s\p{P}\p{S}]', unicode: true);

/// 清洗 EhTagTranslation 数据库中的 Markdown / HTML `intro` 字段：
/// - 移除 Markdown 图片 `![...](...)`、HTML 标签与裸 URL；
/// - 保留 Markdown 链接文字 `[文字](url)`，剥离粗斜体/反引号/标题引用符号；
/// - 规范化多行空白并按自然断句截断至 [maxLength] 补 `…`；
/// - 若清洗后少于 4 个有效字符则返回 `null`。
String? cleanTagIntro(String? rawIntro, {int maxLength = 120}) {
  if (rawIntro == null || rawIntro.trim().isEmpty || maxLength <= 1) {
    return null;
  }

  var text = rawIntro;
  // 1) 移除 Markdown 图片
  text = text.replaceAll(_mdImageRegex, ' ');
  text = text.replaceAll(_mdRefImageRegex, ' ');
  // 2) Markdown 链接保留锚文本
  text = text.replaceAllMapped(_mdLinkRegex, (m) => m.group(1) ?? '');
  // 3) HTML 换行块与标签清理 + 常见实体还原
  text = text.replaceAll(_htmlBreakRegex, '\n');
  text = text.replaceAll(_htmlTagRegex, ' ');
  text = text
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'");
  // 4) 裸 URL 移除
  text = text.replaceAll(_bareUrlRegex, ' ');
  // 5) Markdown 行首标记、反引号、粗斜体、删除线
  text = text.replaceAll(_headingOrQuoteRegex, '');
  text = text.replaceAllMapped(_codeSpanRegex, (m) => m.group(1) ?? '');
  text = text.replaceAllMapped(_boldAsteriskRegex, (m) => m.group(1) ?? '');
  text = text.replaceAllMapped(_boldUnderscoreRegex, (m) => m.group(1) ?? '');
  text = text.replaceAllMapped(_strikeRegex, (m) => m.group(1) ?? '');
  text = text.replaceAllMapped(_italicAsteriskRegex, (m) => m.group(1) ?? '');
  text = text.replaceAllMapped(_italicUnderscoreRegex, (m) => m.group(1) ?? '');
  // 6) 清理因删掉图片/URL 留下的空括号并压缩空白
  text = text.replaceAll(_emptyParensRegex, '');
  text = text.replaceAll(_multiWhitespaceRegex, ' ').trim();

  // 有效字符数少于 4 个直接视为无效简介
  final effectiveCount = _effectiveCharRegex.allMatches(text).length;
  if (effectiveCount < 4) {
    return null;
  }

  if (text.length <= maxLength) {
    return text;
  }

  final hardCut = maxLength - 1;
  final slice = text.substring(0, hardCut);
  final minPreferredCut = (maxLength * 0.55).floor();

  // 优先在自然句末断句，其次在逗号/顿号/空格断句
  int cutIndex = _lastBreakIndex(slice, const ['。', '！', '？', '；', '.', '!', '?']);
  if (cutIndex < minPreferredCut) {
    cutIndex = _lastBreakIndex(slice, const ['，', '、', ',', ' ']);
  }

  final trimmed = (cutIndex >= minPreferredCut
          ? slice.substring(0, cutIndex)
          : slice)
      .replaceFirst(RegExp(r'[\s，。、；：,.;:!?！？]+$'), '')
      .trimRight();

  if (trimmed.isEmpty) {
    return '${text.substring(0, hardCut).trimRight()}…';
  }
  return '$trimmed…';
}

int _lastBreakIndex(String text, List<String> delimiters) {
  int best = -1;
  for (final d in delimiters) {
    final idx = text.lastIndexOf(d);
    if (idx > best) {
      best = idx;
    }
  }
  return best;
}

/// 生成画师 / 社团 / 原作 / 角色的普通模式锐评 + 防社死模式中性点评。
///
/// 完全基于真实阅读/收藏/重刷数据与 `intro` 是否存在确定性生成，绝不编造作品细节。
({String commentary, String safeCommentary}) buildCreatorCommentary({
  required String name,
  required String role,
  required int readCount,
  required int favCount,
  required int totalCount,
  double? completionRate,
  int? representativeSessionCount,
  int? representativeDurationSec,
  String? intro,
}) {
  final displayName = name.trim().isEmpty ? '这位创作者' : name.trim();
  final hasIntro = intro != null && intro.trim().isNotEmpty;
  final favRate = totalCount > 0 ? favCount / totalCount : 0.0;
  final favPct = (favRate * 100).round();
  final sessions = representativeSessionCount ?? 0;
  final durationMin =
      representativeDurationSec != null ? (representativeDurationSec / 60).round() : 0;
  final compPct = completionRate != null ? (completionRate * 100).round() : null;
  final variant = _stableVariant('$role:$displayName:$totalCount:$favCount', 3);

  final String roleSubject = switch (role) {
    'parody' => '这部原作',
    'character' => '这位角色',
    'group' => '这个社团',
    'cosplayer' => '这位 Coser',
    _ => '这位画师',
  };
  final String safeRoleSubject = switch (role) {
    'parody' => '该作品系列',
    'character' => '该角色主题',
    'group' => '该创作社团',
    'cosplayer' => '该创作者',
    _ => '该创作者',
  };

  // 1) 强信号：Phase 3 重刷记录（sessionCount >= 2）
  if (sessions >= 2) {
    final durationHint = durationMin >= 2 ? '、累计停留约 $durationMin 分钟' : '';
    final introTail = hasIntro ? '，词条里记着TA的招牌特色，你直接用反复翻阅投了满分票。' : '，反复点开本身就是最高级别的偏爱。';
    final normalTemplates = <String>[
      '代表作光今年就被你二刷了 $sessions 次$durationHint，在 $totalCount 部「$displayName」里硬生生刷出了私藏经典$introTail',
      '别人看完就划走，你对着「$displayName」的代表作来回回味了 $sessions 遍$durationHint（共关联 $totalCount 部），妥妥的常驻回血位$introTail',
      '今年一共收看 $totalCount 部「$displayName」，头号代表作直接被你盘了 $sessions 次$durationHint，属于闭眼就能认出的真爱档$introTail',
    ];
    final safeTemplates = <String>[
      '今年共记录 $totalCount 部$safeRoleSubject相关作品，其中代表作被重温 $sessions 次，是你反复回访的核心内容。',
      '全年围绕$safeRoleSubject累计阅览 $totalCount 部，单部代表作回访达 $sessions 次，粘性表现非常突出。',
      '共关联 $totalCount 部$safeRoleSubject作品，代表作累计重温 $sessions 次，长期稳居你的高频清单。',
    ];
    return (
      commentary: normalTemplates[variant],
      safeCommentary: safeTemplates[variant],
    );
  }

  // 2) 高收藏锁定（收藏率 >= 70% 且至少收藏 2 本）
  if (favCount >= 2 && favRate >= 0.70) {
    final introTail = hasIntro ? '；词条档案已收录其风格介绍，而你的收藏夹直接用行动盖了章。' : '，属于封面一露面就想先塞进夹子的稳健审美。';
    final normalTemplates = <String>[
      '「$displayName」今年一共碰到 $totalCount 部，你直接收走了 $favCount 部（收藏率 $favPct%）$introTail',
      '对$roleSubject「$displayName」几乎零抵抗力——$totalCount 部里收了 $favCount 部（$favPct%），稳坐今年的高命中本命位$introTail',
      '每逢「$displayName」必出手：关联 $totalCount 部、入库 $favCount 部，高达 $favPct% 的收本率说明画风精准踩在点上$introTail',
    ];
    final safeTemplates = <String>[
      '$safeRoleSubject今年共关联 $totalCount 部作品，其中 $favCount 部进入收藏清单（收藏率 $favPct%），偏好非常明确。',
      '全年在$safeRoleSubject方向累计 $totalCount 部记录，收藏转化达到 $favPct%，属于高认可度常驻项。',
      '共收录 $favCount/$totalCount 部$safeRoleSubject相关作品，是你今年保存比例最高的内容方向之一。',
    ];
    return (
      commentary: normalTemplates[variant],
      safeCommentary: safeTemplates[variant],
    );
  }

  // 3) 高完读投入（已知完读率 >= 75%）
  if (compPct != null && compPct >= 75 && readCount >= 2) {
    final introTail = hasIntro ? '，搭配词条简介一起看更能懂你为什么每本都耐心翻到底。' : '，连一页都舍不得跳，诚意直接拉满。';
    final normalTemplates = <String>[
      '今年翻了 $readCount 部「$displayName」，完读率高达 $compPct%$introTail',
      '遇上$roleSubject「$displayName」就自动切到认真模式：$readCount 部里完读率飙到 $compPct%$introTail',
      '「$displayName」今年贡献了 $readCount 部阅览记录，高达 $compPct% 的完读率足以证明节奏和完成度都很戳你$introTail',
    ];
    final safeTemplates = <String>[
      '今年共阅览 $readCount 部$safeRoleSubject作品，完读率达到 $compPct%，阅读投入度很高。',
      '$safeRoleSubject方向今年共读 $readCount 部，保持了 $compPct% 的高完读表现，是你的深度阅读来源。',
      '全年在$safeRoleSubject留下 $readCount 部阅读记录，完读率 $compPct%，内容契合度稳定。',
    ];
    return (
      commentary: normalTemplates[variant],
      safeCommentary: safeTemplates[variant],
    );
  }

  // 4) 高频产出 / 多部追踪（totalCount >= 5）
  if (totalCount >= 5) {
    final favHint = favCount > 0 ? '，其中 $favCount 部被你收进夹子' : '';
    final introTail = hasIntro ? '；本地词条也有详细背景记载，难怪全年存在感拉满。' : '，刷屏频率高到已经成了今年绕不开的熟面孔。';
    final normalTemplates = <String>[
      '一年刷了足足 $totalCount 部「$displayName」$favHint$introTail',
      '「$displayName」今年在你时间线里疯狂刷存在感：累计关联 $totalCount 部$favHint$introTail',
      '从年头逛到年尾，在$roleSubject「$displayName」这里一共停驻了 $totalCount 次$favHint$introTail',
    ];
    final safeTemplates = <String>[
      '今年共记录 $totalCount 部$safeRoleSubject作品，是全年出现频次最高的内容主题之一。',
      '全年围绕$safeRoleSubject累计阅览与归档 $totalCount 部，长期保持着稳定的关注度。',
      '$safeRoleSubject今年贡献了 $totalCount 部记录，构成了你年度阅读清单中的重要板块。',
    ];
    return (
      commentary: normalTemplates[variant],
      safeCommentary: safeTemplates[variant],
    );
  }

  // 5) 常规降级点评（无强信号且样本偏少，保持自然不生硬）
  final favHint = favCount > 0 ? '并收下了其中 $favCount 部' : '留下了一段轻松的翻阅足迹';
  final introTail = hasIntro ? '（本地词条已附简介，可供随时翻阅考据）。' : '，虽然体量不算庞大，但辨识度足够亮眼。';
  final normalTemplates = <String>[
    '今年一共邂逅了 $totalCount 部「$displayName」，$favHint$introTail',
    '$roleSubject「$displayName」今年上榜共 $totalCount 部，$favHint$introTail',
    '在你的年度足迹里，「$displayName」占下了 $totalCount 席，$favHint$introTail',
  ];
  final safeTemplates = <String>[
    '今年共记录 $totalCount 部$safeRoleSubject相关作品，为年度书单增添了独特风味。',
    '$safeRoleSubject今年累计关联 $totalCount 部作品，属于稳步探索中的关注方向。',
    '年度记录中包含 $totalCount 部$safeRoleSubject内容，呈现了清晰而克制的阅读偏好。',
  ];
  return (
    commentary: normalTemplates[variant],
    safeCommentary: safeTemplates[variant],
  );
}

/// 生成核心 XP 标签（第 6 页）的普通模式露骨锐评 + 防社死模式中性点评。
({String commentary, String safeCommentary}) buildTagCommentary({
  required String label,
  required String namespace,
  required int readCount,
  required int favCount,
  required double favConversionRate,
  bool isFatalSwitch = false,
  bool isSecretCraving = false,
  String? intro,
}) {
  final displayLabel = label.trim().isEmpty ? '该标签' : label.trim();
  final hasIntro = intro != null && intro.trim().isNotEmpty;
  final pct = (favConversionRate * 100).round();
  final variant = _stableVariant('$namespace:$displayLabel:$readCount:$favCount', 3);

  // 1) 致命开关（见一本收一本）
  if (isFatalSwitch) {
    final introTail = hasIntro ? '，词条定义写得明明白白，你的手速比理智更快。' : '，堪称命中即秒收的年度头号按钮。';
    final normalTemplates = <String>[
      '年度致命开关实锤：刷到「$displayLabel」共 $readCount 本直接收走 $favCount 本，高达 $pct% 的收藏转化率$introTail',
      '见「$displayLabel」就走不动道！看 $readCount 本收 $favCount 本（转化率 $pct%），只要封面沾边就稳进收藏夹$introTail',
      '「$displayLabel」是今年唯一能让理智下线的开关：$readCount 遇 $favCount 收（$pct%）$introTail',
    ];
    final safeTemplates = <String>[
      '年度高命中偏好标签：浏览 $readCount 次并收藏 $favCount 次（转化率 $pct%），筛选标准非常笃定。',
      '在高频浏览的题材中收藏比例高达 $pct%（$favCount/$readCount），属于最受认可的核心分类之一。',
      '今年共记录 $readCount 次浏览与 $favCount 次归档，是收藏命中率最突出的内容维度。',
    ];
    return (
      commentary: normalTemplates[variant],
      safeCommentary: safeTemplates[variant],
    );
  }

  // 2) 嘴上不收、偷偷在刷
  if (isSecretCraving) {
    final introTail = hasIntro ? '，哪怕词条介绍写得再正经，也遮不住你偷偷点开的诚实记录。' : '，嘴上说不收，历史记录早就把你卖了。';
    final normalTemplates = <String>[
      '嘴上绝口不收、身体却很诚实：「$displayLabel」偷偷刷了 $readCount 本却只收了 $favCount 本（$pct%）$introTail',
      '高频暗搓搓回访区——「$displayLabel」一口气看了 $readCount 本，收藏率却压在 $pct%$introTail',
      '「$displayLabel」荣获年度“看归看但绝不留底”奖：浏览 $readCount 本、入库仅 $favCount 本（$pct%）$introTail',
    ];
    final safeTemplates = <String>[
      '今年共浏览 $readCount 次、归档 $favCount 次（$pct%），更偏向随手翻阅而非长期收藏。',
      '属于高频探索型题材：阅览次数达 $readCount 次，但收藏比例保持在 $pct%，重在浏览体验。',
      '全年留下 $readCount 次浏览足迹与 $favCount 次收藏，体现了即看即走的轻量化阅读习惯。',
    ];
    return (
      commentary: normalTemplates[variant],
      safeCommentary: safeTemplates[variant],
    );
  }

  // 3) 高转化常驻 XP（转化率 >= 50% 且 favCount >= 2）
  if (favCount >= 2 && favConversionRate >= 0.50) {
    final introTail = hasIntro ? '，本地词条已配好释义，方便你继续顺藤摸瓜。' : '，稳定扛起今年收藏夹的半壁江山。';
    final normalTemplates = <String>[
      '「$displayLabel」今年稳居你的硬核舒适区：看过 $readCount 本收下 $favCount 本（$pct%）$introTail',
      '一见到「$displayLabel」就很难空手离开，$readCount 本里直接打包 $favCount 本（$pct%）$introTail',
      '含金量拉满的常驻标签——「$displayLabel」以 $pct% 收藏转化率（$favCount/$readCount）牢牢锁死你的口味$introTail',
    ];
    final safeTemplates = <String>[
      '今年共浏览 $readCount 次、收藏 $favCount 次（转化率 $pct%），是长期稳定的核心偏好维度。',
      '保持着 $pct% 的较高收藏比例（$favCount/$readCount），属于今年最受青睐的常驻主题之一。',
      '年度统计中录得 $readCount 次阅览与 $favCount 次收录，内容匹配度表现亮眼。',
    ];
    return (
      commentary: normalTemplates[variant],
      safeCommentary: safeTemplates[variant],
    );
  }

  // 4) 高频常客（readCount >= 5）或常规标签
  if (readCount >= 5) {
    final favPart = favCount > 0 ? '，其中 $favCount 本顺利转正进夹' : '，主打一个过眼瘾';
    final introTail = hasIntro ? '（词条档案已有收录）。' : '，存在感一路领跑。';
    final normalTemplates = <String>[
      '「$displayLabel」今年足足出场 $readCount 次$favPart$introTail',
      '年度刷屏常客「$displayLabel」：累计翻了 $readCount 本$favPart$introTail',
      '不管换什么画风，「$displayLabel」总能把你拐进去——全年 $readCount 本$favPart$introTail',
    ];
    final safeTemplates = <String>[
      '全年共出现 $readCount 次，收藏 $favCount 次，是你今年涉猎最多的主题标签之一。',
      '年度高频标签之一，累计关联 $readCount 部作品，呈现了活跃而丰富的阅览轨迹。',
      '共录得 $readCount 次相关浏览记录，在今年的阅读分布中占据显眼席位。',
    ];
    return (
      commentary: normalTemplates[variant],
      safeCommentary: safeTemplates[variant],
    );
  }

  // 5) 轻量/纯云端补充标签
  final countText = readCount > 0 ? '浏览 $readCount 本、收藏 $favCount 本' : '云端收藏命中 $favCount 本';
  final introTail = hasIntro ? '，搭配本地词条说明可以随时回看设定。' : '，是今年口味版图里的一抹亮色。';
  final normalTemplates = <String>[
    '「$displayLabel」今年共$countText$introTail',
    '在你的年度偏好雷达里，「$displayLabel」拿下了$countText的成绩$introTail',
    '悄悄上榜的「$displayLabel」今年累计$countText$introTail',
  ];
  final safeTemplates = <String>[
    '今年累计记录 $readCount 次阅览与 $favCount 次收藏，构成年度偏好的细分支线。',
    '全年关联 $readCount 部阅读记录与 $favCount 部收藏，展现了多元的题材品味。',
    '在年度数据中稳定上榜（浏览 $readCount / 收藏 $favCount），丰富了整体阅读结构。',
  ];
  return (
    commentary: normalTemplates[variant],
    safeCommentary: safeTemplates[variant],
  );
}

int _stableVariant(String seed, int modulo) {
  var hash = 2166136261;
  for (final codeUnit in seed.codeUnits) {
    hash ^= codeUnit;
    hash = (hash * 16777619) & 0x7fffffff;
  }
  return hash % modulo;
}

/// 综合前五高频 XP、致命开关 Top 5 与偷偷在刷 Top 3 生成直白有区分度的多维综合锐评（及社死防护安全版）。
({String commentary, String safeCommentary}) buildXpCompositeCommentary({
  required List<({String label, int readCount, int favCount, double favRate})>
      topXpTags,
  required List<({String label, int readCount, int favCount, double favRate})>
      topFatalSwitches,
  required List<({String label, int readCount, int favCount, double favRate})>
      topSecretCravings,
}) {
  if (topXpTags.isEmpty &&
      topFatalSwitches.isEmpty &&
      topSecretCravings.isEmpty) {
    return (
      commentary: '今年留下的有效内容标签样本还不多，继续多翻几本，属于你的 XP 档案就会立体起来。',
      safeCommentary: '今年有效题材标签样本尚少，后续随着阅读积累将生成更完整的主题画像。',
    );
  }

  final stapleLabels = topXpTags
      .take(3)
      .map((e) => e.label.trim())
      .where((s) => s.isNotEmpty)
      .toList(growable: false);

  final fatalEntries = topFatalSwitches.take(3).toList(growable: false);
  final secretEntries = topSecretCravings.take(3).toList(growable: false);

  final buf = StringBuffer('排除泛用分级与审查标记后，你的真实审美路径清晰得像手术刀：');
  if (stapleLabels.isNotEmpty) {
    buf.write('左手靠「${stapleLabels.join(' · ')}」撑起全年主食盘');
  }

  if (fatalEntries.isNotEmpty) {
    final fatalParts = fatalEntries
        .map((e) => '${e.label} (${(e.favRate * 100).round()}%)')
        .join(' / ');
    if (stapleLabels.isNotEmpty) {
      buf.write('，右手见到「$fatalParts」几乎逢见必收');
    } else {
      buf.write('遇到「$fatalParts」几乎逢见必收');
    }
  }

  if (secretEntries.isNotEmpty) {
    final secretParts = secretEntries
        .map((e) => '${e.label} (${(e.favRate * 100).round()}%)')
        .join(' / ');
    final secretReads =
        secretEntries.fold<int>(0, (sum, e) => sum + e.readCount);
    buf.write(
      '；反观「$secretParts」一口气刷了 $secretReads 本却死活不肯给收藏席位——身体很诚实，藏经阁门槛也一点没松。',
    );
  } else {
    buf.write('，属于只要精准踩中开关就直接果断入库的笃定派。');
  }

  // 安全版（完全不露敏感标签词）
  final safeBuf = StringBuffer('排除基础分类与格式标记后，你的核心阅读偏好高度集中于前');
  final topCount = topXpTags.length >= 5 ? 5 : topXpTags.length;
  safeBuf.write(topCount > 0 ? '$topCount项高频主题' : '几类核心主题');

  if (topFatalSwitches.isNotEmpty) {
    final rates = topFatalSwitches
        .map((e) => (e.favRate * 100).round())
        .toList(growable: false)
      ..sort();
    final rangeStr =
        rates.first == rates.last ? '${rates.last}%' : '${rates.first}%–${rates.last}%';
    safeBuf.write('，高命中主题的收藏转化稳定在 $rangeStr');
  }
  if (secretEntries.isNotEmpty) {
    final rates = secretEntries
        .map((e) => (e.favRate * 100).round())
        .toList(growable: false)
      ..sort();
    final rangeStr =
        rates.first == rates.last ? '${rates.last}%' : '${rates.first}%–${rates.last}%';
    safeBuf.write(
      '；同时对 ${secretEntries.length} 类高频探索题材保持低收藏（$rangeStr）的轻量浏览习惯。',
    );
  } else {
    safeBuf.write('，整体归档风格清晰而笃定。');
  }

  return (
    commentary: buf.toString(),
    safeCommentary: safeBuf.toString(),
  );
}
