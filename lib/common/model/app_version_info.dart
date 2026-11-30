import 'package:eros_fe/common/global.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Release channel of the running application build.
enum AppReleaseChannel {
  stable,
  nightly,
  dev;

  /// Whether this build belongs to a pre-release / nightly stream.
  bool get isPrerelease => this == AppReleaseChannel.nightly;

  /// Default value for the "Receive Nightly updates" preference when the user
  /// has not explicitly overridden it: Nightly builds follow Nightly + Stable,
  /// while Stable/Dev builds follow Stable only by default.
  bool get defaultReceivePrerelease => this == AppReleaseChannel.nightly;

  static AppReleaseChannel? tryParse(String? raw) {
    final normalized = raw?.trim().toLowerCase() ?? '';
    if (normalized.isEmpty) {
      return null;
    }
    switch (normalized) {
      case 'stable':
      case 'release':
      case 'prod':
      case 'production':
        return AppReleaseChannel.stable;
      case 'nightly':
      case 'prerelease':
      case 'pre-release':
      case 'pre':
      case 'beta':
      case 'alpha':
      case 'rc':
        return AppReleaseChannel.nightly;
      case 'dev':
      case 'development':
      case 'debug':
      case 'local':
        return AppReleaseChannel.dev;
      default:
        return null;
    }
  }
}

/// Semantic Version (SemVer 2.0.0) parser and comparator supporting optional
/// leading `v`, pre-release identifiers (e.g. `1.12.0-nightly.4`), and build
/// metadata (`+584`).
@immutable
class AppSemVer implements Comparable<AppSemVer> {
  const AppSemVer({
    required this.major,
    required this.minor,
    required this.patch,
    this.preRelease = const <String>[],
    this.buildMetadata,
  });

  final int major;
  final int minor;
  final int patch;
  final List<String> preRelease;
  final String? buildMetadata;

  bool get isPrerelease => preRelease.isNotEmpty;

  String get coreString => '$major.$minor.$patch';

  String get displayString =>
      preRelease.isEmpty ? coreString : '$coreString-${preRelease.join('.')}';

  // Strict SemVer 2.0.0 grammar with optional leading `v`/`V`:
  // - Rejects leading/trailing whitespace.
  // - Requires major.minor.patch with no leading zeroes on numeric parts.
  // - Rejects empty pre-release segments and leading zeroes in numeric
  //   pre-release identifiers.
  static final RegExp _pattern = RegExp(
    r'^[vV]?(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)'
    r'(?:-((?:0|[1-9]\d*|\d*[A-Za-z-][0-9A-Za-z-]*)'
    r'(?:\.(?:0|[1-9]\d*|\d*[A-Za-z-][0-9A-Za-z-]*))*))?'
    r'(?:\+([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?$',
  );

  static final RegExp _numericIdentifierPattern = RegExp(r'^(?:0|[1-9]\d*)$');

  static int _compareNumericStrings(String a, String b) {
    if (a.length != b.length) {
      return a.length.compareTo(b.length);
    }
    return a.compareTo(b);
  }

