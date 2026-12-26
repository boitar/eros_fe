import 'dart:math' as math;

import 'package:eros_fe/adaptive/adaptive_environment.dart';
import 'package:flutter/widgets.dart';

/// 年度报告多形态设备布局分类。
enum AnnualReportFormFactor {
  /// 手机竖屏单栏。
  compact,

  /// iPhone Duo 外屏：宽矮紧凑 + 非对称侧边系统竖栏安全区。
  duoOuter,

  /// 平板横屏 / 桌面宽屏 / Duo 内屏平展：双栏杂志跨页 + 横向翻页。
  split,

  /// Duo 书本半折：中轴竖向折痕精确分栏，零元素跨折痕 + 横向翻页。
  bookFolded,

  /// Duo 桌面半折：水平折痕上下分栏，上屏纯展示 / 下屏交互操控 + 竖向翻页。
  tabletop,
}

/// 弹射世界等待台的响应式布局模式。
enum PinballLayoutMode {
  /// 手机 / Duo 外屏：全屏竖向机台 + 上下悬浮 HUD。
  vertical,

  /// 平板横屏 / Duo 平展 / Duo 书本半折：左栏同步战报与实时掉落流、右栏独立比例机台。
  split,

  /// Duo 桌面半折：上屏纯展示机台，下屏街机左右双拍板控制台。
  tabletop,
}

/// 纯数据响应式布局规范，由 [AdaptiveEnvironmentSnapshot] 与 [BoxConstraints] 确定性算出。
@immutable
class AnnualReportLayoutSpec {
  const AnnualReportLayoutSpec({
    required this.formFactor,
    required this.pinballLayoutMode,
    required this.isHorizontalNav,
    required this.viewportSize,
    required this.safePadding,
    required this.contentSize,
    required this.hasDuoVerticalBar,
    required this.systemBarEdge,
    required this.leftPaneWidth,
    required this.rightPaneWidth,
    required this.verticalHingeGap,
    required this.topPaneHeight,
    required this.bottomPaneHeight,
    required this.horizontalHingeGap,
    required this.isCompactHeight,
    required this.activeOcclusionRegions,
  });

  /// 从 [BuildContext] 实时计算布局规范。
  factory AnnualReportLayoutSpec.fromContext(
    BuildContext context,
    BoxConstraints constraints,
  ) {
    final env = AdaptiveEnvironment.of(context);
    final size = constraints.biggest.isFinite && !constraints.biggest.isEmpty
        ? constraints.biggest
        : env.size;
    return AnnualReportLayoutSpec.resolve(env, size);
  }

