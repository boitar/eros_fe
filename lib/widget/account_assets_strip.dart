import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/service/account_assets_service.dart';
import 'package:eros_fe/common/service/image_limit_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/const/eh_palette.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/widget/eh_svg_icon.dart';
import 'package:eros_fe/widget/image_limit_tile.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';

const CupertinoDynamicColor _kAssetWarnColor =
    CupertinoDynamicColor.withBrightness(
      debugLabel: 'ehAssetWarn',
      color: Color(0xFFB26A00),
      darkColor: Color(0xFFF0AE42),
    );

String _formatCompactMagnitude(int value, double divisor, String suffix) {
  final scaled = value / divisor;
  var formatted = scaled.toStringAsFixed(2);
  if (formatted.contains('.')) {
    formatted = formatted.replaceFirst(RegExp(r'0+$'), '');
    formatted = formatted.replaceFirst(RegExp(r'\.$'), '');
  }
  return '$formatted$suffix';
}

/// Formats GP balance for the compact three-column strip:
/// - `< 1,000,000`: grouped integer (e.g. `148,000`)
/// - `>= 1,000,000`: compact millions/billions (e.g. `12.48M`, `1.2B`)
String formatAccountGpDisplay(int gp) {
  if (gp < 1000000) {
    return formatQuotaNumber(gp);
  }
  if (gp >= 999995000) {
    return _formatCompactMagnitude(gp, 1000000000.0, 'B');
  }
  return _formatCompactMagnitude(gp, 1000000.0, 'M');
}

/// Formats Credits / Hath balances for the three-column strip, keeping full
/// comma-grouped precision below `10,000,000` and compacting huge balances.
String formatAccountAssetCount(int value) {
  if (value < 10000000) {
    return formatQuotaNumber(value);
  }
  if (value >= 999995000) {
    return _formatCompactMagnitude(value, 1000000000.0, 'B');
  }
  return _formatCompactMagnitude(value, 1000000.0, 'M');
}

String _formatUpdatedAgo(BuildContext context, DateTime syncedAt, DateTime now) {
  final l10n = L10n.of(context);
  final diff = now.difference(syncedAt);
  if (diff.inMinutes < 1) {
    return l10n.image_limits_synced_just_now;
  }
  if (diff.inHours < 1) {
    return l10n.image_limits_synced_minutes_ago(diff.inMinutes);
  }
  if (diff.inDays < 1) {
    return l10n.image_limits_synced_hours_ago(diff.inHours);
  }
  return l10n.account_assets_days_ago(diff.inDays);
}

String _formatCompactAgo(BuildContext context, DateTime syncedAt, DateTime now) {
  final l10n = L10n.of(context);
  final diff = now.difference(syncedAt);
  if (diff.inMinutes < 1) {
    return l10n.image_limits_synced_just_now;
  }
  if (diff.inHours < 1) {
    return l10n.account_assets_minutes_ago(diff.inMinutes);
  }
  if (diff.inDays < 1) {
    return l10n.account_assets_hours_ago(diff.inHours);
  }
  return l10n.account_assets_days_ago(diff.inDays);
}

/// Section header above the unified "Account Assets & Status" card in
/// `AccountSessionPage`, showing sync status and a 44×44pt manual refresh
/// button that triggers a concurrent 3-way refresh.
class AccountAssetsSectionHeader extends StatelessWidget {
  const AccountAssetsSectionHeader({
    super.key,
    required this.onRefresh,
    this.assetsService,
    this.imageLimitService,
    this.topPadding = 12,
  });

