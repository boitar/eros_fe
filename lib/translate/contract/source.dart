import 'package:flutter/foundation.dart';

import 'models.dart';

/// The reserved biliIndex kind uses source ID `bili`.
enum TranslateSourceKind {
  system,
  biliIndex,
  google,
  openAiCompatible,
  deepl,
  custom,
}

enum TranslateCostTier { offline, free, paid }

const Object _sourceConfigUnset = Object();

@immutable
class TranslateSourceConfig {
  const TranslateSourceConfig({
    required this.id,
    required this.kind,
    required this.displayName,
    required this.builtin,
    required this.cost,
    this.enabled = true,
    this.endpoint,
    this.model,
    this.promptVersion,
    this.secretRef,
    this.priceCnyPer1kTokens,
    this.confirmBeforeTranslate = true,
    this.extra = const {},
  });

  factory TranslateSourceConfig.fromJson(Map<String, Object?> json) =>
      TranslateSourceConfig(
        id: json['id'] as String,
        kind:
            TranslateSourceKind.values.asNameMap()[json['kind']] ??
            TranslateSourceKind.custom,
        displayName: json['displayName'] as String,
        builtin: json['builtin'] as bool,
        cost:
            TranslateCostTier.values.asNameMap()[json['cost']] ??
            TranslateCostTier.paid,
        enabled: json['enabled'] as bool? ?? true,
        endpoint: json['endpoint'] == null
            ? null
            : Uri.parse(json['endpoint'] as String),
        model: json['model'] as String?,
        promptVersion: json['promptVersion'] as String?,
        secretRef: json['secretRef'] as String?,
        priceCnyPer1kTokens: (json['priceCnyPer1kTokens'] as num?)?.toDouble(),
        confirmBeforeTranslate: json['confirmBeforeTranslate'] as bool? ?? true,
        extra: json['extra'] as Map<String, Object?>? ?? const {},
      );

  final String id;
  final TranslateSourceKind kind;
  final String displayName;
  final bool builtin;
  final TranslateCostTier cost;
  final bool enabled;
  final Uri? endpoint;
  final String? model;
  final String? promptVersion;

  /// Reference to secure storage. Settings only persist this identifier.
  final String? secretRef;
  final double? priceCnyPer1kTokens;

  /// When `true` (default) on a paid source, prompts once per gallery before
  /// starting translation or switching into this source.
  final bool confirmBeforeTranslate;

  /// Non-secret, JSON-encodable provider options.
  final Map<String, Object?> extra;
  bool get autoAllowed => cost != TranslateCostTier.paid;

