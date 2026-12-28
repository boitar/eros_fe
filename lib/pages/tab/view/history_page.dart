import 'package:eros_fe/adaptive/native_navigation.dart';
import 'package:eros_fe/adaptive/native_single_bar_edge.dart';
import 'package:eros_fe/adaptive/native_top_header.dart';
import 'package:eros_fe/annual_report/data/annual_report_discovery_store.dart';
import 'package:eros_fe/common/controller/history_controller.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/debug/offline_history.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/tab/controller/history_view_controller.dart';
import 'package:eros_fe/pages/tab/controller/tabhome_controller.dart';
import 'package:eros_fe/pages/tab/view/list/tab_base.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:eros_fe/utils/cust_lib/persistent_header_builder.dart';
import 'package:eros_fe/utils/cust_lib/sliver/sliver_persistent_header.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:eros_fe/widget/canvas_grain.dart';
import 'package:eros_fe/widget/eh_svg_icon.dart';
import 'package:eros_fe/widget/refresh.dart';
import 'package:flutter/cupertino.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:keframe/keframe.dart';

import '../comm.dart';

class HistoryTab extends StatefulWidget {
  const HistoryTab({super.key});

  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> {
  final controller = Get.find<HistoryViewController>();
  final EhTabController ehTabController = EhTabController();
  final GlobalKey<SliverAnimatedListState> _sliverAnimatedListKey =
      GlobalKey<SliverAnimatedListState>();
  bool _registeredAsRootTab = false;
  static const Key _firstCardKey = ValueKey<String>('history-first-card');

  @override
  void initState() {
    super.initState();

    HistoryViewController.registerAnimatedListKey(
      controller,
      _sliverAnimatedListKey,
    );
    ehTabController.hasScrollClientsCall = () =>
        mounted &&
        (PrimaryScrollController.maybeOf(context)?.hasClients ?? false);
    ehTabController.scrollToTopCall = () => controller.scrollToTop(context);
    ehTabController.scrollToTopRefreshCall =
        () => controller.scrollToTopRefresh(context);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isTab = ModalRoute.of(context)?.isFirst ?? true;
    final heroTag = controller.heroTag;
    if (heroTag != null && isTab && !_registeredAsRootTab) {
      tabPages.scrollControllerMap[heroTag] = ehTabController;
      _registeredAsRootTab = true;
    }
  }

  @override
  void dispose() {
    HistoryViewController.unregisterAnimatedListKey(
      controller,
      _sliverAnimatedListKey,
    );
    final heroTag = controller.heroTag;
    if (_registeredAsRootTab &&
        heroTag != null &&
        identical(tabPages.scrollControllerMap[heroTag], ehTabController)) {
      tabPages.scrollControllerMap.remove(heroTag);
    }
    ehTabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    logger.t('build Historyview');
    final L10n l10n = L10n.of(context);
    final String _title = l10n.tab_history;
    final bool safeMode = Get.isRegistered<EhSettingService>() &&
        Get.find<EhSettingService>().isSafeMode.value;

    bool isRefresh = false;
    final navigationBar = CupertinoNavigationBar(
      transitionBetweenRoutes: false,
      padding: const EdgeInsetsDirectional.only(end: 4),
      leading: controller.getLeading(context),
      middle: GestureDetector(
          onTap: () => controller.scrollToTop(context), child: Text(_title)),
      trailing: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!safeMode)
            CupertinoButton(
              key: const ValueKey<String>('history-annual-report-button'),
              minimumSize: const Size.square(40),
              padding: const EdgeInsets.all(0),
              child: const EhSvgIcon(CupertinoIcons.sparkles, size: 22),
              onPressed: () => Get.toNamed<void>(EHRoutes.annualReport),
            ),
          if (GetPlatform.isDesktop)
            StatefulBuilder(
              builder: (context, setState) {
                return CupertinoButton(
                  padding: const EdgeInsets.all(0),
                  minSize: 40,
                  child: isRefresh
                      ? const CupertinoActivityIndicator(radius: 10)
                      : const EhSvgIcon(CupertinoIcons.arrow_clockwise, size: 24),
                  onPressed: () async {
                    setState(() {
                      isRefresh = true;
                    });
                    try {
                      await controller.reloadData();
                    } finally {
                      setState(() {
                        isRefresh = false;
                      });
                    }
                  },
                );
              },
            ),
          // 清除按钮
          CupertinoButton(
            minSize: 40,
            padding: const EdgeInsets.all(0),
            child: const EhSvgFaIcon(
              FontAwesomeIcons.solidTrashCan,
              size: 20,
            ),
            onPressed: () {
              controller.clearHistory();
            },
          ),
        ],
      ),
    );
    // The native bar replaces the Flutter one and already pads the page.
    final bool nativeBar = NativeNavigationScope.isEnabled(context);
    final Widget customScrollView = CustomScrollView(
      slivers: <Widget>[
        if (nativeBar)
          SliverToBoxAdapter(
            child: SizedBox(height: MediaQuery.viewPaddingOf(context).top),
          )
        else
          SliverFloatingPinnedPersistentHeader(
            delegate: SliverFloatingPinnedPersistentHeaderBuilder(
              minExtentProtoType: SizedBox(
                height: context.mediaQueryPadding.top,
              ),
              maxExtentProtoType: navigationBar,
              builder: (_, __, ___) => navigationBar,
            ),
          ),
        // CupertinoSliverNavigationBar(
        //   largeTitle: GestureDetector(
        //       onTap: () => controller.scrollToTop(context),
        //       child: Text(_title)),
        // ),
        EhCupertinoSliverRefreshControl(
          onRefresh: controller.syncHistory,
        ),
        SliverSafeArea(
          top: false,
          sliver: GetBuilder<HistoryController>(
            builder: (logic) {
              final discoveryStore = AnnualReportDiscoveryStore.instance;
              final targetYear = discoveryStore.resolvePromptTargetYear();
              return ValueListenableBuilder<int>(
                valueListenable: discoveryStore.revision,
                builder: (ctx, _, _) {
                  final showBanner = !safeMode &&
                      logic.historiesInitialized &&
                      logic.histories.length >=
                          AnnualReportDiscoveryStore.minRecordsForPrompt &&
                      !discoveryStore.isHistoryBannerCollapsed(targetYear);
                  final listSliver = offlineHistorySliver(
                    initialized: logic.historiesInitialized,
                    count: logic.histories.length,
                    sliver: getGallerySliverList(
                      logic.histories,
                      controller.heroTag,
                      key: _sliverAnimatedListKey,
                      firstCardKey: nativeBar ? _firstCardKey : null,
                      contentTopGap: nativeBar && !showBanner
                          ? NativeTopTabHeader.contentGapFor(context)
                          : null,
                    ),
                  );
                  if (!showBanner) {
                    return listSliver;
                  }
                  final topGap = nativeBar
                      ? NativeTopTabHeader.contentGapFor(context)
                      : 8.0;
                  return SliverMainAxisGroup(
                    slivers: <Widget>[
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(14, topGap, 14, 10),
                          child: _HistoryAnnualReportBanner(
                            year: targetYear,
                            onOpen: () {
                              discoveryStore.markYearOpened(targetYear);
                              Get.toNamed<void>(
                                EHRoutes.annualReport,
                                arguments: <String, dynamic>{
                                  'year': targetYear,
                                },
                              );
                            },
                            onCollapse: () {
                              discoveryStore.collapseHistoryBanner(targetYear);
                            },
                          ),
                        ),
                      ),
                      listSliver,
                    ],
                  );
                },
              );
            },
          ),
        ),
      ],
    );

    // A tab of its own names the tabs it hides, as the other root lists do.
    final bool isTab = ModalRoute.of(context)?.isFirst ?? true;
    return NativeNavigationPage(
      tabId: EHRoutes.history,
      chrome: NativePageChrome(
        title: _title,
        actions: [
          if (isTab) ...Get.find<TabHomeController>().nativeHiddenTabActions,
          if (!safeMode)
            NativeNavigationAction(
              id: 'history.annualReport',
              title: l10n.annual_report_title,
              symbol: 'sparkles',
              onPressed: () => Get.toNamed<void>(EHRoutes.annualReport),
            ),
          NativeNavigationAction(
            id: 'history.clear',
            title: l10n.t_Clear_all_history,
            symbol: 'trash',
            onPressed: controller.clearHistory,
          ),
        ],
      ),
      child: CupertinoPageScaffold(
        child: CanvasGrain(
          child: SizeCacheWidget(
            child: NativeSingleBarEdge(child: customScrollView),
          ),
        ),
      ),
    );
  }
}

