import 'package:eros_fe/common/controller/update_controller.dart';
import 'package:eros_fe/common/model/app_version_info.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/const/eh_palette.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/widget/daily_reward_badge.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';

/// Shared semantic colors for app version channels and update status across
/// Settings Home, Split Settings, AboutPage, TopBanner, and UpdateReleaseSheet.
abstract final class AppUpdateColors {
  static const CupertinoDynamicColor stableFg = EhPalette.accent;
  static const CupertinoDynamicColor stableBg = EhPalette.accentSoft;
  static const CupertinoDynamicColor stableBorder =
      CupertinoDynamicColor.withBrightness(
        debugLabel: 'ehUpdateStableBorder',
        color: Color(0x474A5BD8),
        darkColor: Color(0x5C8C9AFF),
      );

  static const CupertinoDynamicColor nightlyFg = DailyRewardColors.pendingFg;
  static const CupertinoDynamicColor nightlyBg = DailyRewardColors.pendingBg;
  static const CupertinoDynamicColor nightlyBorder =
      DailyRewardColors.pendingBorder;

  static const CupertinoDynamicColor upToDateFg = DailyRewardColors.claimedFg;
  static const CupertinoDynamicColor upToDateBg = DailyRewardColors.claimedBg;
  static const CupertinoDynamicColor upToDateBorder =
      DailyRewardColors.claimedBorder;

  static const CupertinoDynamicColor errorFg =
      CupertinoDynamicColor.withBrightness(
        debugLabel: 'ehUpdateErrorFg',
        color: Color(0xFFC9353B),
        darkColor: Color(0xFFFF7B73),
      );

  static const CupertinoDynamicColor errorBg =
      CupertinoDynamicColor.withBrightness(
        debugLabel: 'ehUpdateErrorBg',
        color: Color(0x1CC9353B),
        darkColor: Color(0x29FF6961),
      );

  static const CupertinoDynamicColor errorBorder =
      CupertinoDynamicColor.withBrightness(
        debugLabel: 'ehUpdateErrorBorder',
        color: Color(0x42C9353B),
        darkColor: Color(0x5CFF6961),
      );

  static const CupertinoDynamicColor updateDot =
      CupertinoDynamicColor.withBrightness(
        debugLabel: 'ehUpdateDot',
        color: Color(0xFFE5484D),
        darkColor: Color(0xFFFF5750),
      );

  static String channelLabel(BuildContext context, AppReleaseChannel channel) {
    final l10n = L10n.of(context);
    return switch (channel) {
      AppReleaseChannel.stable => l10n.version_channel_stable,
      AppReleaseChannel.nightly => l10n.version_channel_nightly,
      AppReleaseChannel.dev => l10n.version_channel_dev,
    };
  }
}

/// Compact rounded pill identifying a build or release channel
/// (`Stable` / `Nightly` / `Dev`).
class AppChannelPill extends StatelessWidget {
  const AppChannelPill({
    super.key,
    required this.channel,
    this.compact = false,
  });

  final AppReleaseChannel channel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = ehTheme.palette;
    final (Color fg, Color bg, Color border) = switch (channel) {
      AppReleaseChannel.stable => (
        AppUpdateColors.stableFg.resolveFrom(context),
        AppUpdateColors.stableBg.resolveFrom(context),
        AppUpdateColors.stableBorder.resolveFrom(context),
      ),
      AppReleaseChannel.nightly => (
        AppUpdateColors.nightlyFg.resolveFrom(context),
        AppUpdateColors.nightlyBg.resolveFrom(context),
        AppUpdateColors.nightlyBorder.resolveFrom(context),
      ),
      AppReleaseChannel.dev => (
        palette.text2.resolveFrom(context),
        palette.fill.resolveFrom(context),
        palette.hairline.resolveFrom(context),
      ),
    };
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border, width: 0.9),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 6.5 : 8,
          vertical: compact ? 2 : 3,
        ),
        child: Text(
          AppUpdateColors.channelLabel(context, channel),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textScaler: scaler,
          style: TextStyle(
            fontSize: compact ? 10.5 : 11.5,
            fontWeight: FontWeight.w600,
            height: 1.1,
            letterSpacing: 0.1,
            color: fg,
          ),
        ),
      ),
    );
  }
}

/// Scheme A update notification badge: coral red dot + semantic channel pill
/// (`可更新` / `Update`), sharing the exact 22pt stadium shape of
/// `DailyRewardBadge`.
class AppUpdateBadge extends StatelessWidget {
  const AppUpdateBadge({
    super.key,
    required this.isPrerelease,
    this.margin = EdgeInsets.zero,
  });

