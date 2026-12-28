import 'package:eros_fe/adaptive/browse_layout.dart';
import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/adaptive/tab_navigation.dart';
import 'package:eros_fe/annual_report/ui/annual_report_page.dart';
import 'package:eros_fe/common/controller/cache_controller.dart';
import 'package:eros_fe/common/service/controller_tag_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/pages/gallery/controller/taginfo_controller.dart';
import 'package:eros_fe/pages/gallery/view/add_tags_page.dart';
import 'package:eros_fe/pages/gallery/view/all_thumbnails_page.dart';
import 'package:eros_fe/pages/gallery/view/comment_page.dart';
import 'package:eros_fe/pages/gallery/view/gallery_info_page.dart';
import 'package:eros_fe/pages/gallery/view/sliver/gallery_page.dart';
import 'package:eros_fe/pages/image_view/controller/view_controller.dart';
import 'package:eros_fe/pages/image_view/view/view_page.dart';
import 'package:eros_fe/pages/login/controller/login_controller.dart';
import 'package:eros_fe/pages/login/view/login_page.dart';
import 'package:eros_fe/pages/login/view/web_login_in.dart';
import 'package:eros_fe/pages/setting/about_page.dart';
import 'package:eros_fe/pages/setting/account_session_page.dart';
import 'package:eros_fe/pages/setting/advanced_setting_page.dart';
import 'package:eros_fe/pages/setting/avatar_setting_page.dart';
import 'package:eros_fe/pages/setting/block/block_rule_edit_page.dart';
import 'package:eros_fe/pages/setting/block/block_rules_page.dart';
import 'package:eros_fe/pages/setting/block/blockers_page.dart';
import 'package:eros_fe/pages/setting/fav_rule/fav_rule_edit_page.dart';
import 'package:eros_fe/pages/setting/fav_rule/fav_rule_setting_page.dart';
import 'package:eros_fe/pages/setting/fav_rule/fav_rule_test_page.dart';
import 'package:eros_fe/pages/setting/controller/tab_setting_controller.dart';
import 'package:eros_fe/pages/setting/custom_hosts_page.dart';
import 'package:eros_fe/pages/setting/download_setting_page.dart';
import 'package:eros_fe/pages/setting/eh_mysettings_page.dart';
import 'package:eros_fe/pages/setting/eh_setting_page.dart';
import 'package:eros_fe/pages/setting/image_block/image_block_page.dart';
import 'package:eros_fe/pages/setting/image_block/phash_list_page.dart';
import 'package:eros_fe/pages/setting/image_translate/image_translate_setting_page.dart';
import 'package:eros_fe/pages/setting/item_width_setting_page.dart';
import 'package:eros_fe/pages/setting/layout_setting_page.dart';
import 'package:eros_fe/pages/setting/license_page.dart';
import 'package:eros_fe/pages/setting/log_page.dart';
import 'package:eros_fe/pages/setting/mysql/mysql_sync_page.dart';
import 'package:eros_fe/pages/setting/mytags/eh_mytags_page.dart';
import 'package:eros_fe/pages/setting/mytags/eh_usertag_page.dart';
import 'package:eros_fe/pages/setting/proxy_page.dart';
import 'package:eros_fe/pages/setting/read_setting_page.dart';
import 'package:eros_fe/pages/setting/search_setting_page.dart';
import 'package:eros_fe/pages/setting/security_setting_page.dart';
import 'package:eros_fe/pages/setting/sni_bypass_page.dart';
import 'package:eros_fe/pages/setting/tabbar_setting_page.dart';
import 'package:eros_fe/pages/setting/tag_translat_page.dart';
import 'package:eros_fe/pages/setting/webdav/login_webdav.dart';
import 'package:eros_fe/pages/setting/webdav/webdav_setting_page.dart';
import 'package:eros_fe/pages/tab/bindings/splash_binding.dart';
import 'package:eros_fe/pages/tab/view/download_page.dart';
import 'package:eros_fe/pages/tab/view/empty.dart';
import 'package:eros_fe/pages/tab/view/favorite_sel_page.dart';
import 'package:eros_fe/pages/tab/view/history_page.dart';
import 'package:eros_fe/pages/tab/view/home_page.dart';
import 'package:eros_fe/pages/tab/view/quick_search_page.dart';
import 'package:eros_fe/pages/tab/view/search_image_page.dart';
import 'package:eros_fe/pages/tab/view/search_page.dart';
import 'package:eros_fe/pages/tab/view/splash_page.dart';
import 'package:eros_fe/pages/tab/view/tabbar/custom_profile_setting_page.dart';
import 'package:eros_fe/pages/tab/view/tabbar/custom_profiles_page.dart';
import 'package:eros_fe/pages/tab/view/tabbar/custom_tabbar_page.dart';
import 'package:eros_fe/pages/tab/view/tabbar/favorite_tabbar_page.dart';
import 'package:eros_fe/pages/tab/view/toplist_page.dart';
import 'package:eros_fe/pages/tab/view/unlock_page.dart';
import 'package:eros_fe/route/full_screen_back_gesture.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