class _HistoryAnnualReportBanner extends StatelessWidget {
  const _HistoryAnnualReportBanner({
    required this.year,
    required this.onOpen,
    required this.onCollapse,
  });

  final int year;
  final VoidCallback onOpen;
  final VoidCallback onCollapse;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.maybeOf(context);
    final isDark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final bg = isDark ? const Color(0xFF161317) : const Color(0xFFFBF7EE);
    final accent = isDark ? const Color(0xFFE53D58) : const Color(0xFFC52A3F);
    final accentSoft = accent.withValues(alpha: isDark ? 0.16 : 0.10);
    final border = accent.withValues(alpha: isDark ? 0.42 : 0.34);
    final ink = isDark ? const Color(0xFFFAF6F2) : const Color(0xFF171412);
    final muted = isDark ? const Color(0xFFA29793) : const Color(0xFF695F57);
    final btnBg = ink;
    final btnFg = isDark ? const Color(0xFF0C0A0C) : const Color(0xFFFBF7EE);

    return GestureDetector(
      key: const ValueKey<String>('history-annual-report-banner'),
      behavior: HitTestBehavior.opaque,
      onTap: onOpen,
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[accentSoft, bg],
            stops: const <double>[0.0, 0.65],
          ),
        ),
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    'ANNUAL ARCHIVE · $year',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.9,
                      color: accent,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n?.annual_report_history_banner_title(year) ??
                        '你的 $year 深夜私藏志',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n?.annual_report_history_banner_subtitle ??
                        '双色火力曲线 · 满版画师橱窗 · 致命开关 Top 5',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            CupertinoButton(
              key: const ValueKey<String>('history-annual-report-banner-open'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              minimumSize: const Size(0, 32),
              borderRadius: BorderRadius.circular(10),
              color: btnBg,
              onPressed: onOpen,
              child: Text(
                l10n?.annual_report_history_banner_cta ?? '查看',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: btnFg,
                ),
              ),
            ),
            CupertinoButton(
              key: const ValueKey<String>(
                'history-annual-report-banner-collapse',
              ),
              padding: const EdgeInsets.all(6),
              minimumSize: const Size(28, 28),
              onPressed: onCollapse,
              child: EhSvgIcon(
                CupertinoIcons.xmark,
                size: 13,
                color: muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
