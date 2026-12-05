import 'package:eros_fe/adaptive/native_navigation.dart';
import 'package:eros_fe/adaptive/native_top_header.dart';
import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/controller/download/gallery_update_service.dart';
import 'package:eros_fe/common/controller/download_controller.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/const/eh_palette.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/download_archiver_task_info.dart';
import 'package:eros_fe/pages/gallery/view/gallery_incremental_update_sheet.dart';
import 'package:eros_fe/pages/item/download_archiver_item.dart';
import 'package:eros_fe/pages/item/download_gallery_item.dart';
import 'package:eros_fe/pages/tab/controller/download_view_controller.dart';
import 'package:eros_fe/pages/tab/controller/tabhome_controller.dart';
import 'package:eros_fe/pages/tab/view/constants.dart';
import 'package:eros_fe/pages/tab/view/hidden_tabs_rail_action.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:eros_fe/store/db/entity/gallery_task.dart';
import 'package:eros_fe/utils/liquid_glass.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:eros_fe/utils/share_service.dart';
import 'package:eros_fe/widget/eh_svg_icon.dart';
import 'package:eros_fe/widget/liquid_glass_popup.dart';
import 'package:eros_fe/widget/liquid_glass_rail.dart';
import 'package:eros_fe/widget/scroll_edge_progress.dart';
import 'package:eros_fe/widget/segmented_rail.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';

const Color _kDefaultNavBarBorderColor = Color(0x4D000000);

const Border _kDefaultNavBarBorder = Border(
  bottom: BorderSide(
    color: _kDefaultNavBarBorderColor,
    width: 0.2, // One physical pixel.
    style: BorderStyle.solid,
  ),
);

class DownloadTab extends StatefulWidget {
  const DownloadTab({super.key});

  @override
  State<DownloadTab> createState() => _DownloadTabState();
}

class _DownloadTabState extends State<DownloadTab> {
  final DownloadViewController controller = Get.find();
  late PageController pageController;
  final ScrollController _galleryScrollController = ScrollController();
  final ScrollController _archiverScrollController = ScrollController();
  final _nativeEdgeProgress = ScrollEdgeProgressController(
    revealDistance: LiquidGlassEdgeTokens.reveal,
  );

  int get currIndex => controller.pageList.indexOf(controller.viewType);

  @override
  void initState() {
    super.initState();
    pageController = PageController(initialPage: currIndex);
  }

