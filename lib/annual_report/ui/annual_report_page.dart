import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/route/navigator_util.dart';
import 'package:eros_fe/utils/toast.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Colors;
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../annual_report_repository.dart';
import '../models/annual_report_models.dart';
import 'annual_report_adaptive.dart';
import 'annual_report_controller.dart';
import 'annual_report_theme.dart';
import 'poster_exporter.dart';
import 'widgets/pinball_sync_arena.dart';
import 'widgets/report_slides.dart';
import 'widgets/story_slide_viewport.dart';

/// `eros_fe` 年度报告主页面（多形态响应式 9 页故事流 + 弹射世界纯弹射同步等待台 + 高清 PNG 导出）。
class AnnualReportPage extends StatefulWidget {
  const AnnualReportPage({
    super.key,
    this.controller,
    this.repository,
    this.exporter,
    this.initialYear,
    this.onExportPoster,
    this.onExportSummaryWide,
    this.onExportSummaryLong,
    this.onTapCreator,
  });

  final AnnualReportController? controller;
  final AnnualReportRepository? repository;
  final AnnualReportPosterExporter? exporter;
  final int? initialYear;
  final ValueChanged<GlobalKey>? onExportPoster;
  final ValueChanged<GlobalKey>? onExportSummaryWide;
  final ValueChanged<GlobalKey>? onExportSummaryLong;
  final ValueChanged<String>? onTapCreator;

  @override
  State<AnnualReportPage> createState() => _AnnualReportPageState();
}

class _AnnualReportPageState extends State<AnnualReportPage> {
  late final AnnualReportController _controller;
  late final bool _ownsController;
  late final String _controllerTag;
  late final AnnualReportPosterExporter _exporter;
  Worker? _playgroundFocusWorker;
  final StorySlideViewportController _viewportController =
      StorySlideViewportController();
  final ScrollController _summaryScrollController = ScrollController();
  final GlobalKey _posterBoundaryKey = GlobalKey();
  final GlobalKey _summaryBoundaryKey = GlobalKey();

  bool _isExporting = false;
  Color? _ambientTintOverride;

