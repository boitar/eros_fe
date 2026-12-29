import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:get/get.dart';

import '../annual_report_repository.dart';
import '../data/annual_report_discovery_store.dart';
import '../data/cloud_favorite_sync_service.dart';
import '../models/annual_report_models.dart';
import 'annual_report_theme.dart';

/// 年度报告主控制器：管理年份、同步开关、主题/隐私/动效、报告加载与弹射世界同步等待台。
class AnnualReportController extends GetxController {
  AnnualReportController({
    AnnualReportRepository? repository,
    this.initialYear,
    this.isLoggedInOverride,
    this.memberIdOverride,
    this.displayNameOverride,
    this.isSafeModeOverride,
    this.autoLoad = true,
    DateTime Function()? clock,
  })  : _injectedRepository = repository,
        _clock = clock ?? DateTime.now {
    selectedYear.value = initialYear ??
        AnnualReportDiscoveryStore.resolvePromptTargetYearFor(_clock());
  }

  final AnnualReportRepository? _injectedRepository;
  final DateTime Function() _clock;
  final int? initialYear;
  final bool? isLoggedInOverride;
  final String? memberIdOverride;
  final String? displayNameOverride;
  final bool? isSafeModeOverride;
  final bool autoLoad;

  AnnualReportRepository? _repository;
  AnnualReportRepository get repository =>
      _repository ??= _injectedRepository ?? AnnualReportRepository.createDefault();

  // --- 外观与隐私 ---
  final Rx<AnnualReportThemePreset> themePreset =
      AnnualReportThemePreset.crimson.obs;
  final Rx<AnnualReportPrivacyLevel> privacyLevel =
      AnnualReportPrivacyLevel.normal.obs;
  final Rx<AnnualReportMotionStyle> motionStyle =
      AnnualReportMotionStyle.deck.obs;

  // --- 年份与数据源 ---
  final RxList<int> availableYears = <int>[].obs;
  final RxInt selectedYear =
      AnnualReportDiscoveryStore.resolvePromptTargetYearFor(DateTime.now()).obs;
  final RxBool allowCloudSync = false.obs;
  final Rx<AnnualReportDataMode> activeDataMode =
      AnnualReportDataMode.offline.obs;

  // --- 报告状态 ---
  final Rxn<AnnualReportData> report = Rxn<AnnualReportData>();
  final RxBool isLoading = false.obs;
  final RxnString errorMessage = RxnString();
  final RxInt currentSlideIndex = 0.obs;

  // --- 弹射世界同步等待台状态 ---
  final RxBool playgroundOpen = false.obs;
  final RxBool isSyncing = false.obs;
  final RxBool syncCompleted = false.obs;
  final RxDouble syncProgress = 0.0.obs;
  final RxString syncHeadline = '准备同步云端收藏…'.obs;
  final RxnString syncErrorMessage = RxnString();
  final RxList<String> syncFeedLabels = <String>[].obs;
  final RxInt feverCounter = 0.obs;

  final StreamController<List<CloudFavoritePreviewItem>> _dropsController =
      StreamController<List<CloudFavoritePreviewItem>>.broadcast();
  final List<CloudFavoritePreviewItem> _reservePool =
      <CloudFavoritePreviewItem>[];
  int _reserveCursor = 0;

  CancelToken? _syncCancelToken;
  int _syncReturnSlide = 1;
  int _loadGeneration = 0;

  /// 向 `PinballSyncArena` 推送新打捞球体的实时流。
  Stream<List<CloudFavoritePreviewItem>> get pinballDropsStream =>
      _dropsController.stream;

  /// 当前是否处于已登录状态，决定是否允许勾选云端收藏同步。
  bool get canSyncCloud {
    if (isLoggedInOverride != null) {
      return isLoggedInOverride!;
    }
    if (Get.isRegistered<UserController>()) {
      return Get.find<UserController>().isLogin;
    }
    return false;
  }

  String? get memberId {
    if (memberIdOverride != null) {
      return memberIdOverride;
    }
    if (Get.isRegistered<UserController>()) {
      final id = Get.find<UserController>().user.value.memberId?.trim();
      return (id == null || id.isEmpty) ? null : id;
    }
    return null;
  }