  final VoidCallback onRefresh;
  final AccountAssetsService? assetsService;
  final ImageLimitService? imageLimitService;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    final palette = ehTheme.palette;
    final l10n = L10n.of(context);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return Obx(() {
      final aSvc = assetsService ?? AccountAssetsService.ensure();
      final qSvc = imageLimitService ?? ImageLimitService.ensure();

      final assets = aSvc.assets.value;
      final isSyncing = aSvc.isLoading.value || qSvc.isLoading.value;
      final isStale = aSvc.isStaleFallback;
      final isAllFailed = aSvc.isAllFailed;
      final isPartial = aSvc.isPartialFailure;
      final syncedAt = assets?.syncedAt ?? qSvc.syncedAt.value;

      String statusText = '';
      bool isWarning = false;

      if (isSyncing) {
        statusText = l10n.image_limits_syncing;
      } else if (isStale && assets?.syncedAt != null) {
        statusText = l10n.account_assets_stale_failed(
          _formatCompactAgo(context, assets!.syncedAt!, aSvc.now),
        );
        isWarning = true;
      } else if (isAllFailed) {
        statusText = l10n.account_assets_refresh_failed;
        isWarning = true;
      } else if (isPartial) {
        statusText = l10n.account_assets_partial_error;
        isWarning = true;
      } else if (syncedAt != null) {
        statusText = _formatUpdatedAgo(context, syncedAt, aSvc.now);
      }

      final metaColor = isWarning
          ? _kAssetWarnColor.resolveFrom(context)
          : palette.text3.resolveFrom(context);

      return Padding(
        padding: EdgeInsets.fromLTRB(12, topPadding, 0, 2),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  l10n.account_assets_section,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: palette.text2.resolveFrom(context),
                  ),
                ),
              ),
            ),
            if (statusText.isNotEmpty) ...<Widget>[
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 168),
                child: Text(
                  statusText,
                  key: const ValueKey<String>('account-assets-sync-meta'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: isWarning ? FontWeight.w500 : FontWeight.w400,
                    color: metaColor,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            ],
            Semantics(
              button: true,
              label: l10n.account_assets_refresh,
              enabled: !isSyncing,
              child: GestureDetector(
                key: const ValueKey<String>('account-assets-refresh-button'),
                behavior: HitTestBehavior.opaque,
                onTap: isSyncing ? null : onRefresh,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: isSyncing
                          ? CupertinoActivityIndicator(
                              radius: 7,
                              animating: !disableAnimations,
                            )
                          : EhSvgIcon(
                              CupertinoIcons.refresh,
                              size: 15,
                              color: palette.text2.resolveFrom(context),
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

/// Three-column numeric balance strip (`GP`, `Credits`, `Hath`) embedded at the
/// top of the unified "Account Assets & Status" card in `AccountSessionPage`.
class AccountAssetsStrip extends StatelessWidget {
  const AccountAssetsStrip({
    super.key,
    this.service,
  });

  final AccountAssetsService? service;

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

      final svc = service ?? AccountAssetsService.ensure();
      final assets = svc.assets.value;
      final isLoadingExchange = svc.isLoadingExchange.value;
      final isLoadingHath = svc.isLoadingHath.value;
      final exchangeFromCache = svc.exchangeFromCache.value;
      final hathFromCache = svc.hathFromCache.value;
      final l10n = L10n.of(context);
      final palette = ehTheme.palette;
      final sepColor = EhPalette.separator.resolveFrom(context);

      final gp = assets?.gpBalance;
      final credits = assets?.creditsBalance;
      final hath = assets?.hathBalance;

      final showGpSkeleton = gp == null && isLoadingExchange;
      final showCreditsSkeleton = credits == null && isLoadingExchange;
      final showHathSkeleton = hath == null && isLoadingHath;

      final String gpValue = gp != null ? formatAccountGpDisplay(gp) : '—';
      final String gpSub = gp == null
          ? l10n.account_assets_unavailable
          : (exchangeFromCache
                ? l10n.account_assets_cached
                : l10n.account_assets_kgp_unit(
                    formatQuotaNumber(gp ~/ 1000),
                  ));
      final String gpSemantics = showGpSkeleton
          ? 'GP ${l10n.image_limits_syncing}'
          : gp != null
          ? 'GP ${formatQuotaNumber(gp)}, $gpSub'
          : 'GP ${l10n.account_assets_unavailable}';

      final String creditsValue =
          credits != null ? formatAccountAssetCount(credits) : '—';
      final String creditsSub = credits == null
          ? l10n.account_assets_unavailable
          : (exchangeFromCache
                ? l10n.account_assets_cached
                : l10n.account_assets_available);
      final String creditsSemantics = showCreditsSkeleton
          ? 'Credits ${l10n.image_limits_syncing}'
          : credits != null
          ? 'Credits ${formatQuotaNumber(credits)}, $creditsSub'
          : 'Credits ${l10n.account_assets_unavailable}';

      final String hathValue =
          hath != null ? formatAccountAssetCount(hath) : '—';
      final String hathSub = hath == null
          ? l10n.account_assets_unavailable
          : (hathFromCache
                ? l10n.account_assets_cached
                : l10n.account_assets_available);
      final String hathSemantics = showHathSkeleton
          ? 'Hath ${l10n.image_limits_syncing}'
          : hath != null
          ? 'Hath ${formatQuotaNumber(hath)}, $hathSub'
          : 'Hath ${l10n.account_assets_unavailable}';

      return IntrinsicHeight(
        key: const ValueKey<String>('account-assets-strip'),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: _AssetMetricCell(
                key: const ValueKey<String>('account-assets-cell-gp'),
                skeletonKey: const ValueKey<String>(
                  'account-assets-skeleton-gp',
                ),
                label: 'GP',
                value: gpValue,
                subLabel: gpSub,
                semanticLabel: gpSemantics,
                isLoading: showGpSkeleton,
                isDim: gp == null,
                palette: palette,
              ),
            ),
            _VerticalHairline(color: sepColor),
            Expanded(
              child: _AssetMetricCell(
                key: const ValueKey<String>('account-assets-cell-credits'),
                skeletonKey: const ValueKey<String>(
                  'account-assets-skeleton-credits',
                ),
                label: 'Credits',
                value: creditsValue,
                subLabel: creditsSub,
                semanticLabel: creditsSemantics,
                isLoading: showCreditsSkeleton,
                isDim: credits == null,
                palette: palette,
              ),
            ),
            _VerticalHairline(color: sepColor),
            Expanded(
              child: _AssetMetricCell(
                key: const ValueKey<String>('account-assets-cell-hath'),
                skeletonKey: const ValueKey<String>(
                  'account-assets-skeleton-hath',
                ),
                label: 'Hath',
                value: hathValue,
                subLabel: hathSub,
                semanticLabel: hathSemantics,
                isLoading: showHathSkeleton,
                isDim: hath == null,
                palette: palette,
              ),
            ),
          ],
        ),
      );
    });
  }
}

