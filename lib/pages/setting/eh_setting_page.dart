import 'package:eros_fe/common/controller/tag_trans_controller.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/fav_rule_service.dart';
import 'package:eros_fe/common/service/layout_service.dart';
import 'package:eros_fe/common/service/locale_service.dart';
import 'package:eros_fe/component/setting/setting_scaffold.dart';
import 'package:eros_fe/component/setting_base.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/models/fav_rule.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/pages/setting/avatar_manage.dart';
import 'package:eros_fe/utils/avatar_store.dart';
import 'package:eros_fe/widget/image_limit_tile.dart';
import 'package:eros_fe/widget/user_avatar_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';
import 'package:open_by_default/open_by_default.dart';
import 'package:sliver_tools/sliver_tools.dart';

class EhSettingPage extends StatelessWidget {
  const EhSettingPage({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingScaffold(
      title: L10n.of(context).setting_site,
      child: CustomScrollView(slivers: [
        SliverSafeArea(
          sliver: MultiSliver(
            children: [
              const SliverSettingCategoryHero(route: EHRoutes.ehSetting),
              ListViewEhSetting(),
            ],
          ),
        ),
      ]),
    );
  }
}

class ListViewEhSetting extends StatelessWidget {
  ListViewEhSetting({super.key});

  final EhSettingService _ehSettingService = Get.find();
  final FavRuleService _favRuleService = Get.find();
  final UserController userController = Get.find();
  final TagTransController transController = Get.find();
  final LocaleService localeService = Get.find();

  Future<void> _handleSiteChanged(bool newValue) async {
    _ehSettingService.isSiteEx(newValue);
    Global.forceRefreshUconfig = true;
    if (newValue) {
      getExIgneous();
    }
    Api.selEhProfile();
  }

