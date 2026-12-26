import 'dart:math' as math;
import 'dart:ui';

import 'package:eros_fe/generated/l10n.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Colors;

import '../../models/annual_report_models.dart';
import '../annual_report_adaptive.dart';
import '../annual_report_theme.dart';
import 'report_charts.dart';

/// 诚实描述代表作选作依据的短文案（绝不虚标重刷次数）。
String formatPickReasonBadge(GalleryHighlight? h) {
  if (h == null || h.pickReason == null) {
    return '代表作';
  }
  return switch (h.pickReason!) {
    RepresentativePickReason.mostReread =>
      h.sessionCount >= 2 ? '当年重刷 ${h.sessionCount} 次' : '高频重温',
    RepresentativePickReason.longestDuration =>
      h.totalDurationSec >= 60
          ? '停留 ${(h.totalDurationSec / 60).round()} 分钟'
          : '最久停留',
    RepresentativePickReason.completedFavorited => '完读已收藏',
    RepresentativePickReason.deepestRead =>
      h.completed ? '已完读' : (h.pagesRead > 0 ? '翻阅 ${h.pagesRead} 页' : '深度阅读'),
    RepresentativePickReason.favorited =>
      (h.favNote != null && h.favNote!.trim().isNotEmpty) ? '有备注收藏' : '已收藏',
    RepresentativePickReason.downloaded => '本地已下载',
    RepresentativePickReason.highestRated =>
      h.rating != null ? '高分 ★${h.rating!.toStringAsFixed(1)}' : '高分精选',
    RepresentativePickReason.recent => '近期最常看',
  };
}

String _formatFileSize(int bytes) {
  if (bytes <= 0) {
    return '0 MB';
  }
  final gb = bytes / (1024 * 1024 * 1024);
  if (gb >= 1) {
    return '${gb.toStringAsFixed(1)} GB';
  }
  final mb = bytes / (1024 * 1024);
  return '${mb.toStringAsFixed(0)} MB';
}

String _formatDurationText(int seconds) {
  if (seconds <= 0) {
    return '0 分钟';
  }
  final hours = seconds ~/ 3600;
  final mins = (seconds % 3600) ~/ 60;
  if (hours > 0) {
    return '$hours 小时 $mins 分钟';
  }
  return '${math.max(1, mins)} 分钟';
}

String _formatMonthDay(int? ms) {
  if (ms == null || ms <= 0) {
    return '--';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}';
}

/// 响应式多形态单页容器：
/// - `compact` / `duoOuter`：单栏居中，垂直溢出自动微滚，避开右侧章节条；
/// - `split`：双栏杂志跨页；
/// - `bookFolded`：严格按 `leftPaneWidth` + `verticalHingeGap` + `rightPaneWidth` 排布，零元素跨中轴折痕；
/// - `tabletop`：严格按 `topPaneHeight` + `horizontalHingeGap` + `bottomPaneHeight` 排布，上屏纯视觉 / 下屏交互。
class ReportSpreadScaffold extends StatelessWidget {
  const ReportSpreadScaffold({
    super.key,
    required this.layout,
    required this.palette,
    required this.primary,
    required this.secondary,
    this.swapInTabletop = false,
    this.topChromeHeight = 58,
  });

  final AnnualReportLayoutSpec layout;
  final AnnualReportPalette palette;
  final Widget primary;
  final Widget secondary;

  /// `true` 时桌面半折将 [secondary]（纯展示视觉/封面/图表）置顶、[primary]（交互/文案）置底。
  final bool swapInTabletop;
  final double topChromeHeight;

  @override
  Widget build(BuildContext context) {
    final pad = layout.safePadding;

    // 1) Duo 桌面半折（水平折痕上下分栏）
    if (layout.isTabletop) {
      final topWidget = swapInTabletop ? secondary : primary;
      final bottomWidget = swapInTabletop ? primary : secondary;
      final topUsable = math.max(80.0, layout.topPaneHeight - topChromeHeight);
      final bottomUsable = math.max(80.0, layout.bottomPaneHeight);

      return Padding(
        padding: EdgeInsets.fromLTRB(
          pad.left + 16,
          pad.top + topChromeHeight,
          pad.right + 28,
          pad.bottom + 8,
        ),
        child: Column(
          children: [
            SizedBox(
              height: topUsable,
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: topUsable),
                  child: Center(child: topWidget),
                ),
              ),
            ),
            SizedBox(
              height: layout.horizontalHingeGap,
              child: Center(
                child: Container(
                  height: 1.5,
                  width: 96,
                  decoration: BoxDecoration(
                    color: palette.hingeTint,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: bottomUsable,
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: bottomUsable),
                  child: Center(child: bottomWidget),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // 2) 平板横屏 / 桌面宽屏 / Duo 内屏平展 / Duo 书本半折（双栏跨页，零元素跨折痕）
    if (layout.isTwoColumnSpread) {
      final horizMargin = layout.isBookFolded ? 0.0 : 20.0;
      final leftW = math.max(120.0, layout.leftPaneWidth - horizMargin);
      final rightW = math.max(120.0, layout.rightPaneWidth - horizMargin);
      final gap = layout.verticalHingeGap;
      final bottomReserve = pad.bottom + 36;

      return Padding(
        padding: EdgeInsets.fromLTRB(
          pad.left + horizMargin,
          pad.top + topChromeHeight,
          pad.right + horizMargin,
          bottomReserve,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: leftW,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: layout.isBookFolded ? 16 : 6,
                ),
                child: LayoutBuilder(
                  builder: (_, c) => SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: c.maxHeight),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: primary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: gap,
              child: layout.isBookFolded
                  ? Center(
                      child: Container(
                        width: 1.5,
                        height: 84,
                        decoration: BoxDecoration(
                          color: palette.hingeTint,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    )
                  : null,
            ),
            SizedBox(
              width: rightW,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: layout.isBookFolded ? 16 : 6,
                ),
                child: LayoutBuilder(
                  builder: (_, c) => SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: c.maxHeight),
                      child: Center(child: secondary),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // 3) 手机竖屏 / iPhone Duo 外屏（单栏，保留非对称安全区并避开右侧章节条）
    final compactGap = layout.isCompactHeight ? 12.0 : 18.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        pad.left + 16,
        pad.top + topChromeHeight,
        pad.right + 28,
        pad.bottom + 14,
      ),
      child: LayoutBuilder(
        builder: (_, c) => SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: c.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                primary,
                SizedBox(height: compactGap),
                secondary,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 统一章节小标题（如 `01 / 年度总览`）。
class _SectionKicker extends StatelessWidget {
  const _SectionKicker({
    required this.text,
    required this.palette,
  });

  final String text;
  final AnnualReportPalette palette;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.2,
        color: palette.accent,
      ),
    );
  }
}

/// 敏感文本模糊器：`soft` 模糊，`strict` 替换为中性文本，`normal` 原样展示。
class _PrivacyText extends StatelessWidget {
  const _PrivacyText({
    required this.text,
    required this.safeFallback,
    required this.privacyLevel,
    required this.style,
    this.maxLines,
    this.overflow,
  });

  final String text;
  final String safeFallback;
  final AnnualReportPrivacyLevel privacyLevel;
  final TextStyle style;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    if (privacyLevel == AnnualReportPrivacyLevel.strict) {
      return Text(
        safeFallback,
        style: style,
        maxLines: maxLines,
        overflow: overflow,
      );
    }
    final widget = Text(
      text,
      style: style,
      maxLines: maxLines,
      overflow: overflow,
    );
    if (privacyLevel == AnnualReportPrivacyLevel.soft) {
      return ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 4.5, sigmaY: 4.5),
        child: widget,
      );
    }
    return widget;
  }
}

/// 通用卡片容器。
class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.palette,
    required this.child,
    this.padding = const EdgeInsets.all(13),
    this.highlighted = false,
  });

