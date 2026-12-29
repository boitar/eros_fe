import 'dart:async';

import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/annual_report/annual_report_repository.dart';
import 'package:eros_fe/annual_report/data/annual_report_discovery_store.dart';
import 'package:eros_fe/common/controller/update_controller.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/service/auth_session_service.dart';
import 'package:eros_fe/common/service/dawn_reward_service.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/layout_service.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/pages/login/widget/login_material_chrome.dart';
import 'package:eros_fe/pages/setting/account_session_page.dart';
import 'package:eros_fe/pages/tab/controller/setting_controller.dart';
import 'package:eros_fe/widget/top_banner_queue.dart';
import 'package:eros_fe/widget/update_release_sheet.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';

/// 应用内页面顶部提示胶囊宿主（非系统推送通知）。
///
/// 通过共享 [TopBannerQueue] 串行调度：
/// - 登录态临期 / 超期提醒（冷启动与回到前台检查，停留 7 秒，支持上滑或点 `×` 24h 冷却）；
/// - 每日登录奖励（Dawn of a New Day）到账提醒（停留 4 秒，无 `×`，上滑或点按即收起）；
/// - 新版本更新轻浮条（冷启动静默检查 `boitar/eros_fe`，停留 6 秒，点击开 `UpdateReleaseSheet`，上滑/自动隐藏 24h 静默）。
class AuthExpiryTopBannerHost extends StatefulWidget {
  const AuthExpiryTopBannerHost({
    super.key,
    required this.child,
    this.launchDelay = const Duration(milliseconds: 900),
    this.updateCheckDelay = const Duration(milliseconds: 1400),
    this.annualReportCheckDelay = const Duration(milliseconds: 1850),
    this.autoHideDuration = const Duration(seconds: 7),
    this.enableAutoUpdateCheck = true,
    this.enableAnnualReportPrompt = true,
    this.queue,
    this.updateController,
    this.discoveryStore,
    this.annualReportRecordCounter,
  });

  final Widget child;
  final Duration launchDelay;
  final Duration updateCheckDelay;
  final Duration annualReportCheckDelay;
  final Duration autoHideDuration;
  final bool enableAutoUpdateCheck;
  final bool enableAnnualReportPrompt;
  final TopBannerQueue? queue;
  final UpdateController? updateController;
  final AnnualReportDiscoveryStore? discoveryStore;
  final Future<int> Function(int year)? annualReportRecordCounter;

  @override
  State<AuthExpiryTopBannerHost> createState() =>
      _AuthExpiryTopBannerHostState();
}