  @override
  void dispose() {
    pageController.dispose();
    _galleryScrollController.dispose();
    _archiverScrollController.dispose();
    _nativeEdgeProgress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String _title = L10n.of(context).tab_download;

    final native = NativeNavigationScope.isEnabled(context);

    final viewList = [
      ScrollEdgeProgressListener(
        controller: _nativeEdgeProgress,
        page: 0,
        child: DownloadGalleryView(scrollController: _galleryScrollController),
      ),
      ScrollEdgeProgressListener(
        controller: _nativeEdgeProgress,
        page: 1,
        child: DownloadArchiverView(
          scrollController: _archiverScrollController,
        ),
      ),
    ];

    final middle = GetPlatform.isMobile
        ? CupertinoSlidingSegmentedControl<DownloadType>(
            children: <DownloadType, Widget>{
              DownloadType.gallery: Text(
                L10n.of(context).tab_gallery,
                style: const TextStyle(fontSize: 14),
              ).marginSymmetric(horizontal: 6),
              DownloadType.archiver: Text(
                L10n.of(context).p_Archiver,
                style: const TextStyle(fontSize: 14),
              ).marginSymmetric(horizontal: 6),
            },
            groupValue: controller.viewType,
            onValueChanged: (DownloadType? value) {
              final toIndex = controller.pageList.indexOf(
                value ?? DownloadType.gallery,
              );
              pageController.animateToPage(
                toIndex,
                duration: const Duration(milliseconds: 300),
                curve: Curves.ease,
              );
            },
          )
        : Text(L10n.of(context).download);

    final pages = PageView(
      key: const PageStorageKey<String>('download-pages'),
      controller: pageController,
      children: viewList,
      onPageChanged: (index) {
        setState(() {
          controller.viewType = controller.pageList[index];
        });
        _nativeEdgeProgress.selectPage(index);
      },
    );
    return Obx(() {
      final settings = Get.find<EhSettingService>();
      final activeScrollController = currIndex == 1
          ? _archiverScrollController
          : _galleryScrollController;
      Widget wrapPrimary(Widget child) => PrimaryScrollController(
        controller: activeScrollController,
        automaticallyInheritForPlatforms: const <TargetPlatform>{},
        child: child,
      );
      void select(int index) => pageController.animateToPage(
        index,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
      if (native) {
        return wrapPrimary(
          NativeNavigationPage(
          tabId: EHRoutes.download,
          chrome: NativePageChrome(
            title: _title,
            actions: [
              ...Get.find<TabHomeController>().nativeHiddenTabActions,
              if (currIndex == 0)
                NativeNavigationAction(
                  id: 'checkUpdates',
                  title: L10n.of(context).download_check_updates,
                  symbol: 'arrow.up.circle',
                  enabled: !controller.isCheckingUpdates.value,
                  onPressed: () =>
                      controller.checkAllGalleryUpdates(context: context),
                ),
              if (!kReleaseMode)
                NativeNavigationAction(
                  id: 'export',
                  title: 'Import & Export',
                  symbol: 'arrow.up.arrow.down',
                  onPressed: _showExportDialog,
                ),
            ],
          ),
          child: DownloadNativeScaffold(
            edgeProgress: _nativeEdgeProgress,
            rail: SegmentedRail(
              compact: true,
              selectedIndex: currIndex,
              pageController: pageController,
              followSystemTransparency: settings.liquidGlassMaterial,
              items: [
                LiquidGlassRailCategory(
                  id: 'gallery',
                  title: L10n.of(context).tab_gallery,
                  onTap: () => select(0),
                ),
                LiquidGlassRailCategory(
                  id: 'archiver',
                  title: L10n.of(context).p_Archiver,
                  onTap: () => select(1),
                ),
              ],
            ),
            child: ScrollEdgeProgressListener(
              controller: _nativeEdgeProgress,
              activePage: currIndex,
              child: pages,
            ),
          ),
        ),
        );
      }
      if (settings.liquidGlass &&
          (GlassMode.of(context).forComponent(flutterImplemented: true) !=
              GlassMode.off)) {
        final layout = settings.liquidGlassTopBarLayout;
        final safeTop = MediaQuery.paddingOf(context).top;
        return wrapPrimary(
          DownloadGlassScaffold(
          edgeProgress: _nativeEdgeProgress,
          header: DownloadGlassHeader(
            title: _title,
            galleryLabel: L10n.of(context).tab_gallery,
            archiverLabel: L10n.of(context).p_Archiver,
            safeTop: safeTop,
            layout: layout,
            selectedIndex: currIndex,
            pageController: pageController,
            followSystemTransparency: settings.liquidGlassMaterial,
            leading: hiddenTabsRailAction(context),
            onSelected: select,
            onCheckUpdates: currIndex == 0 && !controller.isCheckingUpdates.value
                ? () => controller.checkAllGalleryUpdates(context: context)
                : null,
            onExport: !kReleaseMode ? _showExportDialog : null,
          ),
          child: ScrollEdgeProgressListener(
            controller: _nativeEdgeProgress,
            activePage: currIndex,
            child: pages,
          ),
        ),
        );
      }
      return wrapPrimary(
        CupertinoPageScaffold(
        navigationBar: CupertinoNavigationBar(
          padding: const EdgeInsetsDirectional.only(end: 16),
          middle: middle,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (currIndex == 0)
                CupertinoButton(
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.all(0),
                  onPressed: controller.isCheckingUpdates.value
                      ? null
                      : () => controller.checkAllGalleryUpdates(
                            context: context,
                          ),
                  child: Semantics(
                    label: L10n.of(context).download_check_updates,
                    child: Opacity(
                      opacity: controller.isCheckingUpdates.value ? 0.35 : 1.0,
                      child: const EhSvgIcon(
                        CupertinoIcons.arrow_up_circle,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              if (!kReleaseMode)
                CupertinoButton(
                  minimumSize: const Size(40, 40),
                  padding: const EdgeInsets.all(0),
                  onPressed: _showExportDialog,
                  child: const EhSvgIcon(
                    CupertinoIcons.arrow_up_arrow_down_square_fill,
                    size: 28,
                  ),
                ),
            ],
          ),
        ),
        child: pages,
      ),
      );
    });
  }

  Future<void> _showExportDialog() async {
    final pageContext = Get.context!;
    return showCupertinoDialog<void>(
      context: pageContext,
      barrierDismissible: true,
      builder: (BuildContext context) {
        return EhAlertDialog(
          title: const Text('Import & Export'),
          content: const Text('Import and Export download task'),
          actions: [
            CupertinoDialogAction(
              onPressed: () async {
                final origin = ShareService.positionOrigin(context);
                Get.back();
                await ShareService.waitForModalDismissal();
                if (pageContext.mounted) {
                  await controller.shareTaskInfoFile(
                    sharePositionOrigin: origin,
                  );
                }
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const EhSvgFaIcon(FontAwesomeIcons.squareShareNodes)
                      .paddingOnly(right: 8),
                  const Text('Share '),
                ],
              ),
            ),
            CupertinoDialogAction(
              onPressed: () async {
                Get.back();
                controller.exportTaskInfoFile();
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const EhSvgFaIcon(FontAwesomeIcons.fileArrowUp)
                      .paddingOnly(right: 8),
                  const Text('Export'),
                ],
              ),
            ),
            CupertinoDialogAction(
              onPressed: () async {
                Get.back();
                await controller.importTaskInfoFile();
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const EhSvgFaIcon(FontAwesomeIcons.fileArrowDown)
                      .paddingOnly(right: 8),
                  const Text('Import'),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Download under the native shell: the system navigation bar, then the same
/// segmented rail and soft edge as the other root tabs.
class DownloadNativeScaffold extends StatelessWidget {
  const DownloadNativeScaffold({
    super.key,
    required this.rail,
    required this.child,
    this.edgeProgress,
  });

  final Widget rail;
  final Widget child;
  final ValueListenable<double>? edgeProgress;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final railHeight = topTabbarHeightFor(context);
    return CupertinoPageScaffold(
      child: SizedBox.expand(
        child: Stack(
          children: [
            Positioned.fill(
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  padding: MediaQuery.paddingOf(context).copyWith(
                    top:
                        topInset +
                        railHeight +
                        NativeTopTabHeader.contentGapFor(context),
                  ),
                ),
                child: child,
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: topInset + railHeight,
              child: NativeTopTabHeader(
                topInset: topInset,
                railHeight: railHeight,
                edgeProgress: edgeProgress,
                child: Padding(
                  padding: EdgeInsets.only(
                    left: MediaQuery.paddingOf(context).left,
                    right: MediaQuery.paddingOf(context).right,
                  ),
                  child: rail,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DownloadGlassScaffold extends StatelessWidget {
  const DownloadGlassScaffold({
    super.key,
    required this.header,
    required this.child,
    this.edgeProgress,
  });

  final DownloadGlassHeader header;
  final Widget child;
  final ValueListenable<double>? edgeProgress;

  @override
  Widget build(BuildContext context) {
    final headerHeight =
        header.safeTop +
        header.layout.expandedHeight(MediaQuery.textScalerOf(context));
    return CupertinoPageScaffold(
      // Positioned children do not size a Stack. Keep the list viewport full
      // height without stretching the intrinsic-height header or scrim.
      child: SizedBox.expand(
        child: Stack(
          children: [
            Positioned.fill(
              child: _DownloadGlassContentScope(
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    padding: MediaQuery.paddingOf(context).copyWith(
                      top:
                          headerHeight +
                          (LiquidGlassEdgeTokens.contentGapFor(context) ?? 12),
                    ),
                  ),
                  child: child,
                ),
              ),
            ),
            LiquidGlassTopScrim(
              firstCardRestTop: !PlatformCapabilities.isDesktop
                  ? AlwaysStoppedAnimation<double?>(headerHeight + 17)
                  : null,
              safeTop: header.safeTop,
              layout: header.layout,
              edgeProgress: edgeProgress,
            ),
            LiquidGlassTopSoftEdge(
              safeTop: header.safeTop,
              layout: header.layout,
              edgeProgress: edgeProgress,
            ),
            header,
          ],
        ),
      ),
    );
  }
}

/// Marks the lists whose existing card margin is included in the header gap.
class _DownloadGlassContentScope extends InheritedWidget {
  const _DownloadGlassContentScope({required super.child});

  static bool of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_DownloadGlassContentScope>() !=
      null;

  @override
  bool updateShouldNotify(_DownloadGlassContentScope oldWidget) => false;
}

class DownloadGlassHeader extends StatelessWidget {
  const DownloadGlassHeader({
    super.key,
    required this.title,
    required this.galleryLabel,
    required this.archiverLabel,
    required this.safeTop,
    required this.layout,
    required this.selectedIndex,
    required this.onSelected,
    this.pageController,
    this.followSystemTransparency = true,
    this.leading,
    this.onCheckUpdates,
    this.onExport,
  });

  final String title;
  final String galleryLabel;
  final String archiverLabel;
  final double safeTop;
  final LiquidGlassTopBarLayout layout;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final PageController? pageController;
  final bool followSystemTransparency;
  final LiquidGlassRailAction? leading;
  final VoidCallback? onCheckUpdates;
  final VoidCallback? onExport;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      LiquidGlassRail(
        title: title,
        safeTop: safeTop,
        layout: layout,
        selectedIndex: selectedIndex,
        compactCategories: true,
        pageController: pageController,
        followSystemTransparency: followSystemTransparency,
        fadeProgress: 0,
        leading: leading,
        categories: [
          LiquidGlassRailCategory(
            id: 'gallery',
            title: galleryLabel,
            onTap: () => onSelected(0),
          ),
          LiquidGlassRailCategory(
            id: 'archiver',
            title: archiverLabel,
            onTap: () => onSelected(1),
          ),
        ],
        trailing: [
          if (onCheckUpdates != null)
            LiquidGlassRailAction(
              icon: CupertinoIcons.arrow_up_circle,
              label: L10n.of(context).download_check_updates,
              onPressed: onCheckUpdates!,
            ),
          if (onExport != null)
            LiquidGlassRailAction(
              icon: CupertinoIcons.arrow_up_arrow_down,
              label: 'Import & Export',
              onPressed: onExport!,
            ),
        ],
      ),
      if (layout == LiquidGlassTopBarLayout.twoRow)
        Positioned(
          top: safeTop,
          left: leading != null || onExport != null || onCheckUpdates != null
              ? 60
              : 16,
          right: leading != null || onExport != null || onCheckUpdates != null
              ? 60
              : 16,
          height: layout.primaryRowHeight,
          child: Center(
            child: Semantics(
              header: true,
              child: Text(
                title,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: CupertinoDynamicColor.resolve(
                    CupertinoColors.label,
                    context,
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

class DownloadArchiverView extends StatefulWidget {
  const DownloadArchiverView({super.key, this.scrollController});

  final ScrollController? scrollController;

  @override
  State<DownloadArchiverView> createState() => _DownloadArchiverViewState();
}

class _DownloadArchiverViewState extends State<DownloadArchiverView>
    with AutomaticKeepAliveClientMixin {
  final DownloadViewController controller = Get.find();

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return SafeArea(
      key: const PageStorageKey<String>('download-archiver-list'),
      top: false,
      bottom: false,
      child: AnimatedList(
        key: controller.animatedArchiverListKey,
        controller: widget.scrollController,
        padding: EdgeInsets.only(
          // Download cards already contribute a 5pt top margin.
          top:
              context.mediaQueryPadding.top -
              (NativeNavigationScope.isEnabled(context) ||
                      (_DownloadGlassContentScope.of(context) &&
                          PlatformCapabilities.isDesktop)
                  ? 5
                  : 0),
          bottom: context.mediaQueryPadding.bottom,
        ),
        initialItemCount: controller.archiverTasks.length,
        itemBuilder: downloadArchiverItemBuilder,
      ),
    );
  }

  @override
  bool get wantKeepAlive => true;
}

class DownloadGalleryView extends StatefulWidget {
  const DownloadGalleryView({super.key, this.scrollController});

  final ScrollController? scrollController;

  @override
  State<DownloadGalleryView> createState() => _DownloadGalleryViewState();
}

class _DownloadGalleryViewState extends State<DownloadGalleryView>
    with AutomaticKeepAliveClientMixin {
  final DownloadController downloadController = Get.find();
  final DownloadViewController controller = Get.find();

  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<void>(
      future: downloadController.downloadInitialization,
      builder: (BuildContext context, AsyncSnapshot<void> snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CupertinoActivityIndicator());
        }
        if (snapshot.hasError) {
          return const Center(child: Text('Failed to load download tasks'));
        }

        return Obx(() {
          // 读取 revision 建立响应式依赖。数据库快照读取完成后，
          // refreshGalleryList 会替换 key，AnimatedList 才会读取任务数量；
          // 后台完整性修复通过对应卡片的 GetBuilder 单独刷新。
          controller.galleryListRevision.value;
          final checking = controller.isCheckingUpdates.value;
          final checked = controller.updateCheckCompleted.value;
          final total = controller.updateCheckTotal.value;
          final updatesFound = controller.updateInfoMap.length;
          final filterOnly = controller.showOnlyUpdatable.value;
          final dismissed = controller.updateSummaryDismissed.value;
          final hasCompleted = controller.hasCompletedUpdateCheck.value;
          final lastCheckedCount = controller.lastUpdateCheckCheckedCount.value;
          final failedCount = controller.lastUpdateCheckFailedCount.value;
          // Observe incrementalProgressMap, updateCreatedTaskGids, and
          // galleryTaskMap changes so the updatable filter stays live.
          downloadController.dState.incrementalProgressMap.length;
          downloadController.dState.updateCreatedTaskGids.length;
          downloadController.dState.galleryTaskMap.length;

          final filteredTasks = filterOnly
              ? controller.filteredGalleryTasks
              : const <GalleryTask>[];
          if (filterOnly && filteredTasks.isEmpty) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              controller.syncUpdatableFilterIfEmpty();
            });
          }
          final effectiveFilterOnly = filterOnly && filteredTasks.isNotEmpty;
          final effectiveHasCompleted =
              hasCompleted || (filterOnly && filteredTasks.isEmpty);

          final showUpdateStrip =
              checking ||
              (!dismissed &&
                  (updatesFound > 0 ||
                      effectiveHasCompleted ||
                      effectiveFilterOnly));
          final topPadding =
              context.mediaQueryPadding.top -
              (NativeNavigationScope.isEnabled(context) ||
                      (_DownloadGlassContentScope.of(context) &&
                          PlatformCapabilities.isDesktop)
                  ? 5
                  : 0);
          return SafeArea(
            key: const PageStorageKey<String>('download-gallery-list'),
            top: false,
            bottom: false,
            child: Column(
              children: <Widget>[
                if (showUpdateStrip)
                  Padding(
                    padding: EdgeInsets.only(top: topPadding + 2),
                    child: _DownloadUpdateStrip(
                      checking: checking,
                      checked: checked,
                      total: total,
                      updatesFound: updatesFound,
                      failedCount: failedCount,
                      checkedCount: lastCheckedCount,
                      filterOnly: effectiveFilterOnly,
                      onStop: controller.cancelUpdateCheck,
                      onToggleFilter: controller.toggleShowOnlyUpdatable,
                      onDismiss: controller.dismissUpdateSummary,
                    ),
                  ),
                Expanded(
                  child: effectiveFilterOnly
                      ? ListView.builder(
                          key: const ValueKey<String>(
                            'download-gallery-filtered-list',
                          ),
                          controller: widget.scrollController,
                          padding: EdgeInsets.only(
                            top: showUpdateStrip ? 2 : topPadding,
                            bottom: context.mediaQueryPadding.bottom,
                          ),
                          itemCount: filteredTasks.length,
                          itemBuilder: (context, index) {
                            final task = filteredTasks[index];
                            final fullIndex = controller.galleryTasks.indexWhere(
                              (t) => t.gid == task.gid,
                            );
                            return _downloadTaskItemBuilder(
                              context,
                              task,
                              fullIndex >= 0 ? fullIndex : index,
                            );
                          },
                        )
                      : AnimatedList(
                          key: controller.animatedGalleryListKey,
                          controller: widget.scrollController,
                          padding: EdgeInsets.only(
                            top: showUpdateStrip ? 2 : topPadding,
                            bottom: context.mediaQueryPadding.bottom,
                          ),
                          initialItemCount: controller.galleryTasks.length,
                          itemBuilder: downloadItemBuilder,
                        ),
                ),
              ],
            ),
          );
        });
      },
    );
  }

  @override
  bool get wantKeepAlive => true;
}

Widget downloadItemBuilder(
  BuildContext context,
  int taskIndex,
  Animation<double> animation,
) {
  return _buildAnimatedListItem(
    animation,
    child: _downloadItemBuilder(context, taskIndex),
  );
}

Widget downloadDelItemBuilder(
  BuildContext context,
  int taskIndex,
  Animation<double> animation,
) {
  return _buildDelAnimatedListItem(
    animation,
    child: _downloadItemBuilder(context, taskIndex),
  );
}

Widget downloadArchiverItemBuilder(
  BuildContext context,
  int taskIndex,
  Animation<double> animation,
) {
  return _buildAnimatedListItem(
    animation,
    child: _downloadArchiverItemBuilder(context, taskIndex),
  );
}

Widget downloadArchiverDelItemBuilder(
  BuildContext context,
  int taskIndex,
  Animation<double> animation,
) {
  return _buildDelAnimatedListItem(
    animation,
    child: _downloadArchiverItemBuilder(context, taskIndex),
  );
}

Widget _downloadItemBuilder(BuildContext context, int taskIndex) {
  final DownloadViewController controller = Get.find();
  if (controller.galleryTasks.length - 1 < taskIndex) {
    return const SizedBox.shrink();
  }
  return _downloadTaskItemBuilder(
    context,
    controller.galleryTasks[taskIndex],
    taskIndex,
  );
}

Widget _downloadTaskItemBuilder(
  BuildContext context,
  GalleryTask initialTask,
  int taskIndex,
) {
  final gid = initialTask.gid;
  return GetBuilder<DownloadViewController>(
    id: '${idDownloadGalleryItem}_$gid',
    builder: (logic) {
      logger.t('rebuild DownloadGalleryItem_$gid');

      final GalleryTask taskInfo = logic.galleryTaskMap[gid] ?? initialTask;
      final String? speed = logic.downloadSpeedMap[taskInfo.gid];
      final String? errInfo = logic.errInfoMap[taskInfo.gid];
      final GalleryUpdateInfo? updateInfo = logic.updateInfoFor(taskInfo.gid);
      final GalleryIncrementalProgress? incrementalProgress =
          logic.incrementalProgressFor(taskInfo.gid);

      return DownloadGalleryItem(
        galleryTask: taskInfo,
        taskIndex: taskIndex,
        speed: speed,
        errInfo: errInfo,
        updateInfo: updateInfo,
        incrementalProgress: incrementalProgress,
        onTapUpdate: updateInfo == null
            ? null
            : () => showGalleryIncrementalUpdateSheet(
                  context,
                  oldTask: taskInfo,
                  newerVersions: updateInfo.newerVersions,
                ),
      );
    },
  );
}

Widget _downloadArchiverItemBuilder(BuildContext context, int taskIndex) {
  final DownloadViewController controller = Get.find();
  if (controller.archiverTasks.length - 1 < taskIndex) {
    return const SizedBox.shrink();
  }

  final tag = controller.archiverTasks[taskIndex].tag;
  return GetBuilder<DownloadViewController>(
    id: '${idDownloadArchiverItem}_$tag',
    builder: (logic) {
      final DownloadArchiverTaskInfo archiveTaskInfo =
          logic.archiverTasks[taskIndex];
      return GestureDetector(
        onLongPress: () =>
            logic.onLongPress(taskIndex, type: DownloadType.archiver),
        behavior: HitTestBehavior.opaque,
        child: DownloadArchiverItem(
          archiverTaskInfo: archiveTaskInfo,
          index: taskIndex,
        ),
      );
    },
  );
}

Widget _buildDelAnimatedListItem(
  Animation<double> animation, {
  required Widget child,
}) {
  return FadeTransition(
    opacity: animation.drive(
      CurveTween(curve: const Interval(0.0, 1.0, curve: Curves.easeOut)),
    ),
    child: SizeTransition(
      sizeFactor: animation.drive(
        CurveTween(curve: const Interval(0.0, 1.0, curve: Curves.easeOut)),
      ),
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
            .animate(
              CurvedAnimation(
                parent: animation,
                curve: const Interval(0.4, 1.0, curve: Curves.easeOut),
              ),
            ),
        child: child,
      ),
    ),
  );
}

Widget _buildAnimatedListItem(
  Animation<double> _animation, {
  required Widget child,
}) {
  return FadeTransition(
    opacity: _animation.drive(CurveTween(curve: Curves.easeIn)),
    child: SizeTransition(
      sizeFactor: _animation.drive(CurveTween(curve: Curves.easeIn)),
      child: child,
    ),
  );
}

class _DownloadUpdateStrip extends StatelessWidget {
  const _DownloadUpdateStrip({
    required this.checking,
    required this.checked,
    required this.total,
    required this.updatesFound,
    required this.failedCount,
    required this.checkedCount,
    required this.filterOnly,
    required this.onStop,
    required this.onToggleFilter,
    required this.onDismiss,
  });

  final bool checking;
  final int checked;
  final int total;
  final int updatesFound;
  final int failedCount;
  final int checkedCount;
  final bool filterOnly;
  final VoidCallback onStop;
  final VoidCallback onToggleFilter;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final palette = ehTheme.palette;
    final accent = EhPalette.accent.resolveFrom(context);
    final accentSoft = EhPalette.accentSoft.resolveFrom(context);
    final text1 = palette.text1.resolveFrom(context);
    final text2 = palette.text2.resolveFrom(context);
    final text3 = palette.text3.resolveFrom(context);
    final baseStyle = CupertinoTheme.of(context).textTheme.textStyle;

    if (checking) {
      final progress = total > 0 ? (checked / total).clamp(0.0, 1.0) : 0.0;
      return Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 12, 0),
        child: Stack(
          children: <Widget>[
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: <Widget>[
                  const CupertinoActivityIndicator(radius: 8.5),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l10n.download_checking_updates_progress(checked, total),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: baseStyle.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0,
                        color: text1,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                  CupertinoButton(
                    key: const ValueKey<String>('download-update-stop'),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(44, 44),
                    onPressed: onStop,
                    child: Text(
                      l10n.download_stop_check,
                      style: baseStyle.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0,
                        color: accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 8,
              bottom: 2,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(1),
                child: SizedBox(
                  height: 2,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      ColoredBox(color: palette.fillPressed.resolveFrom(context)),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FractionallySizedBox(
                          widthFactor: progress,
                          child: ColoredBox(color: accent),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final hasUpdates = updatesFound > 0;
    final hasPartialFailures = !hasUpdates && failedCount > 0;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 8, 0),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          children: <Widget>[
            if (!hasUpdates) ...<Widget>[
              EhSvgIcon(
                hasPartialFailures
                    ? CupertinoIcons.exclamationmark_circle
                    : CupertinoIcons.checkmark_circle,
                size: 17,
                color: hasPartialFailures
                    ? CupertinoColors.systemOrange.resolveFrom(context)
                    : text2,
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: hasUpdates
                  ? Text.rich(
                      TextSpan(
                        children: <InlineSpan>[
                          TextSpan(
                            text: l10n.download_updates_found(updatesFound),
                            style: baseStyle.copyWith(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0,
                              color: text1,
                            ),
                          ),
                          if (failedCount > 0)
                            TextSpan(
                              text:
                                  ' · ${l10n.download_updates_failed_count(failedCount)}',
                              style: baseStyle.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w400,
                                letterSpacing: 0,
                                color: text2,
                              ),
                            ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    )
                  : Text(
                      hasPartialFailures
                          ? l10n.download_updates_checked_with_errors(
                              checkedCount,
                              0,
                              failedCount,
                            )
                          : l10n.download_updates_none(checkedCount),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: baseStyle.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0,
                        color: text2,
                      ),
                    ),
            ),
            if (hasUpdates)
              Semantics(
                button: true,
                toggled: filterOnly,
                label: l10n.download_filter_updatable,
                child: GestureDetector(
                  key: const ValueKey<String>('download-update-filter'),
                  behavior: HitTestBehavior.opaque,
                  onTap: onToggleFilter,
                  child: SizedBox(
                    height: 44,
                    child: Center(
                      child: Container(
                        height: 32,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: filterOnly
                              ? accentSoft
                              : palette.fill.resolveFrom(context),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            EhSvgIcon(
                              CupertinoIcons.line_horizontal_3_decrease,
                              size: 13,
                              color: filterOnly ? accent : text1,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              l10n.download_filter_updatable,
                              style: baseStyle.copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0,
                                color: filterOnly ? accent : text1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            Semantics(
              button: true,
              label: CupertinoLocalizations.of(context)
                  .modalBarrierDismissLabel,
              child: CupertinoButton(
                key: const ValueKey<String>('download-update-dismiss'),
                padding: EdgeInsets.zero,
                minimumSize: const Size(44, 44),
                onPressed: onDismiss,
                child: EhSvgIcon(
                  CupertinoIcons.xmark,
                  size: 13,
                  color: text3,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
