import 'dart:async';

import 'package:dio/dio.dart';
import 'package:eros_fe/common/model/app_version_info.dart';
import 'package:eros_fe/common/service/ehsetting_service.dart';
import 'package:eros_fe/common/service/release_installer.dart';
import 'package:eros_fe/network/request.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

const String kGithubRepoOwner = 'boitar';
const String kGithubRepoName = 'eros_fe';
const String kGithubReleasesPageUrl =
    'https://github.com/$kGithubRepoOwner/$kGithubRepoName/releases';
const String kGithubLatestReleaseApiUrl =
    'https://api.github.com/repos/$kGithubRepoOwner/$kGithubRepoName/releases/latest';
const String kGithubReleasesListApiUrl =
    'https://api.github.com/repos/$kGithubRepoOwner/$kGithubRepoName/releases?per_page=20';

/// Backwards-compatible alias pointing to the migrated repository.
const String kGithubUrl = kGithubLatestReleaseApiUrl;

/// Validates that a GitHub Release URL targets `https://github.com/boitar/eros_fe/...`
/// without embedded credentials; otherwise falls back to [kGithubReleasesPageUrl].
String sanitizeReleaseHtmlUrl(String? rawUrl) {
  final trimmed = rawUrl?.trim() ?? '';
  if (trimmed.isEmpty) {
    return kGithubReleasesPageUrl;
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      uri.scheme.toLowerCase() != 'https' ||
      uri.host.toLowerCase() != 'github.com' ||
      uri.userInfo.isNotEmpty) {
    return kGithubReleasesPageUrl;
  }
  final normalizedPath = uri.path.toLowerCase();
  const expectedPrefix = '/$kGithubRepoOwner/$kGithubRepoName/';
  if (!normalizedPath.startsWith(expectedPrefix)) {
    return kGithubReleasesPageUrl;
  }
  return uri.toString();
}

/// Cooldown window after the user swipes away or auto-hides a top update banner
/// for the same release tag (Scheme A: quiet for 24h without permanently
/// ignoring the version).
const Duration kUpdateBannerCooldown = Duration(hours: 24);

/// Lifecycle state of an update check request.
enum UpdateCheckState {
  idle,
  checking,
  upToDate,
  updateAvailable,
  error,
}

/// Parsed GitHub Release metadata for `boitar/eros_fe`.
@immutable
class UpdateReleaseInfo {
  const UpdateReleaseInfo({
    required this.tagName,
    required this.version,
    required this.name,
    required this.body,
    required this.htmlUrl,
    required this.isPrerelease,
    this.publishedAt,
    this.assets = const [],
  });

  final List<String> assets;
  final String tagName;
  final String version;
  final String name;
  final String body;
  final String htmlUrl;
  final bool isPrerelease;
  final DateTime? publishedAt;

  AppSemVer? get semVer => AppSemVer.tryParse(version);

