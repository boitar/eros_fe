import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/utils/gallery_image_export.dart';
import 'package:eros_fe/utils/share_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/annual_report_models.dart';
import 'annual_report_theme.dart';
import 'widgets/report_charts.dart';
import 'widgets/report_slides.dart';

/// 年度报告支持导出的三种高清 PNG 形态。
enum AnnualReportExportKind {
  /// 精简鉴定卡（对应 Slide 8，逻辑宽 420）。
  certificate,

  /// 横屏全景总结图（固定双栏 Bento 排版，逻辑宽 1040，手机竖屏亦可稳定导出）。
  widePanorama,

  /// 竖版高清长图（固定单列完整长卷，逻辑宽 430，01–06 自然撑开不截断）。
  verticalLongSheet,
}

/// 单次导出或分享的结果摘要。
@immutable
class AnnualReportExportResult {
  const AnnualReportExportResult({
    required this.kind,
    required this.success,
    required this.bytesLength,
    this.filePath,
    this.permissionDenied = false,
    this.shared = false,
    this.message,
  });

  final AnnualReportExportKind kind;
  final bool success;
  final int bytesLength;
  final String? filePath;
  final bool permissionDenied;
  final bool shared;
  final String? message;
}

typedef ExportSaveAdapter = Future<AnnualReportExportResult> Function(
  Uint8List pngBytes,
  String fileName,
  AnnualReportExportKind kind,
);

typedef ExportShareAdapter = Future<bool> Function(
  Uint8List pngBytes,
  String fileName,
  BuildContext? context,
);

/// 跨平台高清 PNG 导出与分享引擎：
/// - 使用独立 Overlay `RepaintBoundary` 离屏渲染，严格遵守主题与 3 档隐私保护；
/// - 针对超长图动态限幅 `pixelRatio`，防止纹理过大引发 OOM；
/// - 移动端复用 [PhotoLibraryWriter] 写相册，桌面端写入下载/文档目录；
/// - 分享复用 [ShareService.shareFiles] 并传入 `context` 保证 iPad popover 锚点有效。
class AnnualReportPosterExporter {
  AnnualReportPosterExporter({
    this.saveAdapter,
    this.shareAdapter,
    this.desktopDirectoryProvider,
    this.tempDirectoryProvider,
    this.platformOverride,
    this.waitForPaintedFrame,
    this.runRasterCapture,
  });

  final ExportSaveAdapter? saveAdapter;
  final ExportShareAdapter? shareAdapter;
  final Future<Directory?> Function()? desktopDirectoryProvider;
  final Future<Directory> Function()? tempDirectoryProvider;
  final TargetPlatform? platformOverride;

  /// 测试中可注入 `() => tester.pump()` 推进离屏 Overlay 绘制帧；生产默认等待真实帧完成。
  final Future<void> Function()? waitForPaintedFrame;

  /// 测试中可注入 `tester.runAsync` 以在真实异步区完成 Skia 光栅编码；生产直接执行。
  final Future<Uint8List> Function(Future<Uint8List> Function() capture)?
      runRasterCapture;

  TargetPlatform get _platform => platformOverride ?? defaultTargetPlatform;

  bool get _isMobile =>
      _platform == TargetPlatform.iOS || _platform == TargetPlatform.android;

  /// 根据导出形态和实测逻辑尺寸计算安全高清缩放倍数，避免超长图纹理 OOM。
  static double computeSafePixelRatio({
    required AnnualReportExportKind kind,
    required double logicalWidth,
    required double logicalHeight,
    double? requestedPixelRatio,
  }) {
    final defaultRatio = switch (kind) {
      AnnualReportExportKind.certificate => 2.5,
      AnnualReportExportKind.widePanorama => 2.25,
      AnnualReportExportKind.verticalLongSheet => 2.4,
    };
    var ratio = (requestedPixelRatio ?? defaultRatio).clamp(1.0, 3.0);

    // 限制单边最大像素 <= 4096，且总像素面积 <= 12M 像素，兼顾清晰度与内存安全。
    const maxEdgePx = 4096.0;
    const maxPixels = 12000000.0;
    if (logicalWidth > 0 && logicalHeight > 0) {
      final byW = maxEdgePx / logicalWidth;
      final byH = maxEdgePx / logicalHeight;
      final byArea = math.sqrt(maxPixels / (logicalWidth * logicalHeight));
      ratio = math.min(ratio, math.min(math.min(byW, byH), byArea));
    }
    if (kind == AnnualReportExportKind.verticalLongSheet && logicalHeight > 1600) {
      ratio = math.min(ratio, 2.0);
    }
    return ratio.clamp(1.0, 3.0);
  }