  /// Returns a copy with specified fields updated. Nullable fields accept
  /// explicit `null` to clear them.
  TranslateSourceConfig copyWith({
    String? id,
    TranslateSourceKind? kind,
    String? displayName,
    bool? builtin,
    TranslateCostTier? cost,
    bool? enabled,
    Object? endpoint = _sourceConfigUnset,
    Object? model = _sourceConfigUnset,
    Object? promptVersion = _sourceConfigUnset,
    Object? secretRef = _sourceConfigUnset,
    Object? priceCnyPer1kTokens = _sourceConfigUnset,
    bool? confirmBeforeTranslate,
    Map<String, Object?>? extra,
  }) => TranslateSourceConfig(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    displayName: displayName ?? this.displayName,
    builtin: builtin ?? this.builtin,
    cost: cost ?? this.cost,
    enabled: enabled ?? this.enabled,
    endpoint: identical(endpoint, _sourceConfigUnset)
        ? this.endpoint
        : endpoint as Uri?,
    model: identical(model, _sourceConfigUnset) ? this.model : model as String?,
    promptVersion: identical(promptVersion, _sourceConfigUnset)
        ? this.promptVersion
        : promptVersion as String?,
    secretRef: identical(secretRef, _sourceConfigUnset)
        ? this.secretRef
        : secretRef as String?,
    priceCnyPer1kTokens: identical(priceCnyPer1kTokens, _sourceConfigUnset)
        ? this.priceCnyPer1kTokens
        : priceCnyPer1kTokens as double?,
    confirmBeforeTranslate:
        confirmBeforeTranslate ?? this.confirmBeforeTranslate,
    extra: extra ?? this.extra,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'displayName': displayName,
    'builtin': builtin,
    'cost': cost.name,
    'enabled': enabled,
    'endpoint': endpoint?.toString(),
    'model': model,
    'promptVersion': promptVersion,
    'secretRef': secretRef,
    'priceCnyPer1kTokens': priceCnyPer1kTokens,
    'confirmBeforeTranslate': confirmBeforeTranslate,
    'extra': extra,
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is TranslateSourceConfig &&
        other.id == id &&
        other.kind == kind &&
        other.displayName == displayName &&
        other.builtin == builtin &&
        other.cost == cost &&
        other.enabled == enabled &&
        other.endpoint == endpoint &&
        other.model == model &&
        other.promptVersion == promptVersion &&
        other.secretRef == secretRef &&
        other.priceCnyPer1kTokens == priceCnyPer1kTokens &&
        other.confirmBeforeTranslate == confirmBeforeTranslate &&
        _jsonValueEquals(other.extra, extra);
  }

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    displayName,
    builtin,
    cost,
    enabled,
    endpoint,
    model,
    promptVersion,
    secretRef,
    priceCnyPer1kTokens,
    confirmBeforeTranslate,
    _jsonValueHash(extra),
  );
}

bool _jsonValueEquals(Object? a, Object? b) {
  if (identical(a, b)) {
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) {
      return false;
    }
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key) ||
          !_jsonValueEquals(entry.value, b[entry.key])) {
        return false;
      }
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (!_jsonValueEquals(a[i], b[i])) {
        return false;
      }
    }
    return true;
  }
  return a == b;
}

int _jsonValueHash(Object? value) {
  if (value is Map) {
    return Object.hashAllUnordered([
      for (final entry in value.entries)
        Object.hash(entry.key, _jsonValueHash(entry.value)),
    ]);
  }
  if (value is List) {
    return Object.hashAll([for (final item in value) _jsonValueHash(item)]);
  }
  return value.hashCode;
}

@immutable
class SourceSegment {
  const SourceSegment(this.bubbleId, this.text, this.kind);
  final String bubbleId, text;
  final BubbleKind kind;
}

@immutable
class TranslatePageRequest {
  const TranslatePageRequest({
    required this.gid,
    required this.ser,
    required this.from,
    required this.to,
    required this.segments,
    this.context = const [],
    this.requestTimeoutSeconds = 60,
    this.shouldDispatch,
    this.onRequestDispatched,
  });
  final String gid;
  final int ser;
  final String from, to;
  final List<SourceSegment> segments;
  final List<String> context;

  /// Per-request HTTP timeout in seconds; `0` means no receive/send timeout.
  final int requestTimeoutSeconds;

  /// Optional pre-dispatch gate checked by providers after async preparation
  /// and immediately before initiating the outbound HTTP or native call.
  /// Returning `false` aborts with [TranslateCancelled] before sending.
  final bool Function()? shouldDispatch;

  /// Optional callback fired by providers right after async preparation (e.g.
  /// reading credentials) and immediately before initiating the outbound HTTP
  /// or native translation call.
  final void Function()? onRequestDispatched;
}

@immutable
class TranslateChunk {
  const TranslateChunk(this.bubbleId, this.text);
  final String bubbleId, text;
}

enum TranslateAvailabilityStatus {
  ready,
  needsLanguagePack,
  downloading,
  unsupported,
  needsKey,
  unavailable,
}

@immutable
class TranslateAvailability {
  const TranslateAvailability(this.status, {this.downloadBytes});
  final TranslateAvailabilityStatus status;
  final int? downloadBytes;
}

sealed class TranslateFailure implements Exception {
  const TranslateFailure();
}

