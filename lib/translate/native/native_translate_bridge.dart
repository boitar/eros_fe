import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart'
    as mlkit;

import '../contract/engine_ports.dart';
import '../contract/language_utils.dart';
import '../contract/source.dart';

/// Platform bridge implementing [NativeTranslateBridge].
///
/// - iOS 18+ / macOS 15+: invokes native `eros/translate-native` channel backed
///   by Apple's `Translation` framework (`TranslationSession`).
/// - Android: probes native Android 12+ `TranslationManager` via
///   `eros/translate-native`, and executes on-device translation / language
///   pack lifecycle via `google_mlkit_translation` (fallback).
/// - Windows / unsupported OS: returns `isSupported() == false` so the System
///   provider stays hidden.
class PlatformNativeTranslateBridge implements NativeTranslateBridge {
  PlatformNativeTranslateBridge({
    MethodChannel? channel,
    bool? isAndroidOverride,
    bool? isAppleOverride,
    bool? isWindowsOverride,
  }) : _channel = channel ?? const MethodChannel(channelName),
       _isAndroid = isAndroidOverride ?? Platform.isAndroid,
       _isApple = isAppleOverride ?? (Platform.isIOS || Platform.isMacOS),
       _isWindows = isWindowsOverride ?? Platform.isWindows;

  static const String channelName = 'eros/translate-native';

  final MethodChannel _channel;
  final bool _isAndroid;
  final bool _isApple;
  final bool _isWindows;

  @override
  Future<bool> isSupported() async {
    if (_isWindows) {
      return false;
    }
    if (_isApple) {
      try {
        final supported = await _channel.invokeMethod<bool>('isSupported');
        return supported ?? false;
      } on MissingPluginException {
        return false;
      } on PlatformException {
        return false;
      }
    }
    if (_isAndroid) {
      // Probe Android 12+ TranslationManager, and fall back to ML Kit on-device
      // translation which works on all supported Android API levels.
      try {
        final nativeSupported = await _channel.invokeMethod<bool>(
          'isSupported',
        );
        if (nativeSupported == true) {
          return true;
        }
      } catch (_) {}
      return true;
    }
    return false;
  }

  @override
  Future<TranslateAvailability> availability(String from, String to) async {
    if (_isWindows) {
      return const TranslateAvailability(
        TranslateAvailabilityStatus.unsupported,
      );
    }
    if (_isApple) {
      final normFrom = normalizeTranslateLanguageTag(from) ?? 'ja';
      final normTo = normalizeTranslateLanguageTag(to) ?? 'zh-Hans';
      try {
        final raw = await _channel.invokeMapMethod<String, Object?>(
          'availability',
          {'from': normFrom, 'to': normTo},
        );
        if (raw == null) {
          return const TranslateAvailability(
            TranslateAvailabilityStatus.unsupported,
          );
        }
        return _parseAvailability(raw);
      } on MissingPluginException {
        return const TranslateAvailability(
          TranslateAvailabilityStatus.unsupported,
        );
      } on PlatformException {
        return const TranslateAvailability(
          TranslateAvailabilityStatus.unavailable,
        );
      }
    }
    if (_isAndroid) {
      final src = _toMlKitLanguage(from);
      final dst = _toMlKitLanguage(to);
      if (src == null || dst == null) {
        return const TranslateAvailability(
          TranslateAvailabilityStatus.unsupported,
        );
      }
      try {
        final manager = mlkit.OnDeviceTranslatorModelManager();
        final srcOk = await manager.isModelDownloaded(src.bcpCode);
        final dstOk = await manager.isModelDownloaded(dst.bcpCode);
        if (srcOk && dstOk) {
          return const TranslateAvailability(TranslateAvailabilityStatus.ready);
        }
        return const TranslateAvailability(
          TranslateAvailabilityStatus.needsLanguagePack,
          downloadBytes: 30 * 1024 * 1024,
        );
      } catch (_) {
        return const TranslateAvailability(
          TranslateAvailabilityStatus.unavailable,
        );
      }
    }
    return const TranslateAvailability(TranslateAvailabilityStatus.unsupported);
  }

  @override
  Future<bool> requestLanguagePack(String from, String to) async {
    if (_isWindows) {
      return false;
    }
    if (_isApple) {
      final normFrom = normalizeTranslateLanguageTag(from) ?? 'ja';
      final normTo = normalizeTranslateLanguageTag(to) ?? 'zh-Hans';
      try {
        final ok = await _channel.invokeMethod<bool>('requestLanguagePack', {
          'from': normFrom,
          'to': normTo,
        });
        return ok ?? false;
      } on MissingPluginException {
        return false;
      } on PlatformException {
        return false;
      }
    }
    if (_isAndroid) {
      final src = _toMlKitLanguage(from);
      final dst = _toMlKitLanguage(to);
      if (src == null || dst == null) {
        return false;
      }
      final manager = mlkit.OnDeviceTranslatorModelManager();
      final srcOk = await manager.downloadModel(src.bcpCode);
      final dstOk = await manager.downloadModel(dst.bcpCode);
      return srcOk && dstOk;
    }
    return false;
  }

