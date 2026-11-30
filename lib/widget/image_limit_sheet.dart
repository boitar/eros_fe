import 'dart:async';

import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/service/account_assets_service.dart';
import 'package:eros_fe/common/service/image_limit_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/const/eh_palette.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/eh_home.dart';
import 'package:eros_fe/pages/image_view/controller/view_controller.dart';
import 'package:eros_fe/widget/eh_buttons.dart';
import 'package:eros_fe/widget/eh_sheet.dart';
import 'package:eros_fe/widget/eh_svg_icon.dart';
import 'package:eros_fe/widget/image_limit_tile.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher_string.dart';

typedef ExternalUrlLauncher = Future<bool> Function(String url);

const String kEhHomePageUrl = '${EHConst.EH_BASE_URL}/home.php';

Future<bool> _defaultExternalLauncher(String url) => launchUrlString(
  url,
  mode: LaunchMode.externalApplication,
);

/// Opens the unified E-Hentai `Image Limits` sheet shared by Settings, Account
/// Center, and the Reader 509 screen.
///
/// When [reloadSer] is provided and an in-app reset completes, all pages in
/// the active [ViewExtController] that hit 509 (starting with [reloadSer]) are
/// reloaded automatically with `changeSource: false`.
Future<void> showImageLimitSheet(
  BuildContext context, {
  int? reloadSer,
  ImageLimitService? service,
  AccountAssetsService? assetsService,
  ExternalUrlLauncher? urlLauncher,
  VoidCallback? onReloadAfterReset,
}) async {
  final svc = service ?? ImageLimitService.ensure();
  svc.resetPhaseIfNotBusy();
  final didBrowserReturn = svc.consumePendingBrowserReturnRefresh();
  if (didBrowserReturn || svc.isStaleForSheet) {
    unawaited(svc.fetch(refresh: true));
  }
  final bool isLoggedIn =
      !Get.isRegistered<UserController>() ||
      Get.find<UserController>().isLogin;
  final AccountAssetsService? resolvedAssetsSvc = assetsService ??
      (Get.isRegistered<AccountAssetsService>()
          ? Get.find<AccountAssetsService>()
          : (service == null && isLoggedIn
                ? AccountAssetsService.ensure()
                : null));
  if (resolvedAssetsSvc != null) {
    final cachedAssets = resolvedAssetsSvc.assets.value;
    if (cachedAssets != null) {
      svc.applyAccountBalances(
        gp: cachedAssets.gpBalance,
        credits: cachedAssets.creditsBalance,
      );
    }
    if (isLoggedIn) {
      unawaited(
        resolvedAssetsSvc.fetchExchangeOnly(refresh: didBrowserReturn),
      );
    }
  }
  final dismissibleNotifier = ValueNotifier<bool>(!svc.isResetBusy);
  final phaseWorker = ever<ImageLimitResetPhase>(svc.phase, (_) {
    dismissibleNotifier.value = !svc.isResetBusy;
  });
  try {
    await showEhSheet<void>(
      context: context,
      dismissibleListenable: dismissibleNotifier,
      builder: (sheetContext) => _ImageLimitSheetBody(
        service: svc,
        assetsService: resolvedAssetsSvc,
        reloadSer: reloadSer,
        urlLauncher: urlLauncher ?? _defaultExternalLauncher,
        onReloadAfterReset: onReloadAfterReset,
      ),
    );
  } finally {
    phaseWorker.dispose();
    dismissibleNotifier.dispose();
  }
}

class _ImageLimitSheetBody extends StatefulWidget {
  const _ImageLimitSheetBody({
    required this.service,
    required this.urlLauncher,
    this.assetsService,
    this.reloadSer,
    this.onReloadAfterReset,
  });

  final ImageLimitService service;
  final AccountAssetsService? assetsService;
  final ExternalUrlLauncher urlLauncher;
  final int? reloadSer;
  final VoidCallback? onReloadAfterReset;

  @override
  State<_ImageLimitSheetBody> createState() => _ImageLimitSheetBodyState();
}

