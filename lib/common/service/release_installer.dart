import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum InstallPhase {
  idle,
  downloading,
  ready,
  installing,
  installerOpened,
  restartRequested,
  deferred,
  failed,
  unavailable,
}

/// Wire contract for the three native runners (StandardMethodCodec).
///
/// `download` receives {requestId: int, tag: String, version: String,
/// prerelease: bool, assets: `List<String>`}. Resolve asset names only under
/// `https://github.com/boitar/eros_fe/releases/download/<encoded tag>/`.
/// Pin the exact selected version; never substitute the latest item in a feed.
/// Native owns download, signature/version checks and staging. Return null
/// only once the verified package is ready. While downloading call `progress`
/// with {requestId: int, fraction: double?} (0..1 or null if unknown).
///
/// `install` receives {requestId: int, tag: String, restart: 'installer' |
/// 'now' | 'later'}. Reject stale/mismatched staging. Android hands off to the
/// system installer. Desktop applies and relaunches now, or arms the staged
/// update for normal exit without closing the app. A subsequent 'now' after
/// 'later' must work. Return null on accepted handoff, not before scheduling.
/// Native must settle every command on success, cancellation and failure.
/// Use PlatformException 'unavailable' for manual migration or missing assets,
/// 'not_staged' to require a fresh download, otherwise return a user-readable
/// message and allow retry. Do not expose credentials, paths or stack traces.
///
/// Release assets expected by the runners and packaging workflow:
/// Android: `Eros-FE_<artifact_version>-android-<abi>-signed.apk` (device ABI,
/// then universal; same package/signing lineage and a higher versionCode).
/// macOS: appcast.xml with signed feed and EdDSA-signed Sparkle archive for
/// this tag, plus DMG for first manual migration. Windows x64: Velopack
/// releases.win-x64.json and matching full .nupkg, plus portable bootstrap ZIP.
class ReleaseInstaller extends ChangeNotifier {
  static const channel = MethodChannel('cn.honjow.fehv/app_update');

  InstallPhase phase = InstallPhase.idle;
  String? tag;
  double? fraction;
  String? error;
  String? _installMode;
  int _requestId = 0;

  bool get busy =>
      phase == InstallPhase.downloading || phase == InstallPhase.installing;

  Future<void> download({
    required String tag,
    required String version,
    required bool prerelease,
    required List<String> assets,
  }) async {
    if (busy) {
      return;
    }
    this.tag = tag;
    fraction = null;
    _installMode = null;
    channel.setMethodCallHandler(_onNativeCall);
    await _command(
      'download',
      {
        'requestId': ++_requestId,
        'tag': tag,
        'version': version,
        'prerelease': prerelease,
        'assets': assets,
      },
      InstallPhase.downloading,
      InstallPhase.ready,
    );
  }

  Future<void> _onNativeCall(MethodCall call) async {
    if (call.method != 'progress') {
      throw MissingPluginException();
    }
    final args = call.arguments;
    if (phase != InstallPhase.downloading ||
        args is! Map ||
        args['requestId'] != _requestId) {
      return;
    }
    final value = args['fraction'];
    fraction = value is num && value.isFinite
        ? value.clamp(0, 1).toDouble()
        : null;
    notifyListeners();
  }

  Future<void> install(String tag, String mode) async {
    final staged =
        phase == InstallPhase.ready ||
        phase == InstallPhase.deferred ||
        phase == InstallPhase.installerOpened ||
        retryInstallMode != null;
    if (tag != this.tag || !staged) {
      return;
    }
    final next = switch (mode) {
      'installer' => InstallPhase.installerOpened,
      'now' => InstallPhase.restartRequested,
      'later' => InstallPhase.deferred,
      _ => throw ArgumentError.value(mode),
    };
    _installMode = mode;
    await _command(
      'install',
      {'requestId': _requestId, 'tag': tag, 'restart': mode},
      InstallPhase.installing,
      next,
    );
  }

  String? get retryInstallMode =>
      phase == InstallPhase.failed ? _installMode : null;

  Future<void> _command(
    String method,
    Map<String, Object?> args,
    InstallPhase pending,
    InstallPhase success,
  ) async {
    phase = pending;
    error = null;
    notifyListeners();
    try {
      await channel.invokeMethod<void>(method, args);
      phase = success;
    } on MissingPluginException {
      phase = InstallPhase.unavailable;
    } on PlatformException catch (e) {
      phase = e.code == 'unavailable'
          ? InstallPhase.unavailable
          : InstallPhase.failed;
      if (e.code == 'not_staged') {
        _installMode = null;
      }
      error = e.message;
    } catch (e) {
      phase = InstallPhase.failed;
      error = e.toString();
    } finally {
      if (method == 'download') {
        channel.setMethodCallHandler(null);
      }
    }
    notifyListeners();
  }
}
