import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/common/parser/gallery_list_parser.dart';
import 'package:eros_fe/common/parser/user_profile_parser.dart';
import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/models/index.dart';
import 'package:eros_fe/network/api.dart';
import 'package:eros_fe/network/app_dio/pdio.dart';
import 'package:eros_fe/network/favorite_mutation.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:synchronized/synchronized.dart';

import '../domain/annual_report_tag_rules.dart';
import '../models/annual_report_models.dart';
import 'annual_report_store.dart';
import 'entities/annual_report_entities.dart';
import 'local_report_source.dart';

/// 云端收藏同步最终状态。
enum CloudFavoriteSyncStatus {
  /// 已扫完目标范围（越过年初边界或到达末页）。
  completed,

  /// 命中增量水位早停，数据已是最新。
  incrementalUpToDate,

  /// 往年已封存，无需重复抓取。
  alreadySealed,

  /// 触达单次软页数上限，已保存断点供下次续拉。
  pausedByPageLimit,

  /// 用户主动取消，已保留断点与已落盘数据。
  cancelled,

  /// 429 / 503 / Cloudflare 限流熔断。
  rateLimited,

  /// IP / 账号被封禁熔断。
  banned,

  /// 登录态失效熔断。
  authExpired,

  /// 其他网络或解析错误熔断。
  error,
}

/// 同步过程中的阶段枚举。
enum CloudFavoriteSyncPhase {
  preparing,
  switchingOrder,
  fetching,
  restoringOrder,
  finished,
}

/// 同步进度快照。
class CloudFavoriteSyncProgress {
  const CloudFavoriteSyncProgress({
    required this.phase,
    required this.pagesFetched,
    required this.maxPages,
    required this.totalScannedItems,
    required this.targetYearMatchedItems,
    this.newestFavTimeMs,
    this.oldestFavTimeMs,
    this.status,
    this.message,
    this.newlyDiscoveredPreviews = const <CloudFavoritePreviewItem>[],
  });

  final CloudFavoriteSyncPhase phase;
  final int pagesFetched;
  final int maxPages;
  final int totalScannedItems;
  final int targetYearMatchedItems;
  final int? newestFavTimeMs;
  final int? oldestFavTimeMs;
  final CloudFavoriteSyncStatus? status;
  final String? message;

  /// 本页新发现并命中目标年份的轻量预览卡片（最多 6 条，跨页去重；无命中时为空列表）。
  final List<CloudFavoritePreviewItem> newlyDiscoveredPreviews;
}

/// 同步结果对象。
class CloudFavoriteSyncResult {
  const CloudFavoriteSyncResult({
    required this.status,
    required this.pagesFetched,
    required this.savedRecordsCount,
    required this.targetYearMatchedCount,
    required this.restoredPostedOrder,
    required this.yearSealed,
    this.resumeCursor,
    this.newestFavTimeMs,
    this.oldestFavTimeMs,
    this.errorMessage,
    this.favcatSummaries = const <AnnualReportFavcatSummary>[],
  });

  final CloudFavoriteSyncStatus status;
  final int pagesFetched;
  final int savedRecordsCount;
  final int targetYearMatchedCount;
  final bool restoredPostedOrder;
  final bool yearSealed;
  final String? resumeCursor;
  final int? newestFavTimeMs;
  final int? oldestFavTimeMs;
  final String? errorMessage;
  final List<AnnualReportFavcatSummary> favcatSummaries;

  bool get isSuccess =>
      status == CloudFavoriteSyncStatus.completed ||
      status == CloudFavoriteSyncStatus.incrementalUpToDate ||
      status == CloudFavoriteSyncStatus.alreadySealed;
}

/// 原始 `/favorites.php` 响应封装。
class FavoritePageResponse {
  const FavoritePageResponse({
    required this.statusCode,
    required this.body,
    this.finalUri,
    this.locationHeader,
    this.headers = const <String, String>{},
  });

  final int statusCode;
  final String body;
  final Uri? finalUri;
  final String? locationHeader;
  final Map<String, String> headers;
}

/// 可注入的只读收藏页抓取通道抽象（不经过会改写全局设置的 `FavoriteListHttpTransformer`）。
abstract class FavoritePageFetcher {
  Future<FavoritePageResponse> fetchFavoritesPage({
    required Map<String, dynamic> queryParameters,
    CancelToken? cancelToken,
  });
}