  final AnnualReportPalette palette;
  final Widget child;
  final EdgeInsets padding;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: palette.bgElev,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: highlighted ? palette.accent.withValues(alpha: 0.45) : palette.hairline,
        ),
      ),
      child: child,
    );
  }
}

// ============================================================================
// Slide 1：封面与云端同步授权
// ============================================================================

class CoverStorySlide extends StatelessWidget {
  const CoverStorySlide({
    super.key,
    required this.year,
    required this.userName,
    required this.report,
    required this.layout,
    required this.palette,
    required this.privacyLevel,
    required this.canSyncCloud,
    required this.allowCloudSync,
    required this.onToggleAllowCloudSync,
    required this.onOpenArchive,
  });

  final int year;
  final String userName;
  final AnnualReportData report;
  final AnnualReportLayoutSpec layout;
  final AnnualReportPalette palette;
  final AnnualReportPrivacyLevel privacyLevel;
  final bool canSyncCloud;
  final bool allowCloudSync;
  final VoidCallback onToggleAllowCloudSync;
  final VoidCallback onOpenArchive;

  List<GalleryHighlight> _pickCoverHighlights() {
    final result = <GalleryHighlight>[];
    final seen = <String>{};
    void addIfValid(GalleryHighlight? h) {
      if (h == null || seen.contains(h.gid)) {
        return;
      }
      seen.add(h.gid);
      result.add(h);
    }

    for (final c in report.topCreators) {
      addIfValid(c.representative);
      if (result.length >= 3) {
        return result;
      }
    }
    addIfValid(report.overview.thickestGallery);
    addIfValid(report.overview.highestRatedGallery);
    addIfValid(report.overview.firstGalleryOfYear);
    addIfValid(report.overview.lastGalleryOfYear);
    return result.take(3).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final covers = _pickCoverHighlights();
    final isStrict = privacyLevel == AnnualReportPrivacyLevel.strict;
    final compact = layout.isCompactHeight;

    final primary = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: palette.accentSoft,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: palette.accent.withValues(alpha: 0.35)),
          ),
          child: Text(
            'FEHVIEWER · ANNUAL ARCHIVE',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
              color: palette.accent,
            ),
          ),
        ),
        SizedBox(height: compact ? 8 : 12),
        ShaderMask(
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [palette.text1, palette.accent],
          ).createShader(bounds),
          child: Text(
            '$year',
            style: TextStyle(
              fontSize: compact ? 52 : (layout.isTwoColumnSpread ? 74 : 64),
              fontWeight: FontWeight.w900,
              height: 0.96,
              letterSpacing: -2.0,
              color: Colors.white,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          isStrict ? '年度阅读档案' : '$userName 的深夜翻阅与私藏记忆',
          style: TextStyle(
            fontSize: compact ? 15 : 18,
            fontWeight: FontWeight.w700,
            color: palette.text1,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '整理你在 $year 年翻过的 ${report.overview.totalBrowsed} 本记录、深夜作息与心动收藏。',
          style: TextStyle(
            fontSize: 12.5,
            color: palette.text2,
            height: 1.45,
          ),
        ),
        SizedBox(height: compact ? 12 : 18),

        // 简洁的云端收藏同步勾选框（无干巴巴工程术语）
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: canSyncCloud ? onToggleAllowCloudSync : null,
          child: Opacity(
            opacity: canSyncCloud ? 1.0 : 0.56,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: palette.bgElev,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: allowCloudSync && canSyncCloud
                      ? palette.accent.withValues(alpha: 0.50)
                      : palette.hairline,
                ),
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: allowCloudSync && canSyncCloud
                          ? palette.accent
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: allowCloudSync && canSyncCloud
                            ? palette.accent
                            : palette.text3,
                        width: 1.6,
                      ),
                    ),
                    child: allowCloudSync && canSyncCloud
                        ? Icon(
                            CupertinoIcons.checkmark_alt,
                            size: 14,
                            color: palette.btnInk,
                          )
                        : null,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '允许同步云端收藏记录',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: palette.text1,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          canSyncCloud
                              ? '同步今年秘密收藏夹与备注，等待时还能玩一把弹射台'
                              : '登录后可同步云端收藏',
                          style: TextStyle(
                            fontSize: 11,
                            color: palette.text3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(height: compact ? 12 : 16),

        // 主按钮
        SizedBox(
          width: double.infinity,
          child: CupertinoButton(
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 18),
            borderRadius: BorderRadius.circular(14),
            color: palette.accent,
            onPressed: onOpenArchive,
            child: Text(
              '翻开我的 $year 档案 →',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: palette.btnInk,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(
              layout.isHorizontalNav
                  ? CupertinoIcons.arrow_left_right
                  : CupertinoIcons.arrow_up_down,
              size: 12,
              color: palette.text3,
            ),
            const SizedBox(width: 6),
            Text(
              layout.isHorizontalNav ? '左右滑动或滚轮翻页' : '上滑翻开下一章',
              style: TextStyle(fontSize: 11, color: palette.text3),
            ),
          ],
        ),
      ],
    );

    final secondary = isStrict
        ? _StrictPrivacyShowcase(
            palette: palette,
            year: year,
            totalBrowsed: report.overview.totalBrowsed,
            compact: compact,
          )
        : _CoverFanShowcase(
            covers: covers,
            palette: palette,
            privacyLevel: privacyLevel,
            compact: compact || layout.isTabletop,
          );

    return ReportSpreadScaffold(
      layout: layout,
      palette: palette,
      primary: primary,
      secondary: secondary,
      swapInTabletop: true,
    );
  }
}

class _CoverFanShowcase extends StatelessWidget {
  const _CoverFanShowcase({
    required this.covers,
    required this.palette,
    required this.privacyLevel,
    required this.compact,
  });

  final List<GalleryHighlight> covers;
  final AnnualReportPalette palette;
  final AnnualReportPrivacyLevel privacyLevel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cardW = compact ? 86.0 : 114.0;
    final cardH = compact ? 120.0 : 158.0;
    final slots = List<GalleryHighlight?>.generate(
      3,
      (i) => i < covers.length ? covers[i] : null,
    );

    Widget buildSlot(int index, double angle, Offset offset, double scale) {
      final item = slots[index];
      final badge = switch (index) {
        0 => 'TOP 1',
        1 => item != null ? formatPickReasonBadge(item) : '精选',
        _ => item?.category.isNotEmpty == true ? item!.category : '私藏',
      };
      return Transform.translate(
        offset: offset,
        child: Transform.rotate(
          angle: angle,
          child: Transform.scale(
            scale: scale,
            child: EhReportCoverCard(
              imageUrl: item?.imgUrl,
              palette: palette,
              privacyLevel: privacyLevel,
              width: cardW,
              height: cardH,
              badge: badge,
              badgeHot: index == 1,
              caption: item?.title,
              motif: '0${index + 1}',
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: cardH + (compact ? 22 : 34),
      child: Center(
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            buildSlot(0, -0.15, Offset(-cardW * 0.62, 10), 0.92),
            buildSlot(2, 0.15, Offset(cardW * 0.62, 10), 0.92),
            buildSlot(1, 0.0, Offset.zero, 1.03),
          ],
        ),
      ),
    );
  }
}

class _StrictPrivacyShowcase extends StatelessWidget {
  const _StrictPrivacyShowcase({
    required this.palette,
    required this.year,
    required this.totalBrowsed,
    required this.compact,
  });