const Duration kUnLockPageTransitionDuration = Duration(milliseconds: 200);

bool isSlideOutPageEnabled() {
  return Get.isRegistered<EhSettingService>() &&
      Get.find<EhSettingService>().enableSlideOutPage;
}

/// Edge-swipe predicate for the reader route (`EHRoutes.galleryViewExt`).
/// Preserves the standard 20pt edge-back gesture in horizontal reading modes
/// and unzoomed vertical mode, while blocking edge-back whenever the vertical
/// continuous reader is zoomed so panning near the left edge never mis-pops.
bool isVerticalReaderEdgeBackEnabled(
  BuildContext context,
  PageRoute<dynamic> route,
) {
  if (!Get.isRegistered<ViewExtController>()) {
    return true;
  }
  final ViewExtController controller = Get.find<ViewExtController>();
  if (controller.vState.viewMode == ViewMode.topToBottom &&
      controller.isVerticalReaderZoomed) {
    return false;
  }
  return true;
}

/// Dynamic full-screen back predicate for the vertical continuous reader
/// (`ViewMode.topToBottom`). Disables itself when zoomed or in horizontal mode.
bool isVerticalReaderFullScreenBackEnabled(
  BuildContext context,
  PageRoute<dynamic> route,
) {
  if (!Get.isRegistered<ViewExtController>()) {
    return false;
  }
  final ViewExtController controller = Get.find<ViewExtController>();
  if (!controller.enableSlideOutPage) {
    return false;
  }
  if (controller.vState.viewMode != ViewMode.topToBottom) {
    return false;
  }
  return !controller.isVerticalReaderZoomed;
}

/// Dynamic full-screen back predicate for [GalleryPage]. In split-pane layout,
/// prevents swiping away the root detail gallery to reveal [EHRoutes.empty],
/// while still allowing stacked galleries or subpages to swipe back.
bool isGalleryFullScreenBackEnabled(
  BuildContext context,
  PageRoute<dynamic> route,
) {
  if (!isSlideOutPageEnabled()) {
    return false;
  }
  final bool split =
      context.getInheritedWidgetOfExactType<BrowsePaneScope>()?.split ?? false;
  if (split) {
    final TabNavigationStack? stack =
        context.getInheritedWidgetOfExactType<TabNavigationScope>()?.stack;
    if (stack != null) {
      final List<Route<dynamic>> history = stack.detailObserver.history;
      final int index = history.indexOf(route);
      if (index > 0) {
        return history[index - 1].settings.name != EHRoutes.empty;
      }
      if (index == 0) {
        return false;
      }
    }
    if (route.settings.name == EHRoutes.galleryPage) {
      return false;
    }
  }
  return true;
}

