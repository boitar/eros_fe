import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:eros_fe/adaptive/adaptive_environment.dart';
import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/controller/update_controller.dart';
import 'package:eros_fe/common/model/app_version_info.dart';
import 'package:eros_fe/common/parser/dawn_reward_parser.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/const/eh_palette.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/login/widget/login_material_chrome.dart';
import 'package:eros_fe/widget/app_update_badge.dart';
import 'package:eros_fe/widget/appkit_interaction.dart';
import 'package:eros_fe/widget/eh_sheet.dart';
import 'package:eros_fe/widget/eh_svg_icon.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';

typedef TopBannerDismissFn = Future<void> Function({bool userDismissed});
typedef TopBannerBuilder = Widget Function(
  BuildContext context,
  TopBannerDismissFn dismiss,
);

/// Single item scheduled on [TopBannerQueue].
class TopBannerItem {
  const TopBannerItem({
    required this.id,
    required this.duration,
    required this.builder,
    this.ownerMemberId,
    this.shouldDisplay,
    this.onShown,
    this.onDismissed,
  });

  final String id;
  final Duration duration;
  final TopBannerBuilder builder;

  /// Optional account owner (`memberId`). When set, switching accounts or
  /// signing out automatically drops this banner from the queue.
  final String? ownerMemberId;

  /// Checked right before promoting this banner to active.
  final bool Function()? shouldDisplay;

  /// Called once when this banner actually becomes active at the head of the
  /// queue.
  final VoidCallback? onShown;

  /// Called when this banner finishes dismissing.
  final void Function({required bool userDismissed})? onDismissed;
}

/// Serializes in-app top banners (auth expiry reminders, Dawn of a New Day
/// rewards, etc.) so two banners never overlap at the top of the screen.
class TopBannerQueue extends GetxService {
  static TopBannerQueue ensure() {
    if (Get.isRegistered<TopBannerQueue>()) {
      return Get.find<TopBannerQueue>();
    }
    return Get.put<TopBannerQueue>(TopBannerQueue(), permanent: true);
  }

  final Queue<TopBannerItem> _pending = Queue<TopBannerItem>();
  final Rx<TopBannerItem?> active = Rx<TopBannerItem?>(null);
  final Set<String> _notifiedShownIds = <String>{};

  int get pendingCount => _pending.length;

  /// Enqueues [item] if eligible and no active or pending item shares [item.id].
  void enqueue(TopBannerItem item) {
    if (item.shouldDisplay != null && !item.shouldDisplay!()) {
      return;
    }
    if (active.value?.id == item.id ||
        _pending.any((queued) => queued.id == item.id)) {
      return;
    }
    if (active.value == null) {
      active.value = item;
      return;
    }
    _pending.addLast(item);
  }

  /// Invoked by [TopBannerOverlayHost] only once [item] is actually mounted
  /// and visible, ensuring `onShown` never fires prematurely while no host is
  /// attached (e.g., during host disposal/remount).
  void notifyDisplayed(TopBannerItem item) {
    if (active.value?.id != item.id) {
      return;
    }
    if (_notifiedShownIds.add(item.id)) {
      item.onShown?.call();
    }
  }

  /// Marks the currently active banner finished and promotes the next eligible
  /// queued item, if any.
  void completeActive(String id) {
    if (active.value?.id != id) {
      return;
    }
    _notifiedShownIds.remove(id);
    _promoteNext();
  }

  void _promoteNext() {
    while (_pending.isNotEmpty) {
      final candidate = _pending.removeFirst();
      if (candidate.shouldDisplay != null && !candidate.shouldDisplay!()) {
        continue;
      }
      active.value = candidate;
      return;
    }
    active.value = null;
  }

  /// Drops any pending or active banners bound to a different account than
  /// [activeMemberId]. Passing an empty string drops all account-bound banners.
  void dismissForAccount(String activeMemberId) {
    final normalized = activeMemberId.trim();
    _pending.removeWhere(
      (item) =>
          item.ownerMemberId != null &&
          item.ownerMemberId!.isNotEmpty &&
          item.ownerMemberId != normalized,
    );
    final current = active.value;
    if (current != null &&
        current.ownerMemberId != null &&
        current.ownerMemberId!.isNotEmpty &&
        current.ownerMemberId != normalized) {
      _notifiedShownIds.remove(current.id);
      _promoteNext();
    }
  }