final class RateLimited extends TranslateFailure {
  const RateLimited({this.retryAfter, this.reason});
  final Duration? retryAfter;
  final String? reason;

  @override
  String toString() => reason == null || reason!.isEmpty
      ? 'RateLimited'
      : 'RateLimited: $reason';
}

final class SourceUnavailable extends TranslateFailure {
  const SourceUnavailable(this.reason);
  final String reason;

  @override
  String toString() => 'SourceUnavailable: $reason';
}

final class LocalRecognitionFailed extends TranslateFailure {
  const LocalRecognitionFailed(this.reason);
  final String reason;

  @override
  String toString() => 'LocalRecognitionFailed: $reason';
}

final class AuthFailed extends TranslateFailure {
  const AuthFailed([this.reason]);
  final String? reason;

  @override
  String toString() =>
      reason == null || reason!.isEmpty ? 'AuthFailed' : 'AuthFailed: $reason';
}

final class NetworkFailed extends TranslateFailure {
  const NetworkFailed([this.reason]);
  final String? reason;

  @override
  String toString() => reason == null || reason!.isEmpty
      ? 'NetworkFailed'
      : 'NetworkFailed: $reason';
}

final class RequestTimedOut extends TranslateFailure {
  const RequestTimedOut({this.timeoutSeconds, this.reason});
  final int? timeoutSeconds;
  final String? reason;

  @override
  String toString() {
    if (reason != null && reason!.isNotEmpty) {
      return 'RequestTimedOut: $reason';
    }
    if (timeoutSeconds != null && timeoutSeconds! > 0) {
      return 'RequestTimedOut (${timeoutSeconds}s)';
    }
    return 'RequestTimedOut';
  }
}

final class LanguagePackMissing extends TranslateFailure {
  const LanguagePackMissing(this.from, this.to);
  final String from, to;

  @override
  String toString() => 'LanguagePackMissing($from -> $to)';
}

final class UnsupportedPair extends TranslateFailure {
  const UnsupportedPair(this.from, this.to);
  final String from, to;

  @override
  String toString() => 'UnsupportedPair($from -> $to)';
}

final class TranslateCancelled extends TranslateFailure {
  const TranslateCancelled();
}

/// Concise human-readable description of a [TranslateFailure] for notices and
/// connection test feedback.
String describeTranslateFailure(TranslateFailure failure) => switch (failure) {
  RateLimited(:final reason) =>
    reason != null && reason.isNotEmpty ? reason : 'HTTP 429',
  SourceUnavailable(:final reason) => reason,
  LocalRecognitionFailed(:final reason) => reason,
  AuthFailed(:final reason) =>
    reason != null && reason.isNotEmpty ? reason : 'Authentication failed',
  NetworkFailed(:final reason) =>
    reason != null && reason.isNotEmpty ? reason : 'Network error',
  RequestTimedOut(:final timeoutSeconds, :final reason) =>
    reason != null && reason.isNotEmpty
        ? reason
        : (timeoutSeconds != null && timeoutSeconds > 0)
        ? 'Request timed out (${timeoutSeconds}s)'
        : 'Request timed out',
  LanguagePackMissing(:final from, :final to) => '$from → $to',
  UnsupportedPair(:final from, :final to) => 'Unsupported pair ($from → $to)',
  TranslateCancelled() => 'Cancelled',
};

abstract interface class CancelToken {
  bool get isCancelled;
  void cancel();
}

abstract interface class TranslateProvider {
  TranslateSourceConfig get config;
  ResultKey resultKeyFor(String to);
  Future<TranslateAvailability> availability({
    required String from,
    required String to,
  });

  /// 流式输出：译好一个气泡就发一个；结束即完成；失败时抛 TranslateFailure。
  Stream<TranslateChunk> translatePage(
    TranslatePageRequest req, {
    CancelToken? cancel,
  });
  Future<double?> estimateCostCny(TranslatePageRequest req);
}