/// Dynamic full-screen back predicate for gallery subpages (comments,
/// all thumbnails, gallery info, add tag).
bool isGallerySubPageFullScreenBackEnabled(
  BuildContext context,
  PageRoute<dynamic> route,
) {
  return isSlideOutPageEnabled();
}

/// Safety predicate shared by both edge and interior back gestures on
/// [GallerySearchPage] (`EHRoutes.search`). Disables back swipe during
/// favorite batch multi-selection and prevents popping root routes or
/// exposing [EHRoutes.empty] in split-pane layouts.
bool isSearchBackSafe(
  BuildContext context,
  PageRoute<dynamic> route,
) {
  if (GallerySearchPage.isRouteSelecting(route)) {
    return false;
  }
  final TabNavigationStack? stack =
      context.getInheritedWidgetOfExactType<TabNavigationScope>()?.stack;
  if (stack != null) {
    final List<Route<dynamic>> primaryHistory = stack.primaryObserver.history;
    final int primaryIndex = primaryHistory.indexOf(route);
    if (primaryIndex >= 0) {
      if (primaryIndex == 0 ||
          primaryHistory[primaryIndex - 1].settings.name == EHRoutes.empty) {
        return false;
      }
    } else {
      final List<Route<dynamic>> detailHistory = stack.detailObserver.history;
      final int detailIndex = detailHistory.indexOf(route);
      if (detailIndex >= 0) {
        final bool split =
            context.getInheritedWidgetOfExactType<BrowsePaneScope>()?.split ??
                false;
        if (detailIndex == 0 ||
            (split &&
                detailHistory[detailIndex - 1].settings.name ==
                    EHRoutes.empty)) {
          return false;
        }
      }
    }
  }
  return true;
}

/// Dynamic full-screen back predicate for [GallerySearchPage] (`EHRoutes.search`).
/// Follows `enableSlideOutPage` and shares [isSearchBackSafe] guards.
bool isSearchFullScreenBackEnabled(
  BuildContext context,
  PageRoute<dynamic> route,
) {
  return isSlideOutPageEnabled() && isSearchBackSafe(context, route);
}

class AppPages {
  static final FullScreenBackCupertinoTransition
      readerFullScreenBackTransition = FullScreenBackCupertinoTransition(
    edgeEnabled: isVerticalReaderEdgeBackEnabled,
    fullScreenEnabled: isVerticalReaderFullScreenBackEnabled,
  );

  static final FullScreenBackCupertinoTransition
      galleryFullScreenBackTransition = FullScreenBackCupertinoTransition(
    fullScreenEnabled: isGalleryFullScreenBackEnabled,
  );

  static final FullScreenBackCupertinoTransition
      gallerySubPageFullScreenBackTransition =
      FullScreenBackCupertinoTransition(
    fullScreenEnabled: isGallerySubPageFullScreenBackEnabled,
  );

  static final FullScreenBackCupertinoTransition
      searchFullScreenBackTransition = FullScreenBackCupertinoTransition(
    edgeEnabled: isSearchBackSafe,
    fullScreenEnabled: isSearchFullScreenBackEnabled,
    onGestureStart: (BuildContext context, PageRoute<dynamic> route) {
      FocusManager.instance.primaryFocus?.unfocus();
      SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    },
  );
  // A macOS host can create AppKit views later after negotiation or recovery.
  // Keep reader opacity stable for its whole lifetime, even with glass off.
  // Other desktop hosts retain their transparent reader/drag-dismiss behavior.
  static bool get readerRouteOpaque => PlatformCapabilities.uiKitGlass ||
      PlatformCapabilities.hostPlatform == TargetPlatform.macOS;