  /// 生成可读且无特殊字符的 PNG 文件名。
  static String buildFileName({
    required int year,
    required AnnualReportExportKind kind,
    required AnnualReportPrivacyLevel privacyLevel,
    DateTime? timestamp,
  }) {
    final kindSlug = switch (kind) {
      AnnualReportExportKind.certificate => 'card',
      AnnualReportExportKind.widePanorama => 'wide',
      AnnualReportExportKind.verticalLongSheet => 'long',
    };
    final privacySlug = privacyLevel == AnnualReportPrivacyLevel.strict
        ? '_safe'
        : (privacyLevel == AnnualReportPrivacyLevel.soft ? '_blur' : '');
    final ts = (timestamp ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
    return 'fehviewer_annual_${year}_$kindSlug${privacySlug}_$ts.png';
  }

  /// 构造供离屏导出与测试断言复用的静态无动画导出画布。
  static Widget buildExportWidget({
    required AnnualReportData report,
    required int year,
    required String userName,
    required AnnualReportPalette palette,
    required AnnualReportPrivacyLevel privacyLevel,
    required AnnualReportExportKind kind,
  }) {
    return AnnualReportExportCanvas(
      report: report,
      year: year,
      userName: userName,
      palette: palette,
      privacyLevel: privacyLevel,
      kind: kind,
    );
  }

  /// 通过 Overlay 离屏 `RepaintBoundary` 渲染三种形态的高清 PNG 字节。
  Future<Uint8List> renderPngBytes({
    required BuildContext context,
    required AnnualReportData report,
    required int year,
    required String userName,
    required AnnualReportPalette palette,
    required AnnualReportPrivacyLevel privacyLevel,
    required AnnualReportExportKind kind,
    double? pixelRatio,
  }) async {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) {
      throw StateError('No Overlay found in context for offscreen PNG export.');
    }

    final boundaryKey = GlobalKey();
    final logicalWidth = switch (kind) {
      AnnualReportExportKind.certificate => 420.0,
      AnnualReportExportKind.widePanorama => 1040.0,
      AnnualReportExportKind.verticalLongSheet => 430.0,
    };

    final entry = OverlayEntry(
      builder: (_) => Positioned(
        left: 0,
        top: 0,
        child: IgnorePointer(
          child: Opacity(
            // 父层微透明度保证肉眼不可见但强制参与完整 layout/paint；
            // 子层 RepaintBoundary 内部仍按 100% 不透明原色光栅化导出。
            opacity: 0.01,
            child: UnconstrainedBox(
              alignment: Alignment.topLeft,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: DefaultTextStyle(
                  style: TextStyle(
                    color: palette.text1,
                    fontSize: 14,
                    decoration: TextDecoration.none,
                  ),
                  child: RepaintBoundary(
                    key: boundaryKey,
                    child: SizedBox(
                      width: logicalWidth,
                      child: buildExportWidget(
                        report: report,
                        year: year,
                        userName: userName,
                        palette: palette,
                        privacyLevel: privacyLevel,
                        kind: kind,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    overlay.insert(entry);
    try {
      if (waitForPaintedFrame != null) {
        await waitForPaintedFrame!();
      } else {
        final painted = Completer<void>();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!painted.isCompleted) {
            painted.complete();
          }
        });
        WidgetsBinding.instance.ensureVisualUpdate();
        await painted.future;
      }

      final renderObject = boundaryKey.currentContext?.findRenderObject();
      if (renderObject is! RenderRepaintBoundary) {
        throw StateError('Export RepaintBoundary failed to mount.');
      }
      final size = renderObject.size;
      final safeRatio = computeSafePixelRatio(
        kind: kind,
        logicalWidth: size.width > 0 ? size.width : logicalWidth,
        logicalHeight: size.height > 0 ? size.height : 600,
        requestedPixelRatio: pixelRatio,
      );

      Future<Uint8List> encodePng() async {
        final ui.Image image = await renderObject.toImage(pixelRatio: safeRatio);
        try {
          final ByteData? byteData =
              await image.toByteData(format: ui.ImageByteFormat.png);
          if (byteData == null) {
            throw StateError('Failed to encode rendered image as PNG.');
          }
          return byteData.buffer.asUint8List();
        } finally {
          image.dispose();
        }
      }

      return runRasterCapture != null
          ? await runRasterCapture!(encodePng)
          : await encodePng();
    } finally {
      entry.remove();
    }
  }

  /// 渲染并保存 PNG 到系统相册（移动端）或下载/文档目录（桌面端）。
  Future<AnnualReportExportResult> exportAndSave({
    required BuildContext context,
    required AnnualReportData report,
    required int year,
    required String userName,
    required AnnualReportPalette palette,
    required AnnualReportPrivacyLevel privacyLevel,
    required AnnualReportExportKind kind,
    double? pixelRatio,
  }) async {
    final l10n = L10n.maybeOf(context);
    final pngBytes = await renderPngBytes(
      context: context,
      report: report,
      year: year,
      userName: userName,
      palette: palette,
      privacyLevel: privacyLevel,
      kind: kind,
      pixelRatio: pixelRatio,
    );
    return savePngBytes(
      pngBytes,
      year: year,
      kind: kind,
      privacyLevel: privacyLevel,
      l10n: l10n,
    );
  }

  /// 将已渲染的 PNG 字节写入相册（移动端）或下载/文档目录（桌面端）。
  Future<AnnualReportExportResult> savePngBytes(
    Uint8List pngBytes, {
    required int year,
    required AnnualReportExportKind kind,
    required AnnualReportPrivacyLevel privacyLevel,
    L10n? l10n,
  }) async {
    final fileName = buildFileName(
      year: year,
      kind: kind,
      privacyLevel: privacyLevel,
    );
    if (saveAdapter != null) {
      return saveAdapter!(pngBytes, fileName, kind);
    }
    return _defaultSave(pngBytes, fileName, kind, l10n);
  }

  /// 渲染并调起系统分享（iPad 自动使用 `context` 作为 popover 锚点）。
  Future<AnnualReportExportResult> exportAndShare({
    required BuildContext context,
    required AnnualReportData report,
    required int year,
    required String userName,
    required AnnualReportPalette palette,
    required AnnualReportPrivacyLevel privacyLevel,
    required AnnualReportExportKind kind,
    double? pixelRatio,
  }) async {
    final pngBytes = await renderPngBytes(
      context: context,
      report: report,
      year: year,
      userName: userName,
      palette: palette,
      privacyLevel: privacyLevel,
      kind: kind,
      pixelRatio: pixelRatio,
    );
    final fileName = buildFileName(
      year: year,
      kind: kind,
      privacyLevel: privacyLevel,
    );

    if (shareAdapter != null) {
      final ok = await shareAdapter!(
        pngBytes,
        fileName,
        context.mounted ? context : null,
      );
      return AnnualReportExportResult(
        kind: kind,
        success: ok,
        shared: ok,
        bytesLength: pngBytes.length,
      );
    }

    final ok = await _defaultShare(
      pngBytes,
      fileName,
      context.mounted ? context : null,
    );
    return AnnualReportExportResult(
      kind: kind,
      success: ok,
      shared: ok,
      bytesLength: pngBytes.length,
    );
  }

  Future<AnnualReportExportResult> _defaultSave(
    Uint8List pngBytes,
    String fileName,
    AnnualReportExportKind kind,
    L10n? l10n,
  ) async {
    if (_isMobile) {
      final tempDir = await (tempDirectoryProvider?.call() ??
          getTemporaryDirectory());
      final stagingDir = await tempDir.createTemp('annual_report_export_');
      final tempFile = File(p.join(stagingDir.path, fileName));
      try {
        await tempFile.writeAsBytes(pngBytes, flush: true);
        await PhotoLibraryWriter.write(tempFile, fileName);
        return AnnualReportExportResult(
          kind: kind,
          success: true,
          bytesLength: pngBytes.length,
          message: l10n?.annual_report_export_saved_gallery ?? '已保存到相册',
        );
      } on ImageExportException catch (e) {
        final isPerm = e.failure == ImageExportFailure.permission;
        return AnnualReportExportResult(
          kind: kind,
          success: false,
          bytesLength: pngBytes.length,
          permissionDenied: isPerm,
          message: isPerm
              ? (l10n?.annual_report_export_permission_denied ??
                  '缺少相册写入权限，请在系统设置中授权')
              : (l10n?.annual_report_export_failed ?? '导出图片失败，请稍后重试'),
        );
      } finally {
        try {
          await stagingDir.delete(recursive: true);
        } catch (_) {}
      }
    }

    // 桌面端（macOS / Windows / Linux）：写入下载目录，回退至文档导出目录。
    Directory? targetDir;
    try {
      targetDir = await (desktopDirectoryProvider?.call() ??
          getDownloadsDirectory());
    } catch (_) {
      targetDir = null;
    }
    targetDir ??= Directory(
      p.join(
        (await getApplicationDocumentsDirectory()).path,
        'annual_reports',
      ),
    );
    await targetDir.create(recursive: true);
    final outFile = File(p.join(targetDir.path, fileName));
    await outFile.writeAsBytes(pngBytes, flush: true);

    return AnnualReportExportResult(
      kind: kind,
      success: true,
      bytesLength: pngBytes.length,
      filePath: outFile.path,
      message: l10n?.annual_report_export_saved_path(outFile.path) ??
          '已保存到：${outFile.path}',
    );
  }

  Future<bool> _defaultShare(
    Uint8List pngBytes,
    String fileName,
    BuildContext? context,
  ) async {
    final origin = ShareService.positionOrigin(context);
    final tempDir =
        await (tempDirectoryProvider?.call() ?? getTemporaryDirectory());
    final outDir = Directory(p.join(tempDir.path, 'annual_report_share'));
    await outDir.create(recursive: true);
    final outFile = File(p.join(outDir.path, fileName));
    await outFile.writeAsBytes(pngBytes, flush: true);

    final result = await ShareService.shareFiles(
      <XFile>[
        XFile(outFile.path, mimeType: 'image/png', name: fileName),
      ],
      sharePositionOrigin: origin,
      subject: fileName,
    );
    return result != null && result.status != ShareResultStatus.unavailable;
  }
}

/// 静态高清导出画布（零动画、确定性尺寸，支持 3 种形态与 3 档隐私保护）。
class AnnualReportExportCanvas extends StatelessWidget {
  const AnnualReportExportCanvas({
    super.key,
    required this.report,
    required this.year,
    required this.userName,
    required this.palette,
    required this.privacyLevel,
    required this.kind,
  });

  final AnnualReportData report;
  final int year;
  final String userName;
  final AnnualReportPalette palette;
  final AnnualReportPrivacyLevel privacyLevel;
  final AnnualReportExportKind kind;

  @override
  Widget build(BuildContext context) {
    if (kind == AnnualReportExportKind.certificate) {
      return _buildCertificateCanvas();
    }
    final isWide = kind == AnnualReportExportKind.widePanorama;
    return _buildSummaryCanvas(isWide: isWide);
  }

  Widget _buildCertificateCanvas() {
    final isStrict = privacyLevel == AnnualReportPrivacyLevel.strict;
    final title = isStrict ? report.titles.safe : report.titles.normal;
    final covers = report.topCreators
        .map((c) => c.representative)
        .whereType<GalleryHighlight>()
        .take(3)
        .toList(growable: false);
    final xpTags = report.topXpTags.take(5).toList(growable: false);
    final favCount = report.collectionRecap.hasCloudFavorites
        ? report.collectionRecap.cloudFavYearAddedCount
        : report.collectionRecap.historyFavoritedCount;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: palette.bg,
        gradient: RadialGradient(
          center: const Alignment(-0.7, -0.8),
          radius: 1.4,
          colors: <Color>[palette.orbA.withValues(alpha: 0.32), palette.bg],
        ),
      ),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: palette.posterBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: palette.posterBorder, width: 1.4),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'EX-LIBRIS · $year 鉴定书',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                      color: palette.amber,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    isStrict ? 'PRIVACY SAFE' : userName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: TextStyle(fontSize: 11.5, color: palette.text3),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              title.title,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: palette.text1,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              title.subtitle,
              style: TextStyle(
                fontSize: 12,
                color: palette.text2,
                height: 1.45,
              ),
            ),
            if (!isStrict && covers.isNotEmpty) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  for (var i = 0; i < covers.length; i++) ...[
                    Expanded(
                      child: AspectRatio(
                        key: ValueKey<String>('export-triptych-cover-$i'),
                        aspectRatio: 0.72,
                        child: EhReportCoverCard(
                          imageUrl: covers[i].imgUrl,
                          palette: palette,
                          privacyLevel: privacyLevel,
                          borderRadius: 10,
                          badge: 'NO.${i + 1}',
                          badgeHot: i == 0,
                          enableHoverTilt: false,
                          preserveFullCover: true,
                          showOverlayScrim: false,
                        ),
                      ),
                    ),
                    if (i != covers.length - 1) const SizedBox(width: 8),
                  ],
                ],
              ),
            ],
            if (!isStrict && xpTags.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in xpTags)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: palette.accentSoft,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '#${t.translatedName}',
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
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _ExportKpiCell(
                    label: '总翻阅',
                    value: '${report.overview.totalBrowsed}',
                    palette: palette,
                  ),
                ),
                Expanded(
                  child: _ExportKpiCell(
                    label: '累计页数',
                    value: '${report.overview.estimatedPagesRead}',
                    palette: palette,
                  ),
                ),
                Expanded(
                  child: _ExportKpiCell(
                    label: '深夜比',
                    value: '${(report.hourlyStats.lateNightRatio * 100).round()}%',
                    palette: palette,
                  ),
                ),
                Expanded(
                  child: _ExportKpiCell(
                    label: '收藏数',
                    value: '$favCount',
                    palette: palette,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isStrict ? '社死防护模式已脱敏' : 'GENERATED BY FEHVIEWER',
                  style: TextStyle(fontSize: 9.5, color: palette.text3),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: palette.stampColor.withValues(alpha: 0.78),
                      width: 1.4,
                    ),
                  ),
                  child: Text(
                    isStrict ? 'ARCHIVED' : 'CERTIFIED',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.0,
                      color: palette.stampColor,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCanvas({required bool isWide}) {
    final isStrict = privacyLevel == AnnualReportPrivacyLevel.strict;
    final isSoft = privacyLevel == AnnualReportPrivacyLevel.soft;
    final title = isStrict ? report.titles.safe : report.titles.normal;
    final topCreators = report.topCreators.take(3).toList(growable: false);
    final topNote = report.collectionRecap.noteHighlights.firstOrNull;
    final contrast = report.xpContrastInsights;

    final leftColumn = <Widget>[
      // 01 核心战绩
      _ExportBox(
        palette: palette,
        highlighted: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '01 / $year 核心战绩',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: palette.accent,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              title.title,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: palette.text1,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              title.subtitle,
              style: TextStyle(fontSize: 12, color: palette.text2, height: 1.4),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _ExportKpiCell(
                    label: '总浏览',
                    value: '${report.overview.totalBrowsed} 本',
                    palette: palette,
                  ),
                ),
                Expanded(
                  child: _ExportKpiCell(
                    label: '估算翻页',
                    value: '${report.overview.estimatedPagesRead} 页',
                    palette: palette,
                  ),
                ),
                Expanded(
                  child: _ExportKpiCell(
                    label: '完读率',
                    value: '${(report.overview.completionRate * 100).round()}%',
                    palette: palette,
                  ),
                ),
                Expanded(
                  child: _ExportKpiCell(
                    label: '深夜比',
                    value: '${(report.hourlyStats.lateNightRatio * 100).round()}%',
                    palette: palette,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      // 02 12 个月火力（静态无动画条形图，确保首帧完整高度渲染）
      _ExportBox(
        palette: palette,
        child: _StaticMonthlyBars(
          monthlyStats: report.monthlyStats,
          palette: palette,
        ),
      ),
      const SizedBox(height: 12),
      // 03 分类占比
      _ExportBox(
        palette: palette,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '03 / 分类版图',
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
              barHeight: 20,
              showLegend: true,
            ),
          ],
        ),
      ),
    ];

    final rightColumn = <Widget>[
      // 04 Top 3 创作者
      _ExportBox(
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
            const SizedBox(height: 10),
            if (topCreators.isEmpty)
              Text(
                '暂无创作者排行数据',
                style: TextStyle(fontSize: 12, color: palette.text3),
              )
            else
              for (var i = 0; i < topCreators.length; i++) ...[
                Row(
                  children: [
                    if (!isStrict) ...[
                      EhReportCoverCard(
                        imageUrl: topCreators[i].representative?.imgUrl,
                        palette: palette,
                        privacyLevel: privacyLevel,
                        width: 46,
                        height: 64,
                        borderRadius: 8,
                        enableHoverTilt: false,
                        preserveFullCover: true,
                        showOverlayScrim: false,
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildPrivacyLabel(
                            text: topCreators[i].name,
                            safeFallback: '年度常驻创作者 #${i + 1}',
                            isStrict: isStrict,
                            isSoft: isSoft,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: palette.text1,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '看过 ${topCreators[i].readCount} · 收藏 ${topCreators[i].favCount} · ${formatPickReasonBadge(topCreators[i].representative)}',
                            style: TextStyle(fontSize: 11, color: palette.text2),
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
      const SizedBox(height: 12),
      // 05 XP 致命开关 Top 5 与综合锐评
      _ExportBox(
        palette: palette,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isStrict ? '05 / 阅读口味结构' : '05 / 致命开关 Top 5 & 综合锐评',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: palette.accent,
              ),
            ),
            const SizedBox(height: 8),
            if (isStrict)
              Text(
                contrast.safeCompositeCommentary.isNotEmpty
                    ? contrast.safeCompositeCommentary
                    : '已开启社死防护：隐藏敏感细分标签，共触达 ${report.topXpTags.length} 类主题。',
                style: TextStyle(fontSize: 12, color: palette.text2, height: 1.45),
              )
            else ...[
              if (contrast.compositeCommentary.isNotEmpty) ...[
                Text(
                  contrast.compositeCommentary,
                  style: TextStyle(
                    fontSize: 12,
                    color: palette.text1,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in (contrast.topFatalSwitches.isNotEmpty
                      ? contrast.topFatalSwitches
                      : report.topXpTags.take(5)))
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
                        '#${t.translatedName} (${(t.favConversionRate * 100).round()}%)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: palette.accent,
                        ),
                      ),
                    ),
                ],
              ),
              if (contrast.topSecretCravings.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  '偷偷在刷：${contrast.topSecretCravings.take(3).map((t) => '#${t.translatedName}(${t.readCount}本)').join(' · ')}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: palette.amber,
                  ),
                ),
              ] else if (contrast.hasAny) ...[
                const SizedBox(height: 8),
                Text(
                  [
                    if (contrast.fatalSwitchTag != null)
                      '致命开关：#${contrast.fatalSwitchTag!.translatedName}（收藏率 ${(contrast.fatalSwitchTag!.favConversionRate * 100).round()}%）',
                    if (contrast.secretCravingTag != null)
                      '偷偷在刷：#${contrast.secretCravingTag!.translatedName}（刷 ${contrast.secretCravingTag!.readCount} 本）',
                  ].join('  ·  '),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: palette.amber,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      // 06 收藏与备注
      _ExportBox(
        palette: palette,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '06 / 收藏夹与年度备注',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: palette.accent,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              report.collectionRecap.hasCloudFavorites
                  ? '全年新增云端收藏 ${report.collectionRecap.cloudFavYearAddedCount} 本 · 本地收藏 ${report.collectionRecap.localFavTotalCount} 本 · 当年下载 ${report.collectionRecap.downloadGalleryCount} 本'
                  : '历史已标星 ${report.collectionRecap.historyFavoritedCount} 本 · 本地收藏 ${report.collectionRecap.localFavTotalCount} 本 · 当年下载 ${report.collectionRecap.downloadGalleryCount} 本',
              style: TextStyle(fontSize: 12, color: palette.text1, height: 1.4),
            ),
            if (topNote != null && !isStrict) ...[
              const SizedBox(height: 8),
              Text(
                '“${topNote.note}”',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: palette.text2,
                ),
              ),
            ],
          ],
        ),
      ),
    ];

    return Container(
      padding: EdgeInsets.all(isWide ? 28 : 18),
      decoration: BoxDecoration(
        color: palette.bg,
        gradient: RadialGradient(
          center: const Alignment(-0.75, -0.85),
          radius: 1.5,
          colors: <Color>[palette.orbA.withValues(alpha: 0.28), palette.bg],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 顶部抬头
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'FEHVIEWER · $year ANNUAL ARCHIVE',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                        color: palette.accent,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isStrict ? '$year 年度阅读总结' : '$userName 的 $year 年度完整档案',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: isWide ? 24 : 20,
                        fontWeight: FontWeight.w900,
                        color: palette.text1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: palette.accentSoft,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: palette.accent.withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  isWide ? 'WIDE PANORAMA' : 'FULL CHRONICLE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: palette.accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (isWide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: leftColumn,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: rightColumn,
                  ),
                ),
              ],
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ...leftColumn,
                const SizedBox(height: 12),
                ...rightColumn,
              ],
            ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  isStrict
                      ? 'PRIVACY SHIELD ACTIVE · 敏感画廊与标签已脱敏'
                      : 'GENERATED LOCALLY BY FEHVIEWER',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: palette.text3),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${palette.preset.label} · ${privacyLevel.label}',
                style: TextStyle(fontSize: 10, color: palette.text3),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPrivacyLabel({
    required String text,
    required String safeFallback,
    required bool isStrict,
    required bool isSoft,
    required TextStyle style,
  }) {
    if (isStrict) {
      return Text(safeFallback, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    }
    final label = Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    if (isSoft) {
      return ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: 4.5, sigmaY: 4.5),
        child: label,
      );
    }
    return label;
  }
}