  static AppSemVer? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final match = _pattern.firstMatch(raw);
    if (match == null) {
      return null;
    }
    final major = int.tryParse(match.group(1) ?? '');
    final minor = int.tryParse(match.group(2) ?? '');
    final patch = int.tryParse(match.group(3) ?? '');
    if (major == null || minor == null || patch == null) {
      return null;
    }
    final preRaw = match.group(4);
    final preParts = preRaw == null || preRaw.isEmpty
        ? const <String>[]
        : preRaw.split('.').toList(growable: false);
    final buildMeta = match.group(5);
    return AppSemVer(
      major: major,
      minor: minor,
      patch: patch,
      preRelease: preParts,
      buildMetadata: buildMeta,
    );
  }

  /// Compares two SemVer strings, returning `< 0` if [a] is older than [b],
  /// `0` if equal in precedence, and `> 0` if newer.
  ///
  /// Falls back to numeric dotted comparison if either input is not strict
  /// SemVer.
  static int compareStrings(String a, String b) {
    final va = tryParse(a);
    final vb = tryParse(b);
    if (va != null && vb != null) {
      return va.compareTo(vb);
    }
    return _legacyNumericCompare(a, b);
  }

  static int _legacyNumericCompare(String preVersion, String latestVersion) {
    final sources = preVersion.trim().replaceFirst(RegExp(r'^[vV]'), '').split('.');
    final dests = latestVersion.trim().replaceFirst(RegExp(r'^[vV]'), '').split('.');
    final maxL = sources.length > dests.length ? sources.length : dests.length;
    for (var i = 0; i < maxL; i++) {
      final preNum = i < sources.length ? int.tryParse(sources[i]) ?? 0 : 0;
      final lastNum = i < dests.length ? int.tryParse(dests[i]) ?? 0 : 0;
      if (preNum != lastNum) {
        return preNum.compareTo(lastNum);
      }
    }
    return 0;
  }

  @override
  int compareTo(AppSemVer other) {
    if (major != other.major) {
      return major.compareTo(other.major);
    }
    if (minor != other.minor) {
      return minor.compareTo(other.minor);
    }
    if (patch != other.patch) {
      return patch.compareTo(other.patch);
    }
    // SemVer 2.0.0 §11.3: a normal version has higher precedence than a
    // pre-release version with the same major.minor.patch.
    if (preRelease.isEmpty && other.preRelease.isEmpty) {
      return 0;
    }
    if (preRelease.isEmpty) {
      return 1;
    }
    if (other.preRelease.isEmpty) {
      return -1;
    }
    final minLen = preRelease.length < other.preRelease.length
        ? preRelease.length
        : other.preRelease.length;
    for (var i = 0; i < minLen; i++) {
      final left = preRelease[i];
      final right = other.preRelease[i];
      if (left == right) {
        continue;
      }
      final leftIsNum = _numericIdentifierPattern.hasMatch(left);
      final rightIsNum = _numericIdentifierPattern.hasMatch(right);
      if (leftIsNum && rightIsNum) {
        return _compareNumericStrings(left, right);
      }
      if (leftIsNum) {
        // SemVer 2.0.0 §11.4.3: numeric identifiers always have lower
        // precedence than non-numeric identifiers, regardless of digit length.
        return -1;
      }
      if (rightIsNum) {
        return 1;
      }
      // SemVer 2.0.0 §11.4.2: non-numeric identifiers are compared lexically
      // in ASCII sort order.
      final cmp = left.compareTo(right);
      if (cmp != 0) {
        return cmp;
      }
    }
    return preRelease.length.compareTo(other.preRelease.length);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is! AppSemVer) {
      return false;
    }
    return major == other.major &&
        minor == other.minor &&
        patch == other.patch &&
        listEquals(preRelease, other.preRelease);
  }

  @override
  int get hashCode => Object.hash(major, minor, patch, Object.hashAll(preRelease));

  @override
  String toString() => displayString;
}

/// Complete compile-time + runtime application version metadata.
///
/// CI builds inject `APP_DISPLAY_VERSION`, `APP_CHANNEL`, `APP_COMMIT_SHA`, and
/// `APP_BUILD_DATE` via `--dart-define`. Local builds gracefully fall back to
/// [PackageInfo] without requiring manual `pubspec.yaml` edits.
@immutable
class AppVersionInfo {
  const AppVersionInfo({
    required this.displayVersion,
    required this.buildNumber,
    required this.channel,
    this.commitSha,
    this.buildDate,
    this.buildModeLabel = '',
  });

  /// Resolves the active [AppVersionInfo] from compile-time defines and
  /// [PackageInfo], falling back cleanly when defines are omitted.
  factory AppVersionInfo.current({PackageInfo? packageInfo}) {
    final override = debugOverride;
    if (override != null) {
      return override;
    }
    final info = packageInfo ?? Global.packageInfo;
    return AppVersionInfo.fromSources(
      envDisplayVersion: _kEnvDisplayVersion,
      envChannel: _kEnvChannel,
      envCommitSha: _kEnvCommitSha,
      envBuildDate: _kEnvBuildDate,
      packageVersion: info.version,
      packageBuildNumber: info.buildNumber,
      isDebugMode: kDebugMode,
      isProfileMode: kProfileMode,
    );
  }