  /// 纯函数推导逻辑，便于单元测试覆盖全部 5 种姿态、Duo 侧栏与内屏摄像头遮挡。
  factory AnnualReportLayoutSpec.resolve(
    AdaptiveEnvironmentSnapshot env,
    Size viewportSize,
  ) {
    final width = viewportSize.width > 0 ? viewportSize.width : env.size.width;
    final height =
        viewportSize.height > 0 ? viewportSize.height : env.size.height;
    final resolvedSize = Size(width, height);

    final effectiveEnv = env.isCompatibleWith(resolvedSize)
        ? env
        : env.copyWithGeometry(size: resolvedSize);

    // 保留原始非对称四边安全区，并额外避让靠近边缘且尚未被垂直边覆盖的活跃遮挡区（例如内屏摄像头）。
    // 关键：角落遮挡区（如 iPhone Duo 外屏右上角位于安全竖栏内的状态区）不得重复推高另一侧安全区。
    var leftInset = effectiveEnv.safeArea.left;
    var topInset = effectiveEnv.safeArea.top;
    var rightInset = effectiveEnv.safeArea.right;
    var bottomInset = effectiveEnv.safeArea.bottom;

    final occlusions = effectiveEnv.activeOcclusionRegions;
    for (final region in occlusions) {
      final f = region.frame;
      final insideHorizContent =
          f.right > leftInset && f.left < width - rightInset;
      if (insideHorizContent) {
        if (f.top <= 48 && f.bottom < height * 0.28 && f.bottom > topInset) {
          topInset = math.max(topInset, f.bottom + 6);
        } else if (f.bottom >= height - 48 &&
            f.top > height * 0.72 &&
            f.top < height - bottomInset) {
          bottomInset = math.max(bottomInset, (height - f.top) + 6);
        }
      }

      final insideVertContent =
          f.bottom > topInset && f.top < height - bottomInset;
      if (insideVertContent) {
        if (f.left <= 36 && f.right < width * 0.22 && f.right > leftInset) {
          leftInset = math.max(leftInset, f.right + 6);
        } else if (f.right >= width - 36 &&
            f.left > width * 0.78 &&
            f.left < width - rightInset) {
          rightInset = math.max(rightInset, (width - f.left) + 6);
        }
      }
    }

    final safePadding = EdgeInsets.fromLTRB(
      leftInset.clamp(0.0, width * 0.35),
      topInset.clamp(0.0, height * 0.35),
      rightInset.clamp(0.0, width * 0.35),
      bottomInset.clamp(0.0, height * 0.35),
    );
    final usableWidth = math.max(0.0, width - safePadding.horizontal);
    final usableHeight = math.max(0.0, height - safePadding.vertical);
    final contentSize = Size(usableWidth, usableHeight);

    final panes = effectiveEnv.paneRects;
    final AnnualReportFormFactor formFactor;

    if (effectiveEnv.isTabletop && panes.length >= 2) {
      formFactor = AnnualReportFormFactor.tabletop;
    } else if (effectiveEnv.isBookFolded && panes.length >= 2) {
      formFactor = AnnualReportFormFactor.bookFolded;
    } else if (effectiveEnv.hasDuoVerticalBar && effectiveEnv.isCompact) {
      formFactor = AnnualReportFormFactor.duoOuter;
    } else if (effectiveEnv.isSplit ||
        (usableWidth >= AdaptiveEnvironmentSnapshot.splitWidth &&
            usableWidth > usableHeight * 1.02)) {
      formFactor = AnnualReportFormFactor.split;
    } else {
      formFactor = AnnualReportFormFactor.compact;
    }

    final isHorizontalNav = formFactor == AnnualReportFormFactor.split ||
        formFactor == AnnualReportFormFactor.bookFolded;

    final pinballLayoutMode = switch (formFactor) {
      AnnualReportFormFactor.tabletop => PinballLayoutMode.tabletop,
      AnnualReportFormFactor.split ||
      AnnualReportFormFactor.bookFolded =>
        PinballLayoutMode.split,
      AnnualReportFormFactor.compact ||
      AnnualReportFormFactor.duoOuter =>
        PinballLayoutMode.vertical,
    };

    // 精确计算左右分栏（Book 模式下严格按 paneRects 绝对坐标减去左侧安全区，零像素跨折痕）。
    double leftPaneWidth = usableWidth;
    double rightPaneWidth = 0;
    double verticalHingeGap = 0;

    if (formFactor == AnnualReportFormFactor.bookFolded && panes.length >= 2) {
      final p0 = panes[0];
      final p1 = panes[1];
      verticalHingeGap = (p1.left - p0.right).clamp(0.0, usableWidth);
      final maxLeft = math.max(0.0, usableWidth - verticalHingeGap);
      leftPaneWidth = (p0.right - safePadding.left).clamp(0.0, maxLeft);
      rightPaneWidth =
          math.max(0.0, usableWidth - leftPaneWidth - verticalHingeGap);
    } else if (formFactor == AnnualReportFormFactor.split) {
      verticalHingeGap = usableWidth >= 920 ? 32.0 : 24.0;
      final totalAvailable = math.max(0.0, usableWidth - verticalHingeGap);
      leftPaneWidth = totalAvailable * 0.51;
      rightPaneWidth = math.max(0.0, totalAvailable - leftPaneWidth);
    }

    // 精确计算上下分栏（Tabletop 模式下严格按 paneRects 绝对坐标减去顶部安全区，零像素跨折痕）。
    double topPaneHeight = usableHeight;
    double bottomPaneHeight = 0;
    double horizontalHingeGap = 0;

    if (formFactor == AnnualReportFormFactor.tabletop && panes.length >= 2) {
      final topPane = panes[0];
      final bottomPane = panes[1];
      horizontalHingeGap = (bottomPane.top - topPane.bottom).clamp(0.0, usableHeight);
      final maxTop = math.max(0.0, usableHeight - horizontalHingeGap);
      topPaneHeight = (topPane.bottom - safePadding.top).clamp(0.0, maxTop);
      bottomPaneHeight =
          math.max(0.0, usableHeight - topPaneHeight - horizontalHingeGap);
    }

    final isCompactHeight = formFactor == AnnualReportFormFactor.duoOuter ||
        usableHeight < 610 ||
        (formFactor == AnnualReportFormFactor.tabletop && topPaneHeight < 320);

    return AnnualReportLayoutSpec(
      formFactor: formFactor,
      pinballLayoutMode: pinballLayoutMode,
      isHorizontalNav: isHorizontalNav,
      viewportSize: resolvedSize,
      safePadding: safePadding,
      contentSize: contentSize,
      hasDuoVerticalBar: effectiveEnv.hasDuoVerticalBar,
      systemBarEdge: effectiveEnv.systemBarEdge,
      leftPaneWidth: leftPaneWidth,
      rightPaneWidth: rightPaneWidth,
      verticalHingeGap: verticalHingeGap,
      topPaneHeight: topPaneHeight,
      bottomPaneHeight: bottomPaneHeight,
      horizontalHingeGap: horizontalHingeGap,
      isCompactHeight: isCompactHeight,
      activeOcclusionRegions: occlusions,
    );
  }

  final AnnualReportFormFactor formFactor;
  final PinballLayoutMode pinballLayoutMode;

  /// `split` / `bookFolded` 为横向滑页 + 底部居中章节条；
  /// `compact` / `duoOuter` / `tabletop` 为竖向滑页 + 右侧安全区内竖向章节条。
  final bool isHorizontalNav;

  final Size viewportSize;

  /// 严格保留非对称四边安全区（包含 Duo 侧边竖栏与活跃遮挡区边缘退让），绝不镜像写死对称 padding。
  final EdgeInsets safePadding;

  /// 扣除 [safePadding] 后的可用内容尺寸。
  final Size contentSize;

  final bool hasDuoVerticalBar;
  final String? systemBarEdge;

  /// 仅在 `split` / `bookFolded` 下有意义：左右栏精确宽度与中轴折痕间距。
  final double leftPaneWidth;
  final double rightPaneWidth;
  final double verticalHingeGap;

  /// 仅在 `tabletop` 下有意义：上下栏精确高度与水平折痕间距。
  final double topPaneHeight;
  final double bottomPaneHeight;
  final double horizontalHingeGap;

  /// 较矮视口（如 Duo 外屏或短屏）下自动收紧字号与封面高度防止溢出。
  final bool isCompactHeight;

  final List<AdaptiveRegion> activeOcclusionRegions;

  bool get isTwoColumnSpread =>
      formFactor == AnnualReportFormFactor.split ||
      formFactor == AnnualReportFormFactor.bookFolded;

  bool get isTabletop => formFactor == AnnualReportFormFactor.tabletop;

  bool get isBookFolded => formFactor == AnnualReportFormFactor.bookFolded;

  bool get isDuoOuter => formFactor == AnnualReportFormFactor.duoOuter;
}