class _ImageLimitSheetBodyState extends State<_ImageLimitSheetBody>
    with WidgetsBindingObserver {
  bool _reloadedAfterDone = false;
  bool _browserLaunchFailed = false;
  bool _refreshAssetsOnResume = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _refreshAssetsOnResume) {
      _refreshAssetsOnResume = false;
      final assetsSvc = widget.assetsService;
      if (assetsSvc != null) {
        unawaited(assetsSvc.fetchExchangeOnly(refresh: true));
      }
    }
  }

  String? _formatSyncedAt(BuildContext context, DateTime? syncedAt) {
    if (syncedAt == null) {
      return null;
    }
    final l10n = L10n.of(context);
    final diff = widget.service.now.difference(syncedAt);
    if (diff.inMinutes < 1) {
      return l10n.image_limits_synced_just_now;
    }
    if (diff.inHours < 1) {
      return l10n.image_limits_synced_minutes_ago(diff.inMinutes);
    }
    return l10n.image_limits_synced_hours_ago(diff.inHours);
  }

  void _triggerReloadAfterDone() {
    if (_reloadedAfterDone) {
      return;
    }
    _reloadedAfterDone = true;
    if (widget.onReloadAfterReset != null) {
      widget.onReloadAfterReset!();
      return;
    }
    if (widget.reloadSer != null && Get.isRegistered<ViewExtController>()) {
      unawaited(
        Get.find<ViewExtController>().reloadAll509Pages(
          prioritySer: widget.reloadSer,
        ),
      );
    }
  }

  Future<void> _handleDirectReset() async {
    final ok = await widget.service.resetLimits();
    if (ok && widget.reloadSer != null) {
      _triggerReloadAfterDone();
    }
  }

  Future<void> _handleOpenInBrowser() async {
    if (_browserLaunchFailed && mounted) {
      setState(() => _browserLaunchFailed = false);
    }
    final launchToken = widget.service.beginBrowserResetLaunch();
    _refreshAssetsOnResume = true;
    bool launched = false;
    try {
      launched = await widget.urlLauncher(kEhHomePageUrl);
    } on Object {
      launched = false;
    }
    // Complete on the long-lived service even if this sheet State unmounted or
    // the app already resumed while the launcher Future was pending.
    widget.service.finishBrowserResetLaunch(launchToken, launched: launched);
    if (!launched) {
      _refreshAssetsOnResume = false;
    }
    if (!launched && mounted) {
      setState(() => _browserLaunchFailed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final svc = widget.service;
      final home = svc.home.value;
      final phase = svc.phase.value;
      final isLoading = svc.isLoading.value;
      final error = svc.errorMessage.value;
      final isBusy = svc.isResetBusy;
      final l10n = L10n.of(context);
      final palette = ehTheme.palette;
      final subtitle = _formatSyncedAt(context, svc.syncedAt.value);

      return PopScope(
        canPop: !isBusy,
        child: SingleChildScrollView(
          key: const ValueKey<String>('image-limit-sheet'),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              EhSheetHeader(
                title: l10n.image_limits,
                subtitle: subtitle,
                canClose: !isBusy,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                child: phase == ImageLimitResetPhase.done
                    ? _buildDoneBody(context, home, l10n, palette)
                    : _buildMainBody(
                        context,
                        svc: svc,
                        home: home,
                        phase: phase,
                        isLoading: isLoading,
                        error: error,
                        l10n: l10n,
                        palette: palette,
                      ),
              ),
            ],
          ),
        ),
      );
    });
  }

  Widget _buildDoneBody(
    BuildContext context,
    EhHome? home,
    L10n l10n,
    EhPalette palette,
  ) {
    final green = CupertinoDynamicColor.resolve(
      CupertinoColors.systemGreen,
      context,
    );
    final base = CupertinoTheme.of(context).textTheme.textStyle;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: 12),
        Center(
          child: EhSvgIcon(
            CupertinoIcons.checkmark_circle,
            size: 40,
            color: green,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          widget.reloadSer != null
              ? l10n.image_limits_reset_done_reloading
              : l10n.image_limits_reset_done,
          textAlign: TextAlign.center,
          style: base.copyWith(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: palette.text1.resolveFrom(context),
          ),
        ),
        if (home != null && !home.isHdLocked && (home.totLimit ?? 0) > 0) ...[
          const SizedBox(height: 6),
          Text(
            '${formatQuotaNumber(home.currentLimit ?? 0)} / ${formatQuotaNumber(home.totLimit ?? 0)}',
            textAlign: TextAlign.center,
            style: base.copyWith(
              fontSize: 14,
              color: palette.text2.resolveFrom(context),
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
        const SizedBox(height: 22),
        EhButton(
          key: const ValueKey<String>('image-limit-done-action'),
          label: widget.reloadSer != null
              ? l10n.image_limits_return_reading
              : l10n.ok,
          style: EhButtonStyle.prominent,
          size: 50,
          expand: true,
          onPressed: () {
            if (widget.reloadSer != null) {
              _triggerReloadAfterDone();
            }
            Navigator.of(context).pop();
          },
        ),
      ],
    );
  }

  Widget _buildMainBody(
    BuildContext context, {
    required ImageLimitService svc,
    required EhHome? home,
    required ImageLimitResetPhase phase,
    required bool isLoading,
    required String? error,
    required L10n l10n,
    required EhPalette palette,
  }) {
    final base = CupertinoTheme.of(context).textTheme.textStyle;

    if (home == null && isLoading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const CupertinoActivityIndicator(radius: 12),
            const SizedBox(height: 12),
            Text(
              l10n.image_limits_syncing,
              style: base.copyWith(
                fontSize: 14,
                color: palette.text2.resolveFrom(context),
              ),
            ),
          ],
        ),
      );
    }

    if (home == null && error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              l10n.image_limits_sync_failed,
              textAlign: TextAlign.center,
              style: base.copyWith(
                fontSize: 15,
                color: CupertinoDynamicColor.resolve(
                  CupertinoColors.systemRed,
                  context,
                ),
              ),
            ),
            const SizedBox(height: 18),
            EhButton(
              key: const ValueKey<String>('image-limit-sync-retry-button'),
              label: l10n.reload,
              style: EhButtonStyle.prominent,
              size: 50,
              expand: true,
              onPressed: () => unawaited(svc.fetch(refresh: true)),
            ),
            if (!svc.supportsDirectReset) ...[
              const SizedBox(height: 10),
              EhButton(
                key: const ValueKey<String>(
                  'image-limit-browser-reset-button',
                ),
                label: l10n.reset_in_browser,
                style: EhButtonStyle.fill,
                size: 50,
                expand: true,
                onPressed: _handleOpenInBrowser,
              ),
              if (_browserLaunchFailed) ...[
                const SizedBox(height: 8),
                Text(
                  l10n.image_limits_reset_failed,
                  textAlign: TextAlign.center,
                  style: base.copyWith(
                    fontSize: 12.5,
                    color: CupertinoDynamicColor.resolve(
                      CupertinoColors.systemRed,
                      context,
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      );
    }

    if (home == null) {
      // Guest / signed-out users opening from Reader 509 (or any state where
      // no snapshot is loaded yet) still get the plain explanation & browser
      // reset link rather than a blank sheet body.
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              l10n.image_limits_sheet_caption,
              textAlign: TextAlign.center,
              style: base.copyWith(
                fontSize: 14,
                height: 1.45,
                color: palette.text2.resolveFrom(context),
              ),
            ),
            if (!svc.supportsDirectReset) ...[
              const SizedBox(height: 18),
              if (_browserLaunchFailed) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    l10n.image_limits_reset_failed,
                    textAlign: TextAlign.center,
                    style: base.copyWith(
                      fontSize: 13,
                      color: CupertinoDynamicColor.resolve(
                        CupertinoColors.systemRed,
                        context,
                      ),
                    ),
                  ),
                ),
              ],
              EhButton(
                key: const ValueKey<String>(
                  'image-limit-browser-reset-button',
                ),
                label: l10n.reset_in_browser,
                style: EhButtonStyle.prominent,
                size: 50,
                expand: true,
                onPressed: _handleOpenInBrowser,
              ),
              const SizedBox(height: 8),
              Text(
                l10n.image_limits_browser_hint,
                textAlign: TextAlign.center,
                style: base.copyWith(
                  fontSize: 12,
                  height: 1.35,
                  color: palette.text3.resolveFrom(context),
                ),
              ),
            ],
          ],
        ),
      );
    }

    final cost = svc.activeCost;
    final statusColor = quotaStatusColor(context, home);
    final gp = svc.gpBalance.value;
    final credits = svc.creditsBalance.value;

    final List<Widget> detailRows = <Widget>[];
    if (home.isIpUnrestricted) {
      // IP-based unrestricted mode omits GP/Credits `—` rows entirely.
    } else if (home.isHdLocked) {
      if (home.unlockCost != null) {
        detailRows.add(
          _DetailKeyValueRow(
            label: l10n.image_limits_unlock_cost_label,
            value: '${formatQuotaNumber(home.unlockCost!)} GP',
          ),
        );
      }
      if (gp != null) {
        detailRows.add(
          _DetailKeyValueRow(
            label: l10n.gp_balance,
            value: '${formatQuotaNumber(gp)} GP',
          ),
        );
      }
      if (credits != null) {
        detailRows.add(
          _DetailKeyValueRow(
            label: l10n.credits_balance,
            value: formatQuotaNumber(credits),
          ),
        );
      }
    } else {
      detailRows.addAll(<Widget>[
        _DetailKeyValueRow(
          label: l10n.image_limits_this_cost,
          value: cost != null ? '${formatQuotaNumber(cost)} GP' : '—',
        ),
        _DetailKeyValueRow(
          label: l10n.gp_balance,
          value: gp != null ? '${formatQuotaNumber(gp)} GP' : '—',
        ),
        _DetailKeyValueRow(
          label: l10n.credits_balance,
          value: credits != null ? formatQuotaNumber(credits) : '—',
        ),
      ]);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildHeroSection(
          context,
          home: home,
          phase: phase,
          statusColor: statusColor,
          l10n: l10n,
          palette: palette,
        ),
        if (detailRows.isNotEmpty) ...[
          const SizedBox(height: 16),
          EhSheetGroup(
            tray: false,
            margin: EdgeInsets.zero,
            dividerIndent: 0,
            children: detailRows,
          ),
        ],
        const SizedBox(height: 18),
        _buildActionSection(
          context,
          svc: svc,
          home: home,
          phase: phase,
          cost: cost,
          l10n: l10n,
          palette: palette,
        ),
      ],
    );
  }

  Widget _buildHeroSection(
    BuildContext context, {
    required EhHome home,
    required ImageLimitResetPhase phase,
    required Color statusColor,
    required L10n l10n,
    required EhPalette palette,
  }) {
    final base = CupertinoTheme.of(context).textTheme.textStyle;

    if (home.isIpUnrestricted) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            l10n.image_limits_ip_unrestricted,
            style: base.copyWith(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: palette.text1.resolveFrom(context),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.image_limits_ip_unrestricted_desc,
            style: base.copyWith(
              fontSize: 14,
              height: 1.45,
              color: palette.text2.resolveFrom(context),
            ),
          ),
          if (home.unlockCost != null) ...[
            const SizedBox(height: 10),
            Text(
              l10n.image_limits_ip_unlock_optional(
                formatQuotaNumber(home.unlockCost!),
              ),
              style: base.copyWith(
                fontSize: 13,
                height: 1.45,
                color: palette.text3.resolveFrom(context),
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      );
    }

    if (home.isHdLocked) {
      final desc = home.unlockCost != null
          ? l10n.image_limits_hd_restricted_desc(
              formatQuotaNumber(home.unlockCost!),
            )
          : l10n.image_limits_hd_restricted_desc_no_cost;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            l10n.image_limits_hd_restricted_title,
            style: base.copyWith(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: statusColor,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            desc,
            style: base.copyWith(
              fontSize: 13.5,
              height: 1.45,
              color: palette.text2.resolveFrom(context),
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      );
    }

    final used = formatQuotaNumber(home.currentLimit ?? 0);
    final total = formatQuotaNumber(home.totLimit ?? 0);
    final remaining = formatQuotaNumber(home.remaining);
    final remainingColor = (home.isExhausted || home.isNear)
        ? statusColor
        : palette.text2.resolveFrom(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: <Widget>[
            Flexible(
              child: Text.rich(
                TextSpan(
                  children: <InlineSpan>[
                    TextSpan(
                      text: used,
                      style: base.copyWith(
                        fontSize: 44,
                        height: 1.05,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.5,
                        color: palette.text1.resolveFrom(context),
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                    TextSpan(
                      text: ' / $total',
                      style: base.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: palette.text2.resolveFrom(context),
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              l10n.image_limits_remaining(remaining),
              style: base.copyWith(
                fontSize: 13,
                fontWeight: home.isExhausted || home.isNear
                    ? FontWeight.w600
                    : FontWeight.w500,
                color: remainingColor,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        QuotaMeter(
          ratio: home.isExhausted ? 1.0 : home.ratio,
          color: statusColor,
          height: 6.0,
        ),
        const SizedBox(height: 10),
        Text(
          phase == ImageLimitResetPhase.nothingToReset
              ? l10n.image_limits_nothing_to_reset
              : l10n.image_limits_sheet_caption,
          style: base.copyWith(
            fontSize: 13,
            height: 1.4,
            color: palette.text2.resolveFrom(context),
          ),
        ),
      ],
    );
  }

  Widget _buildActionSection(
    BuildContext context, {
    required ImageLimitService svc,
    required EhHome home,
    required ImageLimitResetPhase phase,
    required int? cost,
    required L10n l10n,
    required EhPalette palette,
  }) {
    final base = CupertinoTheme.of(context).textTheme.textStyle;

    // IP-based unrestricted mode: never label as "reset"; offer a neutral
    // "View in Browser" action to open home.php (and auto-refresh on return).
    if (home.isIpUnrestricted) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_browserLaunchFailed) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                l10n.image_limits_reset_failed,
                textAlign: TextAlign.center,
                style: base.copyWith(
                  fontSize: 13,
                  color: CupertinoDynamicColor.resolve(
                    CupertinoColors.systemRed,
                    context,
                  ),
                ),
              ),
            ),
          ],
          EhButton(
            key: const ValueKey<String>('image-limit-browser-view-button'),
            label: l10n.view_in_browser,
            style: EhButtonStyle.fill,
            size: 50,
            expand: true,
            onPressed: _handleOpenInBrowser,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.image_limits_browser_view_hint,
            textAlign: TextAlign.center,
            style: base.copyWith(
              fontSize: 12,
              height: 1.35,
              color: palette.text3.resolveFrom(context),
            ),
          ),
        ],
      );
    }

    // Nothing to reset: no action button needed regardless of mode.
    if (phase == ImageLimitResetPhase.nothingToReset) {
      return const SizedBox.shrink();
    }

    // Until the real POST reset contract is confirmed (Phase 5), open the
    // official `/home.php` page in an external browser instead of rendering a
    // non-functional reset button.
    if (!svc.supportsDirectReset) {
      final bool isUnlock = home.isHdLocked;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_browserLaunchFailed) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                l10n.image_limits_reset_failed,
                textAlign: TextAlign.center,
                style: base.copyWith(
                  fontSize: 13,
                  color: CupertinoDynamicColor.resolve(
                    CupertinoColors.systemRed,
                    context,
                  ),
                ),
              ),
            ),
          ],
          EhButton(
            key: const ValueKey<String>('image-limit-browser-reset-button'),
            label: isUnlock ? l10n.unlock_in_browser : l10n.reset_in_browser,
            style: EhButtonStyle.prominent,
            size: 50,
            expand: true,
            onPressed: _handleOpenInBrowser,
          ),
          const SizedBox(height: 8),
          Text(
            isUnlock
                ? l10n.image_limits_browser_view_hint
                : l10n.image_limits_browser_hint,
            textAlign: TextAlign.center,
            style: base.copyWith(
              fontSize: 12,
              height: 1.35,
              color: palette.text3.resolveFrom(context),
            ),
          ),
        ],
      );
    }

    final costText = formatQuotaNumber(cost ?? 0);

    if (phase == ImageLimitResetPhase.submitting ||
        phase == ImageLimitResetPhase.verifying) {
      final label = phase == ImageLimitResetPhase.submitting
          ? l10n.image_limits_submitting
          : l10n.image_limits_verifying;
      return Container(
        key: const ValueKey<String>('image-limit-reset-busy-button'),
        height: 50,
        decoration: BoxDecoration(
          color: EhPalette.accent.resolveFrom(context).withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(25),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            CupertinoActivityIndicator(
              radius: 9,
              color: EhPalette.onAccent.resolveFrom(context),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: base.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: EhPalette.onAccent.resolveFrom(context),
              ),
            ),
          ],
        ),
      );
    }

    if (phase == ImageLimitResetPhase.insufficient) {
      return EhButton(
        key: const ValueKey<String>('image-limit-insufficient-button'),
        label: l10n.gp_insufficient(costText),
        style: EhButtonStyle.fill,
        size: 50,
        expand: true,
        onPressed: null,
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (phase == ImageLimitResetPhase.failed) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              l10n.image_limits_reset_failed,
              textAlign: TextAlign.center,
              style: base.copyWith(
                fontSize: 13,
                color: CupertinoDynamicColor.resolve(
                  CupertinoColors.systemRed,
                  context,
                ),
              ),
            ),
          ),
        ],
        EhButton(
          key: const ValueKey<String>('image-limit-direct-reset-button'),
          label: l10n.reset_image_limits_for(costText),
          style: EhButtonStyle.prominent,
          size: 50,
          expand: true,
          onPressed: _handleDirectReset,
        ),
        const SizedBox(height: 8),
        Text(
          l10n.reset_irreversible,
          textAlign: TextAlign.center,
          style: base.copyWith(
            fontSize: 12,
            height: 1.35,
            color: palette.text3.resolveFrom(context),
          ),
        ),
      ],
    );
  }
}

class _DetailKeyValueRow extends StatelessWidget {
  const _DetailKeyValueRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = ehTheme.palette;
    final base = CupertinoTheme.of(context).textTheme.textStyle;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: base.copyWith(
                fontSize: 14,
                color: palette.text2.resolveFrom(context),
              ),
            ),
          ),
          Text(
            value,
            style: base.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: palette.text1.resolveFrom(context),
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
