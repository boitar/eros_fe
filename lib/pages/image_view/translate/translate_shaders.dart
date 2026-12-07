import 'dart:async';
import 'dart:ui' as ui;

/// Lazily loads and caches the image translation fragment shaders.
///
/// In headless tests or backends without runtime shader support, loaders settle
/// to `null` so painters seamlessly use their Canvas fallback.
abstract final class TranslateShaders {
  static const String liquidAsset = 'shaders/translate_liquid.frag';
  static const String wipeAsset = 'shaders/translate_wipe.frag';

  static ui.FragmentProgram? _liquidProgram;
  static ui.FragmentProgram? _wipeProgram;
  static Future<ui.FragmentProgram?>? _liquidFuture;
  static Future<ui.FragmentProgram?>? _wipeFuture;

  static ui.FragmentProgram? get liquidProgram => _liquidProgram;
  static ui.FragmentProgram? get wipeProgram => _wipeProgram;

  static Future<ui.FragmentProgram?> ensureLiquid() {
    if (_liquidProgram != null) {
      return Future<ui.FragmentProgram?>.value(_liquidProgram);
    }
    return _liquidFuture ??= _load(liquidAsset).then((program) {
      _liquidProgram = program;
      return program;
    });
  }

  static Future<ui.FragmentProgram?> ensureWipe() {
    if (_wipeProgram != null) {
      return Future<ui.FragmentProgram?>.value(_wipeProgram);
    }
    return _wipeFuture ??= _load(wipeAsset).then((program) {
      _wipeProgram = program;
      return program;
    });
  }

  static Future<ui.FragmentProgram?> _load(String asset) async {
    try {
      return await ui.FragmentProgram.fromAsset(asset);
    } catch (_) {
      return null;
    }
  }
}
