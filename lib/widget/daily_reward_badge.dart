import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/service/dawn_reward_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/widget/eh_svg_icon.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';

/// Shared semantic colors for daily check-in status across `DailyRewardBadge`
/// and `DailyRewardTile` in both Light and Dark themes.
abstract final class DailyRewardColors {
  static const CupertinoDynamicColor claimedFg =
      CupertinoDynamicColor.withBrightness(
        debugLabel: 'ehDawnClaimedFg',
        color: Color(0xFF1F8A4C),
        darkColor: Color(0xFF52CC84),
      );

  static const CupertinoDynamicColor claimedBg =
      CupertinoDynamicColor.withBrightness(
        debugLabel: 'ehDawnClaimedBg',
        color: Color(0x1F1F8A4C),
        darkColor: Color(0x293FA86B),
      );

  static const CupertinoDynamicColor claimedBorder =
      CupertinoDynamicColor.withBrightness(
        debugLabel: 'ehDawnClaimedBorder',
        color: Color(0x3D1F8A4C),
        darkColor: Color(0x523FA86B),
      );

  static const CupertinoDynamicColor pendingFg =
      CupertinoDynamicColor.withBrightness(
        debugLabel: 'ehDawnPendingFg',
        color: Color(0xFFB26A00),
        darkColor: Color(0xFFF0AE42),
      );

  static const CupertinoDynamicColor pendingBg =
      CupertinoDynamicColor.withBrightness(
        debugLabel: 'ehDawnPendingBg',
        color: Color(0x21E89614),
        darkColor: Color(0x29E39A2A),
      );

  static const CupertinoDynamicColor pendingBorder =
      CupertinoDynamicColor.withBrightness(
        debugLabel: 'ehDawnPendingBorder',
        color: Color(0x42E89614),
        darkColor: Color(0x57E39A2A),
      );
}

bool _resolveAutoClaimEnabled({
  required DawnRewardService dawnSvc,
  EhSettingService? settingService,
}) {
  final setting =
      settingService ??
      (Get.isRegistered<EhSettingService>()
          ? Get.find<EhSettingService>()
          : null);
  if (setting != null) {
    try {
      return setting.autoClaimDawnObs.value;
    } on Object {
      // Fallback for test stubs that omit autoClaimDawnObs.
    }
  }
  return dawnSvc.isEnabled;
}

/// Shared compact status pill for E-Hentai's `Dawn of a New Day` daily reward,
/// shown beside the signed-in username on Settings Home and Split Settings
/// master column.
///
/// Merges `claimed` and `elsewhere` into a single green "checked in" state so
/// source details are never exposed in the badge. Wrapped in [ExcludeSemantics];
/// parent rows append [semanticSummary] to their accessible label.
class DailyRewardBadge extends StatelessWidget {
  const DailyRewardBadge({
    super.key,
    this.service,
    this.settingService,
    this.margin = EdgeInsets.zero,
  });

  final DawnRewardService? service;
  final EhSettingService? settingService;

  /// Optional outer spacing applied only when the badge is visible (so `off`
  /// renders zero width).
  final EdgeInsetsGeometry margin;

  /// Returns a localized, screen-reader-friendly status phrase for the parent
  /// account row, or `null` when signed out or auto-claim is disabled.
  static String? semanticSummary(
    BuildContext context, {
    DawnRewardService? service,
    EhSettingService? settingService,
  }) {
    if (Get.isRegistered<UserController>()) {
      final userCtrl = Get.find<UserController>();
      userCtrl.user.value;
      if (!userCtrl.isLogin) {
        return null;
      }
    }
    final dawnSvc = service ?? DawnRewardService.ensure();
    final enabled = _resolveAutoClaimEnabled(
      dawnSvc: dawnSvc,
      settingService: settingService,
    );
    if (!enabled) {
      return null;
    }
    final isChecking = dawnSvc.isChecking.value;
    dawnSvc.currentRecord.value;
    final l10n = L10n.of(context);
    if (isChecking) {
      return '${l10n.daily_reward}: ${l10n.daily_reward_badge_checking}';
    }
    final status = dawnSvc.currentDayStatus();
    switch (status) {
      case DawnDayStatus.off:
        return null;
      case DawnDayStatus.claimed:
      case DawnDayStatus.elsewhere:
        return '${l10n.daily_reward}: ${l10n.daily_reward_badge_claimed}';
      case DawnDayStatus.pending:
        return '${l10n.daily_reward}: ${l10n.daily_reward_badge_pending}';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (Get.isRegistered<UserController>()) {
        final userCtrl = Get.find<UserController>();
        userCtrl.user.value;
        if (!userCtrl.isLogin) {
          return const SizedBox.shrink();
        }
      }

      final dawnSvc = service ?? DawnRewardService.ensure();
      final enabled = _resolveAutoClaimEnabled(
        dawnSvc: dawnSvc,
        settingService: settingService,
      );
      if (!enabled) {
        return const SizedBox.shrink();
      }

      final isChecking = dawnSvc.isChecking.value;
      dawnSvc.currentRecord.value;
      final status = dawnSvc.currentDayStatus();
      if (!isChecking && status == DawnDayStatus.off) {
        return const SizedBox.shrink();
      }

      final l10n = L10n.of(context);
      final palette = ehTheme.palette;
      final disableAnimations = MediaQuery.disableAnimationsOf(context);
      final badgeScaler = MediaQuery.textScalerOf(
        context,
      ).clamp(maxScaleFactor: 1.35);

      final Color fg;
      final Color bg;
      final Color border;
      final Widget leadingIcon;
      final String label;

      if (isChecking) {
        fg = palette.text2.resolveFrom(context);
        bg = palette.fill.resolveFrom(context);
        border = palette.hairline.resolveFrom(context);
        leadingIcon = CupertinoActivityIndicator(
          radius: 5.5,
          animating: !disableAnimations,
        );
        label = l10n.daily_reward_badge_checking;
      } else if (status == DawnDayStatus.claimed ||
          status == DawnDayStatus.elsewhere) {
        fg = DailyRewardColors.claimedFg.resolveFrom(context);
        bg = DailyRewardColors.claimedBg.resolveFrom(context);
        border = DailyRewardColors.claimedBorder.resolveFrom(context);
        leadingIcon = EhSvgIcon(
          CupertinoIcons.sunrise,
          size: 12,
          color: fg,
        );
        label = l10n.daily_reward_badge_claimed;
      } else {
        fg = DailyRewardColors.pendingFg.resolveFrom(context);
        bg = DailyRewardColors.pendingBg.resolveFrom(context);
        border = DailyRewardColors.pendingBorder.resolveFrom(context);
        leadingIcon = EhSvgIcon(
          CupertinoIcons.sunrise,
          size: 12,
          color: fg,
        );
        label = l10n.daily_reward_badge_pending;
      }

      return ExcludeSemantics(
        child: Padding(
          padding: margin,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: 22,
              maxWidth: 156,
            ),
            child: DecoratedBox(
              key: const ValueKey<String>('daily-reward-badge'),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: border, width: 1.0),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    leadingIcon,
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textScaler: badgeScaler,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          height: 1.1,
                          letterSpacing: 0.1,
                          color: fg,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}