  final bool isPrerelease;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final fg = (isPrerelease
            ? AppUpdateColors.nightlyFg
            : AppUpdateColors.stableFg)
        .resolveFrom(context);
    final bg = (isPrerelease
            ? AppUpdateColors.nightlyBg
            : AppUpdateColors.stableBg)
        .resolveFrom(context);
    final border = (isPrerelease
            ? AppUpdateColors.nightlyBorder
            : AppUpdateColors.stableBorder)
        .resolveFrom(context);
    final dot = AppUpdateColors.updateDot.resolveFrom(context);
    final surface = ehTheme.palette.surface.resolveFrom(context);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);

    return ExcludeSemantics(
      child: Padding(
        padding: margin,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 22, maxWidth: 132),
          child: DecoratedBox(
            key: const ValueKey<String>('app-update-badge'),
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
                  Container(
                    key: const ValueKey<String>('app-update-badge-dot'),
                    width: 6.5,
                    height: 6.5,
                    decoration: BoxDecoration(
                      color: dot,
                      shape: BoxShape.circle,
                      boxShadow: <BoxShadow>[
                        BoxShadow(color: surface, spreadRadius: 1.0),
                      ],
                    ),
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      L10n.of(context).update_available_badge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textScaler: scaler,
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
  }
}

/// Trailing/subtitle version + update status slot for the Settings "About" row
/// across single-column iOS, Android, and split-pane master columns.
class AppSettingVersionStatus extends StatelessWidget {
  const AppSettingVersionStatus({
    super.key,
    this.controller,
    this.compact = false,
    this.fontSize = 14,
  });

  final UpdateController? controller;
  final bool compact;
  final double fontSize;

  static UpdateController? _maybeFindController(UpdateController? explicit) {
    if (explicit != null) {
      return explicit;
    }
    return Get.isRegistered<UpdateController>()
        ? Get.find<UpdateController>()
        : null;
  }

  /// Wraps [builder] in an [Obx] when [UpdateController] is registered so
  /// parent rows (including Android tiles) rebuild accessibility semantics
  /// whenever update status or ignored state changes.
  static Widget observe(
    Widget Function() builder, {
    UpdateController? controller,
  }) {
    final ctrl = _maybeFindController(controller);
    if (ctrl == null) {
      return builder();
    }
    return Obx(() {
      // Subscribe explicitly to reactive update fields.
      ctrl.checkState.value;
      ctrl.latestRelease.value;
      ctrl.hasUnignoredUpdate;
      ctrl.ignoredTag;
      return builder();
    });
  }

  /// Screen-reader summary for the parent Settings row.
  static String semanticValue(
    BuildContext context, {
    UpdateController? controller,
  }) {
    final ctrl = _maybeFindController(controller);
    final info = ctrl?.currentVersionInfo ?? AppVersionInfo.current();
    if (ctrl != null && ctrl.hasUnignoredUpdate) {
      final latest = ctrl.latestRelease.value;
      if (latest != null) {
        return '${info.displayVersion}, ${L10n.of(context).update_available_title(latest.version)}';
      }
    }
    if (info.channel == AppReleaseChannel.nightly) {
      return '${AppUpdateColors.channelLabel(context, info.channel)} ${info.displayVersion}';
    }
    return info.displayVersion;
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _maybeFindController(controller);
    if (ctrl == null) {
      return _buildContent(
        context,
        info: AppVersionInfo.current(),
        unignoredRelease: null,
      );
    }
    return Obx(() {
      ctrl.checkState.value;
      ctrl.ignoredTag;
      final info = ctrl.currentVersionInfo;
      final unignored = ctrl.hasUnignoredUpdate ? ctrl.latestRelease.value : null;
      return _buildContent(
        context,
        info: info,
        unignoredRelease: unignored,
      );
    });
  }

  Widget _buildContent(
    BuildContext context, {
    required AppVersionInfo info,
    required UpdateReleaseInfo? unignoredRelease,
  }) {
    if (unignoredRelease != null) {
      return AppUpdateBadge(isPrerelease: unignoredRelease.isPrerelease);
    }
    final palette = ehTheme.palette;
    final textStyle = TextStyle(
      fontSize: fontSize,
      color: palette.text2.resolveFrom(context),
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final verText = info.compactDisplayVersion(abbreviateNightly: compact);

    if (info.channel == AppReleaseChannel.nightly) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const AppChannelPill(
            channel: AppReleaseChannel.nightly,
            compact: true,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              verText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textStyle,
            ),
          ),
        ],
      );
    }

    return Text(
      verText,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: textStyle,
    );
  }
}
