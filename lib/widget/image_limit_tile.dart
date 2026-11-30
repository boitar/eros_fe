import 'dart:async';

import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/service/account_assets_service.dart';
import 'package:eros_fe/common/service/image_limit_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/const/eh_palette.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/models/eh_home.dart';
import 'package:eros_fe/widget/cupertino/list_tile.dart';
import 'package:eros_fe/widget/image_limit_sheet.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

/// Shared slim horizontal meter used by [ImageLimitTile] (3pt) and
/// [showImageLimitSheet] (6pt).
class QuotaMeter extends StatelessWidget {
  const QuotaMeter({
    super.key,
    required this.ratio,
    required this.color,
    this.height = 3.0,
  });

  final double ratio;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final clamped = ratio.isFinite ? ratio.clamp(0.0, 1.0) : 0.0;
    final radius = BorderRadius.circular(height / 2);
    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            ColoredBox(color: ehTheme.palette.fill.resolveFrom(context)),
            if (clamped > 0)
              FractionallySizedBox(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: clamped,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: radius,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Formats integer quota/GP numbers with locale-safe thousand separators.
String formatQuotaNumber(int value) => NumberFormat('#,###').format(value);

/// Resolves the semantic meter/status color for a given [EhHome] snapshot.
Color quotaStatusColor(BuildContext context, EhHome home) {
  if (home.isHdLocked || home.isExhausted) {
    return CupertinoDynamicColor.resolve(CupertinoColors.systemRed, context);
  }
  if (home.isNear) {
    return CupertinoDynamicColor.resolve(CupertinoColors.systemOrange, context);
  }
  return EhPalette.accent.resolveFrom(context);
}

/// Single-row entry for E-Hentai `Image Limits`, reused by E-Hentai Settings
/// and the Account Center.
///
/// Hidden automatically when the user is signed out.
class ImageLimitTile extends StatefulWidget {
  const ImageLimitTile({
    super.key,
    this.service,
    this.assetsService,
    this.onOpenSheet,
    this.autoFetch = true,
  });

  final ImageLimitService? service;
  final AccountAssetsService? assetsService;
  final VoidCallback? onOpenSheet;
  final bool autoFetch;

  @override
  State<ImageLimitTile> createState() => _ImageLimitTileState();
}

class _ImageLimitTileState extends State<ImageLimitTile> {
  ImageLimitService get _service =>
      widget.service ?? ImageLimitService.ensure();

  Worker? _userWorker;
  String _lastFetchedMemberId = '';

  @override
  void initState() {
    super.initState();
    if (widget.autoFetch) {
      _attachUserWatcher();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_isSignedIn()) {
          return;
        }
        _lastFetchedMemberId = _activeMemberId();
        unawaited(_service.fetch());
      });
    }
  }

  @override
  void dispose() {
    _userWorker?.dispose();
    _userWorker = null;
    super.dispose();
  }

  String _activeMemberId() {
    if (!Get.isRegistered<UserController>()) {
      return '';
    }
    final userCtrl = Get.find<UserController>();
    if (!userCtrl.isLogin) {
      return '';
    }
    return userCtrl.user.value.memberId?.trim() ?? '';
  }

  void _attachUserWatcher() {
    if (!Get.isRegistered<UserController>()) {
      return;
    }
    final userCtrl = Get.find<UserController>();
    _userWorker = ever(userCtrl.user, (_) {
      if (!mounted) {
        return;
      }
      final nextMember = _activeMemberId();
      if (nextMember.isEmpty) {
        _lastFetchedMemberId = '';
        return;
      }
      if (nextMember != _lastFetchedMemberId) {
        _lastFetchedMemberId = nextMember;
        // Let ImageLimitService finish resetting on account switch, then fetch.
        Future<void>.microtask(() {
          if (mounted && _activeMemberId() == nextMember) {
            unawaited(_service.fetch());
          }
        });
      }
    });
  }

  bool _isSignedIn() {
    if (!Get.isRegistered<UserController>()) {
      return widget.service != null;
    }
    return Get.find<UserController>().isLogin;
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (Get.isRegistered<UserController>()) {
        final userCtrl = Get.find<UserController>();
        // Touch reactive user value so sign-in/out updates visibility.
        userCtrl.user.value;
        if (!userCtrl.isLogin) {
          return const SizedBox.shrink();
        }
      }

      final svc = _service;
      final home = svc.home.value;
      final isLoading = svc.isLoading.value;
      final error = svc.errorMessage.value;
      final l10n = L10n.of(context);
      final palette = ehTheme.palette;
      final subBase = CupertinoTheme.of(context).textTheme.textStyle.copyWith(
        fontSize: 13,
        color: palette.text2.resolveFrom(context),
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      );

      final Widget subtitle;
      final Widget trailing;
      final VoidCallback onTap;

      if (home == null && isLoading) {
        subtitle = Text(l10n.image_limits_syncing, style: subBase);
        trailing = const CupertinoActivityIndicator(radius: 8);
        onTap = () {};
      } else if (home == null && error != null) {
        subtitle = Text(
          l10n.image_limits_sync_failed,
          style: subBase.copyWith(
            color: CupertinoDynamicColor.resolve(
              CupertinoColors.systemRed,
              context,
            ),
          ),
        );
        trailing = const CupertinoListTileChevron();
        onTap = () => unawaited(svc.fetch(refresh: true));
      } else if (home == null) {
        subtitle = Text(l10n.image_limits_syncing, style: subBase);
        trailing = const CupertinoListTileChevron();
        onTap = () {
          unawaited(svc.fetch(refresh: true));
          _openSheet(context, svc);
        };
      } else if (home.isIpUnrestricted) {
        subtitle = Text(
          l10n.image_limits_ip_unrestricted,
          style: subBase,
        );
        trailing = isLoading
            ? const CupertinoActivityIndicator(radius: 8)
            : const CupertinoListTileChevron();
        onTap = () => _openSheet(context, svc);
      } else if (home.isHdLocked) {
        subtitle = Text(
          l10n.image_limits_hd_restricted_title,
          style: subBase.copyWith(
            color: CupertinoDynamicColor.resolve(
              CupertinoColors.systemRed,
              context,
            ),
            fontWeight: FontWeight.w500,
          ),
        );
        trailing = isLoading
            ? const CupertinoActivityIndicator(radius: 8)
            : const CupertinoListTileChevron();
        onTap = () => _openSheet(context, svc);
      } else {
        final used = formatQuotaNumber(home.currentLimit ?? 0);
        final total = formatQuotaNumber(home.totLimit ?? 0);
        final statusColor = quotaStatusColor(context, home);
        final Widget statusText;

        if (home.isExhausted) {
          statusText = Text.rich(
            TextSpan(
              style: subBase,
              children: <InlineSpan>[
                TextSpan(
                  text: l10n.image_limits_exhausted,
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextSpan(text: ' · ${l10n.image_limits_exhausted_desc}'),
              ],
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          );
        } else if (home.isNear) {
          statusText = Text.rich(
            TextSpan(
              style: subBase,
              children: <InlineSpan>[
                TextSpan(
                  text: l10n.image_limits_near,
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextSpan(text: ' · ${l10n.image_limits_used(used, total)}'),
              ],
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          );
        } else {
          statusText = Text(
            l10n.image_limits_used(used, total),
            style: subBase,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );
        }

        subtitle = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            statusText,
            const SizedBox(height: 6),
            QuotaMeter(
              ratio: home.isExhausted ? 1.0 : home.ratio,
              color: statusColor,
              height: 3.0,
            ),
          ],
        );
        trailing = isLoading
            ? const CupertinoActivityIndicator(radius: 8)
            : const CupertinoListTileChevron();
        onTap = () => _openSheet(context, svc);
      }

      return ConstrainedBox(
        key: const ValueKey<String>('image-limit-tile'),
        constraints: const BoxConstraints(minHeight: kSettingRowMinHeight),
        child: EhCupertinoListTile(
          title: Text(l10n.image_limits),
          subtitle: subtitle,
          trailing: trailing,
          onTap: onTap,
        ),
      );
    });
  }

  void _openSheet(BuildContext context, ImageLimitService svc) {
    if (widget.onOpenSheet != null) {
      widget.onOpenSheet!();
      return;
    }
    showImageLimitSheet(
      context,
      service: widget.service,
      assetsService: widget.assetsService,
    );
  }
}
