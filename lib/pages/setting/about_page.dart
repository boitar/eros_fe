import 'dart:async';

import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/controller/update_controller.dart';
import 'package:eros_fe/common/model/app_version_info.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/component/setting/android_setting_group.dart';
import 'package:eros_fe/component/setting/setting_scaffold.dart';
import 'package:eros_fe/const/eh_palette.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/widget/app_update_badge.dart';
import 'package:eros_fe/widget/update_release_sheet.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:sliver_tools/sliver_tools.dart';
import 'package:url_launcher/url_launcher_string.dart';

bool get _useAndroidSettingCards =>
    PlatformCapabilities.hostPlatform == TargetPlatform.android;

class AboutPage extends StatefulWidget {
  const AboutPage({
    super.key,
    this.controller,
    this.urlLauncher,
    this.onOpenLicense,
  });

  final UpdateController? controller;
  final UpdateUrlLauncher? urlLauncher;
  final VoidCallback? onOpenLicense;

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  bool _copied = false;
  Timer? _copyResetTimer;

  UpdateController get _updateController =>
      widget.controller ?? UpdateController.ensure();

  @override
  void dispose() {
    _copyResetTimer?.cancel();
    super.dispose();
  }

  Future<void> _copyVersionInfo(BuildContext context, AppVersionInfo info) async {
    final l10n = L10n.of(context);
    final summary = info.copyableSummary(
      appName: l10n.app_title,
      channelLabel: AppUpdateColors.channelLabel(context, info.channel),
      platformLabel: _platformDisplayName(),
    );
    await Clipboard.setData(ClipboardData(text: summary));
    unawaited(HapticFeedback.selectionClick());
    if (!mounted || !context.mounted) {
      return;
    }
    _copyResetTimer?.cancel();
    setState(() => _copied = true);
    _copyResetTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) {
        setState(() => _copied = false);
      }
    });
    if (Get.context != null) {
      try {
        showActionToast(
          l10n.version_info_copied,
          context: context,
          duration: const Duration(seconds: 2),
        );
      } on Object {
        // Inline button checkmark feedback already confirms the copy.
      }
    }
  }

  String? _platformDisplayName() {
    return switch (PlatformCapabilities.hostPlatform) {
      TargetPlatform.iOS => 'iOS',
      TargetPlatform.android => 'Android',
      TargetPlatform.macOS => 'macOS',
      TargetPlatform.windows => 'Windows',
      TargetPlatform.linux => 'Linux',
      TargetPlatform.fuchsia => 'Fuchsia',
      null => null,
    };
  }

  Future<void> _handleUpdateRowTap(BuildContext context) async {
    final ctrl = _updateController;
    if (ctrl.isChecking) {
      return;
    }
    final release = ctrl.latestRelease.value;
    if (ctrl.hasUpdate && release != null) {
      await showUpdateReleaseSheet(
        context,
        release: release,
        controller: ctrl,
        urlLauncher: widget.urlLauncher,
      );
      return;
    }
    final state = await ctrl.checkUpdate(force: true);
    if (!context.mounted) {
      return;
    }
    final nextRelease = ctrl.latestRelease.value;
    if (state == UpdateCheckState.updateAvailable &&
        nextRelease != null &&
        ctrl.hasUnignoredUpdate) {
      await showUpdateReleaseSheet(
        context,
        release: nextRelease,
        controller: ctrl,
        urlLauncher: widget.urlLauncher,
      );
    }
  }

  Future<void> _openGithubReleases() async {
    final launcher = widget.urlLauncher;
    if (launcher != null) {
      await launcher(kGithubReleasesPageUrl);
      return;
    }
    await launchUrlString(
      kGithubReleasesPageUrl,
      mode: LaunchMode.externalApplication,
    );
  }

  void _openLicense() {
    final callback = widget.onOpenLicense;
    if (callback != null) {
      callback();
      return;
    }
    Get.toNamed(EHRoutes.license);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final ctrl = _updateController;

    return SettingScaffold(
      title: l10n.about,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          SliverSafeArea(
            sliver: MultiSliver(
              children: <Widget>[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                  sliver: SliverToBoxAdapter(
                    child: Obx(() {
                      // Observe controller updates if version info is reactive.
                      ctrl.checkState.value;
                      final info = ctrl.currentVersionInfo;
                      return _AboutIdentityCard(
                        info: info,
                        copied: _copied,
                        onCopy: () => unawaited(_copyVersionInfo(context, info)),
                      );
                    }),
                  ),
                ),
                _buildSection(
                  header: l10n.about_section_update,
                  children: <Widget>[
                    _UpdateStatusRow(
                      controller: ctrl,
                      onTap: () => unawaited(_handleUpdateRowTap(context)),
                    ),
                    _NightlyChannelToggleRow(controller: ctrl),
                  ],
                ),
                _buildSection(
                  header: l10n.about_section_project,
                  children: <Widget>[
                    _AboutLinkRow(
                      rowKey: const ValueKey<String>(
                        'about-github-releases-row',
                      ),
                      icon: CupertinoIcons.globe,
                      title: l10n.about_github_releases,
                      subtitle: '$kGithubRepoOwner/$kGithubRepoName',
                      trailingIcon: CupertinoIcons.arrow_up_right_square,
                      onTap: () => unawaited(_openGithubReleases()),
                    ),
                    _AboutLinkRow(
                      rowKey: const ValueKey<String>('about-license-row'),
                      icon: CupertinoIcons.doc_text,
                      title: l10n.license,
                      onTap: _openLicense,
                    ),
                  ],
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 28)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection({
    required String header,
    required List<Widget> children,
  }) {
    if (_useAndroidSettingCards) {
      return SliverToBoxAdapter(
        child: AndroidSettingGroup(header: header, children: children),
      );
    }
    return SliverCupertinoListSection.listInsetGrouped(
      header: Text(header),
      hasLeading: false,
      children: children,
    );
  }
}

/// Top brand identity & version verification card, replacing the generic
/// [SliverSettingCategoryHero] on split views to eliminate duplicate headers.
class _AboutIdentityCard extends StatelessWidget {
  const _AboutIdentityCard({
    required this.info,
    required this.copied,
    required this.onCopy,
  });

  final AppVersionInfo info;
  final bool copied;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final palette = ehTheme.palette;
    final dark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final text1 = palette.text1.resolveFrom(context);
    final text2 = palette.text2.resolveFrom(context);
    final fill = palette.fill.resolveFrom(context);
    final hairline = palette.hairline.resolveFrom(context);
    final baseStyle = CupertinoTheme.of(context).textTheme.textStyle;

    final copyFg = copied
        ? AppUpdateColors.upToDateFg.resolveFrom(context)
        : text1;
    final copyBg = copied
        ? AppUpdateColors.upToDateBg.resolveFrom(context)
        : fill;
    final copyBorder = copied
        ? AppUpdateColors.upToDateBorder.resolveFrom(context)
        : hairline;

    final metaChips = <Widget>[
      if (info.buildNumber.isNotEmpty)
        _MetaChip(label: 'Build ${info.buildNumber}'),
      if (info.shortCommitSha != null)
        _MetaChip(
          icon: CupertinoIcons.chevron_left_slash_chevron_right,
          label: info.shortCommitSha!,
        ),
      if (info.formattedBuildDate != null)
        _MetaChip(label: info.formattedBuildDate!),
      if (info.buildModeLabel.isNotEmpty)
        _MetaChip(label: info.buildModeLabel),
    ];

    return DecoratedBox(
      key: const ValueKey<String>('about-identity-card'),
      decoration: ShapeDecoration(
        color: palette.surface.resolveFrom(context),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(kInsetGroupedSectionRadius),
          side: BorderSide(color: hairline, width: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                ExcludeSemantics(
                  child: EhFeAppLogo(
                    size: 54,
                    style: dark
                        ? EhFeLogoStyle.darkGlass
                        : EhFeLogoStyle.lightGlass,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 7,
                        runSpacing: 4,
                        children: <Widget>[
                          Text(
                            l10n.app_title,
                            style: baseStyle.copyWith(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                              color: text1,
                            ),
                          ),
                          AppChannelPill(channel: info.channel),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'v${info.displayVersion}',
                        key: const ValueKey<String>('about-display-version'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: baseStyle.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.15,
                          color: text1,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Semantics(
                  button: true,
                  label: copied
                      ? l10n.version_info_copied
                      : l10n.copy_version_info,
                  child: GestureDetector(
                    key: const ValueKey<String>('about-copy-version-button'),
                    behavior: HitTestBehavior.opaque,
                    onTap: onCopy,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        decoration: BoxDecoration(
                          color: copyBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: copyBorder, width: 0.75),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            ExcludeSemantics(
                              child: EhSvgIcon(
                                copied
                                    ? CupertinoIcons.checkmark
                                    : CupertinoIcons.doc_on_doc,
                                size: 15,
                                color: copyFg,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              copied
                                  ? l10n.version_copied_short
                                  : l10n.copy_version_info,
                              style: baseStyle.copyWith(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: copyFg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (metaChips.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              Container(
                height: 0.5,
                color: EhPalette.separator.resolveFrom(context),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: metaChips,
              ),
            ] else ...<Widget>[
              const SizedBox(height: 8),
              Text(
                'An unofficial e-hentai app',
                style: baseStyle.copyWith(fontSize: 12.5, color: text2),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.label, this.icon});

  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final palette = ehTheme.palette;
    final text2 = palette.text2.resolveFrom(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.fill.resolveFrom(context),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              ExcludeSemantics(
                child: EhSvgIcon(icon!, size: 12, color: text2),
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: text2,
                fontFamilyFallback: EHConst.monoFontFamilyFallback,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UpdateStatusRow extends StatefulWidget {
  const _UpdateStatusRow({
    required this.controller,
    required this.onTap,
  });

  final UpdateController controller;
  final VoidCallback onTap;

  @override
  State<_UpdateStatusRow> createState() => _UpdateStatusRowState();
}

class _UpdateStatusRowState extends State<_UpdateStatusRow> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final ctrl = widget.controller;
      final state = ctrl.checkState.value;
      final release = ctrl.latestRelease.value;
      final isIgnored = ctrl.isCurrentUpdateIgnored;
      final hasUnignored = ctrl.hasUnignoredUpdate;
      final includeNightly = ctrl.receiveNightlyUpdates;
      final l10n = L10n.of(context);
      final palette = ehTheme.palette;
      final text1 = palette.text1.resolveFrom(context);
      final text2 = palette.text2.resolveFrom(context);
      final text3 = palette.text3.resolveFrom(context);
      final baseStyle = CupertinoTheme.of(context).textTheme.textStyle;
      final disableAnimations = MediaQuery.disableAnimationsOf(context);

      final Color iconFg;
      final Color iconBg;
      final Widget iconChild;
      final String title;
      final String subtitle;
      final String? ctaLabel;
      final Color? ctaBg;
      final Color? ctaFg;
      final Color? ctaBorder;
      final Color? highlightBg;
      final bool showRedDot;

      if (state == UpdateCheckState.checking) {
        iconFg = text2;
        iconBg = palette.fill.resolveFrom(context);
        iconChild = CupertinoActivityIndicator(
          radius: 8,
          animating: !disableAnimations,
        );
        title = l10n.update_checking;
        subtitle = l10n.update_checking_subtitle;
        ctaLabel = null;
        ctaBg = null;
        ctaFg = null;
        ctaBorder = null;
        highlightBg = null;
        showRedDot = false;
      } else if (hasUnignored && release != null) {
        final nightly = release.isPrerelease;
        iconFg = (nightly
                ? AppUpdateColors.nightlyFg
                : AppUpdateColors.stableFg)
            .resolveFrom(context);
        iconBg = (nightly
                ? AppUpdateColors.nightlyBg
                : AppUpdateColors.stableBg)
            .resolveFrom(context);
        iconChild = EhSvgIcon(
          nightly
              ? CupertinoIcons.lab_flask
              : CupertinoIcons.arrow_up_circle,
          size: 19,
          color: iconFg,
        );
        title = l10n.update_available_title(release.version);
        final date = release.formattedPublishedDate;
        subtitle = date != null
            ? l10n.update_released_subtitle(date)
            : l10n.update_view_details;
        ctaLabel = l10n.update_view_details;
        ctaBg = nightly
            ? AppUpdateColors.nightlyBg.resolveFrom(context)
            : EhPalette.accent.resolveFrom(context);
        ctaFg = nightly
            ? AppUpdateColors.nightlyFg.resolveFrom(context)
            : EhPalette.onAccent.resolveFrom(context);
        ctaBorder = nightly
            ? AppUpdateColors.nightlyBorder.resolveFrom(context)
            : null;
        highlightBg = nightly
            ? AppUpdateColors.nightlyBg.resolveFrom(context)
            : AppUpdateColors.stableBg.resolveFrom(context);
        showRedDot = true;
      } else if (isIgnored && release != null) {
        iconFg = text3;
        iconBg = palette.fill.resolveFrom(context);
        iconChild = EhSvgIcon(
          CupertinoIcons.bell_slash,
          size: 18,
          color: iconFg,
        );
        title = l10n.update_ignored_version(release.version);
        subtitle = l10n.update_ignored_subtitle;
        ctaLabel = l10n.update_view_short;
        ctaBg = palette.fill.resolveFrom(context);
        ctaFg = text1;
        ctaBorder = palette.hairline.resolveFrom(context);
        highlightBg = null;
        showRedDot = false;
      } else if (state == UpdateCheckState.error) {
        iconFg = AppUpdateColors.errorFg.resolveFrom(context);
        iconBg = AppUpdateColors.errorBg.resolveFrom(context);
        iconChild = EhSvgIcon(
          CupertinoIcons.wifi_slash,
          size: 18,
          color: iconFg,
        );
        title = l10n.update_check_failed;
        subtitle = l10n.update_tap_to_retry;
        ctaLabel = l10n.update_retry;
        ctaBg = AppUpdateColors.errorBg.resolveFrom(context);
        ctaFg = AppUpdateColors.errorFg.resolveFrom(context);
        ctaBorder = AppUpdateColors.errorBorder.resolveFrom(context);
        highlightBg = null;
        showRedDot = false;
      } else if (state == UpdateCheckState.upToDate) {
        iconFg = AppUpdateColors.upToDateFg.resolveFrom(context);
        iconBg = AppUpdateColors.upToDateBg.resolveFrom(context);
        iconChild = EhSvgIcon(
          CupertinoIcons.checkmark_circle,
          size: 19,
          color: iconFg,
        );
        title = l10n.update_up_to_date;
        subtitle = includeNightly
            ? l10n.update_up_to_date_nightly_subtitle
            : l10n.update_up_to_date_stable_subtitle;
        ctaLabel = l10n.update_recheck;
        ctaBg = palette.fill.resolveFrom(context);
        ctaFg = text1;
        ctaBorder = palette.hairline.resolveFrom(context);
        highlightBg = null;
        showRedDot = false;
      } else {
        iconFg = AppUpdateColors.stableFg.resolveFrom(context);
        iconBg = AppUpdateColors.stableBg.resolveFrom(context);
        iconChild = EhSvgIcon(
          CupertinoIcons.arrow_up_circle,
          size: 19,
          color: iconFg,
        );
        title = l10n.check_for_update;
        subtitle = l10n.update_check_idle_subtitle;
        ctaLabel = null;
        ctaBg = null;
        ctaFg = null;
        ctaBorder = null;
        highlightBg = null;
        showRedDot = false;
      }

      final canTap = state != UpdateCheckState.checking;
      final pressedBg = _pressed && canTap
          ? palette.fillPressed.resolveFrom(context)
          : null;

      final content = DecoratedBox(
        decoration: BoxDecoration(
          color: pressedBg ??
              (_useAndroidSettingCards ? palette.surface.resolveFrom(context) : null),
          gradient: pressedBg == null && highlightBg != null
              ? LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: <Color>[
                    highlightBg,
                    highlightBg.withValues(alpha: 0),
                  ],
                  stops: const <double>[0.0, 0.78],
                )
              : null,
          borderRadius: _useAndroidSettingCards
              ? AndroidSettingRowShape.of(context)
              : null,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 66),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 36,
                  height: 36,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: iconBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: ExcludeSemantics(child: iconChild),
                      ),
                      if (showRedDot)
                        Positioned(
                          top: -2,
                          right: -2,
                          child: Container(
                            key: const ValueKey<String>(
                              'about-update-status-dot',
                            ),
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: AppUpdateColors.updateDot
                                  .resolveFrom(context),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: palette.surface.resolveFrom(context),
                                width: 1.8,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: baseStyle.copyWith(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: text1,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: baseStyle.copyWith(
                          fontSize: 12.5,
                          height: 1.35,
                          color: text2,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (ctaLabel != null)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: ctaBg,
                      borderRadius: BorderRadius.circular(999),
                      border: ctaBorder != null
                          ? Border.all(color: ctaBorder, width: 0.75)
                          : null,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      child: Text(
                        ctaLabel,
                        maxLines: 1,
                        style: baseStyle.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: ctaFg,
                        ),
                      ),
                    ),
                  )
                else if (state == UpdateCheckState.idle)
                  ExcludeSemantics(
                    child: EhSvgIcon(
                      CupertinoIcons.chevron_right,
                      size: 14,
                      strokeWidth: 1.9,
                      color: text3,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );

      return Semantics(
        button: canTap,
        enabled: canTap,
        label: '$title, $subtitle',
        child: GestureDetector(
          key: const ValueKey<String>('about-update-status-row'),
          behavior: HitTestBehavior.opaque,
          onTapDown: canTap ? (_) => setState(() => _pressed = true) : null,
          onTapUp: canTap ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: _pressed ? () => setState(() => _pressed = false) : null,
          onTap: canTap ? widget.onTap : null,
          child: content,
        ),
      );
    });
  }
}

class _NightlyChannelToggleRow extends StatelessWidget {
  const _NightlyChannelToggleRow({required this.controller});

  final UpdateController controller;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final enabled = controller.receiveNightlyUpdates;
      final isDefaultOnNightly =
          controller.currentVersionInfo.channel == AppReleaseChannel.nightly &&
          !controller.hasExplicitNightlyPreference;
      final l10n = L10n.of(context);
      final palette = ehTheme.palette;
      final baseStyle = CupertinoTheme.of(context).textTheme.textStyle;

      final subtitle = enabled
          ? (isDefaultOnNightly
                ? l10n.update_receive_nightly_on_default_desc
                : l10n.update_receive_nightly_on_desc)
          : l10n.update_receive_nightly_off_desc;

      final switchColor = controller.currentVersionInfo.channel ==
                  AppReleaseChannel.nightly
          ? AppUpdateColors.nightlyFg.resolveFrom(context)
          : EhPalette.accent.resolveFrom(context);

      final inner = ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kSettingRowMinHeight + 6),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 10, 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l10n.update_receive_nightly,
                      style: baseStyle.copyWith(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w500,
                        color: palette.text1.resolveFrom(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: baseStyle.copyWith(
                        fontSize: 12.5,
                        height: 1.35,
                        color: palette.text2.resolveFrom(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                container: true,
                toggled: enabled,
                label: l10n.update_receive_nightly,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  child: Center(
                    child: CupertinoSwitch(
                      key: const ValueKey<String>('about-nightly-switch'),
                      value: enabled,
                      activeTrackColor: switchColor,
                      onChanged: (val) {
                        unawaited(controller.setReceiveNightlyUpdates(val));
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );

      if (_useAndroidSettingCards) {
        return DecoratedBox(
          key: const ValueKey<String>('about-nightly-toggle-row'),
          decoration: BoxDecoration(
            color: palette.surface.resolveFrom(context),
            borderRadius: AndroidSettingRowShape.of(context),
          ),
          child: inner,
        );
      }

      return KeyedSubtree(
        key: const ValueKey<String>('about-nightly-toggle-row'),
        child: inner,
      );
    });
  }
}

class _AboutLinkRow extends StatelessWidget {
  const _AboutLinkRow({
    required this.rowKey,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailingIcon,
    required this.onTap,
  });

  final Key rowKey;
  final IconData icon;
  final String title;
  final String? subtitle;
  final IconData? trailingIcon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ehTheme.palette;
    final text2 = palette.text2.resolveFrom(context);
    final text3 = palette.text3.resolveFrom(context);

    if (_useAndroidSettingCards) {
      return AndroidSettingTile(
        key: rowKey,
        icon: icon,
        title: Text(title),
        subtitle: subtitle != null ? Text(subtitle!) : null,
        trailing: EhSvgIcon(
          trailingIcon ?? CupertinoIcons.chevron_right,
          size: trailingIcon != null ? 16 : 14,
          strokeWidth: 1.9,
          color: text3,
        ),
        onTap: onTap,
      );
    }

    return EhCupertinoListTile(
      key: rowKey,
      leading: EhSvgIcon(icon, size: 20, color: text2),
      title: Text(title),
      subtitle: subtitle != null ? Text(subtitle!) : null,
      trailing: trailingIcon != null
          ? EhSvgIcon(trailingIcon!, size: 16, color: text3)
          : const CupertinoListTileChevron(),
      onTap: onTap,
    );
  }
}