  String get userDisplayName {
    if (displayNameOverride != null && displayNameOverride!.trim().isNotEmpty) {
      return displayNameOverride!.trim();
    }
    if (Get.isRegistered<UserController>()) {
      final user = Get.find<UserController>().user.value;
      final nick = user.nickName?.trim();
      if (nick != null && nick.isNotEmpty) {
        return nick;
      }
      final name = user.username?.trim();
      if (name != null && name.isNotEmpty) {
        return name;
      }
    }
    return '你';
  }

  bool get isSafeModeActive {
    if (isSafeModeOverride != null) {
      return isSafeModeOverride!;
    }
    if (Get.isRegistered<EhSettingService>()) {
      return Get.find<EhSettingService>().isSafeMode.value;
    }
    return false;
  }

  bool get isCloudFused =>
      activeDataMode.value == AnnualReportDataMode.cloudFused ||
      (report.value?.collectionRecap.hasCloudFavorites ?? false);

  @override
  void onInit() {
    super.onInit();
    if (isSafeModeActive) {
      privacyLevel.value = AnnualReportPrivacyLevel.strict;
    }
    allowCloudSync.value = canSyncCloud;
    if (initialYear != null) {
      selectedYear.value = initialYear!;
    }
    if (autoLoad) {
      unawaited(initialize());
    }
  }

  @override
  void onClose() {
    _syncCancelToken?.cancel('controller closed');
    _syncCancelToken = null;
    unawaited(_dropsController.close());
    super.onClose();
  }

  /// 初始化可选年份并加载默认年份报告（优先使用已有云端缓存，否则离线秒开）。
  Future<void> initialize() async {
    isLoading.value = true;
    errorMessage.value = null;
    try {
      final now = _clock();
      final maxReportableYear =
          AnnualReportDiscoveryStore.resolvePromptTargetYearFor(now);
      final yearsInfo = await repository.getAvailableYears(memberId: memberId);
      final allowAboveMax =
          initialYear != null && initialYear! > maxReportableYear;
      final filteredYears = allowAboveMax
          ? yearsInfo.years
          : yearsInfo.years.where((y) => y <= maxReportableYear).toList();
      final sortedYears = filteredYears.isNotEmpty
          ? filteredYears
          : <int>[initialYear ?? maxReportableYear];
      availableYears.assignAll(sortedYears);

      if (initialYear != null) {
        selectedYear.value = initialYear!;
      } else if (sortedYears.contains(maxReportableYear)) {
        selectedYear.value = maxReportableYear;
      } else {
        selectedYear.value = sortedYears.first;
      }

      await loadReportForSelectedYear();
    } catch (e) {
      errorMessage.value = '加载年度报告数据失败：$e';
    } finally {
      isLoading.value = false;
    }
  }

  /// 加载当前选中年份的报告数据。
  Future<void> loadReportForSelectedYear({
    AnnualReportDataMode? forcedMode,
  }) async {
    final gen = ++_loadGeneration;
    isLoading.value = true;
    errorMessage.value = null;
    try {
      final year = selectedYear.value;
      final uid = memberId;
      var mode = forcedMode;
      if (mode == null) {
        if (uid != null && uid.isNotEmpty) {
          final meta = await repository.getSyncMeta(memberId: uid, year: year);
          final hasValidCloudMeta = meta != null &&
              meta.headFavTime != null &&
              meta.headFavTime! > 0;
          mode = hasValidCloudMeta
              ? AnnualReportDataMode.cloudFused
              : AnnualReportDataMode.offline;
        } else {
          mode = AnnualReportDataMode.offline;
        }
      }

      final data = await repository.generateReport(
        AnnualReportConfig(
          year: year,
          mode: mode,
          memberId: uid,
          translateTags: true,
        ),
      );
      if (gen != _loadGeneration || isClosed) {
        return;
      }
      activeDataMode.value = mode;
      report.value = data;
      unawaited(AnnualReportDiscoveryStore.instance.markYearOpened(year));
    } catch (e) {
      if (gen == _loadGeneration && !isClosed) {
        errorMessage.value = '生成 $selectedYear 年度报告失败：$e';
      }
    } finally {
      if (gen == _loadGeneration && !isClosed) {
        isLoading.value = false;
      }
    }
  }

  Future<void> selectYear(int year) async {
    if (selectedYear.value == year && report.value != null) {
      return;
    }
    selectedYear.value = year;
    currentSlideIndex.value = 0;
    await loadReportForSelectedYear();
  }

  void toggleAllowCloudSync() {
    if (!canSyncCloud) {
      allowCloudSync.value = false;
      return;
    }
    allowCloudSync.value = !allowCloudSync.value;
  }