  /// Pure resolver suitable for unit tests without mutating globals.
  factory AppVersionInfo.fromSources({
    String envDisplayVersion = '',
    String envChannel = '',
    String envCommitSha = '',
    String envBuildDate = '',
    required String packageVersion,
    required String packageBuildNumber,
    bool isDebugMode = false,
    bool isProfileMode = false,
  }) {
    final cleanedEnvVersion = envDisplayVersion.trim();
    final cleanedPkgVersion = packageVersion.trim();
    final rawDisplay = cleanedEnvVersion.isNotEmpty
        ? cleanedEnvVersion
        : (cleanedPkgVersion.isNotEmpty ? cleanedPkgVersion : '0.0.0');
    final normalizedDisplay = rawDisplay.replaceFirst(RegExp(r'^[vV]'), '');
    final parsed = AppSemVer.tryParse(normalizedDisplay);

    final explicitChannel = AppReleaseChannel.tryParse(envChannel);
    final AppReleaseChannel resolvedChannel;
    if (explicitChannel != null) {
      resolvedChannel = explicitChannel;
    } else if (parsed != null && parsed.isPrerelease) {
      resolvedChannel = AppReleaseChannel.nightly;
    } else if (isDebugMode || isProfileMode) {
      resolvedChannel = AppReleaseChannel.dev;
    } else {
      resolvedChannel = AppReleaseChannel.stable;
    }

    final sha = envCommitSha.trim();
    final date = envBuildDate.trim();
    final modeLabel = isDebugMode
        ? 'Debug'
        : isProfileMode
            ? 'Profile'
            : '';

    return AppVersionInfo(
      displayVersion: normalizedDisplay,
      buildNumber: packageBuildNumber.trim(),
      channel: resolvedChannel,
      commitSha: sha.isEmpty ? null : sha,
      buildDate: date.isEmpty ? null : date,
      buildModeLabel: modeLabel,
    );
  }

  static const String _kEnvDisplayVersion = String.fromEnvironment(
    'APP_DISPLAY_VERSION',
  );
  static const String _kEnvChannel = String.fromEnvironment('APP_CHANNEL');
  static const String _kEnvCommitSha = String.fromEnvironment('APP_COMMIT_SHA');
  static const String _kEnvBuildDate = String.fromEnvironment('APP_BUILD_DATE');

  /// Test hook allowing widget and unit tests to inject deterministic build info.
  @visibleForTesting
  static AppVersionInfo? debugOverride;

  final String displayVersion;
  final String buildNumber;
  final AppReleaseChannel channel;
  final String? commitSha;
  final String? buildDate;
  final String buildModeLabel;

  /// Parsed semantic version when [displayVersion] follows SemVer syntax.
  AppSemVer? get semVer => AppSemVer.tryParse(displayVersion);

  /// Normalized short commit SHA (up to 7 hex characters) for compact badges.
  String? get shortCommitSha {
    final raw = commitSha?.trim() ?? '';
    if (raw.isEmpty) {
      return null;
    }
    return raw.length > 7 ? raw.substring(0, 7) : raw;
  }

  /// Human-readable build date (`YYYY-MM-DD` when injected as `YYYYMMDD`).
  String? get formattedBuildDate {
    final raw = buildDate?.trim() ?? '';
    if (raw.isEmpty) {
      return null;
    }
    if (raw.length == 8 && int.tryParse(raw) != null) {
      return '${raw.substring(0, 4)}-${raw.substring(4, 6)}-${raw.substring(6, 8)}';
    }
    return raw;
  }

  /// Compact version string used in tight horizontal slots (such as split
  /// settings master rows), abbreviating `-nightly.` to `-n.` when needed.
  String compactDisplayVersion({bool abbreviateNightly = false}) {
    if (!abbreviateNightly) {
      return displayVersion;
    }
    return displayVersion.replaceFirst('-nightly.', '-n.');
  }

  /// Single-line diagnostic summary copied when tapping "Copy" on AboutPage.
  String copyableSummary({
    String appName = 'Eros-FE',
    String? channelLabel,
    String? platformLabel,
  }) {
    final versionPart = buildNumber.isNotEmpty
        ? '$displayVersion ($buildNumber)'
        : displayVersion;
    final parts = <String>[
      '$appName $versionPart',
      if (channelLabel != null && channelLabel.trim().isNotEmpty)
        channelLabel.trim()
      else
        switch (channel) {
          AppReleaseChannel.stable => 'Stable',
          AppReleaseChannel.nightly => 'Nightly',
          AppReleaseChannel.dev => 'Dev',
        },
      if (shortCommitSha != null) shortCommitSha!,
      if (formattedBuildDate != null) formattedBuildDate!,
      if (buildModeLabel.isNotEmpty) buildModeLabel,
      if (platformLabel != null && platformLabel.trim().isNotEmpty)
        platformLabel.trim(),
    ];
    return parts.join(' · ');
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is AppVersionInfo &&
        other.displayVersion == displayVersion &&
        other.buildNumber == buildNumber &&
        other.channel == channel &&
        other.commitSha == commitSha &&
        other.buildDate == buildDate &&
        other.buildModeLabel == buildModeLabel;
  }

  @override
  int get hashCode => Object.hash(
    displayVersion,
    buildNumber,
    channel,
    commitSha,
    buildDate,
    buildModeLabel,
  );
}
