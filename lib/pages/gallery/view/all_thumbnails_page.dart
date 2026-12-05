import 'package:eros_fe/adaptive/native_single_bar_edge.dart';
import 'package:eros_fe/adaptive/native_top_header.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/pages/gallery/controller/all_thumbnails_controller.dart';
import 'package:eros_fe/pages/gallery/view/thumb_box.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';

import 'const.dart';

const double _kThumbnailGridTopPadding = 4;

class AllThumbnailsPage extends StatefulWidget {
  const AllThumbnailsPage({super.key, this.args});

  final AllThumbnailsRouteArgs? args;

  @override
  State<AllThumbnailsPage> createState() => _AllThumbnailsPageState();
}

class _AllThumbnailsPageState extends State<AllThumbnailsPage> {
  final Map<String, bool> _loadCompletes = {};

  GlobalKey centerKey = GlobalKey();
  bool _initialized = false;
  late final String _tag;
  late final AllThumbnailsPageController controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) {
      return;
    }
    _initialized = true;
    _tag = pageCtrlTagOf(context);
    final routeArgs = ModalRoute.settingsOf(context)?.arguments;
    final resolvedArgs =
        widget.args ??
        (routeArgs is AllThumbnailsRouteArgs ? routeArgs : null);
    controller = Get.put(
      AllThumbnailsPageController(
        galleryTag: _tag,
        continueAfterSer: resolvedArgs?.continueAfterSer ?? 0,
      ),
      tag: _tag,
    );
  }

  @override
  void dispose() {
    if (_initialized &&
        Get.isRegistered<AllThumbnailsPageController>(tag: _tag) &&
        identical(
          Get.find<AllThumbnailsPageController>(tag: _tag),
          controller,
        )) {
      Get.delete<AllThumbnailsPageController>(tag: _tag);
    }
    super.dispose();
  }

  Future<void> _jump(BuildContext context) async {
    final rult = await controller.showJumpDialog(context);
    if (rult is int) {
      logger.d('jump to page $rult');
      controller.scrollToTop();
      controller.fetchThumbnailsFromPage(rult);
    }
  }

  /// The same buttons as the Flutter bar, for the native one.
  List<NativeNavigationAction> _nativeActions(BuildContext context) => [
        if (controller.canShowJumpDialog && controller.currPage > 1)
          NativeNavigationAction(
            id: 'thumbnails.first',
            title: L10n.of(context).back_to_top,
            symbol: 'arrow.up.circle',
            onPressed: () => controller.fetchThumbnailsFromPage(1),
          ),
        if (controller.canShowJumpDialog)
          NativeNavigationAction(
            id: 'thumbnails.jump',
            title: L10n.of(context).jump_to_page,
            symbol: 'arrow.uturn.down.circle',
            onPressed: () => _jump(context),
          ),
      ];

  @override
  Widget build(BuildContext context) {
    final int _count = int.parse(controller.fileCount);
    final bool nativeBar = NativeNavigationScope.isEnabled(context);
    final double contentTopGap = nativeBar
        ? NativeTopTabHeader.contentGapFor(context)
        : 0;
    final double topInset = nativeBar
        ? MediaQuery.viewPaddingOf(context).top
        : context.mediaQueryPadding.top;
    final page = CupertinoPageScaffold(
      navigationBar: nativeBar
          ? null
          : CupertinoNavigationBar(
              middle: GestureDetector(
                onTap: controller.scrollToTop,
                child: Text(L10n.of(context).all_thumbnails),
              ),
              previousPageTitle: L10n.of(context).back,
              trailing: controller.canShowJumpDialog
                  ? GetBuilder<AllThumbnailsPageController>(
                      tag: _tag,
                      id: 'trailing',
                      builder: (logic) {
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (logic.currPage > 1)
                              CupertinoButton(
                                padding: const EdgeInsets.all(0),
                                minSize: 38,
                                child: const EhSvgIcon(
                                  CupertinoIcons.arrow_up_circle,
                                  size: 26,
                                ),
                                onPressed: () async {
                                  // controller.fetchPriviewsPrevious();
                                  logic.fetchThumbnailsFromPage(1);
                                },
                              ),
                            CupertinoButton(
                              padding: const EdgeInsets.all(0),
                              minSize: 38,
                              child: const EhSvgIcon(
                                CupertinoIcons.arrow_uturn_down_circle,
                                size: 26,
                              ),
                              onPressed: () => _jump(context),
                            ),
                          ],
                        );
                      },
                    )
                  : const SizedBox(),
            ),
      child: NativeSingleBarEdge(
        child: CupertinoScrollbar(
          controller: controller.scrollController,
          child: controller.obx(
            ((List<GalleryImage>, List<GalleryImage>)? state) {
              final previewPreviousList = state?.$1;
              final previewList = state?.$2;
              final previousList = previewPreviousList ?? <GalleryImage>[];
              final hasPrevious = previousList.isNotEmpty;
              // logger.d('${previewPreviousList?.length}  ${previewList?.length}');
              if (previewList != null) {
                return CustomScrollView(
                  // center: centerKey,
                  physics: const AlwaysScrollableScrollPhysics(),
                  controller: controller.scrollController,
                  slivers: <Widget>[
                    SliverPadding(
                      padding: EdgeInsets.only(
                        top:
                            topInset +
                            contentTopGap +
                            (nativeBar ? 0 : kMinInteractiveDimensionCupertino),
                      ),
                      sliver: CupertinoSliverRefreshControl(
                        onRefresh: controller.fetchPreviewsPrevious,
                      ),
                    ),

                    // 前一页网格视图
                    if (hasPrevious)
                      SliverSafeArea(
                        top: false,
                        bottom: false,
                        sliver: SliverPadding(
                          padding: EdgeInsets.only(
                            top: nativeBar ? 0 : _kThumbnailGridTopPadding,
                            left: 8,
                            right: 8,
                          ),
                          sliver: SliverGrid(
                            gridDelegate:
                                const SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: kMaxCrossAxisExtent,
                                  mainAxisSpacing: kMainAxisSpacing,
                                  crossAxisSpacing: kCrossAxisSpacing,
                                  childAspectRatio: kChildAspectRatio),
                          delegate: SliverChildBuilderDelegate(
                            (BuildContext context, int index) {
                              return Center(
                                child: ThumbBox(
                                  galleryImageList: previousList,
                                  index: index,
                                  gid: controller.gid,
                                  onLoadComplete: () {
                                    final thumbUrl =
                                        previousList[index].thumbUrl ?? '';
                                    Future.delayed(
                                            const Duration(milliseconds: 50))
                                        .then(
                                      (_) {
                                        if (!(_loadCompletes[thumbUrl] ??
                                                false) &&
                                            mounted) {
                                          logger.d('onLoadComplete $thumbUrl');
                                          setState(
                                            () {
                                              _loadCompletes[thumbUrl] = true;
                                            },
                                          );
                                        }
                                      },
                                    );
                                  },
                                ),
                              );
                            }, childCount: previousList.length),
                          ),
                        ),
                      ),

                    // 主网格视图
                    SliverSafeArea(
                      key: centerKey,
                      top: false,
                      sliver: SliverPadding(
                        padding: EdgeInsets.only(
                          top: nativeBar && !hasPrevious
                              ? 0
                              : _kThumbnailGridTopPadding,
                          left: 8,
                          right: 8,
                        ),
                        sliver: SliverGrid(
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: kMaxCrossAxisExtent,
                                mainAxisSpacing: kMainAxisSpacing, //主轴方向的间距
                                crossAxisSpacing:
                                    kCrossAxisSpacing, //交叉轴方向子元素的间距
                                childAspectRatio: kChildAspectRatio, //显示区域宽高比
                              ),
                          delegate: SliverChildBuilderDelegate((
                            BuildContext context,
                            int index,
                          ) {
                            //如果显示到最后一个 获取下一页缩略图
                            if ((index == previewList.length - 1 ||
                                    previewList[index + 1].ser -
                                            previewList[index].ser >
                                        1) &&
                                previewList[index].ser < _count) {
                              controller.fetchThumbnailsNext();
                            } else if (previewList[index].ser >= _count) {
                              controller.fetchFinish();
                            }
                            return Center(
                              key: index == 0 ? controller.globalKey : null,
                              child: ThumbBox(
                                galleryImageList: previewList,
                                index: index,
                                gid: controller.gid,
                                onLoadComplete: () {
                                  final thumbUrl =
                                      previewList[index].thumbUrl ?? '';
                                  Future.delayed(
                                          const Duration(milliseconds: 50))
                                      .then(
                                    (_) {
                                      if (!(_loadCompletes[thumbUrl] ??
                                              false) &&
                                          mounted) {
                                        logger.d('onLoadComplete $thumbUrl');
                                        setState(
                                          () {
                                            _loadCompletes[thumbUrl] = true;
                                          },
                                        );
                                      }
                                    },
                                  );
                                },
                              ),
                            );
                          }, childCount: previewList.length),
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Container(
                        padding: const EdgeInsets.only(bottom: 50, top: 10),
                        child: Column(
                          children: <Widget>[
                            if (controller.isLoadingNext)
                              const CupertinoActivityIndicator(radius: 14)
                            else
                              Container(),
                            if (controller.isLoadFinsh)
                              Container(
                                padding: const EdgeInsets.only(top: 0),
                                child: Text(
                                  L10n.of(context).no_more_thumbnails,
                                  style: const TextStyle(fontSize: 14),
                                ),
                              )
                            else
                              Container(),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              } else {
                return const SizedBox.shrink();
              }
            },
            onLoading: Container(
              alignment: Alignment.center,
              padding: nativeBar
                  ? EdgeInsets.only(top: topInset + contentTopGap)
                  : EdgeInsets.zero,
              child: const CupertinoActivityIndicator(radius: 18),
            ),
          ),
        ),
      ),
    );
    // Only the bar follows the page number; the grid stays as built.
    return GetBuilder<AllThumbnailsPageController>(
      tag: _tag,
      id: 'trailing',
      builder: (_) => NativeNavigationPage(
        chrome: NativePageChrome(
          title: L10n.of(context).all_thumbnails,
          actions: _nativeActions(context),
        ),
        child: PrimaryScrollController(
          controller: controller.scrollController,
          automaticallyInheritForPlatforms: const <TargetPlatform>{},
          child: page,
        ),
      ),
    );
  }
}
