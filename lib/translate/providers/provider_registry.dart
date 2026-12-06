import 'dart:io' show Platform;

import 'package:dio/dio.dart' as dio;

import '../contract/engine_ports.dart';
import '../contract/settings.dart';
import '../contract/source.dart';
import '../store/secret_store.dart';
import 'bili_index_provider.dart';
import 'deepl_provider.dart';
import 'google_provider.dart';
import 'openai_compatible_provider.dart';
import 'system_provider.dart';

/// Registry of built-in and user-configured [TranslateProvider]s.
///
/// Built-in sources:
/// - `system` (hidden on Windows where native system translation is unavailable).
/// - `google` (free online Google Translate).
/// - `bili` (`TranslateSourceKind.biliIndex` — free Bilibili Index-Translate API).
/// - Default source order is `['system', 'google', 'bili']`.
class ProviderRegistry {
  ProviderRegistry({
    required this.nativeBridge,
    required this.secretStore,
    GoogleProvider? googleProvider,
    BiliIndexProvider? biliProvider,
    this.httpClient,
    bool? isWindowsOverride,
  }) : _googleProvider = googleProvider ?? GoogleProvider(),
       _injectedBiliProvider = biliProvider,
       _isWindows = isWindowsOverride ?? Platform.isWindows;

  /// Built-in source ID for Bilibili Index-Translate.
  static const String biliSourceId = BiliIndexProvider.sourceId;

  /// Legacy alias kept for source compatibility with callers referencing the
  /// previously reserved slot constant.
  static const String reservedBiliSourceId = biliSourceId;

  static const Set<String> builtinIds = {'system', 'google', biliSourceId};

  final NativeTranslateBridge nativeBridge;
  final SecretStore secretStore;
  final GoogleProvider _googleProvider;
  final BiliIndexProvider? _injectedBiliProvider;
  final dio.Dio? httpClient;
  final bool _isWindows;

  SystemProvider? _systemProvider;
  BiliIndexProvider? _biliProvider;
  String? _cachedBiliModel;

  bool isBuiltinId(String id) => builtinIds.contains(id);

  BiliIndexProvider _resolveBiliProvider(ImageTranslateSettings settings) {
    final model = ImageTranslateSettings.normalizeBiliModel(settings.biliModel);
    if (_biliProvider != null && _cachedBiliModel == model) {
      return _biliProvider!;
    }
    final injected = _injectedBiliProvider;
    if (injected != null) {
      _biliProvider = injected.withModel(model);
      _cachedBiliModel = model;
      return _biliProvider!;
    }
    _biliProvider = BiliIndexProvider(model: model, httpClient: httpClient);
    _cachedBiliModel = model;
    return _biliProvider!;
  }

  /// Returns all active providers ordered according to [settings.sourceOrder].
  List<TranslateProvider> orderedProviders(ImageTranslateSettings settings) {
    final byId = <String, TranslateProvider>{};
    if (!_isWindows) {
      _systemProvider ??= SystemProvider(nativeBridge);
      byId['system'] = _systemProvider!;
    }
    byId['google'] = _googleProvider;
    byId[biliSourceId] = _resolveBiliProvider(settings);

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