class _VerticalHairline extends StatelessWidget {
  const _VerticalHairline({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: SizedBox(
        width: 0.5,
        child: ColoredBox(color: color),
      ),
    );
  }
}

class _AssetMetricCell extends StatelessWidget {
  const _AssetMetricCell({
    super.key,
    required this.skeletonKey,
    required this.label,
    required this.value,
    required this.subLabel,
    required this.semanticLabel,
    required this.isLoading,
    required this.isDim,
    required this.palette,
  });

  final Key skeletonKey;
  final String label;
  final String value;
  final String subLabel;
  final String semanticLabel;
  final bool isLoading;
  final bool isDim;
  final EhPalette palette;

  @override
  Widget build(BuildContext context) {
    final text1 = palette.text1.resolveFrom(context);
    final text2 = palette.text2.resolveFrom(context);
    final text3 = palette.text3.resolveFrom(context);
    final skelColor = palette.fillPressed.resolveFrom(context);

    return Semantics(
      container: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 10, 11),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  height: 1.22,
                  color: text2,
                ),
              ),
              const SizedBox(height: 3),
              if (isLoading)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2.5),
                  child: FractionallySizedBox(
                    widthFactor: 0.72,
                    child: Container(
                      key: skeletonKey,
                      height: 16,
                      decoration: BoxDecoration(
                        color: skelColor,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ),
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: isDim ? FontWeight.w500 : FontWeight.w600,
                        height: 1.27,
                        letterSpacing: -0.25,
                        color: isDim ? text3 : text1,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 3),
              SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    isLoading ? ' ' : subLabel,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.24,
                      color: text3,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
