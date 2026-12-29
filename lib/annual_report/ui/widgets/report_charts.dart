import 'dart:math' as math;
import 'dart:ui';

import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/widget/image/eh_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Colors;
import 'package:get/get.dart';

import '../../models/annual_report_models.dart';
import '../annual_report_theme.dart';

/// 安全的年度报告画廊封面组件：
/// - 在运行时复用项目 [EhNetworkImage]（自动携带 ExHentai cookies/代理/缓存）；
/// - 默认启用 [preserveFullCover] 双层暗房装帧：底层 `BoxFit.cover` + 高斯模糊氛围衬纸，
///   前景 `BoxFit.contain` 100% 完整居中展示封面，无论竖版、方图或横版 CG 均零裁切零黑边；
/// - 无图、加载失败或未注册 `EhSettingService`（纯单测）时优雅退化为高质感渐变艺术封面；
/// - 响应 [AnnualReportPrivacyLevel]：`soft` 自动高斯模糊，`strict` 自动隐藏。
class EhReportCoverCard extends StatefulWidget {
  const EhReportCoverCard({
    super.key,
    required this.imageUrl,
    required this.palette,
    required this.privacyLevel,
    this.badge,
    this.badgeHot = false,
    this.caption,
    this.motif = '',
    this.width,
    this.height,
    this.borderRadius = 11,
    this.enableHoverTilt = true,
    this.preserveFullCover = true,
    this.showOverlayScrim = true,
  });

  final String? imageUrl;
  final AnnualReportPalette palette;
  final AnnualReportPrivacyLevel privacyLevel;
  final String? badge;
  final bool badgeHot;
  final String? caption;
  final String motif;
  final double? width;
  final double? height;
  final double borderRadius;
  final bool enableHoverTilt;

  /// `true` 时使用「模糊氛围衬纸 + `BoxFit.contain` 完整居中封面」双层装帧，绝不裁切封面。
  final bool preserveFullCover;

  /// 是否在有底部标题文案时绘制暗调渐变遮罩；无 [caption] 时默认不压暗封面主体。
  final bool showOverlayScrim;

  @override
  State<EhReportCoverCard> createState() => _EhReportCoverCardState();
}

class _EhReportCoverCardState extends State<EhReportCoverCard> {
  Offset _hoverOffset = Offset.zero;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    if (widget.privacyLevel == AnnualReportPrivacyLevel.strict) {
      return const SizedBox.shrink();
    }

    final url = widget.imageUrl?.trim() ?? '';
    final softBlur = widget.privacyLevel == AnnualReportPrivacyLevel.soft;
    final radius = BorderRadius.circular(widget.borderRadius);