  final AnnualReportPalette palette;
  final int year;
  final int totalBrowsed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(compact ? 14 : 20),
      decoration: BoxDecoration(
        color: palette.bgElev,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            CupertinoIcons.shield_lefthalf_fill,
            size: compact ? 32 : 42,
            color: palette.accent,
          ),
          const SizedBox(height: 10),
          Text(
            '社死防护已开启',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: palette.text1,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '已隐藏全部封面、作品标题、画师名与敏感标签，仅呈现 $year 年 $totalBrowsed 册阅读数据概览。',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: palette.text2,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Slide 2：阅读总量与最厚持久战
// ============================================================================

class VolumeStorySlide extends StatelessWidget {
  const VolumeStorySlide({
    super.key,
    required this.report,
    required this.layout,
    required this.palette,
    required this.privacyLevel,
  });

  final AnnualReportData report;
  final AnnualReportLayoutSpec layout;
  final AnnualReportPalette palette;
  final AnnualReportPrivacyLevel privacyLevel;

  @override
  Widget build(BuildContext context) {
    final ov = report.overview;
    final tele = report.sessionTelemetry;
    final thickest = ov.thickestGallery;
    final isStrict = privacyLevel == AnnualReportPrivacyLevel.strict;

    final primary = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionKicker(text: '01 / 阅读总量', palette: palette),
        const SizedBox(height: 6),
        Text(
          '这一年，你一共翻开了',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: palette.text2,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            AnimatedCountText(
              value: ov.totalBrowsed,
              style: TextStyle(
                fontSize: layout.isCompactHeight ? 48 : 62,
                fontWeight: FontWeight.w900,
                height: 1.0,
                color: palette.text1,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '本画廊',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: palette.accent,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _KpiTile(
                label: '估算翻页',
                value: '${ov.estimatedPagesRead}',
                unit: '页',
                palette: palette,
                accentColor: palette.accent,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiTile(
                label: '完读率',
                value: '${(ov.completionRate * 100).round()}%',
                unit: '${ov.completedCount}本',
                palette: palette,
                accentColor: palette.amber,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiTile(
                label: '平均厚度',
                value: ov.averagePages.toStringAsFixed(0),
                unit: '页/本',
                palette: palette,
                accentColor: palette.teal,
              ),
            ),
          ],
        ),
        if (ov.totalFileSizeBytes > 0 ||
            ov.firstGalleryOfYear != null ||
            ov.cloudOnlyFootprintCount > 0) ...[
          const SizedBox(height: 10),
          Text(
            <String>[
              if (ov.cloudOnlyFootprintCount > 0)
                '含 ${ov.cloudOnlyFootprintCount} 本跨设备云端足迹',
              if (ov.totalFileSizeBytes > 0)
                '累计流经指尖的图源体积约 ${_formatFileSize(ov.totalFileSizeBytes)}',
              if (ov.firstGalleryOfYear?.timestampMs != null)
                '首本 ${_formatMonthDay(ov.firstGalleryOfYear?.timestampMs)}',
              if (ov.lastGalleryOfYear?.timestampMs != null)
                '收官 ${_formatMonthDay(ov.lastGalleryOfYear?.timestampMs)}',
            ].join(' · '),
            style: TextStyle(fontSize: 11.5, color: palette.text3, height: 1.4),
          ),
        ],
      ],
    );

    final secondary = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (thickest != null)
          _ReportCard(
            palette: palette,
            highlighted: true,
            child: Row(
              children: [
                if (!isStrict) ...[
                  EhReportCoverCard(
                    imageUrl: thickest.imgUrl,
                    palette: palette,
                    privacyLevel: privacyLevel,
                    width: 68,
                    height: 94,
                    badge: '${thickest.filecount}P',
                    badgeHot: true,
                    enableHoverTilt: false,
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '年度最厚持久战',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: palette.amber,
                        ),
                      ),
                      const SizedBox(height: 4),
                      _PrivacyText(
                        text: thickest.title,
                        safeFallback: '年度最长篇单本画册',
                        privacyLevel: privacyLevel,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: palette.text1,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '全本 ${thickest.filecount} 页 · '
                        '${thickest.pagesRead > 0 ? "实读 ${thickest.pagesRead} 页" : "已记录在案"}',
                        style: TextStyle(fontSize: 11.5, color: palette.text2),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        _ReportCard(
          palette: palette,
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: palette.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  tele.hasSessionTelemetry
                      ? CupertinoIcons.timer_fill
                      : CupertinoIcons.sparkles,
                  size: 18,
                  color: palette.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tele.hasSessionTelemetry
                          ? '实测阅读时长 ${_formatDurationText(tele.totalDurationSec)}'
                          : '持续记录阅读时长与重刷',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: palette.text1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tele.hasSessionTelemetry
                          ? '共记录 ${tele.sessionCount} 次阅读会话'
                              '${tele.topRereads.isNotEmpty ? " · 最高重刷 ${tele.topRereads.first.sessionCount} 次" : ""}'
                              '${tele.longestStreakDays >= 2 ? " · 最长连续 ${tele.longestStreakDays} 天" : ""}'
                          : '此后每次打开阅读器都会在本地自动累计阅读时长与重刷榜。',
                      style: TextStyle(fontSize: 11, color: palette.text2, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return ReportSpreadScaffold(
      layout: layout,
      palette: palette,
      primary: primary,
      secondary: secondary,
      swapInTabletop: false,
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.unit,
    required this.palette,
    required this.accentColor,
  });

  final String label;
  final String value;
  final String unit;
  final AnnualReportPalette palette;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: palette.bgElev,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 10.5, color: palette.text3),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: accentColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            unit,
            style: TextStyle(fontSize: 10, color: palette.text2),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Slide 3：午夜雷达与 12 个月火力
// ============================================================================

class RhythmStorySlide extends StatelessWidget {
  const RhythmStorySlide({
    super.key,
    required this.report,
    required this.layout,
    required this.palette,
  });

  final AnnualReportData report;
  final AnnualReportLayoutSpec layout;
  final AnnualReportPalette palette;

  @override
  Widget build(BuildContext context) {
    final monthly = report.monthlyStats;
    final hourly = report.hourlyStats;
    final tele = report.sessionTelemetry;
    final latePct = (hourly.lateNightRatio * 100).round();
    final peakHourStr = hourly.peakHour != null
        ? '${hourly.peakHour!.toString().padLeft(2, '0')}:00'
        : '--:--';

    final primary = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionKicker(text: '02 / 午夜雷达', palette: palette),
        const SizedBox(height: 6),
        Text(
          hourly.peakHour != null
              ? '你在 $peakHourStr 最清醒'
              : '你的全天候翻阅节律',
          style: TextStyle(
            fontSize: layout.isCompactHeight ? 20 : 24,
            fontWeight: FontWeight.w900,
            color: palette.text1,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '黄金阅读时段：${hourly.peakPeriodLabel} · 深夜（00:00–05:59）占比 $latePct%'
          '${report.overview.cloudOnlyFootprintCount > 0 ? ' · 已融合跨设备云端收藏时间' : ''}',
          style: TextStyle(fontSize: 12, color: palette.text2, height: 1.4),
        ),
        const SizedBox(height: 12),
        MonthlyFirepowerChart(
          monthlyStats: monthly,
          palette: palette,
          barHeight: layout.isCompactHeight ? 58 : 74,
        ),
      ],
    );

    final secondary = _ReportCard(
      palette: palette,
      child: Row(
        children: [
          MidnightRadarClock(
            hourlyStats: hourly,
            palette: palette,
            size: layout.isCompactHeight ? 112 : 138,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _MiniStatRow(
                  label: '深夜占比',
                  value: '$latePct%（${hourly.lateNightCount}本）',
                  palette: palette,
                  highlight: true,
                ),
                const SizedBox(height: 10),
                _MiniStatRow(
                  label: '最狠单日',
                  value: monthly.busiestDay != null
                      ? '${monthly.busiestDay!.month}/${monthly.busiestDay!.day} · ${monthly.busiestDay!.count} 本'
                      : '平平稳稳',
                  palette: palette,
                ),
                const SizedBox(height: 10),
                _MiniStatRow(
                  label: tele.longestStreakDays >= 2 ? '最长连刷' : '最活跃月',
                  value: tele.longestStreakDays >= 2
                      ? '连续 ${tele.longestStreakDays} 天'
                      : (monthly.mostActiveMonth != null
                          ? '${monthly.mostActiveMonth} 月（${monthly.mostActiveMonthCount}本）'
                          : '--'),
                  palette: palette,
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return ReportSpreadScaffold(
      layout: layout,
      palette: palette,
      primary: primary,
      secondary: secondary,
      swapInTabletop: true,
    );
  }
}

class _MiniStatRow extends StatelessWidget {
  const _MiniStatRow({
    required this.label,
    required this.value,
    required this.palette,
    this.highlight = false,
  });

  final String label;
  final String value;
  final AnnualReportPalette palette;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 10.5, color: palette.text3)),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: highlight ? palette.amber : palette.text1,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// Slide 4：分类版图与语言口味
// ============================================================================

class CategoryLanguageSlide extends StatelessWidget {
  const CategoryLanguageSlide({
    super.key,
    required this.report,
    required this.layout,
    required this.palette,
  });

  final AnnualReportData report;
  final AnnualReportLayoutSpec layout;
  final AnnualReportPalette palette;

  @override
  Widget build(BuildContext context) {
    final topCat =
        report.categories.isNotEmpty ? report.categories.first : null;
    final langs = report.languages.take(4).toList(growable: false);
    final rawDelta = report.languages
        .where((l) => l.language == 'japanese' && l.favReadDeltaRatio.abs() >= 0.05)
        .firstOrNull;

    final primary = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionKicker(text: '03 / 分类与语言', palette: palette),
        const SizedBox(height: 6),
        Text(
          topCat != null
              ? '${topCat.category} 占领了你的主场'
              : '你的阅读版图分布',
          style: TextStyle(
            fontSize: layout.isCompactHeight ? 20 : 24,
            fontWeight: FontWeight.w900,
            color: palette.text1,
          ),
        ),
        const SizedBox(height: 12),
        CategoryRibbonBar(
          categories: report.categories,
          palette: palette,
          barHeight: 28,
          showLegend: true,
        ),
      ],
    );

    final secondary = _ReportCard(
      palette: palette,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '语言口味倾向',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: palette.text1,
            ),
          ),
          const SizedBox(height: 10),
          if (langs.isEmpty)
            Text(
              '暂无足够的语言标签样本',
              style: TextStyle(fontSize: 12, color: palette.text3),
            )
          else
            for (final lang in langs) ...[
              _LanguageBarRow(lang: lang, palette: palette),
              const SizedBox(height: 9),
            ],
          if (rawDelta != null)
            Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: palette.amberSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                rawDelta.favReadDeltaRatio > 0
                    ? '有趣反差：${report.collectionRecap.hasCloudFavorites ? '你的云端收藏里' : '你的收藏记录里'}「${rawDelta.displayName}」比整体翻阅占比高出 ${(rawDelta.favReadDeltaRatio * 100).round()}%，好图果然还是得存生肉。'
                    : '有趣反差：平时偶尔啃「${rawDelta.displayName}」，但真正放进收藏夹的还是熟肉居多。',
                style: TextStyle(
                  fontSize: 11.5,
                  color: palette.text1,
                  height: 1.4,
                ),
              ),
            ),
        ],
      ),
    );

    return ReportSpreadScaffold(
      layout: layout,
      palette: palette,
      primary: primary,
      secondary: secondary,
    );
  }
}

class _LanguageBarRow extends StatelessWidget {
  const _LanguageBarRow({
    required this.lang,
    required this.palette,
  });

  final LanguageStat lang;
  final AnnualReportPalette palette;

  @override
  Widget build(BuildContext context) {
    final ratio = lang.readCount > 0 ? lang.readRatio : lang.favRatio;
    final pct = (ratio * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              lang.displayName,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: palette.text1,
              ),
            ),
            Text(
              '$pct% · ${lang.readCount > 0 ? lang.readCount : lang.favCount} 本',
              style: TextStyle(
                fontSize: 11.5,
                color: palette.text2,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 7,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: palette.hairline),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: ratio.clamp(0.04, 1.0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [palette.accent, palette.amber],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// Slide 5：本命画师 / 社团 & 原作 / 角色（含本地词条 intro + 离线锐评）
// ============================================================================

class CreatorsParodiesSlide extends StatefulWidget {
  const CreatorsParodiesSlide({
    super.key,
    required this.report,
    required this.layout,
    required this.palette,
    required this.privacyLevel,
    this.onTapCreator,
  });

  final AnnualReportData report;
  final AnnualReportLayoutSpec layout;
  final AnnualReportPalette palette;
  final AnnualReportPrivacyLevel privacyLevel;
  final ValueChanged<String>? onTapCreator;

  @override
  State<CreatorsParodiesSlide> createState() => _CreatorsParodiesSlideState();
}

class _CreatorsParodiesSlideState extends State<CreatorsParodiesSlide> {
  int _tabIndex = 0; // 0: 画师/社团, 1: 原作/角色
  int _selectedIndex = 0;

  List<_SpotlightEntry> _buildEntries() {
    if (_tabIndex == 0) {
      return widget.report.topCreators
          .take(5)
          .map(
            (c) => _SpotlightEntry(
              title: c.name,
              safeTitle: '年度常驻创作者',
              query: c.namespace != null ? '${c.namespace}:"${c.canonicalKey}"' : c.name,
              countText: '看过 ${c.readCount} · 收藏 ${c.favCount}',
              representative: c.representative,
              intro: c.intro,
              commentary: c.commentary,
              safeCommentary: c.safeCommentary,
            ),
          )
          .toList(growable: false);
    }

    final merged = <TagRankItem>[
      ...widget.report.topParodies.take(3),
      ...widget.report.topCharacters.take(2),
    ];
    return merged
        .map(
          (t) => _SpotlightEntry(
            title: t.translatedName.isNotEmpty ? t.translatedName : t.key,
            safeTitle: t.namespace == 'parody' ? '常看题材系列' : '高频登场角色',
            query: '${t.namespace}:"${t.key}"',
            countText: '看过 ${t.readCount} · 收藏 ${t.favCount}',
            representative: t.representative,
            intro: t.intro,
            commentary: t.commentary,
            safeCommentary: t.safeCommentary,
          ),
        )
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final privacy = widget.privacyLevel;
    final isStrict = privacy == AnnualReportPrivacyLevel.strict;
    final entries = _buildEntries();
    final safeIdx =
        entries.isEmpty ? 0 : _selectedIndex.clamp(0, entries.length - 1);
    final active = entries.isNotEmpty ? entries[safeIdx] : null;

    final primary = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _SectionKicker(text: '04 / 本命羁绊', palette: palette),
            _MiniSegmentedControl(
              labels: const ['画师 / 社团', '原作 / 角色'],
              selectedIndex: _tabIndex,
              palette: palette,
              onChanged: (idx) => setState(() {
                _tabIndex = idx;
                _selectedIndex = 0;
              }),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (active == null)
          _ReportCard(
            palette: palette,
            child: Text(
              '当前分类暂无足够标注数据。',
              style: TextStyle(fontSize: 12.5, color: palette.text2),
            ),
          )
        else ...[
          _ReportCard(
            palette: palette,
            highlighted: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isStrict) ...[
                  EhReportCoverCard(
                    imageUrl: active.representative?.imgUrl,
                    palette: palette,
                    privacyLevel: privacy,
                    width: widget.layout.isCompactHeight ? 74 : 92,
                    height: widget.layout.isCompactHeight ? 104 : 128,
                    badge: formatPickReasonBadge(active.representative),
                    badgeHot: true,
                    motif: 'NO.${safeIdx + 1}',
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: palette.accentSoft,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'NO.${safeIdx + 1}',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: palette.accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              formatPickReasonBadge(active.representative),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: palette.amber,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      _PrivacyText(
                        text: active.title,
                        safeFallback: '${active.safeTitle} #${safeIdx + 1}',
                        privacyLevel: privacy,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: palette.text1,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        active.countText,
                        style: TextStyle(fontSize: 11.5, color: palette.text2),
                      ),
                      if (!isStrict && widget.onTapCreator != null) ...[
                        const SizedBox(height: 8),
                        GestureDetector(
                          onTap: () => widget.onTapCreator!(active.query),
                          child: Text(
                            '去搜索 TA 的全部作品 →',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: palette.accent,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // 本地词条库 intro + 离线锐评卡片
          _CommentaryBox(
            intro: isStrict ? null : active.intro,
            commentary: isStrict
                ? (active.safeCommentary ?? '该创作者在你本年度的阅读记录中稳定占据前列。')
                : (active.commentary ?? active.safeCommentary ?? '本年度反复相逢的常驻名字。'),
            palette: palette,
            badgeLabel: isStrict ? '数据简评' : '档案锐评',
          ),
        ],
      ],
    );

    final secondary = _ReportCard(
      palette: palette,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _tabIndex == 0 ? '点击切换查看 Top 画师点评' : '点击切换查看 Top 原作 / 角色点评',
            style: TextStyle(fontSize: 11, color: palette.text3),
          ),
          const SizedBox(height: 8),
          if (entries.isEmpty)
            Text(
              '暂无排行条目',
              style: TextStyle(fontSize: 12, color: palette.text3),
            )
          else
            for (var i = 0; i < entries.length; i++) ...[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _selectedIndex = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: i == safeIdx
                        ? palette.accentSoft
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: i == safeIdx
                          ? palette.accent.withValues(alpha: 0.45)
                          : Colors.transparent,
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text(
                          '0${i + 1}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: i == safeIdx ? palette.accent : palette.text3,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      Expanded(
                        child: _PrivacyText(
                          text: entries[i].title,
                          safeFallback: '${entries[i].safeTitle} #${i + 1}',
                          privacyLevel: privacy,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: palette.text1,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        entries[i].countText,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: palette.text2,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (i != entries.length - 1) const SizedBox(height: 4),
            ],
        ],
      ),
    );

    return ReportSpreadScaffold(
      layout: widget.layout,
      palette: palette,
      primary: primary,
      secondary: secondary,
    );
  }
}

class _SpotlightEntry {
  const _SpotlightEntry({
    required this.title,
    required this.safeTitle,
    required this.query,
    required this.countText,
    this.representative,
    this.intro,
    this.commentary,
    this.safeCommentary,
  });

  final String title;
  final String safeTitle;
  final String query;
  final String countText;
  final GalleryHighlight? representative;
  final String? intro;
  final String? commentary;
  final String? safeCommentary;
}

class _MiniSegmentedControl extends StatelessWidget {
  const _MiniSegmentedControl({
    required this.labels,
    required this.selectedIndex,
    required this.palette,
    required this.onChanged,
  });

  final List<String> labels;
  final int selectedIndex;
  final AnnualReportPalette palette;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: palette.bgElev,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < labels.length; i++)
            GestureDetector(
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: i == selectedIndex ? palette.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(7.5),
                ),
                child: Text(
                  labels[i],
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: i == selectedIndex ? palette.btnInk : palette.text2,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CommentaryBox extends StatelessWidget {
  const _CommentaryBox({
    required this.intro,
    required this.commentary,
    required this.palette,
    required this.badgeLabel,
  });

  final String? intro;
  final String commentary;
  final AnnualReportPalette palette;
  final String badgeLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.bgCard,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: palette.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: palette.amberSoft,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  badgeLabel,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: palette.amber,
                  ),
                ),
              ),
              if (intro != null && intro!.isNotEmpty) ...[
                const SizedBox(width: 6),
                Text(
                  '含本地词条释义',
                  style: TextStyle(fontSize: 10, color: palette.text3),
                ),
              ],
            ],
          ),
          if (intro != null && intro!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              intro!,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: palette.text2,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            commentary,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: palette.text1,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Slide 6：XP 公开处刑 & 致命开关对比 & 年度称号印章
// ============================================================================

class XpPersonaSlide extends StatefulWidget {
  const XpPersonaSlide({
    super.key,
    required this.report,
    required this.layout,
    required this.palette,
    required this.privacyLevel,
  });

  final AnnualReportData report;
  final AnnualReportLayoutSpec layout;
  final AnnualReportPalette palette;
  final AnnualReportPrivacyLevel privacyLevel;

  @override
  State<XpPersonaSlide> createState() => _XpPersonaSlideState();
}

class _XpPersonaSlideState extends State<XpPersonaSlide> {
  int _selectedTagIndex = 0;

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final privacy = widget.privacyLevel;
    final isStrict = privacy == AnnualReportPrivacyLevel.strict;
    final tags = widget.report.topXpTags.take(10).toList(growable: false);
    final safeIdx = tags.isEmpty ? 0 : _selectedTagIndex.clamp(0, tags.length - 1);
    final selectedTag = tags.isNotEmpty ? tags[safeIdx] : null;
    final contrast = widget.report.xpContrastInsights;
    final annualTitle = isStrict
        ? widget.report.titles.safe
        : widget.report.titles.normal;

    final primary = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionKicker(
          text: isStrict ? '05 / 年度阅读画像' : '05 / XP 公开处刑',
          palette: palette,
        ),
        const SizedBox(height: 8),
        if (isStrict)
          _ReportCard(
            palette: palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '偏好词云已隐藏（社死防护中）',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: palette.text1,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '你今年共触达 ${widget.report.topXpTags.length} 个核心细分题材，'
                  '偏好集中度清晰，已切换为体面版本年度画像展示。',
                  style: TextStyle(
                    fontSize: 12,
                    color: palette.text2,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          )
        else ...[
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (var i = 0; i < tags.length; i++)
                GestureDetector(
                  onTap: () => setState(() => _selectedTagIndex = i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: i == safeIdx
                          ? palette.accent
                          : palette.bgElev,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: i == safeIdx
                            ? palette.accent
                            : palette.hairline,
                      ),
                    ),
                    child: Text(
                      '#${tags[i].translatedName} · ${tags[i].readCount}',
                      style: TextStyle(
                        fontSize: i < 3 ? 12.5 : 11.5,
                        fontWeight: FontWeight.w700,
                        color: i == safeIdx ? palette.btnInk : palette.text1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (selectedTag != null) ...[
            const SizedBox(height: 10),
            _CommentaryBox(
              intro: selectedTag.intro,
              commentary: selectedTag.commentary ??
                  selectedTag.safeCommentary ??
                  '今年被你翻牌 ${selectedTag.readCount} 次的核心口味。',
              palette: palette,
              badgeLabel: '#${selectedTag.translatedName} 点评',
            ),
          ],
          if (contrast.hasAny) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (contrast.fatalSwitchTag != null)
                  Expanded(
                    child: _ContrastMiniCard(
                      kicker: '致命开关 · 见一本收一本',
                      tagName: '#${contrast.fatalSwitchTag!.translatedName}',
                      detail:
                          '收藏率 ${(contrast.fatalSwitchTag!.favConversionRate * 100).round()}%',
                      palette: palette,
                      accent: palette.accent,
                    ),
                  ),
                if (contrast.fatalSwitchTag != null &&
                    contrast.secretCravingTag != null)
                  const SizedBox(width: 8),
                if (contrast.secretCravingTag != null)
                  Expanded(
                    child: _ContrastMiniCard(
                      kicker: '嘴上不收 · 偷偷在刷',
                      tagName: '#${contrast.secretCravingTag!.translatedName}',
                      detail:
                          '刷了 ${contrast.secretCravingTag!.readCount} 本 · 仅收 ${(contrast.secretCravingTag!.favConversionRate * 100).round()}%',
                      palette: palette,
                      accent: palette.violet,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ],
    );

    final secondary = TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 1.18, end: 1.0),
      duration: const Duration(milliseconds: 520),
      curve: Curves.elasticOut,
      builder: (_, stampScale, child) {
        return _ReportCard(
          palette: palette,
          highlighted: true,
          padding: const EdgeInsets.all(16),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '年度鉴定称号',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: palette.accent,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    annualTitle.title,
                    style: TextStyle(
                      fontSize: widget.layout.isCompactHeight ? 20 : 24,
                      fontWeight: FontWeight.w900,
                      color: palette.text1,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    annualTitle.subtitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: palette.text2,
                      height: 1.5,
                    ),
                  ),
                  if (annualTitle.badges.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final b in annualTitle.badges)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: palette.accentSoft,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              b,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: palette.accent,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
              Positioned(
                right: -4,
                top: -8,
                child: Transform.rotate(
                  angle: -0.22,
                  child: Transform.scale(
                    scale: stampScale,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: palette.stampColor.withValues(alpha: 0.78),
                          width: 1.8,
                        ),
                      ),
                      child: Text(
                        isStrict ? 'ARCHIVED' : 'CERTIFIED',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.1,
                          color: palette.stampColor,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );

    return ReportSpreadScaffold(
      layout: widget.layout,
      palette: palette,
      primary: primary,
      secondary: secondary,
      swapInTabletop: true,
    );
  }
}

class _ContrastMiniCard extends StatelessWidget {
  const _ContrastMiniCard({
    required this.kicker,
    required this.tagName,
    required this.detail,
    required this.palette,
    required this.accent,
  });

  final String kicker;
  final String tagName;
  final String detail;
  final AnnualReportPalette palette;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.bgElev,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.42)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            kicker,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tagName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: palette.text1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            detail,
            style: TextStyle(fontSize: 10.5, color: palette.text2),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Slide 7：秘密收藏夹与囤积回顾（离线态 vs 云端融合态）
// ============================================================================

class StashStorySlide extends StatelessWidget {
  const StashStorySlide({
    super.key,
    required this.report,
    required this.layout,
    required this.palette,
    required this.privacyLevel,
    required this.canSyncCloud,
    required this.onSyncCloudPressed,
  });

  final AnnualReportData report;
  final AnnualReportLayoutSpec layout;
  final AnnualReportPalette palette;
  final AnnualReportPrivacyLevel privacyLevel;
  final bool canSyncCloud;
  final VoidCallback onSyncCloudPressed;

  @override
  Widget build(BuildContext context) {
    final recap = report.collectionRecap;
    final isStrict = privacyLevel == AnnualReportPrivacyLevel.strict;

    final primary = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionKicker(text: '06 / 秘密收藏夹', palette: palette),
        const SizedBox(height: 6),
        Text(
          recap.hasCloudFavorites
              ? '全年新增 ${recap.cloudFavYearAddedCount} 本云端珍藏'
              : '本机记录里已标星 ${recap.historyFavoritedCount} 本',
          style: TextStyle(
            fontSize: layout.isCompactHeight ? 20 : 24,
            fontWeight: FontWeight.w900,
            color: palette.text1,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _KpiTile(
                label: '历史收藏转化',
                value: '${(recap.historyFavConversionRate * 100).round()}%',
                unit: '${recap.historyFavoritedCount} 本',
                palette: palette,
                accentColor: palette.accent,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiTile(
                label: '本地收藏',
                value: '${recap.localFavTotalCount}',
                unit: recap.localFavYearAddedCount > 0
                    ? '当年+${recap.localFavYearAddedCount}'
                    : '累计',
                palette: palette,
                accentColor: palette.amber,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiTile(
                label: '当年下载',
                value: '${recap.downloadGalleryCount}',
                unit: '${recap.downloadTotalPages} 页',
                palette: palette,
                accentColor: palette.teal,
              ),
            ),
          ],
        ),
        if (!recap.hasCloudFavorites) ...[
          const SizedBox(height: 12),
          _ReportCard(
            palette: palette,
            highlighted: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '解锁 10 个云端收藏夹排行与走心备注',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: palette.text1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  canSyncCloud
                      ? '立即同步本年度云端收藏记录，解锁完整夹子分布与收藏备注回顾。'
                      : '当前未登录账号，登录后即可一键同步云端收藏夹。',
                  style: TextStyle(fontSize: 11.5, color: palette.text2),
                ),
                if (canSyncCloud) ...[
                  const SizedBox(height: 10),
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    color: palette.accent,
                    borderRadius: BorderRadius.circular(11),
                    onPressed: onSyncCloudPressed,
                    child: Text(
                      '同步云端收藏并进弹射台 →',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: palette.btnInk,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );

    final topFolders = recap.favcatDistribution
        .where((f) => f.yearAddedCount > 0)
        .take(5)
        .toList(growable: false);
    final topNote = recap.noteHighlights.firstOrNull;

    final secondary = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (topFolders.isNotEmpty)
          _ReportCard(
            palette: palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '最常装满的收藏夹',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: palette.text1,
                  ),
                ),
                const SizedBox(height: 10),
                for (final f in topFolders) ...[
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: Color(f.colorValue),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isStrict ? '收藏夹 #${f.favcat}' : f.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: palette.text1,
                          ),
                        ),
                      ),
                      Text(
                        '+${f.yearAddedCount}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Color(f.colorValue),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: SizedBox(
                      height: 5,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ColoredBox(color: palette.hairline),
                          FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: f.ratio.clamp(0.05, 1.0),
                            child: ColoredBox(color: Color(f.colorValue)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        if (topNote != null && !isStrict) ...[
          const SizedBox(height: 10),
          _ReportCard(
            palette: palette,
            highlighted: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '年度走心备注 · ${topNote.favTitle}',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: palette.amber,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '“${topNote.note}”',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontStyle: FontStyle.italic,
                    color: palette.text1,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 4),
                _PrivacyText(
                  text: '—— ${topNote.title}',
                  safeFallback: '—— 收藏作品备注',
                  privacyLevel: privacyLevel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: palette.text3),
                ),
              ],
            ),
          ),
        ] else if (topFolders.isEmpty)
          _ReportCard(
            palette: palette,
            child: Text(
              '离线统计已汇总本地浏览标星、本地收藏与当年下载；开启云端收藏同步后将展示 10 夹子色彩分布与备注摘录。',
              style: TextStyle(fontSize: 12, color: palette.text2, height: 1.45),
            ),
          ),
      ],
    );

    return ReportSpreadScaffold(
      layout: layout,
      palette: palette,
      primary: primary,
      secondary: secondary,
    );
  }
}

// ============================================================================
// Slide 8：精简鉴定书海报卡片（预留 GlobalKey 供 Stage B2 导出）
// ============================================================================

class PosterCardSlide extends StatelessWidget {
  const PosterCardSlide({
    super.key,
    required this.year,
    required this.userName,
    required this.report,
    required this.layout,
    required this.palette,
    required this.privacyLevel,
    required this.posterBoundaryKey,
    required this.onCyclePrivacy,
    required this.onJumpToSummary,
    this.onExportPoster,
    this.onSharePoster,
  });

  final int year;
  final String userName;
  final AnnualReportData report;
  final AnnualReportLayoutSpec layout;
  final AnnualReportPalette palette;
  final AnnualReportPrivacyLevel privacyLevel;
  final GlobalKey posterBoundaryKey;
  final VoidCallback onCyclePrivacy;
  final VoidCallback onJumpToSummary;
  final VoidCallback? onExportPoster;
  final VoidCallback? onSharePoster;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.maybeOf(context);
    final isStrict = privacyLevel == AnnualReportPrivacyLevel.strict;
    final title = isStrict ? report.titles.safe : report.titles.normal;
    final covers = report.topCreators
        .map((c) => c.representative)
        .whereType<GalleryHighlight>()
        .take(3)
        .toList(growable: false);
    final xpTags = report.topXpTags.take(4).toList(growable: false);

    final posterCard = RepaintBoundary(
      key: posterBoundaryKey,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: palette.posterBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: palette.posterBorder, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: palette.isLight ? 0.14 : 0.44),
              blurRadius: 28,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'FEHVIEWER · $year 鉴定书',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                    color: palette.accent,
                  ),
                ),
                Text(
                  isStrict ? 'PRIVACY SAFE' : userName,
                  style: TextStyle(fontSize: 11, color: palette.text3),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title.title,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: palette.text1,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              title.subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: palette.text2, height: 1.4),
            ),
            if (!isStrict && covers.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  for (var i = 0; i < covers.length; i++) ...[
                    Expanded(
                      child: EhReportCoverCard(
                        imageUrl: covers[i].imgUrl,
                        palette: palette,
                        privacyLevel: privacyLevel,
                        height: 88,
                        borderRadius: 9,
                        badge: 'NO.${i + 1}',
                        badgeHot: i == 0,
                        enableHoverTilt: false,
                      ),
                    ),
                    if (i != covers.length - 1) const SizedBox(width: 8),
                  ],
                ],
              ),
            ],
            if (!isStrict && xpTags.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in xpTags)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: palette.accentSoft,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '#${t.translatedName}',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: palette.accent,
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _PosterMiniKpi(
                    label: '翻阅',
                    value: '${report.overview.totalBrowsed}',
                    palette: palette,
                  ),
                ),
                Expanded(
                  child: _PosterMiniKpi(
                    label: '累计页数',
                    value: '${report.overview.estimatedPagesRead}',
                    palette: palette,
                  ),
                ),
                Expanded(
                  child: _PosterMiniKpi(
                    label: '深夜比',
                    value: '${(report.hourlyStats.lateNightRatio * 100).round()}%',
                    palette: palette,
                  ),
                ),
                Expanded(
                  child: _PosterMiniKpi(
                    label: '收藏',
                    value: '${report.collectionRecap.hasCloudFavorites ? report.collectionRecap.cloudFavYearAddedCount : report.collectionRecap.historyFavoritedCount}',
                    palette: palette,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    final actionPanel = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionKicker(text: '07 / 精简鉴定卡片', palette: palette),
        const SizedBox(height: 6),
        Text(
          '拿去发群里，或者切防社死体面晒圈',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: palette.text1,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(vertical: 11),
                borderRadius: BorderRadius.circular(12),
                color: palette.accent,
                onPressed: onExportPoster ?? () {},
                child: Text(
                  l10n?.annual_report_export_certificate ?? '存这张鉴定卡',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: palette.btnInk,
                  ),
                ),
              ),
            ),
            if (onSharePoster != null) ...[
              const SizedBox(width: 8),
              CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                borderRadius: BorderRadius.circular(12),
                color: palette.bgElev,
                onPressed: onSharePoster,
                child: Text(
                  l10n?.annual_report_share ?? '分享图片',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: palette.text1,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 8),
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              borderRadius: BorderRadius.circular(12),
              color: palette.bgElev,
              onPressed: onCyclePrivacy,
              child: Text(
                privacyLevel.shortLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: palette.text1,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        CupertinoButton(
          padding: const EdgeInsets.symmetric(vertical: 10),
          borderRadius: BorderRadius.circular(12),
          color: palette.bgElev,
          onPressed: onJumpToSummary,
          child: Text(
            l10n?.annual_report_view_full_summary ?? '查看全年完整一图流 →',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: palette.accent,
            ),
          ),
        ),
      ],
    );