  /// Convenience helper for enqueuing a `Dawn of a New Day` reward pill banner.
  void enqueueDawnReward(
    DawnReward reward, {
    Duration duration = const Duration(seconds: 4),
    String? id,
    String? ownerMemberId,
    bool Function()? shouldDisplay,
  }) {
    enqueue(
      TopBannerItem(
        id: id ?? 'dawn-reward-${reward.hashCode}',
        duration: duration,
        ownerMemberId: ownerMemberId,
        shouldDisplay: shouldDisplay,
        builder: (context, dismiss) => _DawnRewardTopBanner(
          reward: reward,
          onDismiss: () => unawaited(dismiss(userDismissed: true)),
        ),
      ),
    );
  }

  /// Convenience helper for enqueuing a lightweight app update banner sharing
  /// the exact [LoginFloatingMaterial] family as auth-expiry and dawn banners.
  void enqueueAppUpdate(
    UpdateReleaseInfo release, {
    required VoidCallback onOpenDetails,
    Duration duration = const Duration(seconds: 6),
    String? id,
    bool Function()? shouldDisplay,
    VoidCallback? onShown,
    void Function({required bool userDismissed, required bool openedDetails})?
        onDismissed,
  }) {
    var openedDetails = false;
    var userSwipedDismiss = false;
    enqueue(
      TopBannerItem(
        id: id ?? 'app-update-${release.tagName}',
        duration: duration,
        shouldDisplay: shouldDisplay,
        onShown: onShown,
        onDismissed: ({required bool userDismissed}) {
          onDismissed?.call(
            userDismissed: userDismissed,
            openedDetails: openedDetails,
          );
        },
        builder: (context, dismiss) => _AppUpdateTopBanner(
          release: release,
          onOpenDetails: () {
            if (openedDetails || userSwipedDismiss) {
              return;
            }
            openedDetails = true;
            unawaited(dismiss(userDismissed: false));
            onOpenDetails();
          },
          onDismiss: () {
            userSwipedDismiss = true;
            unawaited(dismiss(userDismissed: true));
          },
        ),
      ),
    );
  }

  /// Convenience helper for enqueuing a cold-start annual report invitation
  /// capsule sharing the exact [LoginFloatingMaterial] family and safe-area
  /// queue guarantees (iPhone Duo / desktop / multi-banner serialization).
  void enqueueAnnualReportInvite({
    required int year,
    required int recordCount,
    required VoidCallback onOpenReport,
    Duration duration = const Duration(seconds: 8),
    String? id,
    bool Function()? shouldDisplay,
    VoidCallback? onShown,
    void Function({required bool userDismissed, required bool openedReport})?
        onDismissed,
  }) {
    var openedReport = false;
    var userSwipedDismiss = false;
    enqueue(
      TopBannerItem(
        id: id ?? 'annual-report-invite-$year',
        duration: duration,
        shouldDisplay: shouldDisplay,
        onShown: onShown,
        onDismissed: ({required bool userDismissed}) {
          onDismissed?.call(
            userDismissed: userDismissed,
            openedReport: openedReport,
          );
        },
        builder: (context, dismiss) => _AnnualReportInviteTopBanner(
          year: year,
          recordCount: recordCount,
          onOpenReport: () {
            if (openedReport || userSwipedDismiss) {
              return;
            }
            openedReport = true;
            unawaited(dismiss(userDismissed: false));
            onOpenReport();
          },
          onDismiss: () {
            userSwipedDismiss = true;
            unawaited(dismiss(userDismissed: true));
          },
        ),
      ),
    );
  }

  void clear() {
    _pending.clear();
    _notifiedShownIds.clear();
    active.value = null;
  }
}