    Widget art = _buildArt(url);
    if (softBlur) {
      art = ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 11, sigmaY: 11),
        child: Transform.scale(scale: 1.08, child: art),
      );
    }

    Widget card = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: widget.width,
      height: widget.height,
      transformAlignment: Alignment.center,
      transform: _hovered && widget.enableHoverTilt
          ? (Matrix4.identity()
            ..setEntry(3, 2, 0.0018)
            ..rotateX(-_hoverOffset.dy * 0.16)
            ..rotateY(_hoverOffset.dx * 0.16)
            ..scaleByDouble(1.03, 1.03, 1.0, 1.0))
          : Matrix4.identity(),
      decoration: BoxDecoration(
        borderRadius: radius,
        color: widget.palette.bgRaised,
        border: Border.all(
          color: _hovered ? widget.palette.accent : widget.palette.glassBorder,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: widget.palette.isLight ? 0.16 : 0.42),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            art,
            if (widget.showOverlayScrim &&
                widget.caption != null &&
                widget.caption!.isNotEmpty)
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: <Color>[
                      Color(0xD808060C),
                      Color(0x2808060C),
                      Color(0x0008060C),
                    ],
                    stops: <double>[0.0, 0.45, 1.0],
                  ),
                ),
              ),
            if ((widget.badge != null && widget.badge!.isNotEmpty) ||
                (widget.caption != null && widget.caption!.isNotEmpty))
              Padding(
                padding: const EdgeInsets.all(7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (widget.badge != null && widget.badge!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: widget.badgeHot
                              ? widget.palette.accent.withValues(alpha: 0.90)
                              : const Color(0xBD0C0912),
                          borderRadius: BorderRadius.circular(6),
                          border: widget.badgeHot
                              ? null
                              : Border.all(
                                  color: Colors.white.withValues(alpha: 0.18),
                                ),
                        ),
                        child: Text(
                          widget.badge!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            height: 1.2,
                          ),
                        ),
                      )
                    else
                      const SizedBox.shrink(),
                    if (widget.caption != null && widget.caption!.isNotEmpty)
                      ImageFiltered(
                        imageFilter: softBlur
                            ? ImageFilter.blur(sigmaX: 5, sigmaY: 5)
                            : ImageFilter.blur(sigmaX: 0, sigmaY: 0),
                        child: Text(
                          widget.caption!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            height: 1.24,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            shadows: [
                              Shadow(
                                color: Color(0xC8000000),
                                blurRadius: 6,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );

    if (!widget.enableHoverTilt) {
      return card;
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _hoverOffset = Offset.zero;
      }),
      onHover: (event) {
        final box = context.findRenderObject() as RenderBox?;
        if (box == null || !box.hasSize || box.size.isEmpty) {
          return;
        }
        final local = box.globalToLocal(event.position);
        setState(() {
          _hoverOffset = Offset(
            ((local.dx / box.size.width) - 0.5) * 2,
            ((local.dy / box.size.height) - 0.5) * 2,
          );
        });
      },
      child: card,
    );
  }

  Widget _buildArt(String url) {
    final fallback = _ArtFallback(
      seed: url.isNotEmpty ? url : (widget.caption ?? widget.motif),
      motif: widget.motif,
      palette: widget.palette,
    );
    if (url.isEmpty || !Get.isRegistered<EhSettingService>()) {
      return fallback;
    }
    if (!widget.preserveFullCover) {
      return EhNetworkImage(
        imageUrl: url,
        fit: BoxFit.cover,
        placeholder: (_, _) => fallback,
        errorWidget: (_, _, _) => fallback,
      );
    }

    // 双层暗房装帧：底层模糊氛围衬纸铺满避免黑边 + 前景 BoxFit.contain 100% 完整展示封面
    return Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Transform.scale(
            scale: 1.12,
            child: EhNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              placeholder: (_, _) => fallback,
              errorWidget: (_, _, _) => fallback,
            ),
          ),
        ),
        ColoredBox(
          color: widget.palette.isLight
              ? const Color(0x4D171412)
              : const Color(0x780C0A0C),
        ),
        Center(
          child: EhNetworkImage(
            key: const ValueKey<String>('eh-report-cover-full-image'),
            imageUrl: url,
            fit: BoxFit.contain,
            placeholder: (_, _) => fallback,
            errorWidget: (_, _, _) => fallback,
          ),
        ),
      ],
    );
  }
}

class _ArtFallback extends StatelessWidget {
  const _ArtFallback({
    required this.seed,
    required this.motif,
    required this.palette,
  });

  final String seed;
  final String motif;
  final AnnualReportPalette palette;

  @override
  Widget build(BuildContext context) {
    final hash = seed.codeUnits.fold<int>(0, (acc, c) => (acc * 31 + c) & 0xFFFF);
    final presets = <List<Color>>[
      [palette.accent, const Color(0xFF3C1532), palette.amber],
      [const Color(0xFF5865F2), const Color(0xFF1B1D3A), palette.accent],
      [const Color(0xFF28887F), const Color(0xFF12212B), palette.amber],
      [palette.violet, const Color(0xFF221738), palette.accent],
    ];
    final colors = presets[hash % presets.length];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (motif.isNotEmpty)
            Positioned(
              right: 8,
              top: 8,
              child: Text(
                motif,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: Colors.white.withValues(alpha: 0.54),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 滚动数字展示文本。
class AnimatedCountText extends StatelessWidget {
  const AnimatedCountText({
    super.key,
    required this.value,
    required this.style,
    this.duration = const Duration(milliseconds: 760),
    this.suffix = '',
  });

  final int value;
  final TextStyle style;
  final Duration duration;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value.toDouble()),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (_, animatedVal, _) {
        return Text(
          '${_formatThousands(animatedVal.round())}$suffix',
          style: style.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        );
      },
    );
  }

  static String _formatThousands(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final pos = s.length - i;
      buf.write(s[i]);
      if (pos > 1 && pos % 3 == 1) {
        buf.write(',');
      }
    }
    return buf.toString();
  }
}

/// 24 小时精密深夜环形表盘（00:00–05:59 午夜扇区高亮 + 峰值点柔和脉冲光环 + 时刻标注）。
class MidnightRadarClock extends StatefulWidget {
  const MidnightRadarClock({
    super.key,
    required this.hourlyStats,
    required this.palette,
    this.size = 144,
  });

  final HourlyStats hourlyStats;
  final AnnualReportPalette palette;
  final double size;

  @override
  State<MidnightRadarClock> createState() => _MidnightRadarClockState();
}