  void setThemePreset(AnnualReportThemePreset preset) {
    themePreset.value = preset;
  }

  void setPrivacyLevel(AnnualReportPrivacyLevel level) {
    if (isSafeModeActive) {
      privacyLevel.value = AnnualReportPrivacyLevel.strict;
      return;
    }
    privacyLevel.value = level;
  }

  void cyclePrivacyLevel() {
    if (isSafeModeActive) {
      privacyLevel.value = AnnualReportPrivacyLevel.strict;
      return;
    }
    privacyLevel.value = privacyLevel.value.next;
  }

  void setMotionStyle(AnnualReportMotionStyle style) {
    motionStyle.value = style;
  }

  void setCurrentSlideIndex(int index) {
    final clamped = index.clamp(0, 8);
    if (currentSlideIndex.value != clamped) {
      currentSlideIndex.value = clamped;
    }
  }

  /// 从封面主按钮或第 7 页触发「翻开档案 / 同步云端收藏」。
  Future<void> openArchive({
    required void Function(int slideIndex) navigateToSlide,
    int returnSlide = 1,
    bool forceCloudSync = false,
  }) async {
    final shouldSync =
        (forceCloudSync || allowCloudSync.value) && canSyncCloud && memberId != null;
    if (!shouldSync) {
      navigateToSlide(returnSlide);
      return;
    }
    await startCloudSyncPlayground(returnSlide: returnSlide);
  }

  /// 打开弹射世界同步等待台：先投首批 2 颗本地真实种子球，再流式投放云端新打捞球体。
  Future<void> startCloudSyncPlayground({int returnSlide = 1}) async {
    final uid = memberId;
    if (!canSyncCloud || uid == null || uid.isEmpty) {
      return;
    }
    _syncCancelToken?.cancel('restart sync');
    final cancelToken = CancelToken();
    _syncCancelToken = cancelToken;

    _syncReturnSlide = returnSlide;
    _reservePool.clear();
    _reserveCursor = 0;
    syncFeedLabels.clear();
    syncErrorMessage.value = null;
    syncCompleted.value = false;
    isSyncing.value = true;
    syncProgress.value = 0.04;
    syncHeadline.value = '正在连接 ${selectedYear.value} 云端收藏夹…';
    playgroundOpen.value = true;

    final year = selectedYear.value;
    // 1) 0% 阶段先从本地历史/本地收藏抽样，立刻落首批 2 颗真实球。
    try {
      final seeds = await repository.loadPinballSeedPreviews(year, limit: 10);
      if (!cancelToken.isCancelled && !isClosed && seeds.isNotEmpty) {
        _reservePool.addAll(seeds);
        final initialWave = seeds.take(2).toList(growable: false);
        _reserveCursor = initialWave.length;
        _pushPinballWave(initialWave);
        syncProgress.value = math.max(syncProgress.value, 0.08);
        syncHeadline.value = '已投放本机藏品热身，正在扫描云端收藏…';
      }
    } catch (_) {}

    if (cancelToken.isCancelled || isClosed) {
      return;
    }

    // 2) 启动真实云端增量同步，逐页消费 newlyDiscoveredPreviews 落球。
    try {
      final result = await repository.syncCloudFavorites(
        memberId: uid,
        year: year,
        cancelToken: cancelToken,
        onProgress: (progress) {
          if (cancelToken.isCancelled || isClosed) {
            return;
          }
          final p = _estimateProgress(progress);
          if (p > syncProgress.value) {
            syncProgress.value = p;
          }
          if (progress.phase == CloudFavoriteSyncPhase.switchingOrder) {
            syncHeadline.value = '临时切换为按收藏时间排序，同步后自动还原…';
          } else if (progress.phase == CloudFavoriteSyncPhase.restoringOrder) {
            syncHeadline.value = '正在还原你的远端收藏夹排序…';
          } else if (progress.pagesFetched > 0) {
            syncHeadline.value =
                '已扫描第 ${progress.pagesFetched} 页 · 命中 ${progress.targetYearMatchedItems} 本 $year 收藏';
          }
          if (progress.newlyDiscoveredPreviews.isNotEmpty) {
            _reservePool.addAll(progress.newlyDiscoveredPreviews);
            _pushPinballWave(progress.newlyDiscoveredPreviews);
          }
        },
      );

      if (cancelToken.isCancelled || isClosed) {
        return;
      }

      if (result.isSuccess ||
          result.status == CloudFavoriteSyncStatus.pausedByPageLimit) {
        syncProgress.value = 1.0;
        syncCompleted.value = true;
        isSyncing.value = false;
        if (result.status == CloudFavoriteSyncStatus.alreadySealed) {
          syncHeadline.value = '$year 年云端收藏已完整归档，直接就绪！';
          _dropFromReserve(4);
        } else if (result.status ==
            CloudFavoriteSyncStatus.pausedByPageLimit) {
          syncHeadline.value =
              '已同步 ${result.pagesFetched} 页（触达单次页数保护，可稍后续拉）';
        } else {
          syncHeadline.value =
              'FEVER！云端收藏同步完成（扫描 ${result.pagesFetched} 页），随时进入档案';
        }
        feverCounter.value++;
        await loadReportForSelectedYear(
          forcedMode: AnnualReportDataMode.cloudFused,
        );
      } else if (result.status == CloudFavoriteSyncStatus.cancelled) {
        isSyncing.value = false;
      } else {
        isSyncing.value = false;
        syncErrorMessage.value = result.errorMessage ?? '云端同步受限，已保留本地数据';
        syncHeadline.value = syncErrorMessage.value!;
        // 即使熔断，若之前已有落盘页也刷新一次融合报告，否则保持离线降级。
        await loadReportForSelectedYear();
      }
    } catch (e) {
      if (!cancelToken.isCancelled && !isClosed) {
        isSyncing.value = false;
        syncErrorMessage.value = '云端同步失败：$e';
        syncHeadline.value = '网络开小差了，可以先用本机记录翻开档案';
      }
    }
  }