  /// Builds the reader [GetPage] reading [readerRouteOpaque] dynamically for
  /// the current host platform (useful both in [routes] and platform-isolated
  /// route tests).
  static GetPage<dynamic> buildReaderGetPage() => GetPage<dynamic>(
        name: EHRoutes.galleryViewExt,
        page: () => const ViewPage(),
        binding: BindingsBuilder<dynamic>(bindViewExtController),
        // opaque: kDebugMode,
        // macOS readers must remove covered AppKit views.
        opaque: readerRouteOpaque,
        showCupertinoParallax: false,
        customTransition: readerFullScreenBackTransition,
        transitionDuration: CupertinoRouteTransitionMixin.kTransitionDuration,
        popGesture: false,
      );

  static final List<GetPage> routes = <GetPage>[
    GetPage(
      name: EHRoutes.root,
      page: () => const SplashPage(),
      binding: SplashBinding(),
      transition: Transition.fadeIn,
    ),
    GetPage(
      name: EHRoutes.empty,
      page: () => const EmptyPage(),
      transition: Transition.fadeIn,
    ),
    GetPage(
      name: EHRoutes.unlockPage,
      page: () => const UnLockPage(),
      transition: Transition.noTransition,
      // transitionDuration: kUnLockPageTransitionDuration,
    ),
    GetPage(
      name: EHRoutes.home,
      page: () => const HomePage(),
      // page: () => const TabHomeSmall(),
      // transition: Transition.fadeIn,
    ),
    GetPage(
      name: EHRoutes.selFavorite,
      page: () => const FavoriteSelectorPage(),
    ),
    GetPage(
      name: EHRoutes.ehSetting,
      page: () => const EhSettingPage(),
    ),
    GetPage(
      name: EHRoutes.accountSession,
      page: () => const AccountSessionPage(),
    ),
    GetPage(
      name: EHRoutes.layoutSetting,
      page: () => const LayoutSettingPage(),
    ),
    GetPage(
      name: EHRoutes.itemWidthSetting,
      page: () => const ItemWidthSettingPage(),
    ),
    GetPage(
      name: EHRoutes.advancedSetting,
      page: () => const AdvancedSettingPage(),
      binding: BindingsBuilder(() => Get.lazyPut(() => CacheController())),
    ),
    GetPage(
      name: EHRoutes.about,
      page: () => const AboutPage(),
    ),
    GetPage(
      name: EHRoutes.license,
      page: () => const LicensePage(),
    ),
    GetPage(
      name: EHRoutes.downloadSetting,
      page: () => const DownloadSettingPage(),
    ),
    GetPage(
      name: EHRoutes.searchSetting,
      page: () => const SearchSettingPage(),
    ),
    GetPage(
      name: EHRoutes.securitySetting,
      page: () => const SecuritySettingPage(),
    ),
    GetPage(
      name: EHRoutes.readSetting,
      page: () => const ReadSettingPage(),
    ),
    GetPage(
      name: EHRoutes.imageTranslateSetting,
      page: () => const ImageTranslateSettingPage(),
    ),
    GetPage(
      name: EHRoutes.login,
      page: () => const LoginPage(),
      binding: BindingsBuilder(
        () => Get.lazyPut(() => LoginController()),
      ),
    ),
    GetPage(
      name: EHRoutes.webLogin,
      page: () => const WebLoginViewIn(),
    ),
    GetPage(
      name: EHRoutes.galleryComment,
      page: () => const ControllerTagRoute(child: CommentPage()),
      customTransition: gallerySubPageFullScreenBackTransition,
      transitionDuration: CupertinoRouteTransitionMixin.kTransitionDuration,
      popGesture: false,
    ),
    GetPage(
      name: EHRoutes.galleryAllThumbnails,
      page: () => const ControllerTagRoute(child: AllThumbnailsPage()),
      customTransition: gallerySubPageFullScreenBackTransition,
      transitionDuration: CupertinoRouteTransitionMixin.kTransitionDuration,
      popGesture: false,
    ),
    GetPage(
      name: EHRoutes.addTag,
      page: () => const ControllerTagRoute(child: AddTagPage()),
      customTransition: gallerySubPageFullScreenBackTransition,
      transitionDuration: CupertinoRouteTransitionMixin.kTransitionDuration,
      popGesture: false,
      binding: BindingsBuilder(
        () => Get.lazyPut(() => TagInfoController(), tag: pageCtrlTag),
      ),
    ),
    GetPage(
      name: EHRoutes.galleryInfo,
      page: () => const ControllerTagRoute(child: GalleryInfoPage()),
      customTransition: gallerySubPageFullScreenBackTransition,
      transitionDuration: CupertinoRouteTransitionMixin.kTransitionDuration,
      popGesture: false,
    ),
    GetPage(
      name: EHRoutes.pageSetting,
      page: () => const TabbarSettingPage(),
      binding: BindingsBuilder(
        () => Get.lazyPut(() => TabSettingController()),
      ),
    ),
    GetPage(
      name: EHRoutes.history,
      page: () => const HistoryTab(),
    ),
    GetPage(
      name: EHRoutes.favorite,
      // page: () => const FavoriteTab(),
      page: () => const FavoriteTabTabBarPage(),
    ),
    GetPage(
      name: EHRoutes.favoriteTabbar,
      page: () => const FavoriteTabTabBarPage(),
    ),
    GetPage(
      name: EHRoutes.toplist,
      page: () => const ToplistTab(),
      // page: () => const ToplistTabDebug(),
    ),
    GetPage(
      name: EHRoutes.download,
      page: () => const DownloadTab(),
    ),
    GetPage(
      name: EHRoutes.gallery,
      // page: () => const GalleryListTab(),
      page: () => const CustomTabbarList(),
    ),
    buildReaderGetPage(),
    GetPage(
      name: EHRoutes.galleryPage,
      // page: () => const GallerySliverPage(),
      page: () => const ControllerTagRoute(child: GalleryPage()),
      preventDuplicates: false,
      customTransition: galleryFullScreenBackTransition,
      transitionDuration: CupertinoRouteTransitionMixin.kTransitionDuration,
      popGesture: false,
    ),
    GetPage(
      name: EHRoutes.search,
      page: () => const ControllerTagRoute(child: GallerySearchPage()),
      // page: () => const SearchPage(),
      // page: () => const EmptyPage(),
      preventDuplicates: false,
      customTransition: searchFullScreenBackTransition,
      transitionDuration: CupertinoRouteTransitionMixin.kTransitionDuration,
      popGesture: false,
    ),
    GetPage(
      name: EHRoutes.quickSearch,
      page: () => const QuickSearchListPage(),
    ),
    GetPage(
      name: EHRoutes.customHosts,
      page: () => const CustomHostsPage(),
    ),
    GetPage(
      name: EHRoutes.proxySetting,
      page: () => const ProxyPage(),
    ),
    GetPage(
      name: EHRoutes.sniBypass,
      page: () => const SniBypassPage(),
    ),
    GetPage(
      name: EHRoutes.webDavSetting,
      page: () => const WebDavSetting(),
    ),
    GetPage(
      name: EHRoutes.mysqlSync,
      page: () => const MysqlSyncPage(),
    ),
    GetPage(
      name: EHRoutes.avatarSetting,
      page: () => const AvatarSettingPage(),
    ),
    GetPage(
      name: EHRoutes.tagTranslate,
      page: () => const TagTranslatePage(),
    ),
    GetPage(
      name: EHRoutes.blockers,
      page: () => const BlockersPage(),
    ),
    GetPage(
      name: EHRoutes.blockRules,
      page: () => const BlockRulesPage(),
    ),
    GetPage(
      name: EHRoutes.blockRuleEdit,
      page: () => const BlockRuleEditPage(),
    ),
    GetPage(
      name: EHRoutes.favRuleSetting,
      page: () => const FavRuleSettingPage(),
    ),
    GetPage(
      name: EHRoutes.favRuleEdit,
      page: () => FavRuleEditPage(
        args: Get.arguments is FavRuleEditArgs
            ? Get.arguments as FavRuleEditArgs
            : null,
      ),
    ),
    GetPage(
      name: EHRoutes.favRuleTest,
      page: () => const FavRuleTestPage(),
    ),
    GetPage(
      name: EHRoutes.logfile,
      page: () => const LogPage(),
    ),
    GetPage(
      name: EHRoutes.mySettings,
      page: () => const EhMySettingsPage(),
    ),
    GetPage(
      name: EHRoutes.myTags,
      page: () => const EhMyTagsPage(),
    ),
    GetPage(
      name: EHRoutes.userTags,
      page: () => const EhUserTagsPage(),
    ),
    GetPage(
      name: EHRoutes.imageHide,
      page: () => const ImageBlockPage(),
    ),
    GetPage(
      name: EHRoutes.mangaHidedImage,
      page: () => const PHashImageListPage(),
    ),
    GetPage(
      name: EHRoutes.loginWebDAV,
      page: () => const LoginWebDAV(),
    ),
    GetPage(
      name: EHRoutes.customList,
      page: () => const CustomTabbarList(),
    ),
    GetPage(
      name: EHRoutes.customProfiles,
      page: () => const CustomProfilesPage(),
    ),
    GetPage(
      name: EHRoutes.customProfileSetting,
      page: () => const CustomProfileSettingPage(),
    ),
    GetPage(
      name: EHRoutes.searchImage,
      page: () => SearchImagePage(),
    ),
    GetPage(
      name: EHRoutes.annualReport,
      page: () {
        final args = Get.arguments;
        final year = args is Map ? args['year'] as int? : null;
        return AnnualReportPage(initialYear: year);
      },
      fullscreenDialog: true,
      popGesture: false,
      showCupertinoParallax: false,
    ),
  ];