/// 复用项目 Dio 网络层（Cookie、代理、SNI bypass、BaseUrl、CancelToken）的只读抓取实现。
class DioFavoritePageFetcher implements FavoritePageFetcher {
  DioFavoritePageFetcher({Dio? dio}) : _injectedDio = dio;

  final Dio? _injectedDio;

  Dio get _dio => _injectedDio ?? DioHttpClient(dioConfig: globalDioConfig).dio;

  @override
  Future<FavoritePageResponse> fetchFavoritesPage({
    required Map<String, dynamic> queryParameters,
    CancelToken? cancelToken,
  }) async {
    final options = favoriteNetworkCacheOptions(Api.cacheOption).toOptions()
      ..responseType = ResponseType.plain
      ..followRedirects = true
      ..validateStatus = (int? status) => status != null && status < 600;

    final Response<dynamic> response = await _dio.get<dynamic>(
      '/favorites.php',
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
    );

    final headers = <String, String>{};
    response.headers.forEach((name, values) {
      if (values.isNotEmpty) {
        headers[name.toLowerCase()] = values.join(', ');
      }
    });
    final body = response.data is String
        ? response.data as String
        : (response.data?.toString() ?? '');
    return FavoritePageResponse(
      statusCode: response.statusCode ?? 0,
      body: body,
      finalUri: response.realUri,
      locationHeader: headers['location'],
      headers: headers,
    );
  }
}

typedef PageDelayCallback = Future<void> Function(
  int pageIndex,
  CancelToken? cancelToken,
);

/// Phase 2 云端收藏增量同步引擎。
///
/// 具备：
/// - 独立只读通道，不改写用户本地排序设置；
/// - 排序现场保护（若远端为 `Published` / `fs_p`，自动临时切 `fs_f` 并在 `finally` 还原 `fs_p`）；
/// - 往年 `seek` 定位加速与异常自动回退；
/// - 越界封存、增量早停、页数软上限断点续传、取消保护、429/503/ban/登录失效熔断；
/// - 单并发互斥锁与可注入页间抖动防频控。
class CloudFavoriteSyncService {
  CloudFavoriteSyncService({
    required this.store,
    FavoritePageFetcher? fetcher,
    DateTime Function()? clock,
    PageDelayCallback? pageDelay,
    this.defaultMaxPages = 80,
    this.incrementalStopThreshold = 5,
  })  : _fetcher = fetcher ?? DioFavoritePageFetcher(),
        _clock = clock ?? DateTime.now,
        _pageDelay = pageDelay ?? _defaultPageDelay;

  final AnnualReportStore store;
  final FavoritePageFetcher _fetcher;
  final DateTime Function() _clock;
  final PageDelayCallback _pageDelay;
  final int defaultMaxPages;
  final int incrementalStopThreshold;

  static final Map<String, Lock> _syncLocksByAccount = <String, Lock>{};

  static Lock _lockForAccount(String accountKey) {
    final normalized = accountKey.isEmpty ? '__anonymous__' : accountKey;
    return _syncLocksByAccount.putIfAbsent(normalized, Lock.new);
  }

  static const int _maxPreviewsPerPage = 6;
  static final math.Random _random = math.Random();

  static Future<void> _defaultPageDelay(
    int pageIndex,
    CancelToken? cancelToken,
  ) async {
    final delayMs = 800 + _random.nextInt(601); // 800 ~ 1400ms
    final completer = Completer<void>();
    final timer = Timer(Duration(milliseconds: delayMs), () {
      if (!completer.isCompleted) {
        completer.complete();
      }
    });
    if (cancelToken != null) {
      unawaited(
        cancelToken.whenCancel.then((_) {
          timer.cancel();
          if (!completer.isCompleted) {
            completer.complete();
          }
        }),
      );
    }
    await completer.future;
  }

  /// 针对指定年份执行云端收藏增量同步的语义化入口（[syncFavorites] 便捷封装）。
  Future<CloudFavoriteSyncResult> syncYear({
    required String memberId,
    required int year,
    bool forceFullSync = false,
    int? maxPages,
    CancelToken? cancelToken,
    void Function(CloudFavoriteSyncProgress progress)? onProgress,
  }) {
    return syncFavorites(
      memberId: memberId,
      year: year,
      forceFullSync: forceFullSync,
      maxPages: maxPages,
      cancelToken: cancelToken,
      onProgress: onProgress,
    );
  }

