import 'dart:async';

import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/service/dawn_reward_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/widget/cupertino/list_tile.dart';
import 'package:eros_fe/widget/daily_reward_badge.dart';
import 'package:eros_fe/widget/eh_svg_icon.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';

/// Account-page row for E-Hentai's automatic `Dawn of a New Day` daily reward,
/// placed directly below `ImageLimitTile` inside the unified Account Assets &
/// Status card.
///
/// - Left row body (`minHeight >= 52pt`) triggers `checkAndClaim(force: true)`
///   when tapped in the `pending` (and not `isChecking`) state.
/// - Right `CupertinoSwitch` lives in its own isolated `44×44pt` hit target so
///   toggling auto-claim never accidentally triggers a manual check-in.
class DailyRewardTile extends StatefulWidget {
  const DailyRewardTile({
    super.key,
    this.service,
    this.settingService,
  });

  final DawnRewardService? service;
  final EhSettingService? settingService;

  @override
  State<DailyRewardTile> createState() => _DailyRewardTileState();
}

class _DailyRewardTileState extends State<DailyRewardTile> {
  bool _pressed = false;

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

      final dawnSvc = widget.service ?? DawnRewardService.ensure();
      final setting = widget.settingService ?? Get.find<EhSettingService>();
      final enabled = setting.autoClaimDawnObs.value;
      final isChecking = dawnSvc.isChecking.value;
      final record = dawnSvc.currentRecord.value;
      final status = enabled ? dawnSvc.currentDayStatus() : DawnDayStatus.off;
      final l10n = L10n.of(context);
      final palette = ehTheme.palette;
      final disableAnimations = MediaQuery.disableAnimationsOf(context);

      final bool canTapToCheck =
          enabled && status == DawnDayStatus.pending && !isChecking;

      final baseStyle = CupertinoTheme.of(context).textTheme.textStyle;
      final titleStyle = baseStyle.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: palette.text1.resolveFrom(context),
      );
      final subStyle = baseStyle.copyWith(
        fontSize: 13,
        height: 1.35,
        color: palette.text2.resolveFrom(context),
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      );

      final Color claimedFg = DailyRewardColors.claimedFg.resolveFrom(context);
      final Color pendingFg = DailyRewardColors.pendingFg.resolveFrom(context);
      final Color mutedFg = palette.text3.resolveFrom(context);

      final Widget titleIcon;
      final Widget subtitleWidget;

      if (isChecking) {
        titleIcon = CupertinoActivityIndicator(
          radius: 6.5,
          animating: !disableAnimations,
        );
        subtitleWidget = Text(
          l10n.daily_reward_checking,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: subStyle,
        );
      } else {
        switch (status) {
          case DawnDayStatus.off:
            titleIcon = EhSvgIcon(
              CupertinoIcons.sunrise,
              size: 14,
              color: mutedFg,
            );
            subtitleWidget = Text(
              l10n.daily_reward_off,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: subStyle,
            );
          case DawnDayStatus.claimed:
            titleIcon = EhSvgIcon(
              CupertinoIcons.sunrise,
              size: 14,
              color: claimedFg,
            );
            final timeStr = record?.claimedAt != null
                ? formatLocalHourMinute(record!.claimedAt!)
                : formatDawnLocalResetTime(dawnSvc.now);
            final items = record?.reward?.summary ?? '';
            if (items.isNotEmpty) {
              subtitleWidget = Text.rich(
                TextSpan(
                  style: subStyle,
                  children: <InlineSpan>[
                    TextSpan(text: '${l10n.daily_reward_claimed(timeStr)}\n'),
                    TextSpan(
                      text: items,
                      style: TextStyle(
                        color: claimedFg,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              );
            } else {
              subtitleWidget = Text(
                l10n.daily_reward_claimed(timeStr),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: subStyle,
              );
            }
          case DawnDayStatus.elsewhere:
            titleIcon = EhSvgIcon(
              CupertinoIcons.sunrise,
              size: 14,
              color: claimedFg,
            );
            subtitleWidget = Text(
              l10n.daily_reward_elsewhere,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: subStyle,
            );
          case DawnDayStatus.pending:
            titleIcon = EhSvgIcon(
              CupertinoIcons.sunrise,
              size: 14,
              color: pendingFg,
            );
            subtitleWidget = Text(
              l10n.daily_reward_pending_tap(
                formatDawnLocalResetTime(dawnSvc.now),
              ),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: subStyle.copyWith(
                color: pendingFg,
                fontWeight: FontWeight.w500,
              ),
            );
        }
      }

      final Color pressedBg = _pressed && canTapToCheck
          ? palette.fillPressed.resolveFrom(context)
          : const Color(0x00000000);

      return ConstrainedBox(
        key: const ValueKey<String>('daily-reward-tile'),
        constraints: const BoxConstraints(minHeight: kSettingRowMinHeight),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Semantics(
                button: canTapToCheck,
                enabled: canTapToCheck ? true : null,
                child: GestureDetector(
                  key: const ValueKey<String>('daily-reward-row-action'),
                  behavior: HitTestBehavior.opaque,
                  onTapDown: canTapToCheck
                      ? (_) => setState(() => _pressed = true)
                      : null,
                  onTapUp: canTapToCheck
                      ? (_) => setState(() => _pressed = false)
                      : null,
                  onTapCancel: _pressed
                      ? () => setState(() => _pressed = false)
                      : null,
                  onTap: canTapToCheck
                      ? () => unawaited(dawnSvc.checkAndClaim(force: true))
                      : null,
                  child: ColoredBox(
                    color: pressedBg,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: kSettingRowMinHeight,
                      ),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          16,
                          10,
                          8,
                          10,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Flexible(
                                  child: Text(
                                    l10n.daily_reward,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: titleStyle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                ExcludeSemantics(child: titleIcon),
                              ],
                            ),
                            const SizedBox(height: 2),
                            subtitleWidget,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 10),
              child: Semantics(
                container: true,
                label: l10n.daily_reward,
                toggled: enabled,
                onTap: () {
                  setting.autoClaimDawn = !enabled;
                },
                child: GestureDetector(
                  key: const ValueKey<String>('daily-reward-switch-hit-area'),
                  excludeFromSemantics: true,
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    setting.autoClaimDawn = !enabled;
                  },
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    child: Center(
                      child: ExcludeSemantics(
                        child: CupertinoSwitch(
                          key: const ValueKey<String>('daily-reward-switch'),
                          value: enabled,
                          onChanged: (bool val) {
                            setting.autoClaimDawn = val;
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    });
  }
}