/// Visual host that animates banners emitted by [TopBannerQueue].
///
/// Keeps [child] at a stable slot in the [Stack] whether or not a banner is
/// visible so showing/hiding banners never unmounts nested navigators or resets
/// tab state.
class TopBannerOverlayHost extends StatefulWidget {
  const TopBannerOverlayHost({
    super.key,
    required this.child,
    this.queue,
    this.animationDuration = const Duration(milliseconds: 320),
  });

  final Widget child;
  final TopBannerQueue? queue;
  final Duration animationDuration;

  @override
  State<TopBannerOverlayHost> createState() => _TopBannerOverlayHostState();
}

class _TopBannerOverlayHostState extends State<TopBannerOverlayHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  late final Animation<Offset> _slideAnimation;
  late final TopBannerQueue _queue;
  Worker? _activeWorker;
  Timer? _autoHideTimer;
  TopBannerItem? _displayed;
  String? _builtItemId;
  bool _isDismissing = false;

  @override
  void initState() {
    super.initState();
    _queue = widget.queue ?? TopBannerQueue.ensure();
    _animController = AnimationController(
      vsync: this,
      duration: widget.animationDuration,
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -1.5),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _animController,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeOutCubic,
      ),
    );
    _activeWorker = ever<TopBannerItem?>(_queue.active, _handleActiveChanged);
    if (_queue.active.value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _handleActiveChanged(_queue.active.value);
        }
      });
    }
  }

  void _handleActiveChanged(TopBannerItem? next) {
    if (!mounted) {
      return;
    }
    if (next == null) {
      _autoHideTimer?.cancel();
      _autoHideTimer = null;
      _isDismissing = false;
      _builtItemId = null;
      if (_displayed != null) {
        setState(() => _displayed = null);
      }
      return;
    }
    if (next.shouldDisplay != null && !next.shouldDisplay!()) {
      _queue.completeActive(next.id);
      return;
    }
    if (_displayed?.id == next.id) {
      return;
    }
    _isDismissing = false;
    _builtItemId = null;
    _autoHideTimer?.cancel();
    setState(() => _displayed = next);
    _animController.forward(from: 0);
    final itemId = next.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _isDismissing ||
          _displayed?.id != itemId ||
          _builtItemId != itemId) {
        return;
      }
      _queue.notifyDisplayed(next);
    });
    _autoHideTimer = Timer(next.duration, () {
      unawaited(_dismissItem(itemId, userDismissed: false));
    });
  }

  Future<void> _dismissItem(String itemId, {bool userDismissed = false}) async {
    final current = _displayed;
    if (current == null || current.id != itemId || _isDismissing) {
      return;
    }
    _isDismissing = true;
    _autoHideTimer?.cancel();
    _autoHideTimer = null;
    current.onDismissed?.call(userDismissed: userDismissed);
    try {
      if (mounted) {
        await _animController.reverse().orCancel;
      }
    } on TickerCanceled {
      // Host disposed mid-exit; dispose() completes the active item.
    }
    if (!mounted) {
      return;
    }
    if (_displayed?.id != itemId) {
      return;
    }
    setState(() => _displayed = null);
    _builtItemId = null;
    _isDismissing = false;
    _queue.completeActive(itemId);
  }

  @override
  void dispose() {
    _activeWorker?.dispose();
    _autoHideTimer?.cancel();
    _autoHideTimer = null;
    final dismissingId = _isDismissing ? _displayed?.id : null;
    _animController.dispose();
    if (dismissingId != null) {
      _queue.completeActive(dismissingId);
    }
    super.dispose();
  }

  /// Resolves left/right horizontal bounds for top banners so unfolded iPhone
  /// Duo layouts anchor the banner on the trailing pane clear of the central
  /// fold (`x = 475.5pt ± 13.5pt`) and clear of the 84pt vertical rail.
  static (double? left, double right) resolveHorizontalBounds({
    required Size viewportSize,
    required EdgeInsets safeArea,
    required bool isDesktop,
    AdaptiveEnvironmentSnapshot? environment,
  }) {
    if (isDesktop) {
      return (null, 18);
    }
    const double minMargin = 12;
    const double minDuoAvoidWidth = 27;
    final effectiveRight = math.max(safeArea.right, environment?.safeArea.right ?? 0.0);

    double? avoidRight;
    if (environment != null) {
      for (final region in environment.activeDivisionRegions) {
        final fold = region.frame;
        if (fold.height > fold.width && fold.height > 0) {
          final center = (fold.left + fold.right) / 2;
          final halfAvoid = math.max(fold.width, minDuoAvoidWidth) / 2;
          avoidRight = center + halfAvoid;
          break;
        }
      }
      if (avoidRight == null &&
          environment.nativeSupported &&
          environment.duoVerticalBar &&
          viewportSize.width >= EhSheetFrame.duoInnerMinWidth) {
        avoidRight = viewportSize.width / 2 + minDuoAvoidWidth / 2;
      }
    }
    if (avoidRight == null &&
        PlatformCapabilities.hostPlatform == TargetPlatform.iOS &&
        viewportSize.width >= EhSheetFrame.duoInnerMinWidth &&
        viewportSize.width < 1024 &&
        viewportSize.height >= 600 &&
        viewportSize.height < 768) {
      avoidRight = viewportSize.width / 2 + minDuoAvoidWidth / 2;
    }

    if (avoidRight != null) {
      final trailingPaneWidth = viewportSize.width - effectiveRight - avoidRight;
      if (trailingPaneWidth >= 260) {
        return (avoidRight + minMargin, effectiveRight + minMargin);
      }
    }
    return (minMargin, minMargin);
  }

  @override
  Widget build(BuildContext context) {
    final current = _displayed;
    final isDesktop = PlatformCapabilities.isDesktop;
    if (current != null) {
      _builtItemId = current.id;
    }

    final media = MediaQuery.of(context);
    final liveServiceEnv = Get.isRegistered<AdaptiveEnvironmentService>()
        ? Get.find<AdaptiveEnvironmentService>().snapshot.value
        : null;
    final env =
        AdaptiveEnvironmentScope.maybeOf(context) ??
        (liveServiceEnv != null && !liveServiceEnv.size.isEmpty
            ? liveServiceEnv
            : null);
    final (double? resolvedLeft, double resolvedRight) =
        resolveHorizontalBounds(
          viewportSize: media.size,
          safeArea: media.padding,
          isDesktop: isDesktop,
          environment: env,
        );
    final bool anchoredTrailingPane =
        !isDesktop && resolvedLeft != null && resolvedLeft > 20;
    final bool yieldUiKitViews =
        UiKitOverlayYieldScope.isYieldedOf(context) || current != null;

    // Keep widget.child permanently at index 0 of this Stack (under a stable
    // UiKitOverlayYieldScope) so showing or hiding a banner never unmounts or
    // resets the home navigation tree, while allowing iOS UiKitViews beneath
    // the banner to yield cleanly to their Flutter underlays so they never
    // paint or slice above the banner.
    return Stack(
      children: <Widget>[
        UiKitOverlayYieldScope(
          yielded: yieldUiKitViews,
          child: widget.child,
        ),
        if (current != null)
          Positioned(
            key: ValueKey<String>('top-banner-slot-${current.id}'),
            top: 0,
            left: resolvedLeft,
            right: resolvedRight,
            child: SafeArea(
              left: !anchoredTrailingPane,
              right: !anchoredTrailingPane,
              bottom: false,
              child: Padding(
                padding: EdgeInsets.only(top: isDesktop ? 46 : 0),
                child: ClipRect(
                  clipper: const _TopBannerEdgeClipper(),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: SlideTransition(
                      position: _slideAnimation,
                      child: current.builder(
                        context,
                        ({bool userDismissed = false}) => _dismissItem(
                          current.id,
                          userDismissed: userDismissed,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Clips only the top boundary (above the banner's safe-area/navigation-bar
/// ceiling) while preserving generous horizontal and bottom bleed for drop
/// shadows so sliding banners never pass visibly behind iOS native navigation
/// bar buttons or desktop title chrome.
class _TopBannerEdgeClipper extends CustomClipper<Rect> {
  const _TopBannerEdgeClipper();

  static const double _shadowBleed = 64.0;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    -_shadowBleed,
    0,
    size.width + _shadowBleed,
    size.height + _shadowBleed,
  );

  @override
  bool shouldReclip(_TopBannerEdgeClipper oldClipper) => false;
}

class _DawnRewardTopBanner extends StatelessWidget {
  const _DawnRewardTopBanner({
    required this.reward,
    required this.onDismiss,
  });

  final DawnReward reward;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final palette = ehTheme.palette;
    final accent = EhPalette.accent.resolveFrom(context);
    final accentSoft = EhPalette.accentSoft.resolveFrom(context);
    final l10n = L10n.of(context);
    final isDesktop = PlatformCapabilities.isDesktop;
    final summary = reward.summary;

    return GestureDetector(
      key: const ValueKey<String>('dawn-reward-top-banner'),
      behavior: HitTestBehavior.opaque,
      onTap: onDismiss,
      onVerticalDragEnd: (details) {
        if ((details.primaryVelocity ?? 0) < -80) {
          onDismiss();
        }
      },
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: 58,
          maxWidth: isDesktop ? 420 : 520,
        ),
        child: LoginFloatingMaterial(
          radius: 29,
          tone: LoginGlassTone.regular,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: isDesktop ? MainAxisSize.min : MainAxisSize.max,
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accentSoft,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: EhSvgIcon(
                  CupertinoIcons.sunrise,
                  size: 18,
                  color: accent,
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l10n.daily_reward_banner_title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: palette.text1.resolveFrom(context),
                      ),
                    ),
                    if (summary.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        summary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: palette.text2.resolveFrom(context),
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppUpdateTopBanner extends StatelessWidget {
  const _AppUpdateTopBanner({
    required this.release,
    required this.onOpenDetails,
    required this.onDismiss,
  });

  final UpdateReleaseInfo release;
  final VoidCallback onOpenDetails;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final palette = ehTheme.palette;
    final l10n = L10n.of(context);
    final isDesktop = PlatformCapabilities.isDesktop;
    final isNightly = release.isPrerelease;
    final iconFg = (isNightly
            ? AppUpdateColors.nightlyFg
            : AppUpdateColors.stableFg)
        .resolveFrom(context);
    final iconBg = (isNightly
            ? AppUpdateColors.nightlyBg
            : AppUpdateColors.stableBg)
        .resolveFrom(context);
    final channel = isNightly
        ? AppReleaseChannel.nightly
        : AppReleaseChannel.stable;

    return GestureDetector(
      key: const ValueKey<String>('app-update-top-banner'),
      behavior: HitTestBehavior.opaque,
      onTap: onOpenDetails,
      onVerticalDragEnd: (details) {
        if ((details.primaryVelocity ?? 0) < -80) {
          onDismiss();
        }
      },
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: 58,
          maxWidth: isDesktop ? 440 : 520,
        ),
        child: LoginFloatingMaterial(
          radius: isDesktop ? 999 : 24,
          tone: LoginGlassTone.regular,
          padding: EdgeInsets.symmetric(
            horizontal: isDesktop ? 14 : 12,
            vertical: isDesktop ? 8 : 10,
          ),
          child: Row(
            mainAxisSize: isDesktop ? MainAxisSize.min : MainAxisSize.max,
            children: <Widget>[
              Container(
                width: isDesktop ? 32 : 36,
                height: isDesktop ? 32 : 36,
                decoration: BoxDecoration(
                  color: iconBg,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: EhSvgIcon(
                  isNightly
                      ? CupertinoIcons.lab_flask
                      : CupertinoIcons.arrow_up_circle,
                  size: isDesktop ? 17 : 18,
                  color: iconFg,
                ),
              ),
              const SizedBox(width: 11),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            l10n.update_available_title(release.version),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: palette.text1.resolveFrom(context),
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        AppChannelPill(channel: channel, compact: true),
                      ],
                    ),
                    if (!isDesktop) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        l10n.update_banner_subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: palette.text2.resolveFrom(context),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              LoginTintedActionPill(
                key: const ValueKey<String>('app-update-banner-action'),
                label: l10n.update_view_short,
                height: isDesktop ? 28 : 32,
                horizontalPadding: 13,
                onPressed: onOpenDetails,
              ),
              if (isDesktop) ...<Widget>[
                const SizedBox(width: 6),
                Semantics(
                  button: true,
                  label: CupertinoLocalizations.of(context)
                      .modalBarrierDismissLabel,
                  child: GestureDetector(
                    key: const ValueKey<String>('app-update-banner-dismiss'),
                    behavior: HitTestBehavior.opaque,
                    onTap: onDismiss,
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: EhSvgIcon(
                        CupertinoIcons.xmark,
                        size: 13,
                        color: palette.text3.resolveFrom(context),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AnnualReportInviteTopBanner extends StatelessWidget {
  const _AnnualReportInviteTopBanner({
    required this.year,
    required this.recordCount,
    required this.onOpenReport,
    required this.onDismiss,
  });

  final int year;
  final int recordCount;
  final VoidCallback onOpenReport;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final palette = ehTheme.palette;
    final l10n = L10n.maybeOf(context);
    final isDesktop = PlatformCapabilities.isDesktop;
    const crimsonAccent = Color(0xFFE53D58);
    const crimsonSoft = Color(0x26E53D58);

    final title = l10n?.annual_report_invite_title(year) ?? '$year 年度阅读特刊已出刊';
    final subtitle = l10n?.annual_report_invite_subtitle(recordCount) ??
        '$recordCount 本足迹 · 解锁深夜表盘与 XP 鉴定';
    final actionLabel = l10n?.annual_report_invite_open ?? '翻开';

    return GestureDetector(
      key: const ValueKey<String>('annual-report-invite-top-banner'),
      behavior: HitTestBehavior.opaque,
      onTap: onOpenReport,
      onVerticalDragEnd: (details) {
        if ((details.primaryVelocity ?? 0) < -80) {
          onDismiss();
        }
      },
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: 58,
          maxWidth: isDesktop ? 450 : 520,
        ),
        child: LoginFloatingMaterial(
          radius: isDesktop ? 999 : 24,
          tone: LoginGlassTone.regular,
          padding: EdgeInsets.symmetric(
            horizontal: isDesktop ? 14 : 12,
            vertical: isDesktop ? 8 : 10,
          ),
          child: Row(
            mainAxisSize: isDesktop ? MainAxisSize.min : MainAxisSize.max,
            children: <Widget>[
              Container(
                width: isDesktop ? 32 : 36,
                height: isDesktop ? 32 : 36,
                decoration: BoxDecoration(
                  color: crimsonSoft,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: crimsonAccent.withValues(alpha: 0.42),
                  ),
                ),
                alignment: Alignment.center,
                child: const EhSvgIcon(
                  CupertinoIcons.sparkles,
                  size: 17,
                  color: crimsonAccent,
                ),
              ),
              const SizedBox(width: 11),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: palette.text1.resolveFrom(context),
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                    if (!isDesktop) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: palette.text2.resolveFrom(context),
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              LoginTintedActionPill(
                key: const ValueKey<String>('annual-report-invite-action'),
                label: actionLabel,
                height: isDesktop ? 28 : 32,
                horizontalPadding: 13,
                onPressed: onOpenReport,
              ),
              const SizedBox(width: 4),
              Semantics(
                button: true,
                label: CupertinoLocalizations.of(context)
                    .modalBarrierDismissLabel,
                child: GestureDetector(
                  key: const ValueKey<String>('annual-report-invite-dismiss'),
                  behavior: HitTestBehavior.opaque,
                  onTap: onDismiss,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: EhSvgIcon(
                      CupertinoIcons.xmark,
                      size: 13,
                      color: palette.text3.resolveFrom(context),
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