  String? get formattedPublishedDate {
    final dt = publishedAt?.toLocal();
    if (dt == null) {
      return null;
    }
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Parses a single GitHub Release JSON object, returning `null` for drafts or
  /// malformed entries lacking a valid semantic version tag.
  static UpdateReleaseInfo? tryFromJson(Map<dynamic, dynamic> json) {
    if (json['draft'] == true) {
      return null;
    }
    final rawTag = (json['tag_name'] as String?) ?? '';
    if (rawTag.isEmpty) {
      return null;
    }
    final parsedVer = AppSemVer.tryParse(rawTag);
    if (parsedVer == null) {
      return null;
    }
    final htmlUrl = (json['html_url'] as String?)?.trim() ?? '';
    final name = (json['name'] as String?)?.trim() ?? '';
    final body = (json['body'] as String?)?.trim() ?? '';
    final publishedRaw = (json['published_at'] as String?)?.trim() ??
        (json['created_at'] as String?)?.trim() ??
        '';
    final publishedAt =
        publishedRaw.isNotEmpty ? DateTime.tryParse(publishedRaw) : null;
    final prereleaseFlag = json['prerelease'] == true || parsedVer.isPrerelease;

    return UpdateReleaseInfo(
      assets: List.unmodifiable(switch (json['assets']) {
        final List assets =>
          assets
              .whereType<Map>()
              .map((a) => a['name'])
              .whereType<String>()
              .where(
                (name) =>
                    name.isNotEmpty &&
                    !name.contains(RegExp(r'[/\\]')) &&
                    name != '.' &&
                    name != '..',
              ),
        _ => <String>[],
      }),
      tagName: rawTag,
      version: parsedVer.displayString,
      name: name.isNotEmpty ? name : rawTag,
      body: body,
      htmlUrl: sanitizeReleaseHtmlUrl(htmlUrl),
      isPrerelease: prereleaseFlag,
      publishedAt: publishedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is UpdateReleaseInfo &&
        listEquals(other.assets, assets) &&
        other.tagName == tagName &&
        other.version == version &&
        other.name == name &&
        other.body == body &&
        other.htmlUrl == htmlUrl &&
        other.isPrerelease == isPrerelease &&
        other.publishedAt == publishedAt;
  }

  @override
  int get hashCode => Object.hash(
    Object.hashAll(assets),
    tagName,
    version,
    name,
    body,
    htmlUrl,
    isPrerelease,
    publishedAt,
  );
}

/// Selects the highest semantic version release from [releases], respecting the
/// channel policy ([includePrerelease]).
UpdateReleaseInfo? selectBestRelease(
  Iterable<UpdateReleaseInfo> releases, {
  required bool includePrerelease,
}) {
  UpdateReleaseInfo? best;
  AppSemVer? bestVer;
  for (final release in releases) {
    if (!includePrerelease && release.isPrerelease) {
      continue;
    }
    final ver = release.semVer;
    if (ver == null) {
      continue;
    }
    if (best == null || bestVer == null) {
      best = release;
      bestVer = ver;
      continue;
    }
    final cmp = ver.compareTo(bestVer);
    if (cmp > 0) {
      best = release;
      bestVer = ver;
    } else if (cmp == 0 &&
        release.publishedAt != null &&
        (best.publishedAt == null ||
            release.publishedAt!.isAfter(best.publishedAt!))) {
      best = release;
      bestVer = ver;
    }
  }
  return best;
}

typedef GithubLatestFetcher = Future<Map<dynamic, dynamic>> Function(String url);
typedef GithubReleasesListFetcher = Future<List<dynamic>> Function(String url);

/// Manages GitHub Release update checks, channel switching (Stable vs Nightly),
/// version ignoring, and top-banner deduplication / 24h cooldown.
class UpdateController extends GetxController {
  UpdateController({
    AppVersionInfo Function()? versionResolver,
    GithubLatestFetcher? fetchLatestRelease,
    GithubReleasesListFetcher? fetchReleaseList,
    EhSettingService? settingService,
    DateTime Function()? clock,
  }) : _versionResolver = versionResolver ?? AppVersionInfo.current,
       _fetchLatestRelease = fetchLatestRelease ?? getGithubApi,
       _fetchReleaseList = fetchReleaseList ?? getGithubApiList,
       _settingServiceOverride = settingService,
       _clock = clock ?? DateTime.now;

  static UpdateController ensure() {
    if (Get.isRegistered<UpdateController>()) {
      return Get.find<UpdateController>();
    }
    return Get.put<UpdateController>(UpdateController(), permanent: true);
  }

  final AppVersionInfo Function() _versionResolver;
  final GithubLatestFetcher _fetchLatestRelease;
  final GithubReleasesListFetcher _fetchReleaseList;
  final EhSettingService? _settingServiceOverride;
  final DateTime Function() _clock;

  final installer = ReleaseInstaller();

  final Rx<UpdateCheckState> checkState = UpdateCheckState.idle.obs;
  final Rx<UpdateReleaseInfo?> latestRelease = Rx<UpdateReleaseInfo?>(null);
  final Rxn<DateTime> lastCheckedAt = Rxn<DateTime>();
  final RxnString errorMessage = RxnString();
  final RxBool _hasUpdate = false.obs;

  // Fallback reactive storage when EhSettingService is not registered in tests.
  final RxnBool _fallbackNightlyOverride = RxnBool();
  final RxString _fallbackIgnoredTag = ''.obs;
  String _fallbackBannerSilencedTag = '';
  DateTime? _fallbackBannerSilencedAt;

  final Set<String> _shownBannerTagsInSession = <String>{};
  int _checkEpoch = 0;
  Future<UpdateCheckState>? _inFlightCheck;

  EhSettingService? get _settingService =>
      _settingServiceOverride ??
      (Get.isRegistered<EhSettingService>()
          ? Get.find<EhSettingService>()
          : null);

  AppVersionInfo get currentVersionInfo => _versionResolver();

  DateTime get now => _clock();

  bool get isChecking => checkState.value == UpdateCheckState.checking;

  bool get hasUpdate => _hasUpdate.value;

  /// Backwards-compatible getters.
  bool get canUpdate => _hasUpdate.value;
  bool get isLatestVersion => !_hasUpdate.value;
  String get latestVersion => latestRelease.value?.version ?? '';

  /// Whether the controller is configured to check Nightly + Stable releases.
  /// Reads reactive Rx state so `Obx` widgets rebuild automatically.
  bool get receiveNightlyUpdates {
    final override = _resolveNightlyOverride();
    return override ?? currentVersionInfo.channel.defaultReceivePrerelease;
  }

  /// Whether the user has explicitly toggled the Nightly channel preference.
  bool get hasExplicitNightlyPreference => _resolveNightlyOverride() != null;

  bool? _resolveNightlyOverride() {
    final setting = _settingService;
    if (setting != null) {
      try {
        return setting.updateReceiveNightlyOverrideObs.value;
      } on Object {
        // Fallback for test stubs that do not expose update observables.
      }
    }
    return _fallbackNightlyOverride.value;
  }

  String get ignoredTag {
    final setting = _settingService;
    if (setting != null) {
      try {
        return setting.updateIgnoredTagObs.value;
      } on Object {
        // Fallback for test stubs.
      }
    }
    return _fallbackIgnoredTag.value;
  }

  bool get isCurrentUpdateIgnored {
    final release = latestRelease.value;
    if (!_hasUpdate.value || release == null) {
      return false;
    }
    return _isSameTag(ignoredTag, release.tagName);
  }

  /// True only when a newer release exists AND has not been ignored by the user.
  bool get hasUnignoredUpdate {
    final release = latestRelease.value;
    if (!_hasUpdate.value || release == null) {
      return false;
    }
    return !_isSameTag(ignoredTag, release.tagName);
  }

  /// Whether the startup/background top update banner should be enqueued for
  /// the currently discovered update.
  bool shouldShowTopBanner() {
    if (!hasUnignoredUpdate) {
      return false;
    }
    final release = latestRelease.value;
    if (release == null) {
      return false;
    }
    final normalizedTag = _normalizeTag(release.tagName);
    if (_shownBannerTagsInSession.contains(normalizedTag)) {
      return false;
    }
    final (silencedTag, silencedAt) = _readBannerSilence();
    if (silencedTag.isNotEmpty &&
        _isSameTag(silencedTag, release.tagName) &&
        silencedAt != null) {
      final elapsed = _clock().toUtc().difference(silencedAt.toUtc());
      if (elapsed >= Duration.zero && elapsed < kUpdateBannerCooldown) {
        return false;
      }
    }
    return true;
  }

  void markBannerShownInSession(String tag) {
    final normalized = _normalizeTag(tag);
    if (normalized.isNotEmpty) {
      _shownBannerTagsInSession.add(normalized);
    }
  }

  void silenceBannerForCooldown(String tag) {
    final normalized = tag.trim();
    if (normalized.isEmpty) {
      return;
    }
    final timestamp = _clock().toUtc();
    _shownBannerTagsInSession.add(_normalizeTag(normalized));
    final setting = _settingService;
    if (setting != null) {
      try {
        setting.recordUpdateBannerSilenced(normalized, timestamp);
        return;
      } on Object {
        // Fallback for test stubs.
      }
    }
    _fallbackBannerSilencedTag = normalized;
    _fallbackBannerSilencedAt = timestamp;
  }

  /// Clears a 24-hour banner cooldown if it currently matches [tag].
  ///
  /// Used when the user taps an update banner during its auto-hide exit
  /// animation after `onDismissed` has already fired, ensuring opening details
  /// never leaves a stale 24-hour silence behind.
  void clearBannerCooldownForTag(String tag) {
    final normalized = tag.trim();
    if (normalized.isEmpty) {
      return;
    }
    final (silencedTag, _) = _readBannerSilence();
    if (silencedTag.isNotEmpty && _isSameTag(silencedTag, normalized)) {
      _clearBannerSilence();
    }
  }

  (String, DateTime?) _readBannerSilence() {
    final setting = _settingService;
    if (setting != null) {
      try {
        return (
          setting.updateBannerSilencedTag,
          setting.updateBannerSilencedAt,
        );
      } on Object {
        // Fallback for test stubs.
      }
    }
    return (_fallbackBannerSilencedTag, _fallbackBannerSilencedAt);
  }

  /// Toggles whether Nightly/pre-release versions are included in update checks
  /// and immediately refreshes against the selected channel.
  Future<UpdateCheckState> setReceiveNightlyUpdates(
    bool enabled, {
    bool triggerCheck = true,
  }) async {
    final setting = _settingService;
    if (setting != null) {
      try {
        setting.updateReceiveNightlyOverride = enabled;
      } on Object {
        _fallbackNightlyOverride.value = enabled;
      }
    } else {
      _fallbackNightlyOverride.value = enabled;
    }
    if (!triggerCheck) {
      return checkState.value;
    }
    return checkUpdate(force: true);
  }

  /// Permanently ignores [release] until a higher version is published or the
  /// user explicitly unignores it from AboutPage.
  void ignoreRelease(UpdateReleaseInfo release) {
    _writeIgnoredTag(release.tagName);
    _shownBannerTagsInSession.add(_normalizeTag(release.tagName));
  }

  /// Clears any previously ignored release tag so badges and prompts resume.
  void clearIgnoredRelease() {
    _writeIgnoredTag('');
    _clearBannerSilence();
  }

  void _writeIgnoredTag(String tag) {
    final normalized = tag.trim();
    final setting = _settingService;
    if (setting != null) {
      try {
        setting.updateIgnoredTag = normalized;
        return;
      } on Object {
        // Fallback for test stubs.
      }
    }
    _fallbackIgnoredTag.value = normalized;
  }

  void _clearBannerSilence() {
    final setting = _settingService;
    if (setting != null) {
      try {
        setting.clearUpdateBannerSilence();
        return;
      } on Object {
        // Fallback for test stubs.
      }
    }
    _fallbackBannerSilencedTag = '';
    _fallbackBannerSilencedAt = null;
  }

  /// Checks `boitar/eros_fe` GitHub Releases according to the active channel.
  ///
  /// - When [force] is `false` and a check is already running, awaits the
  ///   in-flight check instead of issuing duplicate HTTP requests.
  /// - When [force] is `true`, advances [_checkEpoch] so stale responses from
  ///   previous channel checks are safely discarded.
  /// - Never leaves [checkState] stuck in [UpdateCheckState.checking] on error.
  Future<UpdateCheckState> checkUpdate({
    bool force = false,
    bool silent = false,
  }) async {
    if (!force && _inFlightCheck != null) {
      return _inFlightCheck!;
    }
    final int epoch = ++_checkEpoch;
    final future = _runCheck(epoch: epoch, silent: silent);
    _inFlightCheck = future;
    try {
      return await future;
    } finally {
      if (_checkEpoch == epoch) {
        _inFlightCheck = null;
      }
    }
  }

  Future<UpdateCheckState> _runCheck({
    required int epoch,
    required bool silent,
  }) async {
    final includePrerelease = receiveNightlyUpdates;
    final currentInfo = currentVersionInfo;
    checkState.value = UpdateCheckState.checking;
    errorMessage.value = null;

    try {
      final UpdateReleaseInfo? candidate;
      if (includePrerelease) {
        final rawList = await _fetchReleaseList(kGithubReleasesListApiUrl);
        final parsed = rawList
            .whereType<Map<dynamic, dynamic>>()
            .map(UpdateReleaseInfo.tryFromJson)
            .whereType<UpdateReleaseInfo>()
            .toList(growable: false);
        candidate = selectBestRelease(parsed, includePrerelease: true);
      } else {
        candidate = await _fetchBestStableRelease();
      }

      if (epoch != _checkEpoch) {
        return checkState.value;
      }

      lastCheckedAt.value = _clock();
      latestRelease.value = candidate;

      if (candidate == null) {
        _hasUpdate.value = false;
        checkState.value = UpdateCheckState.upToDate;
        return UpdateCheckState.upToDate;
      }

      final cmp = AppSemVer.compareStrings(
        currentInfo.displayVersion,
        candidate.version,
      );
      if (cmp < 0) {
        _hasUpdate.value = true;
        checkState.value = UpdateCheckState.updateAvailable;
      } else {
        _hasUpdate.value = false;
        checkState.value = UpdateCheckState.upToDate;
      }
      return checkState.value;
    } on Object catch (error, stackTrace) {
      if (epoch != _checkEpoch) {
        return checkState.value;
      }
      logger.w(
        'Update check failed (silent=$silent): $error',
        error: error,
        stackTrace: stackTrace,
      );
      errorMessage.value = error.toString();
      checkState.value = UpdateCheckState.error;
      return UpdateCheckState.error;
    }
  }

  Future<UpdateReleaseInfo?> _fetchBestStableRelease() async {
    try {
      final rawLatest = await _fetchLatestRelease(kGithubLatestReleaseApiUrl);
      final parsedLatest = UpdateReleaseInfo.tryFromJson(rawLatest);
      if (parsedLatest != null && !parsedLatest.isPrerelease) {
        return parsedLatest;
      }
    } on Object catch (error) {
      // GitHub returns 404 on `/releases/latest` when a repository only has
      // pre-releases published. Fall back to scanning `/releases` before
      // surfacing a genuine network failure.
      final isHttp404 =
          error is DioException && error.response?.statusCode == 404;
      final msg = error.toString();
      final looksLikeNotFound =
          isHttp404 ||
          msg.contains('404') ||
          msg.toLowerCase().contains('not found');
      if (!looksLikeNotFound) {
        rethrow;
      }
    }
    final rawList = await _fetchReleaseList(kGithubReleasesListApiUrl);
    final parsed = rawList
        .whereType<Map<dynamic, dynamic>>()
        .map(UpdateReleaseInfo.tryFromJson)
        .whereType<UpdateReleaseInfo>()
        .toList(growable: false);
    return selectBestRelease(parsed, includePrerelease: false);
  }

  /// Directly sets state in tests without performing HTTP calls.
  @visibleForTesting
  void setDebugState({
    required UpdateCheckState state,
    UpdateReleaseInfo? release,
    bool? hasUpdate,
    DateTime? checkedAt,
    String? error,
  }) {
    checkState.value = state;
    latestRelease.value = release;
    _hasUpdate.value = hasUpdate ?? (state == UpdateCheckState.updateAvailable);
    lastCheckedAt.value = checkedAt;
    errorMessage.value = error;
  }

  static String _normalizeTag(String tag) =>
      tag.trim().toLowerCase().replaceFirst(RegExp(r'^v'), '');

  static bool _isSameTag(String a, String b) {
    final na = _normalizeTag(a);
    final nb = _normalizeTag(b);
    return na.isNotEmpty && nb.isNotEmpty && na == nb;
  }
}

/// Preserved helper delegating to [AppSemVer.compareStrings] for compatibility.
int versionStringCompare({String preVersion = '', String latestVersion = ''}) {
  return AppSemVer.compareStrings(preVersion, latestVersion);
}