  static RouteFactory get onGenerateRoute => (settings) {
        switch (settings.name) {
          case EHRoutes.about:
            return GetPageRoute(
              settings: settings,
              page: () => const AboutPage(),
              transition: Transition.fadeIn,
              showCupertinoParallax: false,
            );

          case EHRoutes.ehSetting:
            return GetPageRoute(
              settings: settings,
              page: () => const EhSettingPage(),
              transition: Transition.fadeIn,
              showCupertinoParallax: false,
            );
          case EHRoutes.layoutSetting:
            return GetPageRoute(
              settings: settings,
              page: () => const LayoutSettingPage(),
              transition: Transition.fadeIn,
              showCupertinoParallax: false,
            );
          case EHRoutes.itemWidthSetting:
            return GetPageRoute(
              settings: settings,
              page: () => const ItemWidthSettingPage(),
            );
          case EHRoutes.readSetting:
            return GetPageRoute(
              settings: settings,
              page: () => const ReadSettingPage(),
              transition: Transition.fadeIn,
              showCupertinoParallax: false,
            );
          case EHRoutes.imageTranslateSetting:
            return GetPageRoute(
              settings: settings,
              page: () => const ImageTranslateSettingPage(),
              transition: Transition.fadeIn,
              showCupertinoParallax: false,
            );
          case EHRoutes.downloadSetting:
            return GetPageRoute(
              settings: settings,
              page: () => const DownloadSettingPage(),
              transition: Transition.fadeIn,
              showCupertinoParallax: false,
            );
          case EHRoutes.searchSetting:
            return GetPageRoute(
              settings: settings,
              page: () => const SearchSettingPage(),
              transition: Transition.fadeIn,
              showCupertinoParallax: false,
            );
          case EHRoutes.quickSearch:
            return GetPageRoute(
              settings: settings,
              page: () => const QuickSearchListPage(),
            );
          case EHRoutes.advancedSetting:
            return GetPageRoute(
              settings: settings,
              page: () => const AdvancedSettingPage(),
              binding:
                  BindingsBuilder(() => Get.lazyPut(() => CacheController())),
              transition: Transition.fadeIn,
              showCupertinoParallax: false,
            );
          case EHRoutes.customHosts:
            return GetPageRoute(
              settings: settings,
              page: () => const CustomHostsPage(),
            );
          case EHRoutes.proxySetting:
            return GetPageRoute(
              settings: settings,
              page: () => const ProxyPage(),
            );
          case EHRoutes.sniBypass:
            return GetPageRoute(
              settings: settings,
              page: () => const SniBypassPage(),
            );
          case EHRoutes.webDavSetting:
            return GetPageRoute(
              settings: settings,
              page: () => const WebDavSetting(),
            );
          case EHRoutes.mysqlSync:
            return GetPageRoute(
              settings: settings,
              page: () => const MysqlSyncPage(),
            );
          case EHRoutes.tagTranslate:
            return GetPageRoute(
              settings: settings,
              page: () => const TagTranslatePage(),
            );
          case EHRoutes.blockers:
            return GetPageRoute(
              settings: settings,
              page: () => const BlockersPage(),
            );
          case EHRoutes.blockRules:
            return GetPageRoute(
              settings: settings,
              page: () => const BlockRulesPage(),
            );
          case EHRoutes.blockRuleEdit:
            return GetPageRoute(
              settings: settings,
              page: () => const BlockRuleEditPage(),
            );
          case EHRoutes.favRuleSetting:
            return GetPageRoute(
              settings: settings,
              page: () => const FavRuleSettingPage(),
            );
          case EHRoutes.favRuleEdit:
            return GetPageRoute(
              settings: settings,
              page: () => FavRuleEditPage(
                args: settings.arguments is FavRuleEditArgs
                    ? settings.arguments as FavRuleEditArgs
                    : null,
              ),
            );
          case EHRoutes.favRuleTest:
            return GetPageRoute(
              settings: settings,
              page: () => const FavRuleTestPage(),
            );
          case EHRoutes.avatarSetting:
            return GetPageRoute(
              settings: settings,
              page: () => const AvatarSettingPage(),
            );
          case EHRoutes.accountSession:
            return GetPageRoute(
              settings: settings,
              page: () => const AccountSessionPage(),
              transition: Transition.fadeIn,
              showCupertinoParallax: false,
            );
          case EHRoutes.logfile:
            return GetPageRoute(
              settings: settings,
              page: () => const LogPage(),
            );
          case EHRoutes.securitySetting:
            return GetPageRoute(
              settings: settings,
              page: () => const SecuritySettingPage(),
              transition: Transition.fadeIn,
              showCupertinoParallax: false,
            );
          case EHRoutes.galleryPage:
            return GetPageRoute(
              settings: settings,
              // page: () => const GallerySliverPage(),
              page: () => const GalleryPage(),
              customTransition: galleryFullScreenBackTransition,
              transitionDuration:
                  CupertinoRouteTransitionMixin.kTransitionDuration,
              popGesture: false,
              showCupertinoParallax: false,
              // fullscreenDialog: true,
            );
          case EHRoutes.galleryComment:
            return GetPageRoute(
              settings: settings,
              page: () => const CommentPage(),
              customTransition: gallerySubPageFullScreenBackTransition,
              transitionDuration:
                  CupertinoRouteTransitionMixin.kTransitionDuration,
              popGesture: false,
            );
          case EHRoutes.galleryAllThumbnails:
            return GetPageRoute(
              settings: settings,
              page: () => const AllThumbnailsPage(),
              customTransition: gallerySubPageFullScreenBackTransition,
              transitionDuration:
                  CupertinoRouteTransitionMixin.kTransitionDuration,
              popGesture: false,
            );
          case EHRoutes.addTag:
            return GetPageRoute(
              settings: settings,
              page: () => const AddTagPage(),
              customTransition: gallerySubPageFullScreenBackTransition,
              transitionDuration:
                  CupertinoRouteTransitionMixin.kTransitionDuration,
              popGesture: false,
              binding: BindingsBuilder(
                () => Get.lazyPut(() => TagInfoController(), tag: pageCtrlTag),
              ),
            );
          case EHRoutes.galleryInfo:
            return GetPageRoute(
              settings: settings,
              page: () => const GalleryInfoPage(),
              customTransition: gallerySubPageFullScreenBackTransition,
              transitionDuration:
                  CupertinoRouteTransitionMixin.kTransitionDuration,
              popGesture: false,
            );
          case EHRoutes.search:
            return GetPageRoute(
              settings: settings,
              page: () => const ControllerTagRoute(child: GallerySearchPage()),
              customTransition: searchFullScreenBackTransition,
              transitionDuration:
                  CupertinoRouteTransitionMixin.kTransitionDuration,
              popGesture: false,
            );
          case EHRoutes.pageSetting:
            return GetPageRoute(
              settings: settings,
              page: () => const TabbarSettingPage(),
              binding: BindingsBuilder(
                () => Get.lazyPut(() => TabSettingController()),
              ),
            );
          case EHRoutes.empty:
            return GetPageRoute(
              settings: settings,
              page: () => const EmptyPage(),
              popGesture: false,
              transition: Transition.fadeIn,
            );
          case EHRoutes.download:
            return GetPageRoute(
              settings: settings,
              page: () => const DownloadTab(),
            );
          case EHRoutes.mySettings:
            return GetPageRoute(
              settings: settings,
              page: () => const EhMySettingsPage(),
            );
          case EHRoutes.myTags:
            return GetPageRoute(
              settings: settings,
              page: () => const EhMyTagsPage(),
            );
          case EHRoutes.userTags:
            return GetPageRoute(
              settings: settings,
              page: () => const EhUserTagsPage(),
            );
          case EHRoutes.imageHide:
            return GetPageRoute(
              settings: settings,
              page: () => const ImageBlockPage(),
            );
          case EHRoutes.mangaHidedImage:
            return GetPageRoute(
              settings: settings,
              page: () => const PHashImageListPage(),
            );
          case EHRoutes.annualReport:
            final args = settings.arguments;
            final year = args is Map ? args['year'] as int? : null;
            return GetPageRoute(
              settings: settings,
              page: () => AnnualReportPage(initialYear: year),
              fullscreenDialog: true,
              popGesture: false,
              showCupertinoParallax: false,
            );
          case EHRoutes.loginWebDAV:
            return GetPageRoute(
              settings: settings,
              page: () => const LoginWebDAV(),
            );
          case EHRoutes.customProfiles:
            return GetPageRoute(
              settings: settings,
              page: () => const CustomProfilesPage(),
            );
          case EHRoutes.customProfileSetting:
            return GetPageRoute(
              settings: settings,
              page: () => const CustomProfileSettingPage(),
              transition: Transition.fadeIn,
            );
          case EHRoutes.license:
            return GetPageRoute(
              settings: settings,
              page: () => const LicensePage(),
            );
          default:
            return GetPageRoute(
              settings: settings,
              routeName: EHRoutes.empty,
              page: () => const EmptyPage(),
              popGesture: false,
              transition: Transition.fadeIn,
            );
        }
      };
}

/// Registers the reader controller for the incoming route. `fenix` must stay
/// off: it would let an exit-animation rebuild revive a deleted controller
/// with no route arguments, and the next reader session would reuse that
/// empty instance.
void bindViewExtController() {
  // Created on the reader route's first lookup, from the arguments of that
  // route; route-scoped management retires it when the route is disposed, and
  // ViewPage.dispose deletes it by identity as a fallback.
  Get.lazyPut(() => ViewExtController(
        repository: Get.arguments is ViewRepository
            ? Get.arguments as ViewRepository
            : null,
      ));
}