class _MidnightRadarClockState extends State<MidnightRadarClock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _pulseController,
        builder: (_, _) {
          return CustomPaint(
            painter: _MidnightRadarPainter(
              hourCounts: widget.hourlyStats.hourCounts,
              peakHour: widget.hourlyStats.peakHour,
              pulsePhase: Curves.easeInOut.transform(_pulseController.value),
              palette: widget.palette,
            ),
          );
        },
      ),
    );
  }
}

class _MidnightRadarPainter extends CustomPainter {
  const _MidnightRadarPainter({
    required this.hourCounts,
    required this.peakHour,
    required this.pulsePhase,
    required this.palette,
  });

  final List<int> hourCounts;
  final int? peakHour;
  final double pulsePhase;
  final AnnualReportPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) * 0.40;
    final midRadius = radius * 0.72;
    final innerRadius = radius * 0.44;

    // 1) 00:00–05:59 午夜高能扇区高亮（顶部 12 点钟 -> 右侧 3 点钟）
    final midnightPath = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..arcTo(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        math.pi / 2,
        false,
      )
      ..lineTo(center.dx + innerRadius, center.dy)
      ..arcTo(
        Rect.fromCircle(center: center, radius: innerRadius),
        0,
        -math.pi / 2,
        false,
      )
      ..close();
    canvas.drawPath(
      midnightPath,
      Paint()..color = palette.accent.withValues(alpha: 0.14),
    );

    // 2) 精密表盘同心刻度圈（外圈虚线感 + 中圈细线 + 内圈）
    final ringPaint = Paint()
      ..color = palette.hairline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    final strongRingPaint = Paint()
      ..color = palette.glassBorder.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawCircle(center, midRadius, ringPaint);
    canvas.drawCircle(center, innerRadius, strongRingPaint);

    // 外圈 48 段微虚线刻痕
    const dashCount = 48;
    const step = (math.pi * 2) / dashCount;
    for (var i = 0; i < dashCount; i++) {
      final start = i * step;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        step * 0.52,
        false,
        strongRingPaint,
      );
    }

    // 3) 24 条小时射线（峰值小时暖赤金脉冲 + 午夜小时绯红高亮 + 白天克制灰墨）
    final maxCount = hourCounts.fold<int>(0, (prev, v) => math.max(prev, v));
    final safeMax = maxCount > 0 ? maxCount : 1;
    Offset? peakTip;

    for (var h = 0; h < 24 && h < hourCounts.length; h++) {
      final val = hourCounts[h];
      final angle = (h / 24) * math.pi * 2 - math.pi / 2;
      final isNight = h >= 0 && h <= 5;
      final isPeak = peakHour != null && h == peakHour && val > 0;
      final rayLen = innerRadius +
          (val > 0 ? math.max(0.12, val / safeMax) : 0.04) *
              (radius - innerRadius);
      final p0 = Offset(
        center.dx + math.cos(angle) * innerRadius,
        center.dy + math.sin(angle) * innerRadius,
      );
      final p1 = Offset(
        center.dx + math.cos(angle) * rayLen,
        center.dy + math.sin(angle) * rayLen,
      );
      if (isPeak) {
        peakTip = p1;
      }
      final rayColor = isPeak
          ? palette.amber
          : (isNight
              ? palette.accent.withValues(alpha: val > 0 ? 0.88 : 0.25)
              : palette.text3.withValues(alpha: val > 0 ? 0.45 : 0.16));
      canvas.drawLine(
        p0,
        p1,
        Paint()
          ..color = rayColor
          ..strokeWidth = isPeak ? 4.0 : (isNight ? 2.8 : 1.9)
          ..strokeCap = StrokeCap.round,
      );
    }

    // 4) 峰值点柔和脉冲光环
    if (peakTip != null) {
      canvas.drawCircle(
        peakTip,
        4.0 + pulsePhase * 4.5,
        Paint()
          ..color = palette.amber.withValues(alpha: 0.48 * (1 - pulsePhase * 0.65))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      canvas.drawCircle(peakTip, 2.8, Paint()..color = palette.amber);
    }

    // 5) 中心脉冲圈 + 实底圆徽章 + 巅峰小时读数
    final hubRadius = innerRadius * 0.72;
    canvas.drawCircle(
      center,
      hubRadius + 3.2,
      Paint()
        ..color = palette.accent.withValues(alpha: 0.28 + pulsePhase * 0.50)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.drawCircle(center, hubRadius, Paint()..color = palette.bg);
    canvas.drawCircle(
      center,
      hubRadius,
      Paint()
        ..color = palette.accent.withValues(alpha: 0.46)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    final label = peakHour != null
        ? '${peakHour.toString().padLeft(2, '0')}h'
        : '--';
    _drawCenteredText(
      canvas,
      label,
      center,
      TextStyle(
        color: palette.accent,
        fontSize: math.max(11.0, size.width * 0.088),
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );

    // 6) 00 / 06 / 12 / 18 时刻方位刻度
    final labelOffset = radius + math.max(10.0, size.width * 0.072);
    final tickStyle = TextStyle(
      color: palette.text3,
      fontSize: math.max(10.5, size.width * 0.072),
      fontWeight: FontWeight.w500,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    _drawCenteredText(
      canvas,
      '00',
      Offset(center.dx, center.dy - labelOffset),
      tickStyle,
    );
    _drawCenteredText(
      canvas,
      '06',
      Offset(center.dx + labelOffset, center.dy),
      tickStyle,
    );
    _drawCenteredText(
      canvas,
      '12',
      Offset(center.dx, center.dy + labelOffset),
      tickStyle,
    );
    _drawCenteredText(
      canvas,
      '18',
      Offset(center.dx - labelOffset, center.dy),
      tickStyle,
    );
  }

  void _drawCenteredText(
    Canvas canvas,
    String text,
    Offset center,
    TextStyle style,
  ) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _MidnightRadarPainter oldDelegate) {
    return oldDelegate.pulsePhase != pulsePhase ||
        oldDelegate.peakHour != peakHour ||
        oldDelegate.palette != palette ||
        oldDelegate.hourCounts != hourCounts;
  }
}

/// 12 个月交互式火力柱状图（点击任意月份切换读数）。
class MonthlyFirepowerChart extends StatefulWidget {
  const MonthlyFirepowerChart({
    super.key,
    required this.monthlyStats,
    required this.palette,
    this.barHeight = 76,
    this.useCloudIfBrowsedEmpty = true,
  });

  final MonthlyStats monthlyStats;
  final AnnualReportPalette palette;
  final double barHeight;
  final bool useCloudIfBrowsedEmpty;

  @override
  State<MonthlyFirepowerChart> createState() => _MonthlyFirepowerChartState();
}

class _MonthlyFirepowerChartState extends State<MonthlyFirepowerChart> {
  int? _selectedMonth;

  @override
  Widget build(BuildContext context) {
    final buckets = widget.monthlyStats.months;
    final hasUnified = buckets.any((b) => b.unifiedCount > 0);
    final hasCloudOnly =
        hasUnified && buckets.any((b) => b.cloudOnlyCount > 0);
    int valueOf(MonthlyBucket b) =>
        hasUnified || !widget.useCloudIfBrowsedEmpty
            ? b.unifiedCount
            : b.cloudFavCount;

    final maxVal =
        buckets.fold<int>(0, (prev, b) => math.max(prev, valueOf(b)));
    final activeMonth =
        _selectedMonth ?? widget.monthlyStats.mostActiveMonth ?? 1;
    final activeBucket = buckets.firstWhere(
      (b) => b.month == activeMonth,
      orElse: () => buckets.first,
    );
    final activeVal = valueOf(activeBucket);

    String buildReadout() {
      if (maxVal <= 0) {
        return '暂无月度记录';
      }
      final prefix = _selectedMonth != null
          ? '$activeMonth月'
          : '巅峰 · $activeMonth月';
      if (hasUnified &&
          activeBucket.browsedCount > 0 &&
          activeBucket.cloudOnlyCount > 0) {
        return '$prefix · $activeVal本 (${activeBucket.browsedCount}+${activeBucket.cloudOnlyCount}云)';
      }
      if (hasUnified &&
          activeBucket.browsedCount == 0 &&
          activeBucket.cloudOnlyCount > 0) {
        return '$prefix · ${activeBucket.cloudOnlyCount} 本（云端补齐）';
      }
      return '$prefix · $activeVal 本';
    }

    final readout = buildReadout();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: widget.palette.bgElev,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: widget.palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '12 个月火力曲线',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: widget.palette.text1,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  readout,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: (hasCloudOnly &&
                            activeBucket.browsedCount == 0 &&
                            activeBucket.cloudOnlyCount > 0)
                        ? widget.palette.amber
                        : widget.palette.accent,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: widget.barHeight + 20,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final bucket in buckets)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _selectedMonth = bucket.month),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          SizedBox(
                            height: widget.barHeight,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: TweenAnimationBuilder<double>(
                                tween: Tween<double>(
                                  begin: 0,
                                  end: maxVal > 0
                                      ? math.max(
                                          0.06,
                                          valueOf(bucket) / maxVal,
                                        )
                                      : 0.06,
                                ),
                                duration: Duration(
                                  milliseconds: 520 + bucket.month * 28,
                                ),
                                curve: Curves.easeOutCubic,
                                builder: (_, frac, _) {
                                  final isHighlighted =
                                      bucket.month == activeMonth && maxVal > 0;
                                  final barH =
                                      math.max(4.0, widget.barHeight * frac);
                                  final localColor = isHighlighted
                                      ? widget.palette.chartLocal
                                      : widget.palette.chartLocalDim;
                                  final cloudColor = isHighlighted
                                      ? widget.palette.chartCloud
                                      : widget.palette.chartCloudDim;

                                  Widget barBody;
                                  if (hasCloudOnly &&
                                      bucket.cloudOnlyCount > 0 &&
                                      bucket.browsedCount > 0) {
                                    barBody = Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          flex: bucket.cloudOnlyCount,
                                          child: ColoredBox(color: cloudColor),
                                        ),
                                        Expanded(
                                          flex: bucket.browsedCount,
                                          child: ColoredBox(color: localColor),
                                        ),
                                      ],
                                    );
                                  } else if (hasCloudOnly &&
                                      bucket.cloudOnlyCount > 0) {
                                    barBody = ColoredBox(color: cloudColor);
                                  } else {
                                    barBody = ColoredBox(color: localColor);
                                  }

                                  return ClipRRect(
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(5),
                                      bottom: Radius.circular(2),
                                    ),
                                    child: SizedBox(
                                      width: 12,
                                      height: barH,
                                      child: barBody,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${bucket.month}',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: bucket.month == activeMonth
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                              color: bucket.month == activeMonth
                                  ? widget.palette.text1
                                  : widget.palette.text3,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (hasCloudOnly) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _MiniLegendDot(
                  color: widget.palette.chartLocal,
                  label: '本机浏览',
                  textColor: widget.palette.text3,
                ),
                const SizedBox(width: 12),
                _MiniLegendDot(
                  color: widget.palette.chartCloud,
                  label: '云端补齐',
                  textColor: widget.palette.text3,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniLegendDot extends StatelessWidget {
  const _MiniLegendDot({
    required this.color,
    required this.label,
    required this.textColor,
  });

  final Color color;
  final String label;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 10, color: textColor),
        ),
      ],
    );
  }
}