    return ReportSpreadScaffold(
      layout: layout,
      palette: palette,
      primary: layout.isTwoColumnSpread ? posterCard : posterCard,
      secondary: actionPanel,
      swapInTabletop: false,
    );
  }
}

class _PosterMiniKpi extends StatelessWidget {
  const _PosterMiniKpi({
    required this.label,
    required this.value,
    required this.palette,
  });

  final String label;
  final String value;
  final AnnualReportPalette palette;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: palette.text1,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(label, style: TextStyle(fontSize: 10, color: palette.text3)),
      ],
    );
  }
}

// ============================================================================
// Slide 9：全年完整总结一图流（竖屏长卷 / 平板与 Duo 内屏双栏 Bento 看板）
// ============================================================================

class FullYearSummarySlide extends StatelessWidget {
  const FullYearSummarySlide({
    super.key,
    required this.year,
    required this.userName,
    required this.report,
    required this.layout,
    required this.palette,
    required this.privacyLevel,
    required this.scrollController,
    required this.summaryBoundaryKey,
    required this.onCyclePrivacy,
    required this.onReplay,
    this.onExportWide,
    this.onExportLong,
    this.onShareSummary,
  });

  final int year;
  final String userName;
  final AnnualReportData report;
  final AnnualReportLayoutSpec layout;
  final AnnualReportPalette palette;
  final AnnualReportPrivacyLevel privacyLevel;
  final ScrollController scrollController;
  final GlobalKey summaryBoundaryKey;
  final VoidCallback onCyclePrivacy;
  final VoidCallback onReplay;
  final VoidCallback? onExportWide;
  final VoidCallback? onExportLong;
  final VoidCallback? onShareSummary;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.maybeOf(context);
    final pad = layout.safePadding;
    final isStrict = privacyLevel == AnnualReportPrivacyLevel.strict;
    final title = isStrict ? report.titles.safe : report.titles.normal;
    final useTwoColBento = layout.isTwoColumnSpread;