  @override
  void initState() {
    super.initState();
    _exporter = widget.exporter ?? AnnualReportPosterExporter();
    _controllerTag = 'annual_report_${identityHashCode(this)}';
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      _controller = Get.put<AnnualReportController>(
        AnnualReportController(
          repository: widget.repository,
          initialYear: widget.initialYear,
        ),
        tag: _controllerTag,
      );
      _ownsController = true;
    }
    _playgroundFocusWorker = ever<bool>(_controller.playgroundOpen, (open) {
      if (!open && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _viewportController.requestFocus();
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _playgroundFocusWorker?.dispose();
    _summaryScrollController.dispose();
    if (_ownsController) {
      Get.delete<AnnualReportController>(tag: _controllerTag, force: true);
    }
    super.dispose();
  }

  void _navigateToSlide(int index) {
    _controller.setCurrentSlideIndex(index);
    _viewportController.snapTo(index);
  }

  void _handleCreatorTap(String query) {
    if (widget.onTapCreator != null) {
      widget.onTapCreator!(query);
      return;
    }
    if (!Get.isRegistered<ControllerTagService>()) {
      return;
    }
    NavigatorUtil.goSearchPageWithParam(simpleSearch: query);
  }

  Future<void> _runExport({
    required AnnualReportExportKind kind,
    required bool share,
    required AnnualReportData report,
    required int year,
    required AnnualReportPalette palette,
    required AnnualReportPrivacyLevel privacy,
  }) async {
    if (_isExporting) {
      return;
    }
    final l10n = L10n.maybeOf(context);
    setState(() => _isExporting = true);
    try {
      final result = share
          ? await _exporter.exportAndShare(
              context: context,
              report: report,
              year: year,
              userName: _controller.userDisplayName,
              palette: palette,
              privacyLevel: privacy,
              kind: kind,
            )
          : await _exporter.exportAndSave(
              context: context,
              report: report,
              year: year,
              userName: _controller.userDisplayName,
              palette: palette,
              privacyLevel: privacy,
              kind: kind,
            );

      if (!mounted) {
        return;
      }
      if (!share) {
        final msg = result.message ??
            (result.success
                ? (l10n?.annual_report_export_saved_gallery ?? '已保存到相册')
                : (l10n?.annual_report_export_failed ?? '导出图片失败，请稍后重试'));
        _safeToast(msg);
      }
    } catch (_) {
      if (mounted) {
        _safeToast(l10n?.annual_report_export_failed ?? '导出图片失败，请稍后重试');
      }
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  void _safeToast(String message) {
    try {
      showToast(message);
    } catch (_) {}
  }

  String _privacyShortLabel(L10n? l10n, AnnualReportPrivacyLevel level) {
    return switch (level) {
      AnnualReportPrivacyLevel.normal =>
        l10n?.annual_report_privacy_short_normal ?? level.shortLabel,
      AnnualReportPrivacyLevel.soft =>
        l10n?.annual_report_privacy_short_soft ?? level.shortLabel,
      AnnualReportPrivacyLevel.strict =>
        l10n?.annual_report_privacy_short_strict ?? level.shortLabel,
    };
  }

  String _privacyFullLabel(L10n? l10n, AnnualReportPrivacyLevel level) {
    return switch (level) {
      AnnualReportPrivacyLevel.normal =>
        l10n?.annual_report_privacy_normal ?? level.label,
      AnnualReportPrivacyLevel.soft =>
        l10n?.annual_report_privacy_soft ?? level.label,
      AnnualReportPrivacyLevel.strict =>
        l10n?.annual_report_privacy_strict ?? level.label,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.maybeOf(context);

    return Obx(() {
      final preset = _controller.themePreset.value;
      final palette = preset.palette;
      final privacy = _controller.privacyLevel.value;
      final motion = _controller.motionStyle.value;
      final year = _controller.selectedYear.value;
      final slideIdx = _controller.currentSlideIndex.value;
      final report = _controller.report.value;
      final loading = _controller.isLoading.value;
      final error = _controller.errorMessage.value;
      final playgroundOpen = _controller.playgroundOpen.value;

      return CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (playgroundOpen) {
              _controller.skipSyncAndEnter(_navigateToSlide);
            } else {
              Navigator.of(context).maybePop();
            }
          },
        },
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: palette.isLight
              ? SystemUiOverlayStyle.dark
              : SystemUiOverlayStyle.light,
          child: CupertinoPageScaffold(
            backgroundColor: palette.bg,
            child: DefaultTextStyle(
              style: TextStyle(
                color: palette.text1,
                fontSize: 14,
                decoration: TextDecoration.none,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final layout = AnnualReportLayoutSpec.fromContext(
                    context,
                    constraints,
                  );

                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      // 1) 主内容层
                      if (loading && report == null)
                        _buildLoadingState(palette, year, l10n)
                      else if (error != null && report == null)
                        _buildErrorState(palette, error, l10n)
                      else if (report == null || report.isEmpty)
                        AnnualReportEmptyView(
                          year: year,
                          availableYears: _controller.availableYears.toList(),
                          canSyncCloud: _controller.canSyncCloud,
                          palette: palette,
                          layout: layout,
                          onSelectYear: _controller.selectYear,
                          onSyncCloud: () =>
                              _controller.startCloudSyncPlayground(
                            returnSlide: 0,
                          ),
                        )
                      else
                        TickerMode(
                          enabled: !playgroundOpen && !_isExporting,
                          child: StorySlideViewport(
                            slides: _buildSlides(
                              report: report,
                              year: year,
                              layout: layout,
                              palette: palette,
                              privacy: privacy,
                            ),
                            layout: layout,
                            palette: palette,
                            motionStyle: motion,
                            controller: _viewportController,
                            summaryScrollController: _summaryScrollController,
                            onSettledChanged: _controller.setCurrentSlideIndex,
                            interactionEnabled: !playgroundOpen && !_isExporting,
                            ambientTintOverride: _ambientTintOverride,
                          ),
                        ),

                      // 2) 顶部 Story Chrome（避让非对称四边安全区与 Duo 侧边竖栏）
                      if (!playgroundOpen)
                        _buildTopChrome(
                          context: context,
                          layout: layout,
                          palette: palette,
                          privacy: privacy,
                          year: year,
                          slideIndex: slideIdx,
                          hasReport: report != null && !report.isEmpty,
                          l10n: l10n,
                        ),

                      // 3) 弹射世界纯弹射同步等待台浮层
                      if (playgroundOpen)
                        Positioned.fill(
                          child: PinballSyncArena(
                            controller: _controller,
                            layout: layout,
                            palette: palette,
                            privacyLevel: privacy,
                            onSkip: () =>
                                _controller.skipSyncAndEnter(_navigateToSlide),
                            onEnter: () =>
                                _controller.enterAfterSync(_navigateToSlide),
                          ),
                        ),

                      // 4) 导出中轻量半透明提示层
                      if (_isExporting)
                        Positioned.fill(
                          child: ColoredBox(
                            color: Colors.black.withValues(alpha: 0.48),
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 14,
                                ),
                                decoration: BoxDecoration(
                                  color: palette.bgCard,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: palette.glassBorder),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CupertinoActivityIndicator(
                                      color: palette.accent,
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      l10n?.annual_report_exporting ??
                                          '正在生成高清图片…',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: palette.text1,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );
    });
  }

  List<Widget> _buildSlides({
    required AnnualReportData report,
    required int year,
    required AnnualReportLayoutSpec layout,
    required AnnualReportPalette palette,
    required AnnualReportPrivacyLevel privacy,
  }) {
    final userName = _controller.userDisplayName;
    return <Widget>[
      CoverStorySlide(
        year: year,
        userName: userName,
        report: report,
        layout: layout,
        palette: palette,
        privacyLevel: privacy,
        canSyncCloud: _controller.canSyncCloud,
        allowCloudSync: _controller.allowCloudSync.value,
        onToggleAllowCloudSync: _controller.toggleAllowCloudSync,
        onOpenArchive: () => _controller.openArchive(
          navigateToSlide: _navigateToSlide,
          returnSlide: 1,
        ),
        onAmbientTintChanged: (tint) {
          if (mounted && _ambientTintOverride != tint) {
            setState(() => _ambientTintOverride = tint);
          }
        },
      ),
      VolumeStorySlide(
        report: report,
        layout: layout,
        palette: palette,
        privacyLevel: privacy,
      ),
      RhythmStorySlide(
        report: report,
        layout: layout,
        palette: palette,
      ),
      CategoryLanguageSlide(
        report: report,
        layout: layout,
        palette: palette,
      ),
      CreatorsParodiesSlide(
        report: report,
        layout: layout,
        palette: palette,
        privacyLevel: privacy,
        onTapCreator: _handleCreatorTap,
      ),
      XpPersonaSlide(
        report: report,
        layout: layout,
        palette: palette,
        privacyLevel: privacy,
      ),
      StashStorySlide(
        report: report,
        layout: layout,
        palette: palette,
        privacyLevel: privacy,
        canSyncCloud: _controller.canSyncCloud,
        onSyncCloudPressed: () =>
            _controller.startCloudSyncPlayground(returnSlide: 6),
      ),
      PosterCardSlide(
        year: year,
        userName: userName,
        report: report,
        layout: layout,
        palette: palette,
        privacyLevel: privacy,
        posterBoundaryKey: _posterBoundaryKey,
        onCyclePrivacy: _controller.cyclePrivacyLevel,
        onJumpToSummary: () => _navigateToSlide(8),
        onExportPoster: () {
          if (widget.onExportPoster != null) {
            widget.onExportPoster!(_posterBoundaryKey);
          } else {
            _runExport(
              kind: AnnualReportExportKind.certificate,
              share: false,
              report: report,
              year: year,
              palette: palette,
              privacy: privacy,
            );
          }
        },
        onSharePoster: () => _runExport(
          kind: AnnualReportExportKind.certificate,
          share: true,
          report: report,
          year: year,
          palette: palette,
          privacy: privacy,
        ),
      ),
      FullYearSummarySlide(
        year: year,
        userName: userName,
        report: report,
        layout: layout,
        palette: palette,
        privacyLevel: privacy,
        scrollController: _summaryScrollController,
        summaryBoundaryKey: _summaryBoundaryKey,
        onCyclePrivacy: _controller.cyclePrivacyLevel,
        onReplay: () => _navigateToSlide(0),
        onExportWide: () {
          if (widget.onExportSummaryWide != null) {
            widget.onExportSummaryWide!(_summaryBoundaryKey);
          } else {
            _runExport(
              kind: AnnualReportExportKind.widePanorama,
              share: false,
              report: report,
              year: year,
              palette: palette,
              privacy: privacy,
            );
          }
        },
        onExportLong: () {
          if (widget.onExportSummaryLong != null) {
            widget.onExportSummaryLong!(_summaryBoundaryKey);
          } else {
            _runExport(
              kind: AnnualReportExportKind.verticalLongSheet,
              share: false,
              report: report,
              year: year,
              palette: palette,
              privacy: privacy,
            );
          }
        },
        onShareSummary: () => _runExport(
          kind: layout.isTwoColumnSpread
              ? AnnualReportExportKind.widePanorama
              : AnnualReportExportKind.verticalLongSheet,
          share: true,
          report: report,
          year: year,
          palette: palette,
          privacy: privacy,
        ),
      ),
    ];
  }

  Widget _buildTopChrome({
    required BuildContext context,
    required AnnualReportLayoutSpec layout,
    required AnnualReportPalette palette,
    required AnnualReportPrivacyLevel privacy,
    required int year,
    required int slideIndex,
    required bool hasReport,
    required L10n? l10n,
  }) {
    final pad = layout.safePadding;
    return Positioned(
      left: pad.left + 12,
      right: pad.right + 12,
      top: pad.top + 6,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasReport)
            Row(
              children: [
                for (var i = 0; i < 9; i++) ...[
                  Expanded(
                    child: GestureDetector(
                      key: ValueKey<String>('annual-report-progress-$i'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _navigateToSlide(i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          height: 2.8,
                          decoration: BoxDecoration(
                            color: i <= slideIndex
                                ? palette.accent
                                : palette.text3.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (i != 8) const SizedBox(width: 4),
                ],
              ],
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              // 年份下拉选择胶囊
              GestureDetector(
                onTap: () => _showYearPicker(context, palette, l10n),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: palette.glass,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: palette.glassBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$year',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: palette.text1,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 3),
                      Icon(
                        CupertinoIcons.chevron_down,
                        size: 11,
                        color: palette.text2,
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              // 快捷防社死切换
              GestureDetector(
                onTap: _controller.cyclePrivacyLevel,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: privacy == AnnualReportPrivacyLevel.normal
                        ? palette.glass
                        : palette.accentSoft,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: privacy == AnnualReportPrivacyLevel.normal
                          ? palette.hairline
                          : palette.accent.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        privacy == AnnualReportPrivacyLevel.strict
                            ? CupertinoIcons.eye_slash_fill
                            : CupertinoIcons.eye_fill,
                        size: 12,
                        color: privacy == AnnualReportPrivacyLevel.normal
                            ? palette.text2
                            : palette.accent,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _privacyShortLabel(l10n, privacy),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: privacy == AnnualReportPrivacyLevel.normal
                              ? palette.text1
                              : palette.accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              // 主题 & 3D 翻页风格抽屉按钮
              _ChromeIconButton(
                icon: CupertinoIcons.slider_horizontal_3,
                palette: palette,
                onTap: () => _showAppearanceSheet(context),
              ),
              const SizedBox(width: 6),
              // 关闭页面按钮
              _ChromeIconButton(
                icon: CupertinoIcons.xmark,
                palette: palette,
                onTap: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingState(
    AnnualReportPalette palette,
    int year,
    L10n? l10n,
  ) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CupertinoActivityIndicator(color: palette.accent, radius: 13),
          const SizedBox(height: 12),
          Text(
            l10n?.annual_report_loading(year) ?? '正在整理你的 $year 年度档案…',
            style: TextStyle(fontSize: 13, color: palette.text2),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(
    AnnualReportPalette palette,
    String message,
    L10n? l10n,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              CupertinoIcons.exclamationmark_triangle_fill,
              size: 36,
              color: palette.amber,
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: palette.text2),
            ),
            const SizedBox(height: 14),
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              color: palette.accent,
              borderRadius: BorderRadius.circular(11),
              onPressed: _controller.initialize,
              child: Text(
                l10n?.annual_report_retry ?? '重新加载',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: palette.btnInk,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showYearPicker(
    BuildContext context,
    AnnualReportPalette palette,
    L10n? l10n,
  ) {
    final years = _controller.availableYears.isNotEmpty
        ? _controller.availableYears.toList()
        : <int>[_controller.selectedYear.value];
    showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) {
        return CupertinoActionSheet(
          title: Text(l10n?.annual_report_select_year ?? '选择年度报告年份'),
          actions: [
            for (final y in years)
              CupertinoActionSheetAction(
                isDefaultAction: y == _controller.selectedYear.value,
                onPressed: () {
                  Navigator.of(ctx).pop();
                  _controller.selectYear(y);
                  _viewportController.snapTo(0);
                },
                child: Text(
                  l10n?.annual_report_year_archive(y) ?? '$y 年度档案',
                ),
              ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n?.cancel ?? '取消'),
          ),
        );
      },
    );
  }

  void _showAppearanceSheet(BuildContext context) {
    final l10n = L10n.maybeOf(context);
    showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) {
        return Obx(() {
          final palette = _controller.themePreset.value.palette;
          final currentTheme = _controller.themePreset.value;
          final currentMotion = _controller.motionStyle.value;
          final currentPrivacy = _controller.privacyLevel.value;

          return SafeArea(
            top: false,
            child: Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.bgCard,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: palette.glassBorder),
              ),
              child: DefaultTextStyle(
                style: TextStyle(
                  color: palette.text1,
                  fontSize: 13,
                  decoration: TextDecoration.none,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          l10n?.annual_report_appearance ?? '外观与翻页质感',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: palette.text1,
                          ),
                        ),
                        GestureDetector(
                          onTap: () => Navigator.of(ctx).pop(),
                          child: Icon(
                            CupertinoIcons.xmark_circle_fill,
                            size: 20,
                            color: palette.text3,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      l10n?.annual_report_theme ?? '视觉主题',
                      style: TextStyle(fontSize: 11.5, color: palette.text3),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final p in AnnualReportThemePreset.values)
                          _SheetChoiceChip(
                            label: p.label,
                            swatch: p.palette.accent,
                            selected: p == currentTheme,
                            palette: palette,
                            onTap: () => _controller.setThemePreset(p),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      l10n?.annual_report_motion ?? '3D 翻页动效',
                      style: TextStyle(fontSize: 11.5, color: palette.text3),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final m in AnnualReportMotionStyle.values)
                          _SheetChoiceChip(
                            label: m.label,
                            selected: m == currentMotion,
                            palette: palette,
                            onTap: () => _controller.setMotionStyle(m),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      l10n?.annual_report_privacy ?? '隐私保护档位',
                      style: TextStyle(fontSize: 11.5, color: palette.text3),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final pr in AnnualReportPrivacyLevel.values)
                          _SheetChoiceChip(
                            label: _privacyFullLabel(l10n, pr),
                            selected: pr == currentPrivacy,
                            palette: palette,
                            onTap: () => _controller.setPrivacyLevel(pr),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        });
      },
    );
  }
}

class _ChromeIconButton extends StatelessWidget {
  const _ChromeIconButton({
    required this.icon,
    required this.palette,
    required this.onTap,
  });

  final IconData icon;
  final AnnualReportPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: palette.glass,
          shape: BoxShape.circle,
          border: Border.all(color: palette.hairline),
        ),
        child: Icon(icon, size: 13.5, color: palette.text1),
      ),
    );
  }
}

class _SheetChoiceChip extends StatelessWidget {
  const _SheetChoiceChip({
    required this.label,
    required this.selected,
    required this.palette,
    required this.onTap,
    this.swatch,
  });

  final String label;
  final bool selected;
  final AnnualReportPalette palette;
  final VoidCallback onTap;
  final Color? swatch;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? palette.accent : palette.bgElev,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? palette.accent : palette.hairline,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (swatch != null) ...[
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: swatch,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected
                        ? palette.btnInk.withValues(alpha: 0.6)
                        : Colors.transparent,
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? palette.btnInk : palette.text1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
