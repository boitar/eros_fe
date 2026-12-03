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

  /// Non-secret, JSON-encodable provider options.
  final Map<String, Object?> extra;
  bool get autoAllowed => cost != TranslateCostTier.paid;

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
    'extra': extra,
  };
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
  });
  final String gid;
  final int ser;
  final String from, to;
  final List<SourceSegment> segments;
  final List<String> context;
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
  const RateLimited({this.retryAfter});
  final Duration? retryAfter;
}

final class SourceUnavailable extends TranslateFailure {
  const SourceUnavailable(this.reason);
  final String reason;
}

final class AuthFailed extends TranslateFailure {
  const AuthFailed();
}

final class NetworkFailed extends TranslateFailure {
  const NetworkFailed();
}

final class LanguagePackMissing extends TranslateFailure {
  const LanguagePackMissing(this.from, this.to);
  final String from, to;
}

final class UnsupportedPair extends TranslateFailure {
  const UnsupportedPair(this.from, this.to);
  final String from, to;
}

final class TranslateCancelled extends TranslateFailure {
  const TranslateCancelled();
}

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
