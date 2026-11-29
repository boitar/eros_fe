import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/service/dawn_reward_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/widget/cupertino/list_tile.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';

/// Settings row for E-Hentai's automatic `Dawn of a New Day` daily reward,
/// placed directly below `ImageLimitTile` in E-Hentai Settings.
class DailyRewardTile extends StatelessWidget {
  const DailyRewardTile({
    super.key,
    this.service,
    this.settingService,
  });

  final DawnRewardService? service;
  final EhSettingService? settingService;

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
      final setting = settingService ?? Get.find<EhSettingService>();
      final enabled = setting.autoClaimDawnObs.value;
      final record = dawnSvc.currentRecord.value;
      final status = enabled ? dawnSvc.currentDayStatus() : DawnDayStatus.off;
      final l10n = L10n.of(context);
      final palette = ehTheme.palette;
      final subStyle = CupertinoTheme.of(context).textTheme.textStyle.copyWith(
        fontSize: 13,
        color: palette.text2.resolveFrom(context),
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      );

      final String subtitleText;
      switch (status) {
        case DawnDayStatus.off:
          subtitleText = l10n.daily_reward_off;
        case DawnDayStatus.claimed:
          final timeStr = record?.claimedAt != null
              ? formatLocalHourMinute(record!.claimedAt!)
              : formatDawnLocalResetTime(dawnSvc.now);
          final items = record?.reward?.summary ?? '';
          subtitleText = items.isNotEmpty
              ? l10n.daily_reward_claimed_with_items(timeStr, items)
              : l10n.daily_reward_claimed(timeStr);
        case DawnDayStatus.pending:
          subtitleText = l10n.daily_reward_pending(
            formatDawnLocalResetTime(dawnSvc.now),
          );
        case DawnDayStatus.elsewhere:
          subtitleText = l10n.daily_reward_elsewhere;
      }

      return ConstrainedBox(
        key: const ValueKey<String>('daily-reward-tile'),
        constraints: const BoxConstraints(minHeight: kSettingRowMinHeight),
        child: EhCupertinoListTile(
          title: Text(l10n.daily_reward),
          subtitle: Text(
            subtitleText,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: subStyle,
          ),
          trailing: CupertinoSwitch(
            key: const ValueKey<String>('daily-reward-switch'),
            value: enabled,
            onChanged: (bool val) {
              setting.autoClaimDawn = val;
            },
          ),
        ),
      );
    });
  }
}