class _AuthExpiryTopBannerHostState extends State<AuthExpiryTopBannerHost>
    with WidgetsBindingObserver {
  Timer? _launchTimer;
  Timer? _updateTimer;
  Timer? _annualReportTimer;

  TopBannerQueue get _queue => widget.queue ?? TopBannerQueue.ensure();
  AnnualReportDiscoveryStore get _discoveryStore =>
      widget.discoveryStore ?? AnnualReportDiscoveryStore.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleCheck(widget.launchDelay);
    if (widget.enableAutoUpdateCheck) {
      _updateTimer = Timer(
        widget.updateCheckDelay,
        () => unawaited(_checkAndEnqueueAppUpdate()),
      );
    }
    if (widget.enableAnnualReportPrompt) {
      _annualReportTimer = Timer(
        widget.annualReportCheckDelay,
        () => unawaited(_checkAndEnqueueAnnualReport()),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _scheduleCheck(const Duration(milliseconds: 600));
    }
  }

  void _scheduleCheck(Duration delay) {
    _launchTimer?.cancel();
    _launchTimer = Timer(delay, _evaluateAndEnqueue);
  }

  void _evaluateAndEnqueue() {
    if (!mounted || !Get.isRegistered<UserController>()) {
      return;
    }
    final userCtrl = Get.find<UserController>();
    final memberId = userCtrl.isLogin
        ? (userCtrl.user.value.memberId?.trim() ?? '')
        : '';
    final authService = AuthSessionService.ensure();
    if (authService.shouldShowStartupBanner(isLoggedIn: userCtrl.isLogin)) {
      _queue.enqueue(
        TopBannerItem(
          id: 'auth-expiry-top-banner-$memberId',
          ownerMemberId: memberId,
          duration: widget.autoHideDuration,
          shouldDisplay: () =>
              Get.isRegistered<UserController>() &&
              Get.find<UserController>().isLogin &&
              (Get.find<UserController>().user.value.memberId?.trim() ?? '') ==
                  memberId &&
              AuthSessionService.ensure().shouldShowStartupBanner(
                isLoggedIn: true,
              ),
          onShown: () => AuthSessionService.ensure().markStartupBannerShown(),
          onDismissed: ({required bool userDismissed}) {
            if (!userDismissed) {
              return;
            }
            if (Get.isRegistered<UserController>() &&
                (Get.find<UserController>().user.value.memberId?.trim() ?? '') ==
                    memberId) {
              AuthSessionService.ensure().dismissStartupBannerForCooldown();
            }
          },
          builder: (bannerContext, dismiss) => _buildAuthExpiryBanner(
            bannerContext,
            dismiss: dismiss,
          ),
        ),
      );
    }

    if (userCtrl.isLogin && Get.isRegistered<DawnRewardService>()) {
      unawaited(Get.find<DawnRewardService>().checkAndClaim());
    }
  }

  Future<void> _checkAndEnqueueAppUpdate() async {
    if (!mounted) {
      return;
    }
    final updateCtrl = widget.updateController ??
        (Get.isRegistered<UpdateController>()
            ? Get.find<UpdateController>()
            : null);
    if (updateCtrl == null) {
      return;
    }
    final state = await updateCtrl.checkUpdate(silent: true);
    if (!mounted ||
        state != UpdateCheckState.updateAvailable ||
        !updateCtrl.shouldShowTopBanner()) {
      return;
    }
    final release = updateCtrl.latestRelease.value;
    if (release == null) {
      return;
    }
    final tag = release.tagName;
    _queue.enqueueAppUpdate(
      release,
      shouldDisplay: () =>
          mounted &&
          updateCtrl.hasUnignoredUpdate &&
          updateCtrl.latestRelease.value?.tagName == tag &&
          updateCtrl.shouldShowTopBanner(),
      onShown: () => updateCtrl.markBannerShownInSession(tag),
      onDismissed: ({required bool userDismissed, required bool openedDetails}) {
        if (!openedDetails) {
          // Scheme A: both swipe-up dismissal and auto-hide silence the same
          // release tag for 24h without permanently ignoring the version.
          updateCtrl.silenceBannerForCooldown(tag);
        }
      },
      onOpenDetails: () {
        // If the user tapped the banner mid-exit during auto-hide, undo any
        // 24-hour silence that auto-hide just wrote for this same tag.
        updateCtrl.clearBannerCooldownForTag(tag);
        updateCtrl.markBannerShownInSession(tag);
        if (!mounted) {
          return;
        }
        unawaited(
          showUpdateReleaseSheet(
            context,
            release: release,
            controller: updateCtrl,
          ),
        );
      },
    );
  }

  Future<void> _checkAndEnqueueAnnualReport() async {
    if (!mounted) {
      return;
    }
    var isSafeMode = false;
    if (Get.isRegistered<EhSettingService>()) {
      try {
        isSafeMode = Get.find<EhSettingService>().isSafeMode.value;
      } catch (_) {
        isSafeMode = false;
      }
    }
    if (isSafeMode) {
      return;
    }
    final targetYear = _discoveryStore.resolveActiveSeasonYear();
    if (targetYear == null) {
      return;
    }
    if (_discoveryStore.isYearOpened(targetYear) ||
        _discoveryStore.isLaunchBannerInCooldown()) {
      return;
    }

    int recordCount = 0;
    try {
      if (widget.annualReportRecordCounter != null) {
        recordCount = await widget.annualReportRecordCounter!(targetYear);
      } else {
        final (startMs, endMs) =
            AnnualReportRepository.resolveTimeRange(targetYear);
        if (startMs != null && endMs != null) {
          final items = await isarHelper.getHistoryInRange(startMs, endMs);
          recordCount = items.length;
        }
      }
    } catch (_) {
      return;
    }

    if (!mounted ||
        !_discoveryStore.shouldShowLaunchBanner(
          isSafeMode: isSafeMode,
          targetYear: targetYear,
          recordCount: recordCount,
        )) {
      return;
    }

    _queue.enqueueAnnualReportInvite(
      year: targetYear,
      recordCount: recordCount,
      shouldDisplay: () {
        if (!mounted) {
          return false;
        }
        var safe = false;
        if (Get.isRegistered<EhSettingService>()) {
          try {
            safe = Get.find<EhSettingService>().isSafeMode.value;
          } catch (_) {
            safe = false;
          }
        }
        return _discoveryStore.shouldShowLaunchBanner(
          isSafeMode: safe,
          targetYear: targetYear,
          recordCount: recordCount,
        );
      },
      onDismissed: ({required bool userDismissed, required bool openedReport}) {
        if (userDismissed && !openedReport) {
          unawaited(_discoveryStore.dismissLaunchBanner());
        }
      },
      onOpenReport: () {
        unawaited(_discoveryStore.markYearOpened(targetYear));
        if (!mounted) {
          return;
        }
        Get.toNamed<void>(
          EHRoutes.annualReport,
          arguments: <String, dynamic>{'year': targetYear},
        );
      },
    );
  }

  void _openAccountCenter(TopBannerDismissFn dismiss) {
    unawaited(dismiss(userDismissed: false));
    if (usesDesktopSettingPanes && Get.isRegistered<LayoutServices>()) {
      Get.find<LayoutServices>().tabNavigation.select(EHRoutes.setting);
      if (Get.isRegistered<SettingViewController>()) {
        Get.find<SettingViewController>().open(EHRoutes.accountSession);
      }
      return;
    }
    Get.toNamed(EHRoutes.accountSession);
  }

  Future<void> _openReauthenticate(
    BuildContext bannerContext,
    TopBannerDismissFn dismiss,
  ) async {
    await dismiss(userDismissed: false);
    if (!bannerContext.mounted) {
      return;
    }
    await showReauthenticateSheet(bannerContext);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _launchTimer?.cancel();
    _updateTimer?.cancel();
    _annualReportTimer?.cancel();
    super.dispose();
  }

  Widget _buildAuthExpiryBanner(
    BuildContext bannerContext, {
    required TopBannerDismissFn dismiss,
  }) {
    final authService = AuthSessionService.ensure();
    final snap = authService.snapshot.value;
    final now = authService.now;
    final remDays = snap.remainingDaysAt(now);
    final progress = snap.progressAt(now);
    final status = snap.statusAt(now);
    final tone = switch (status) {
      AuthCountdownStatus.valid => AuthCountdownTone.valid,
      AuthCountdownStatus.expiring => AuthCountdownTone.expiring,
      AuthCountdownStatus.expired => AuthCountdownTone.expired,
    };
    final strings = AuthStrings.of(bannerContext);
    final palette = ehTheme.palette;
    final isDesktop = PlatformCapabilities.isDesktop;

    return GestureDetector(
      key: const ValueKey<String>('auth-expiry-top-banner'),
      onVerticalDragEnd: (details) {
        if ((details.primaryVelocity ?? 0) < -80) {
          unawaited(dismiss(userDismissed: true));
        }
      },
      onTap: () => _openAccountCenter(dismiss),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: isDesktop ? 460 : 520,
        ),
        child: LoginFloatingMaterial(
          radius: isDesktop ? 999 : 22,
          tone: LoginGlassTone.regular,
          padding: EdgeInsets.symmetric(
            horizontal: isDesktop ? 14 : 13,
            vertical: isDesktop ? 8 : 11,
          ),
          child: Row(
            mainAxisSize: isDesktop ? MainAxisSize.min : MainAxisSize.max,
            children: <Widget>[
              CountdownRingBadge(
                remainingDays: remDays,
                progress: progress,
                status: tone,
                size: isDesktop ? 32 : 38,
                strokeWidth: 3.6,
                compact: true,
              ),
              const SizedBox(width: 11),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      strings.bannerTitle(remDays),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: palette.text1.resolveFrom(bannerContext),
                      ),
                    ),
                    if (!isDesktop)
                      Text(
                        strings.bannerSubtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.text2.resolveFrom(bannerContext),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              LoginTintedActionPill(
                key: const ValueKey<String>('auth-expiry-banner-action'),
                label: strings.reauthenticate,
                height: isDesktop ? 28 : 32,
                horizontalPadding: 13,
                onPressed: () => _openReauthenticate(bannerContext, dismiss),
              ),
              if (isDesktop) ...<Widget>[
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () => unawaited(dismiss(userDismissed: true)),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: EhSvgIcon(
                      CupertinoIcons.xmark,
                      size: 13,
                      color: palette.text3.resolveFrom(bannerContext),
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

  @override
  Widget build(BuildContext context) {
    return TopBannerOverlayHost(
      queue: _queue,
      child: widget.child,
    );
  }
}