  @override
  Widget build(BuildContext context) {
    final bool isLogin = userController.isLogin;

    return MultiSliver(children: [
      SliverCupertinoListSection.listInsetGrouped(
          footer: Text('${L10n.of(context).link_redirect_summary}\n'
              '${L10n.of(context).redirect_thumb_link_summary}'),
          children: [
            if (isLogin)
              EhCupertinoListTile(
                title: Text(L10n.of(context).galery_site),
                trailing: Obx(() {
                  return CupertinoSlidingSegmentedControl<String>(
                    groupValue: _ehSettingService.isSiteEx.value
                        ? EHConst.EX_BASE_HOST
                        : EHConst.EH_BASE_HOST,
                    children: const {
                      EHConst.EH_BASE_HOST: Text(
                        'E-Hentai',
                        textScaler: TextScaler.linear(0.9),
                      ),
                      EHConst.EX_BASE_HOST: Text(
                        'ExHentai',
                        textScaler: TextScaler.linear(0.9),
                      ),
                    },
                    onValueChanged: (String? val) {
                      if (val != null) {
                        _handleSiteChanged(val == EHConst.EX_BASE_HOST);
                      }
                    },
                  );
                }),
              ),
            EhCupertinoListTile(
              title: Text(L10n.of(context).link_redirect),
              trailing: Obx(() {
                return CupertinoSwitch(
                  value: _ehSettingService.linkRedirect,
                  onChanged: (bool val) {
                    _ehSettingService.linkRedirect = val;
                  },
                );
              }),
            ),
            EhCupertinoListTile(
              title: Text(L10n.of(context).redirect_thumb_link),
              trailing: Obx(() {
                return CupertinoSwitch(
                  value: _ehSettingService.redirectThumbLink,
                  onChanged: (bool val) {
                    _ehSettingService.redirectThumbLink = val;
                  },
                );
              }),
            ),
          ]),
      SliverCupertinoListSection.listInsetGrouped(children: [
        if (isLogin)
          const EhCupertinoListTile(
            title: Text('Cookie'),
            trailing: CupertinoListTileChevron(),
            onTap: showUserCookie,
          ),
        EhCupertinoListTile(
          title: Text(L10n.of(context).auto_select_profile),
          trailing: Obx(() {
            return CupertinoSwitch(
              value: _ehSettingService.autoSelectProfile,
              onChanged: (bool val) =>
                  _ehSettingService.autoSelectProfile = val,
            );
          }),
        ),
        if (isLogin)
          EhCupertinoListTile(
            title: Text(L10n.of(context).ehentai_settings),
            subtitle: Text(L10n.of(context).setting_on_website),
            trailing: const CupertinoListTileChevron(),
            onTap: () {
              Get.toNamed(
                EHRoutes.mySettings,
                id: detailNavigatorId,
              );
            },
          ),
        if (isLogin)
          EhCupertinoListTile(
            title: Text(L10n.of(context).ehentai_my_tags),
            subtitle: Text(L10n.of(context).mytags_on_website),
            trailing: const CupertinoListTileChevron(),
            onTap: () {
              Get.toNamed(
                EHRoutes.myTags,
                id: detailNavigatorId,
              );
            },
          ),
        if (isLogin) const ImageLimitTile(),
        if (isLogin)
          Obx(() {
            final l10n = L10n.of(context);
            final avatarUrl = userController.user.value.avatarUrl;
            final reloading =
                UserController.maybeAvatarReloadingRx(userController)?.value ??
                    false;
            final String subtitleText;
            if (reloading) {
              subtitleText = l10n.avatar_reloading;
            } else if (AvatarStore.isLocalAvatarPath(avatarUrl)) {
              subtitleText = l10n.avatar_source_badge_local;
            } else if (AvatarStore.isRemoteAvatarUrl(avatarUrl)) {
              subtitleText = l10n.avatar_source_badge_forum;
            } else {
              subtitleText = l10n.avatar_source_badge_empty;
            }
            return EhCupertinoListTile(
              key: const ValueKey<String>('eh-setting-avatar-row'),
              title: Text(l10n.avatar_manage_title),
              subtitle: Text(subtitleText),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  ClipOval(
                    child: SizedBox(
                      width: 29,
                      height: 29,
                      child: UserAvatarImage(
                        url: avatarUrl,
                        size: 29,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const CupertinoListTileChevron(),
                ],
              ),
              onTap: () {
                showAvatarManageFlow(context);
              },
            );
          }),
      ]),

      // 云服务
      SliverCupertinoListSection.listInsetGrouped(children: [
        EhCupertinoListTile(
          title: const Text('WebDAV'),
          trailing: const CupertinoListTileChevron(),
          onTap: () {
            Get.toNamed(
              EHRoutes.webDavSetting,
              id: detailNavigatorId,
            );
          },
        ),
        EhCupertinoListTile(
          title: const Text('MySQL Sync'),
          trailing: const CupertinoListTileChevron(),
          onTap: () {
            Get.toNamed(
              EHRoutes.mysqlSync,
              id: detailNavigatorId,
            );
          },
        ),
      ]),

      // 默认打开
      FutureBuilder<bool>(future: () async {
        return GetPlatform.isAndroid &&
            (await deviceInfo.androidInfo).version.sdkInt >= 31;
      }(), builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done &&
            (snapshot.data ?? false)) {
          return SliverCupertinoListSection.listInsetGrouped(
            footer: Text(L10n.of(context).open_supported_links_summary),
            children: [
              EhCupertinoListTile(
                title: Text(L10n.of(context).open_supported_links),
                trailing: const CupertinoListTileChevron(),
                // subtitle: Text(L10n.of(context).open_supported_links_summary),
                onTap: () {
                  OpenByDefault.open();
                },
              ),
            ],
          );
        } else {
          return const SizedBox.shrink();
        }
      }),

      // 收藏设置：独立「单点收藏」与「规则收藏」
      Obx(() {
        final oneStepOn = _ehSettingService.isFavLongTap.value;
        final cfg = _favRuleService.config;
        final statusText = cfg.enabled
            ? (cfg.rules.isEmpty
                ? L10n.of(context).fav_rule_status_enabled
                : L10n.of(context)
                    .fav_rule_status_enabled_count(cfg.rules.length))
            : L10n.of(context).fav_rule_status_disabled;
        final coexistHint = (oneStepOn && cfg.enabled)
            ? (cfg.trigger == FavRuleTrigger.longPress
                ? L10n.of(context).fav_rule_coexist_long_press_hint
                : L10n.of(context).fav_rule_coexist_tap_hint)
            : null;
        return SliverCupertinoListSection.listInsetGrouped(
          footer: coexistHint != null ? Text(coexistHint) : null,
          children: [
            EhCupertinoListTile(
              key: const ValueKey<String>('eh-setting-one-step-fav-row'),
              title: Text(L10n.of(context).one_step_favorite),
              subtitle: Text(L10n.of(context).one_step_favorite_desc),
              trailing: CupertinoSwitch(
                value: oneStepOn,
                onChanged: (bool val) =>
                    _ehSettingService.isFavLongTap.value = val,
              ),
            ),
            EhCupertinoListTile(
              key: const ValueKey<String>('eh-setting-fav-rule-row'),
              title: Text(L10n.of(context).fav_rule_title),
              subtitle: Text(L10n.of(context).fav_rule_entry_desc),
              additionalInfo: Text(statusText),
              trailing: const CupertinoListTileChevron(),
              onTap: () {
                Get.toNamed(
                  EHRoutes.favRuleSetting,
                  id: detailNavigatorId,
                );
              },
            ),
          ],
        );
      }),

      SliverCupertinoListSection.listInsetGrouped(
          footer: Text(L10n.of(context).clipboard_detection_desc),
          children: [
            EhCupertinoListTile(
              title: Text(L10n.of(context).clipboard_detection),
              trailing: Obx(() {
                return CupertinoSwitch(
                  value: _ehSettingService.isClipboardLink.value,
                  onChanged: (bool val) =>
                      _ehSettingService.isClipboardLink.value = val,
                );
              }),
            ),
          ]),
    ]);
  }
}