class _ExportBox extends StatelessWidget {
  const _ExportBox({
    required this.palette,
    required this.child,
    this.highlighted = false,
  });

  final AnnualReportPalette palette;
  final Widget child;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.bgElev,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: highlighted
              ? palette.accent.withValues(alpha: 0.48)
              : palette.hairline,
        ),
      ),
      child: child,
    );
  }
}

class _ExportKpiCell extends StatelessWidget {
  const _ExportKpiCell({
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
            fontSize: 16,
            fontWeight: FontWeight.w900,
            color: palette.text1,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(label, style: TextStyle(fontSize: 10.5, color: palette.text3)),
      ],
    );
  }
}

/// 静态 12 个月柱状图（导出首帧直接满高绘制，支持本机浏览 + 云端补齐双色堆叠柱）。
class _StaticMonthlyBars extends StatelessWidget {
  const _StaticMonthlyBars({
    required this.monthlyStats,
    required this.palette,
  });

  final MonthlyStats monthlyStats;
  final AnnualReportPalette palette;

  @override
  Widget build(BuildContext context) {
    final buckets = monthlyStats.months;
    final hasUnified = buckets.any((b) => b.unifiedCount > 0);
    final hasCloudOnly =
        hasUnified && buckets.any((b) => b.cloudOnlyCount > 0);
    int valueOf(MonthlyBucket b) =>
        hasUnified ? b.unifiedCount : b.cloudFavCount;
    final maxVal =
        buckets.fold<int>(0, (prev, b) => math.max(prev, valueOf(b)));
    final peakMonth = monthlyStats.mostActiveMonth;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '02 / 12 个月火力分布',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: palette.accent,
              ),
            ),
            if (peakMonth != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '巅峰 · $peakMonth 月 (${monthlyStats.mostActiveMonthCount}本)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: palette.amber,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 78,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final b in buckets)
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                          bottom: Radius.circular(2),
                        ),
                        child: SizedBox(
                          width: 12,
                          height: maxVal > 0
                              ? math.max(5.0, (valueOf(b) / maxVal) * 56.0)
                              : 5.0,
                          child: _buildStaticBarBody(
                            b,
                            hasCloudOnly: hasCloudOnly,
                            isPeak: b.month == peakMonth && maxVal > 0,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${b.month}',
                        style: TextStyle(
                          fontSize: 9.5,
                          color: b.month == peakMonth
                              ? palette.text1
                              : palette.text3,
                        ),
                      ),
                    ],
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
              _ExportLegendDot(
                color: palette.chartLocal,
                label: '本机浏览',
                textColor: palette.text3,
              ),
              const SizedBox(width: 12),
              _ExportLegendDot(
                color: palette.chartCloud,
                label: '云端补齐',
                textColor: palette.text3,
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildStaticBarBody(
    MonthlyBucket b, {
    required bool hasCloudOnly,
    required bool isPeak,
  }) {
    final localColor = isPeak ? palette.chartLocal : palette.chartLocalDim;
    final cloudColor = isPeak ? palette.chartCloud : palette.chartCloudDim;
    if (hasCloudOnly && b.cloudOnlyCount > 0 && b.browsedCount > 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: b.cloudOnlyCount,
            child: ColoredBox(color: cloudColor),
          ),
          Expanded(
            flex: b.browsedCount,
            child: ColoredBox(color: localColor),
          ),
        ],
      );
    }
    if (hasCloudOnly && b.cloudOnlyCount > 0) {
      return ColoredBox(color: cloudColor);
    }
    return ColoredBox(color: localColor);
  }
}

class _ExportLegendDot extends StatelessWidget {
  const _ExportLegendDot({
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
