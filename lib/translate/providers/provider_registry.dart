import 'dart:io' show Platform;

import 'package:dio/dio.dart' as dio;

import '../contract/engine_ports.dart';
import '../contract/settings.dart';
import '../contract/source.dart';
import '../store/secret_store.dart';
import 'deepl_provider.dart';
import 'google_provider.dart';
import 'openai_compatible_provider.dart';
import 'system_provider.dart';

/// Registry of built-in and user-configured [TranslateProvider]s.
///
/// B1 constraint:
/// - `TranslateSourceKind.biliIndex` / `sourceId: 'bili'` is kept as a reserved
///   extension slot in the contract, with NO active provider registered in v1.
/// - Default source order is `['system', 'google']`.
/// - On Windows, the `system` provider is hidden (`includeSystem: false`).
class ProviderRegistry {
  ProviderRegistry({
    required this.nativeBridge,
    required this.secretStore,
    GoogleProvider? googleProvider,
    this.httpClient,
    bool? isWindowsOverride,
  }) : _googleProvider = googleProvider ?? GoogleProvider(),
       _isWindows = isWindowsOverride ?? Platform.isWindows;

  /// Reserved source ID for Bilibili Index (B1: no active v1 provider).
  static const String reservedBiliSourceId = 'bili';

  static const Set<String> builtinIds = {'system', 'google'};

  final NativeTranslateBridge nativeBridge;
  final SecretStore secretStore;
  final GoogleProvider _googleProvider;
  final dio.Dio? httpClient;
  final bool _isWindows;

  SystemProvider? _systemProvider;

  bool isBuiltinId(String id) =>
      builtinIds.contains(id) || id == reservedBiliSourceId;

  /// Returns all active providers ordered according to [settings.sourceOrder].
  List<TranslateProvider> orderedProviders(ImageTranslateSettings settings) {
    final byId = <String, TranslateProvider>{};
    if (!_isWindows) {
      _systemProvider ??= SystemProvider(nativeBridge);
      byId['system'] = _systemProvider!;
    }
    byId['google'] = _googleProvider;

    for (final custom in settings.customSources) {
      if (!custom.enabled) {
        continue;
      }
      final provider = buildCustomProvider(custom);
      if (provider != null) {
        byId[custom.id] = provider;
      }
    }

    final result = <TranslateProvider>[];
    final seen = <String>{};
    for (final id in settings.sourceOrder) {
      if (id == reservedBiliSourceId) {
        continue;
      }
      final provider = byId[id];
      if (provider != null && seen.add(id)) {
        result.add(provider);
      }
    }
    for (final entry in byId.entries) {
      if (seen.add(entry.key)) {
        result.add(entry.value);
      }
    }
    return result;
  }

  TranslateProvider? findById(String id, ImageTranslateSettings settings) {
    if (id == reservedBiliSourceId) {
      return null;
    }
    for (final provider in orderedProviders(settings)) {
      if (provider.config.id == id) {
        return provider;
      }
    }
    return null;
  }

  /// Suggests a fallback free/offline provider when [failedId] fails or hits
  /// rate limits. Never auto-suggests a paid provider; prefers `'google'`.
  TranslateProvider? suggestFreeFallback({
    required String failedId,
    required ImageTranslateSettings settings,
  }) {
    final providers = orderedProviders(settings);
    if (failedId != 'google') {
      for (final p in providers) {
        if (p.config.id == 'google' && p.config.autoAllowed) {
          return p;
        }
      }
    }
    for (final p in providers) {
      if (p.config.id != failedId && p.config.autoAllowed) {
        return p;
      }
    }
    return null;
  }

  TranslateProvider? buildCustomProvider(
    TranslateSourceConfig config, {
    String? ephemeralApiKey,
  }) => switch (config.kind) {
    TranslateSourceKind.openAiCompatible ||
    TranslateSourceKind.custom => OpenAiCompatibleProvider(
      config: config,
      secretStore: secretStore,
      httpClient: httpClient,
      ephemeralApiKey: ephemeralApiKey,
    ),
    TranslateSourceKind.deepl => DeepLProvider(
      config: config,
      secretStore: secretStore,
      httpClient: httpClient,
      ephemeralApiKey: ephemeralApiKey,
    ),
    TranslateSourceKind.biliIndex => null,
    TranslateSourceKind.system => null,
    TranslateSourceKind.google => null,
  };
}