  /// 执行一次针对 [memberId] 与目标 [year]（`null` 表示全量/全部时间，meta 键使用 `0`）的同步。
  Future<CloudFavoriteSyncResult> syncFavorites({
    required String memberId,
    int? year,
    bool forceFullSync = false,
    int? maxPages,
    CancelToken? cancelToken,
    void Function(CloudFavoriteSyncProgress progress)? onProgress,
  }) {
    final trimmedMemberId = memberId.trim();
    return _lockForAccount(trimmedMemberId).synchronized(
      () => _runSyncLocked(
        memberId: trimmedMemberId,
        year: year,
        forceFullSync: forceFullSync,
        maxPages: maxPages ?? defaultMaxPages,
        cancelToken: cancelToken,
        onProgress: onProgress,
      ),
    );
  }

  Future<CloudFavoriteSyncResult> _runSyncLocked({
    required String memberId,
    required int? year,
    required bool forceFullSync,
    required int maxPages,
    required CancelToken? cancelToken,
    required void Function(CloudFavoriteSyncProgress progress)? onProgress,
  }) async {
    if (memberId.isEmpty) {
      return const CloudFavoriteSyncResult(
        status: CloudFavoriteSyncStatus.authExpired,
        pagesFetched: 0,
        savedRecordsCount: 0,
        targetYearMatchedCount: 0,
        restoredPostedOrder: false,
        yearSealed: false,
        errorMessage: '未登录账号，无法同步云端收藏',
      );
    }

    final now = _clock();
    final currentYear = now.year;
    final metaYearKey = year ?? 0;
    final isPastYear = year != null && year < currentYear;
    final existingMeta = await store.getSyncMeta(memberId, metaYearKey);
    final allAccountMetas = await store.getAllSyncMetas(memberId);
    final hadPendingRestore =
        (existingMeta?.pendingRestorePostedOrder ?? false) ||
            allAccountMetas.any((m) => m.pendingRestorePostedOrder);

    final bool staleMissingFavTimeMeta = existingMeta != null &&
        (existingMeta.headFavTime == null || existingMeta.headFavTime! <= 0);

    if (isPastYear &&
        !forceFullSync &&
        !staleMissingFavTimeMeta &&
        existingMeta != null &&
        existingMeta.yearSealed &&
        (existingMeta.resumeCursor?.isEmpty ?? true)) {
      var restoredFromCrash = false;
      if (hadPendingRestore) {
        try {
          await _fetcher.fetchFavoritesPage(
            queryParameters: const <String, dynamic>{
              'inline_set': EHConst.FAV_ORDER_POSTED,
            },
          );
          restoredFromCrash = true;
          await _clearPendingRestoreFlags(memberId, allAccountMetas);
        } catch (e) {
          logger.w('restore pending posted order (fs_p) failed: $e');
        }
      }
      final summaries =
          AnnualReportFavcatSummary.decodeList(existingMeta.favcatSummaryJson);
      final progress = CloudFavoriteSyncProgress(
        phase: CloudFavoriteSyncPhase.finished,
        pagesFetched: 0,
        maxPages: maxPages,
        totalScannedItems: 0,
        targetYearMatchedItems: 0,
        status: CloudFavoriteSyncStatus.alreadySealed,
        message: '$year 年云端收藏已封存，无需重复拉取',
      );
      onProgress?.call(progress);
      return CloudFavoriteSyncResult(
        status: CloudFavoriteSyncStatus.alreadySealed,
        pagesFetched: 0,
        savedRecordsCount: 0,
        targetYearMatchedCount: 0,
        restoredPostedOrder: restoredFromCrash,
        yearSealed: true,
        favcatSummaries: summaries,
      );
    }

    final yearStartMs =
        year != null ? DateTime(year, 1, 1).millisecondsSinceEpoch : null;
    final yearEndMs =
        year != null ? DateTime(year + 1, 1, 1).millisecondsSinceEpoch : null;
    final lowerBoundMs = yearStartMs != null
        ? yearStartMs - Duration.millisecondsPerDay
        : null;

    final bool effectiveFullSync = forceFullSync || staleMissingFavTimeMeta;
    final previousHeadFavTime =
        effectiveFullSync ? null : existingMeta?.headFavTime;
    String? activeCursor =
        effectiveFullSync ? null : existingMeta?.resumeCursor;
    if (activeCursor != null && activeCursor.isEmpty) {
      activeCursor = null;
    }

    bool needRestorePostedOrder = hadPendingRestore;
    bool restoredPostedOrder = false;
    bool sawUnparsedFavTimePage = false;
    int pagesFetched = 0;
    int savedRecordsCount = 0;
    int targetYearMatchedCount = 0;
    int consecutiveUnchanged = 0;
    int? newestFavTimeMs;
    String? newestGid;
    int? oldestFavTimeMs;
    List<AnnualReportFavcatSummary> latestFavcatSummaries =
        AnnualReportFavcatSummary.decodeList(existingMeta?.favcatSummaryJson);
    bool yearSealed =
        !effectiveFullSync && (existingMeta?.yearSealed ?? false);
    String? nextCursorToPersist = activeCursor;
    final Set<String> emittedPreviewGids = <String>{};

    CloudFavoriteSyncStatus finalStatus = CloudFavoriteSyncStatus.completed;
    String? errorMessage;

    void emitProgress(
      CloudFavoriteSyncPhase phase, {
      CloudFavoriteSyncStatus? status,
      String? message,
      List<CloudFavoritePreviewItem> newlyDiscoveredPreviews =
          const <CloudFavoritePreviewItem>[],
    }) {
      onProgress?.call(
        CloudFavoriteSyncProgress(
          phase: phase,
          pagesFetched: pagesFetched,
          maxPages: maxPages,
          totalScannedItems: savedRecordsCount,
          targetYearMatchedItems: targetYearMatchedCount,
          newestFavTimeMs: newestFavTimeMs,
          oldestFavTimeMs: oldestFavTimeMs,
          status: status,
          message: message,
          newlyDiscoveredPreviews: newlyDiscoveredPreviews,
        ),
      );
    }

    emitProgress(CloudFavoriteSyncPhase.preparing, message: '准备同步云端收藏');

    try {
      bool useSeekOnFirstPage = isPastYear && activeCursor == null;
      bool seekFallbackTried = false;

      while (true) {
        if (cancelToken?.isCancelled ?? false) {
          finalStatus = CloudFavoriteSyncStatus.cancelled;
          break;
        }

        if (pagesFetched > 0) {
          await _pageDelay(pagesFetched, cancelToken);
          if (cancelToken?.isCancelled ?? false) {
            finalStatus = CloudFavoriteSyncStatus.cancelled;
            break;
          }
        }

        final query = <String, dynamic>{};
        final bool sendingSeek = pagesFetched == 0 && useSeekOnFirstPage;
        if (activeCursor != null && activeCursor.isNotEmpty) {
          query['next'] = activeCursor;
        } else if (sendingSeek && year != null) {
          query['seek'] = '${year + 1}-01-02';
        }

        emitProgress(
          CloudFavoriteSyncPhase.fetching,
          message: '正在同步第 ${pagesFetched + 1} 页',
        );

        var response = await _fetchChecked(
          queryParameters: query,
          cancelToken: cancelToken,
        );

        // 视图模式非 Compact (dm_l) 时先切为 dm_l 以确保解析出完整列与收藏时间。
        if (!isGalleryListDmL(response.body)) {
          final dmlQuery = Map<String, dynamic>.of(query)
            ..['inline_set'] = 'dm_l';
          response = await _fetchChecked(
            queryParameters: dmlQuery,
            cancelToken: cancelToken,
          );
        }

        // 首包排序现场检测：若远端当前为 Published (fs_p)，临时切换为 Favorited (fs_f)。
        if (pagesFetched == 0) {
          final bool? isOrderFav = isFavoriteOrder(response.body);
          if (isOrderFav == false) {
            needRestorePostedOrder = true;
            // 在发出 inline_set=fs_f 之前先落盘崩溃兜底标记，防止进程中途被杀导致远端排序丢失。
            await store.putSyncMeta(
              AnnualReportSyncMeta(
                memberId: memberId,
                year: metaYearKey,
                headFavTime: existingMeta?.headFavTime,
                headGid: existingMeta?.headGid,
                resumeCursor: activeCursor,
                yearSealed: yearSealed,
                pendingRestorePostedOrder: true,
                lastSyncTime: existingMeta?.lastSyncTime,
                lastSyncedPages: existingMeta?.lastSyncedPages ?? 0,
                favcatSummaryJson: existingMeta?.favcatSummaryJson,
              ),
            );
            emitProgress(
              CloudFavoriteSyncPhase.switchingOrder,
              message: '检测到收藏夹按发布时间排序，临时切换为按收藏时间读取',
            );
            final reorderQuery = Map<String, dynamic>.of(query)
              ..['inline_set'] = EHConst.FAV_ORDER_FAV;
            response = await _fetchChecked(
              queryParameters: reorderQuery,
              cancelToken: cancelToken,
            );
            if (!isGalleryListDmL(response.body)) {
              final dmlQuery = Map<String, dynamic>.of(query)
                ..['inline_set'] = 'dm_l';
              response = await _fetchChecked(
                queryParameters: dmlQuery,
                cancelToken: cancelToken,
              );
            }
          }
        }

        var galleryList = parseGalleryListOfFav(response.body);

        // 往年 seek 异常落空时（空列表但账户总收藏 > 0），平滑退回常规首页游标翻页。
        if (sendingSeek &&
            !seekFallbackTried &&
            (galleryList.gallerys?.isEmpty ?? true) &&
            _hasAnyFavoriteCount(galleryList.favList)) {
          seekFallbackTried = true;
          useSeekOnFirstPage = false;
          response = await _fetchChecked(
            queryParameters: const <String, dynamic>{},
            cancelToken: cancelToken,
          );
          if (!isGalleryListDmL(response.body)) {
            response = await _fetchChecked(
              queryParameters: const <String, dynamic>{'inline_set': 'dm_l'},
              cancelToken: cancelToken,
            );
          }
          galleryList = parseGalleryListOfFav(response.body);
        }

        pagesFetched += 1;

        if (galleryList.favList != null && galleryList.favList!.isNotEmpty) {
          latestFavcatSummaries = galleryList.favList!
              .map(
                (f) => AnnualReportFavcatSummary(
                  favId: f.favId,
                  favTitle: f.favTitle,
                  totNum: f.totNum,
                ),
              )
              .toList(growable: false);
        }

        final providers = galleryList.gallerys ?? const <GalleryProvider>[];
        final syncNowMs = _clock().millisecondsSinceEpoch;
        final pageRecords = <CloudFavoriteRecord>[];
        final providerByGid = <String, GalleryProvider>{};
        for (final provider in providers) {
          final gid = provider.gid?.trim() ?? '';
          if (gid.isEmpty) {
            continue;
          }
          providerByGid.putIfAbsent(gid, () => provider);
          final favTime = provider.favTime ?? 0;
          final tagsJson = jsonEncode(
            (provider.simpleTags ?? const <SimpleTag>[])
                .map((e) => e.toJson())
                .toList(growable: false),
          );
          final filecount = int.tryParse(provider.filecount ?? '') ?? 0;
          final title = (provider.japaneseTitle?.trim().isNotEmpty ?? false)
              ? provider.japaneseTitle!.trim()
              : (provider.englishTitle?.trim() ?? '');
          pageRecords.add(
            CloudFavoriteRecord(
              memberId: memberId,
              gid: gid,
              token: provider.token ?? '',
              title: title,
              imgUrl: provider.imgUrl ?? '',
              category: provider.category ?? '',
              filecount: filecount,
              rating: provider.rating ?? provider.ratingFallBack,
              favcat: provider.favcat ?? '',
              favTitle: provider.favTitle ?? '',
              favTime: favTime,
              favNote: provider.favNote,
              postTime: provider.postTime,
              simpleTagsJson: tagsJson,
              syncedAt: syncNowMs,
            ),
          );
        }

        // 增量水位比对（在落盘覆盖前先取本地快照）。
        int pageUnchangedCount = 0;
        bool reachedIncrementalStop = false;
        if (!forceFullSync &&
            previousHeadFavTime != null &&
            pageRecords.isNotEmpty) {
          final existingMap = await store.getCloudFavoritesByGids(
            memberId,
            pageRecords.map((e) => e.gid),
          );
          for (final rec in pageRecords) {
            final local = existingMap[rec.gid];
            final sameAsLocal = rec.favTime > 0 &&
                rec.favTime <= previousHeadFavTime &&
                local != null &&
                local.favcat == rec.favcat &&
                (local.favNote ?? '') == (rec.favNote ?? '');
            if (sameAsLocal) {
              pageUnchangedCount += 1;
              consecutiveUnchanged += 1;
              if (consecutiveUnchanged >= incrementalStopThreshold) {
                reachedIncrementalStop = true;
              }
            } else {
              consecutiveUnchanged = 0;
            }
          }
          if (pageUnchangedCount == pageRecords.length) {
            reachedIncrementalStop = true;
          }
        }

        // 本页落盘。
        if (pageRecords.isNotEmpty) {
          await store.upsertCloudFavorites(pageRecords);
          savedRecordsCount += pageRecords.length;
        }

        int? pageMinFavTime;
        final pagePreviews = <CloudFavoritePreviewItem>[];
        for (final rec in pageRecords) {
          var matchedTargetYear = false;
          if (rec.favTime > 0) {
            if (newestFavTimeMs == null || rec.favTime > newestFavTimeMs) {
              newestFavTimeMs = rec.favTime;
              newestGid = rec.gid;
            }
            if (oldestFavTimeMs == null || rec.favTime < oldestFavTimeMs) {
              oldestFavTimeMs = rec.favTime;
            }
            if (pageMinFavTime == null || rec.favTime < pageMinFavTime) {
              pageMinFavTime = rec.favTime;
            }
            if (yearStartMs == null ||
                (rec.favTime >= yearStartMs && rec.favTime < yearEndMs!)) {
              targetYearMatchedCount += 1;
              matchedTargetYear = true;
            }
          } else if (yearStartMs == null) {
            targetYearMatchedCount += 1;
            matchedTargetYear = true;
          }

          if (matchedTargetYear &&
              pagePreviews.length < _maxPreviewsPerPage &&
              emittedPreviewGids.add(rec.gid)) {
            final sourceProvider = providerByGid[rec.gid];
            final tagInputs = sourceProvider?.simpleTags != null
                ? AnnualReportInputMapper.fromSimpleTags(
                    sourceProvider!.simpleTags!,
                  )
                : AnnualReportInputMapper.decodeSimpleTagsJson(
                    rec.simpleTagsJson,
                  );
            final previewTags = AnnualReportTagRules.extractPreviewTags(
              tagInputs.map(
                (t) => (
                  namespace: t.namespace,
                  key: t.key,
                  translated: t.translatedName,
                ),
              ),
            );
            final resolvedTitle =
                (sourceProvider?.japaneseTitle?.trim().isNotEmpty ?? false)
                    ? sourceProvider!.japaneseTitle!.trim()
                    : ((sourceProvider?.englishTitle?.trim().isNotEmpty ??
                            false)
                        ? sourceProvider!.englishTitle!.trim()
                        : rec.title.trim());
            pagePreviews.add(
              CloudFavoritePreviewItem(
                gid: rec.gid,
                title: resolvedTitle,
                imgUrl: rec.imgUrl.trim().isEmpty ? null : rec.imgUrl.trim(),
                category:
                    rec.category.trim().isEmpty ? null : rec.category.trim(),
                favcat: int.tryParse(rec.favcat.trim()),
                previewTags: previewTags,
              ),
            );
          }
        }

        if (pageRecords.isNotEmpty && pageMinFavTime == null) {
          sawUnparsedFavTimePage = true;
        }

        emitProgress(
          CloudFavoriteSyncPhase.fetching,
          newlyDiscoveredPreviews:
              List<CloudFavoritePreviewItem>.unmodifiable(pagePreviews),
          message: '已同步第 $pagesFetched 页',
        );

        final String? nextGid = _extractValidNextCursor(galleryList.nextGid);
        nextCursorToPersist = nextGid;

        // 终止条件 1：越过目标年初边界（本页落盘后判定）。
        if (lowerBoundMs != null &&
            pageMinFavTime != null &&
            pageMinFavTime < lowerBoundMs) {
          nextCursorToPersist = null;
          if (isPastYear && !sawUnparsedFavTimePage) {
            yearSealed = true;
          }
          finalStatus = CloudFavoriteSyncStatus.completed;
          break;
        }

        // 终止条件 2：命中增量早停水位。
        if (reachedIncrementalStop) {
          nextCursorToPersist = null;
          finalStatus = CloudFavoriteSyncStatus.incrementalUpToDate;
          break;
        }

        // 终止条件 3：无 nextGid 游标（已到底）。
        if (nextGid == null) {
          nextCursorToPersist = null;
          if (isPastYear && !sawUnparsedFavTimePage) {
            yearSealed = true;
          }
          finalStatus = CloudFavoriteSyncStatus.completed;
          break;
        }

        // 终止条件 4：达到单次软页数上限，暂停并保留断点供续拉。
        if (pagesFetched >= maxPages) {
          finalStatus = CloudFavoriteSyncStatus.pausedByPageLimit;
          break;
        }

        activeCursor = nextGid;
      }
    } on _SyncAbortException catch (abort) {
      finalStatus = abort.status;
      errorMessage = abort.message;
    } on EhError catch (e) {
      if (e.type == EhErrorType.banned) {
        finalStatus = CloudFavoriteSyncStatus.banned;
        errorMessage = e.message;
      } else {
        finalStatus = CloudFavoriteSyncStatus.error;
        errorMessage = e.message;
      }
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        finalStatus = CloudFavoriteSyncStatus.cancelled;
      } else {
        final statusCode = e.response?.statusCode;
        if (statusCode == 429 || statusCode == 503) {
          finalStatus = CloudFavoriteSyncStatus.rateLimited;
          errorMessage = '请求频率受限（HTTP $statusCode）';
        } else if (statusCode == 401) {
          finalStatus = CloudFavoriteSyncStatus.authExpired;
          errorMessage = '登录状态已失效（HTTP 401）';
        } else {
          finalStatus = CloudFavoriteSyncStatus.error;
          errorMessage = e.message ?? e.toString();
        }
      }
    } on CancelException {
      finalStatus = CloudFavoriteSyncStatus.cancelled;
    } on CloudflareChallengeException catch (e) {
      finalStatus = CloudFavoriteSyncStatus.rateLimited;
      errorMessage = e.message;
    } catch (e) {
      finalStatus = CloudFavoriteSyncStatus.error;
      errorMessage = e.toString();
    } finally {
      // 无论成功、取消、早停还是异常，若改动过远端排序（或上次崩溃遗留未还原），必须尝试还原为 Published (fs_p)。
      if (needRestorePostedOrder) {
        emitProgress(
          CloudFavoriteSyncPhase.restoringOrder,
          message: '正在还原远端收藏夹排序',
        );
        try {
          await _fetcher.fetchFavoritesPage(
            queryParameters: const <String, dynamic>{
              'inline_set': EHConst.FAV_ORDER_POSTED,
            },
          );
          restoredPostedOrder = true;
        } catch (e) {
          logger.w('restore favorites posted order (fs_p) failed: $e');
        }
      }

      // 持久化同步元数据与断点（还原成功则清除 pendingRestorePostedOrder，失败则保留待下次兜底）。
      final bool pendingRestoreToPersist =
          needRestorePostedOrder && !restoredPostedOrder;
      try {
        if (restoredPostedOrder) {
          await _clearPendingRestoreFlags(
            memberId,
            allAccountMetas,
            skipYear: metaYearKey,
          );
        }

        int? resolvedHeadFavTime = existingMeta?.headFavTime;
        String? resolvedHeadGid = existingMeta?.headGid;
        if (newestFavTimeMs != null &&
            (resolvedHeadFavTime == null ||
                newestFavTimeMs >= resolvedHeadFavTime)) {
          resolvedHeadFavTime = newestFavTimeMs;
          resolvedHeadGid = newestGid;
        }

        final meta = AnnualReportSyncMeta(
          memberId: memberId,
          year: metaYearKey,
          headFavTime: resolvedHeadFavTime,
          headGid: resolvedHeadGid,
          resumeCursor: nextCursorToPersist,
          yearSealed: yearSealed,
          pendingRestorePostedOrder: pendingRestoreToPersist,
          lastSyncTime: _clock().millisecondsSinceEpoch,
          lastSyncedPages: pagesFetched,
          favcatSummaryJson: latestFavcatSummaries.isNotEmpty
              ? AnnualReportFavcatSummary.encodeList(latestFavcatSummaries)
              : existingMeta?.favcatSummaryJson,
        );
        await store.putSyncMeta(meta);
      } catch (e) {
        logger.w('persist annual report sync meta failed: $e');
      }
    }