    final leftCards = <Widget>[
      // 01 核心战绩
      _ReportCard(
        palette: palette,
        highlighted: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '01 / $year 核心战绩 · ${isStrict ? "安全版" : userName}',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: palette.accent,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              title.title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: palette.text1,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _PosterMiniKpi(
                    label: '总浏览',
                    value: '${report.overview.totalBrowsed} 本',
                    palette: palette,
                  ),
                ),
                Expanded(
                  child: _PosterMiniKpi(
                    label: '累计翻页',
                    value: '${report.overview.estimatedPagesRead} 页',
                    palette: palette,
                  ),
                ),
                Expanded(
                  child: _PosterMiniKpi(
                    label: '完读率',
                    value: '${(report.overview.completionRate * 100).round()}%',
                    palette: palette,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      // 02 迷你 12 月图
      MonthlyFirepowerChart(
        monthlyStats: report.monthlyStats,
        palette: palette,
        barHeight: 54,
      ),
      const SizedBox(height: 10),
      // 03 分类彩带
      _ReportCard(
        palette: palette,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '03 / 分类占比',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: palette.accent,
              ),
            ),
            const SizedBox(height: 8),
            CategoryRibbonBar(
              categories: report.categories,
              palette: palette,
              barHeight: 18,
              showLegend: true,
            ),
          ],
        ),
      ),
    ];

    final topCreators = report.topCreators.take(3).toList(growable: false);
    final topNote = report.collectionRecap.noteHighlights.firstOrNull;
    final rightCards = <Widget>[
      // 04 Top 3 画师带代表作封面
      _ReportCard(
        palette: palette,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '04 / 年度 Top 3 创作者',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: palette.accent,
              ),
            ),
            const SizedBox(height: 8),
            if (topCreators.isEmpty)
              Text('暂无创作者排行', style: TextStyle(fontSize: 12, color: palette.text3))
            else
              for (var i = 0; i < topCreators.length; i++) ...[
                Row(
                  children: [
                    if (!isStrict) ...[
                      EhReportCoverCard(
                        imageUrl: topCreators[i].representative?.imgUrl,
                        palette: palette,
                        privacyLevel: privacyLevel,
                        width: 40,
                        height: 54,
                        borderRadius: 7,
                        enableHoverTilt: false,
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _PrivacyText(
                            text: topCreators[i].name,
                            safeFallback: '常驻创作者 #${i + 1}',
                            privacyLevel: privacyLevel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: palette.text1,
                            ),
                          ),
                          Text(
                            '看过 ${topCreators[i].readCount} · ${formatPickReasonBadge(topCreators[i].representative)}',
                            style: TextStyle(fontSize: 10.5, color: palette.text2),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (i != topCreators.length - 1) const SizedBox(height: 8),
              ],
          ],
        ),
      ),
      const SizedBox(height: 10),
      // 05 XP 摘要
      _ReportCard(
        palette: palette,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isStrict ? '05 / 阅读口味摘要' : '05 / XP 关键词与身体很诚实',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: palette.accent,
              ),
            ),
            const SizedBox(height: 8),
            if (isStrict)
              Text(
                '社死防护模式下隐藏细分偏好标签，仅保留阅读结构统计。',
                style: TextStyle(fontSize: 12, color: palette.text2),
              )
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in report.topXpTags.take(8))
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: palette.accentSoft,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '#${t.translatedName} (${t.readCount})',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: palette.accent,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      // 06 收藏夹与备注
      _ReportCard(
        palette: palette,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '06 / 收藏与囤积',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: palette.accent,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              report.collectionRecap.hasCloudFavorites
                  ? '全年新增云端收藏 ${report.collectionRecap.cloudFavYearAddedCount} 本 · 本地下载 ${report.collectionRecap.downloadGalleryCount} 本'
                  : '历史已标星 ${report.collectionRecap.historyFavoritedCount} 本 · 本地收藏 ${report.collectionRecap.localFavTotalCount} 本 · 下载 ${report.collectionRecap.downloadGalleryCount} 本',
              style: TextStyle(fontSize: 12, color: palette.text1),
            ),
            if (topNote != null && !isStrict) ...[
              const SizedBox(height: 6),
              Text(
                '“${topNote.note}”',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontStyle: FontStyle.italic,
                  color: palette.text2,
                ),
              ),
            ],
          ],
        ),
      ),
    ];

    Widget bentoContent;
    if (useTwoColBento) {
      final leftFlex = math.max(1, (layout.leftPaneWidth * 10).round());
      final rightFlex = math.max(1, (layout.rightPaneWidth * 10).round());
      bentoContent = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: leftFlex,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: layout.isBookFolded ? 12 : 6,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: leftCards,
              ),
            ),
          ),
          SizedBox(width: layout.verticalHingeGap),
          Expanded(
            flex: rightFlex,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: layout.isBookFolded ? 12 : 6,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: rightCards,
              ),
            ),
          ),
        ],
      );
    } else {
      bentoContent = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [...leftCards, const SizedBox(height: 10), ...rightCards],
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        SingleChildScrollView(
          controller: scrollController,
          physics: const ClampingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            pad.left + (useTwoColBento ? (layout.isBookFolded ? 0 : 18) : 16),
            pad.top + 58,
            pad.right + (useTwoColBento ? (layout.isBookFolded ? 0 : 18) : 28),
            pad.bottom + 84,
          ),
          child: RepaintBoundary(
            key: summaryBoundaryKey,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: palette.bg,
                borderRadius: BorderRadius.circular(18),
              ),
              child: bentoContent,
            ),
          ),
        ),
        // 底部悬浮操作栏
        Positioned(
          left: pad.left + 16,
          right: pad.right + 16,
          bottom: pad.bottom + (layout.isHorizontalNav ? 34 : 12),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: palette.glass,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.glassBorder),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  if (onExportWide != null)
                    _SmallActionPill(
                      label: l10n?.annual_report_export_wide ?? '导出横屏全景图',
                      primary: useTwoColBento,
                      palette: palette,
                      onTap: onExportWide!,
                    ),
                  if (onExportLong != null)
                    _SmallActionPill(
                      label: l10n?.annual_report_export_long ?? '导出竖版长图',
                      primary: !useTwoColBento,
                      palette: palette,
                      onTap: onExportLong!,
                    ),
                  if (onShareSummary != null)
                    _SmallActionPill(
                      label: l10n?.annual_report_share ?? '分享图片',
                      primary: false,
                      palette: palette,
                      onTap: onShareSummary!,
                    ),
                  _SmallActionPill(
                    label: privacyLevel.shortLabel,
                    primary: false,
                    palette: palette,
                    onTap: onCyclePrivacy,
                  ),
                  _SmallActionPill(
                    label: l10n?.annual_report_replay ?? '回到封面重看',
                    primary: false,
                    palette: palette,
                    onTap: onReplay,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SmallActionPill extends StatelessWidget {
  const _SmallActionPill({
    required this.label,
    required this.primary,
    required this.palette,
    required this.onTap,
  });

  final String label;
  final bool primary;
  final AnnualReportPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: primary ? palette.accent : palette.bgElev,
          borderRadius: BorderRadius.circular(10),
          border: primary ? null : Border.all(color: palette.hairline),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: primary ? palette.btnInk : palette.text1,
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// 空数据引导页（当所选年份 0 条历史且无云收藏时展示）
// ============================================================================

class AnnualReportEmptyView extends StatelessWidget {
  const AnnualReportEmptyView({
    super.key,
    required this.year,
    required this.availableYears,
    required this.canSyncCloud,
    required this.palette,
    required this.layout,
    required this.onSelectYear,
    required this.onSyncCloud,
  });

  final int year;
  final List<int> availableYears;
  final bool canSyncCloud;
  final AnnualReportPalette palette;
  final AnnualReportLayoutSpec layout;
  final ValueChanged<int> onSelectYear;
  final VoidCallback onSyncCloud;

  @override
  Widget build(BuildContext context) {
    final otherYears = availableYears.where((y) => y != year).take(4).toList();
    final pad = layout.safePadding;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        pad.left + 24,
        pad.top + 72,
        pad.right + 24,
        pad.bottom + 24,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: _ReportCard(
            palette: palette,
            highlighted: true,
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  CupertinoIcons.book_circle,
                  size: 46,
                  color: palette.accent,
                ),
                const SizedBox(height: 12),
                Text(
                  L10n.maybeOf(context)?.annual_report_empty_title(year) ??
                      '$year 年还没有留下翻阅痕迹',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: palette.text1,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  canSyncCloud
                      ? '本机暂未找到 $year 年的浏览记录；你可以同步云端收藏夹补全这一年，或切换到其他有数据的年份。'
                      : '本机暂未找到 $year 年的浏览记录；你可以切换到其他年份，或登录后同步云端收藏夹。',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: palette.text2,
                    height: 1.5,
                  ),
                ),
                if (canSyncCloud) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: CupertinoButton(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      color: palette.accent,
                      borderRadius: BorderRadius.circular(12),
                      onPressed: onSyncCloud,
                      child: Text(
                        '同步 $year 年云端收藏 →',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: palette.btnInk,
                        ),
                      ),
                    ),
                  ),
                ],
                if (otherYears.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final y in otherYears)
                        GestureDetector(
                          onTap: () => onSelectYear(y),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: palette.bgCard,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: palette.hairline),
                            ),
                            child: Text(
                              '查看 $y 年',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: palette.text1,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