  /// 用户点击弹射台「+ 落球」时，优先从已抽样/打捞的真实预览池中补球。
  List<CloudFavoritePreviewItem> takeMoreBalls({int count = 3}) {
    if (_reservePool.isEmpty) {
      return const <CloudFavoritePreviewItem>[];
    }
    final batch = <CloudFavoritePreviewItem>[];
    for (var i = 0; i < count; i++) {
      batch.add(_reservePool[_reserveCursor % _reservePool.length]);
      _reserveCursor++;
    }
    _pushPinballWave(batch);
    return batch;
  }

  void _dropFromReserve(int count) {
    if (_reservePool.isEmpty) {
      return;
    }
    final batch = <CloudFavoritePreviewItem>[];
    for (var i = 0; i < count && i < _reservePool.length; i++) {
      batch.add(_reservePool[_reserveCursor % _reservePool.length]);
      _reserveCursor++;
    }
    _pushPinballWave(batch);
  }

  void _pushPinballWave(List<CloudFavoritePreviewItem> items) {
    if (items.isEmpty || _dropsController.isClosed) {
      return;
    }
    _dropsController.add(items);
    final strict = privacyLevel.value == AnnualReportPrivacyLevel.strict;
    for (final item in items) {
      final label = strict
          ? (item.category ?? '云端藏品')
          : (item.previewTags.isNotEmpty
              ? '#${item.previewTags.first}'
              : item.title);
      syncFeedLabels.insert(0, label);
    }
    if (syncFeedLabels.length > 14) {
      syncFeedLabels.removeRange(14, syncFeedLabels.length);
    }
  }

  double _estimateProgress(CloudFavoriteSyncProgress progress) {
    if (progress.phase == CloudFavoriteSyncPhase.finished) {
      return 1.0;
    }
    if (progress.pagesFetched <= 0) {
      return 0.12;
    }
    // 渐进饱和曲线：1 页 28%，2 页 46%，4 页 68%，8 页 84%，最高封顶 0.94 等终态拉满。
    final normalized = 1.0 - math.exp(-progress.pagesFetched * 0.28);
    return (0.14 + normalized * 0.80).clamp(0.14, 0.94);
  }

  /// 跳过同步，取消未完成请求并立刻进入目标页。
  void skipSyncAndEnter(void Function(int slideIndex) navigateToSlide) {
    _syncCancelToken?.cancel('user skipped');
    _syncCancelToken = null;
    isSyncing.value = false;
    playgroundOpen.value = false;
    navigateToSlide(_syncReturnSlide);
  }

  /// 同步完成后点击「进入档案 →」关闭弹射台。
  void enterAfterSync(void Function(int slideIndex) navigateToSlide) {
    playgroundOpen.value = false;
    navigateToSlide(_syncReturnSlide);
  }
}