  @override
  Future<List<String>> translateBatch(
    String from,
    String to,
    List<String> texts, {
    bool Function()? shouldDispatch,
    void Function()? onRequestDispatched,
  }) async {
    if (texts.isEmpty) {
      return const [];
    }
    if (_isWindows) {
      throw UnsupportedPair(from, to);
    }
    if (_isApple) {
      final normFrom = normalizeTranslateLanguageTag(from) ?? 'ja';
      final normTo = normalizeTranslateLanguageTag(to) ?? 'zh-Hans';
      try {
        if (shouldDispatch?.call() == false) {
          throw const TranslateCancelled();
        }
        onRequestDispatched?.call();
        final raw = await _channel.invokeListMethod<String>('translateBatch', {
          'from': normFrom,
          'to': normTo,
          'texts': texts,
        });
        if (raw == null) {
          throw const SourceUnavailable('Native translation returned null');
        }
        return raw;
      } on MissingPluginException {
        throw const SourceUnavailable('Native translation bridge unavailable');
      } on PlatformException catch (e) {
        if (e.code == 'language_pack_missing') {
          throw LanguagePackMissing(normFrom, normTo);
        }
        if (e.code == 'unsupported_pair') {
          throw UnsupportedPair(normFrom, normTo);
        }
        final msg = e.message?.trim();
        final detail = (msg != null && msg.isNotEmpty)
            ? '[${e.code}] $msg'
            : '[${e.code}]';
        throw SourceUnavailable(detail);
      }
    }
    if (_isAndroid) {
      final src = _toMlKitLanguage(from);
      final dst = _toMlKitLanguage(to);
      if (src == null || dst == null) {
        throw UnsupportedPair(from, to);
      }
      final manager = mlkit.OnDeviceTranslatorModelManager();
      final srcOk = await manager.isModelDownloaded(src.bcpCode);
      final dstOk = await manager.isModelDownloaded(dst.bcpCode);
      if (!srcOk || !dstOk) {
        throw LanguagePackMissing(from, to);
      }
      final translator = mlkit.OnDeviceTranslator(
        sourceLanguage: src,
        targetLanguage: dst,
      );
      try {
        if (shouldDispatch?.call() == false) {
          throw const TranslateCancelled();
        }
        onRequestDispatched?.call();
        final out = <String>[];
        for (final text in texts) {
          out.add(await translator.translateText(text));
        }
        return out;
      } finally {
        await translator.close();
      }
    }
    throw UnsupportedPair(from, to);
  }

  @override
  Future<void> deleteLanguagePack(String from, String to) async {
    if (_isWindows) {
      return;
    }
    if (_isApple) {
      try {
        await _channel.invokeMethod<void>('deleteLanguagePack', {
          'from': from,
          'to': to,
        });
      } catch (_) {}
      return;
    }
    if (_isAndroid) {
      final src = _toMlKitLanguage(from);
      final dst = _toMlKitLanguage(to);
      final manager = mlkit.OnDeviceTranslatorModelManager();
      if (src != null) {
        await manager.deleteModel(src.bcpCode);
      }
      if (dst != null) {
        await manager.deleteModel(dst.bcpCode);
      }
    }
  }

  static TranslateAvailability _parseAvailability(Map<String, Object?> raw) {
    final statusName = raw['status'] as String? ?? 'unsupported';
    final status =
        TranslateAvailabilityStatus.values.asNameMap()[statusName] ??
        TranslateAvailabilityStatus.unsupported;
    final bytes = (raw['downloadBytes'] as num?)?.toInt();
    return TranslateAvailability(status, downloadBytes: bytes);
  }

  static mlkit.TranslateLanguage? _toMlKitLanguage(String tag) {
    final lower = (normalizeTranslateLanguageTag(tag) ?? tag)
        .trim()
        .toLowerCase();
    if (lower.startsWith('zh')) {
      return mlkit.TranslateLanguage.chinese;
    }
    if (lower.startsWith('ja') || lower == 'jp') {
      return mlkit.TranslateLanguage.japanese;
    }
    if (lower.startsWith('en')) {
      return mlkit.TranslateLanguage.english;
    }
    if (lower.startsWith('ko')) {
      return mlkit.TranslateLanguage.korean;
    }
    if (lower.startsWith('fr')) {
      return mlkit.TranslateLanguage.french;
    }
    if (lower.startsWith('de')) {
      return mlkit.TranslateLanguage.german;
    }
    if (lower.startsWith('es')) {
      return mlkit.TranslateLanguage.spanish;
    }
    if (lower.startsWith('ru')) {
      return mlkit.TranslateLanguage.russian;
    }
    if (lower.startsWith('pt')) {
      return mlkit.TranslateLanguage.portuguese;
    }
    if (lower.startsWith('it')) {
      return mlkit.TranslateLanguage.italian;
    }
    if (lower.startsWith('th')) {
      return mlkit.TranslateLanguage.thai;
    }
    if (lower.startsWith('vi')) {
      return mlkit.TranslateLanguage.vietnamese;
    }
    return null;
  }
}
