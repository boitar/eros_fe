import 'dart:convert';

import 'package:hive/hive.dart';

import '../contract/settings.dart';

/// Persistence layer for [ImageTranslateSettings].
abstract interface class SettingsStore {
  Future<ImageTranslateSettings> load();

  Future<void> save(ImageTranslateSettings settings);
}

/// Hive-backed [SettingsStore] storing JSON under [ImageTranslateSettings.hiveKey].
class HiveSettingsStore implements SettingsStore {
  HiveSettingsStore({this.boxName = defaultBoxName, Box<String>? initialBox})
    : _box = initialBox;

  static const String defaultBoxName = 'image_translate_settings_box';

  final String boxName;
  Box<String>? _box;

  Future<Box<String>> _ensureBox() async {
    final existing = _box;
    if (existing != null && existing.isOpen) {
      return existing;
    }
    final opened = Hive.isBoxOpen(boxName)
        ? Hive.box<String>(boxName)
        : await Hive.openBox<String>(boxName);
    _box = opened;
    return opened;
  }

  @override
  Future<ImageTranslateSettings> load() async {
    final box = await _ensureBox();
    final raw = box.get(ImageTranslateSettings.hiveKey);
    if (raw == null || raw.isEmpty) {
      return const ImageTranslateSettings();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, Object?>) {
        return ImageTranslateSettings.fromJson(decoded);
      }
    } catch (_) {}
    return const ImageTranslateSettings();
  }

  @override
  Future<void> save(ImageTranslateSettings settings) async {
    final box = await _ensureBox();
    final encoded = jsonEncode(settings.toJson());
    await box.put(ImageTranslateSettings.hiveKey, encoded);
  }
}

/// In-memory [SettingsStore] for unit tests.
class InMemorySettingsStore implements SettingsStore {
  InMemorySettingsStore([this._current = const ImageTranslateSettings()]);

  ImageTranslateSettings _current;
  String? lastSavedJson;

  @override
  Future<ImageTranslateSettings> load() async => _current;

  @override
  Future<void> save(ImageTranslateSettings settings) async {
    _current = settings;
    lastSavedJson = jsonEncode(settings.toJson());
  }
}