/// 分类比例动画彩带条（含可选 2×2 图例）。
class CategoryRibbonBar extends StatelessWidget {
  const CategoryRibbonBar({
    super.key,
    required this.categories,
    required this.palette,
    this.barHeight = 28,
    this.showLegend = true,
  });

  final List<CategoryStat> categories;
  final AnnualReportPalette palette;
  final double barHeight;
  final bool showLegend;

  @override
  Widget build(BuildContext context) {
    final top = _compactCategories(categories);
    if (top.isEmpty) {
      return Container(
        height: barHeight,
        decoration: BoxDecoration(
          color: palette.hairline,
          borderRadius: BorderRadius.circular(10),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(barHeight >= 24 ? 10 : 6),
          child: SizedBox(
            height: barHeight,
            child: Row(
              children: [
                for (var i = 0; i < top.length; i++) ...[
                  Expanded(
                    flex: math.max(1, (top[i].ratio * 1000).round()),
                    child: Container(
                      color: palette.categoryColor(top[i].name),
                    ),
                  ),
                  if (i != top.length - 1) const SizedBox(width: 2.5),
                ],
              ],
            ),
          ),
        ),
        if (showLegend) ...[
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 3.7,
            children: [
              for (final item in top)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: palette.bgElev,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: palette.hairline),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                color: palette.categoryColor(item.name),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: palette.text1,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${(item.ratio * 100).round()}%',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: palette.text2,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  static List<({String name, double ratio})> _compactCategories(
    List<CategoryStat> items,
  ) {
    final hasRead = items.any((e) => e.readCount > 0);
    double ratioOf(CategoryStat c) => hasRead ? c.readRatio : c.favRatio;
    final filtered = items.where((c) => ratioOf(c) > 0).toList();
    if (filtered.isEmpty) {
      return const [];
    }
    if (filtered.length <= 4) {
      return filtered
          .map((c) => (name: c.category, ratio: ratioOf(c)))
          .toList(growable: false);
    }
    final head = filtered.take(3).map((c) => (name: c.category, ratio: ratioOf(c)));
    final restRatio =
        filtered.skip(3).fold<double>(0, (sum, c) => sum + ratioOf(c));
    return [
      ...head,
      (name: '其他分类', ratio: restRatio),
    ];
  }
}