    emitProgress(
      CloudFavoriteSyncPhase.finished,
      status: finalStatus,
      message: errorMessage,
    );

    return CloudFavoriteSyncResult(
      status: finalStatus,
      pagesFetched: pagesFetched,
      savedRecordsCount: savedRecordsCount,
      targetYearMatchedCount: targetYearMatchedCount,
      restoredPostedOrder: restoredPostedOrder,
      yearSealed: yearSealed,
      resumeCursor: nextCursorToPersist,
      newestFavTimeMs: newestFavTimeMs,
      oldestFavTimeMs: oldestFavTimeMs,
      errorMessage: errorMessage,
      favcatSummaries: latestFavcatSummaries,
    );
  }

  Future<void> _clearPendingRestoreFlags(
    String memberId,
    List<AnnualReportSyncMeta> metas, {
    int? skipYear,
  }) async {
    for (final m in metas) {
      if (!m.pendingRestorePostedOrder || m.year == skipYear) {
        continue;
      }
      await store.putSyncMeta(
        AnnualReportSyncMeta(
          memberId: memberId,
          year: m.year,
          headFavTime: m.headFavTime,
          headGid: m.headGid,
          resumeCursor: m.resumeCursor,
          yearSealed: m.yearSealed,
          pendingRestorePostedOrder: false,
          lastSyncTime: m.lastSyncTime,
          lastSyncedPages: m.lastSyncedPages,
          favcatSummaryJson: m.favcatSummaryJson,
        ),
      );
    }
  }

  Future<FavoritePageResponse> _fetchChecked({
    required Map<String, dynamic> queryParameters,
    required CancelToken? cancelToken,
  }) async {
    final response = await _fetcher.fetchFavoritesPage(
      queryParameters: queryParameters,
      cancelToken: cancelToken,
    );
    _validateResponse(response);
    return response;
  }

  void _validateResponse(FavoritePageResponse response) {
    final status = response.statusCode;
    final body = response.body;
    final lowerBody = body.toLowerCase();

    if (status == 429 || status == 503) {
      throw _SyncAbortException(
        CloudFavoriteSyncStatus.rateLimited,
        '请求频率受限（HTTP $status）',
      );
    }

    final cfMitigated = response.headers['cf-mitigated']?.toLowerCase() ?? '';
    if (cfMitigated.contains('challenge') || isCloudflareChallenge(body)) {
      throw const _SyncAbortException(
        CloudFavoriteSyncStatus.rateLimited,
        '触发 Cloudflare 安全验证，请稍后重试',
      );
    }

    if (status == 401 || _isAuthRedirectOrLoginHtml(response, lowerBody)) {
      throw const _SyncAbortException(
        CloudFavoriteSyncStatus.authExpired,
        '账号登录态已失效，请重新登录后同步',
      );
    }

    if (lowerBody.contains('your ip address has been temporarily banned') ||
        (lowerBody.contains('banned') && !lowerBody.contains('<table'))) {
      throw _SyncAbortException(
        CloudFavoriteSyncStatus.banned,
        body.trim().isEmpty ? 'IP 已被临时封禁' : body.trim(),
      );
    }

    if (status >= 400) {
      throw _SyncAbortException(
        CloudFavoriteSyncStatus.error,
        '请求失败（HTTP $status）',
      );
    }
  }

  bool _isAuthRedirectOrLoginHtml(
    FavoritePageResponse response,
    String lowerBody,
  ) {
    final finalHost = response.finalUri?.host.toLowerCase() ?? '';
    final finalPath = response.finalUri?.path.toLowerCase() ?? '';
    final location = response.locationHeader?.toLowerCase() ?? '';
    if (finalHost.contains('forums.') ||
        finalPath.contains('login') ||
        location.contains('act=login') ||
        location.contains('forums.')) {
      return true;
    }
    if (lowerBody.contains('this page requires you to log on') ||
        lowerBody.contains('you must be logged in')) {
      return true;
    }
    return false;
  }

  bool _hasAnyFavoriteCount(List<Favcat>? favList) {
    if (favList == null || favList.isEmpty) {
      return false;
    }
    return favList.any((e) => (e.totNum ?? 0) > 0);
  }

  String? _extractValidNextCursor(String? rawNextGid) {
    if (rawNextGid == null) {
      return null;
    }
    final trimmed = rawNextGid.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }
}

class _SyncAbortException implements Exception {
  const _SyncAbortException(this.status, this.message);

  final CloudFavoriteSyncStatus status;
  final String message;
}
