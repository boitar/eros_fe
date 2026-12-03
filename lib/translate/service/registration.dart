import 'package:eros_fe/common/global.dart';
import 'package:eros_fe/store/hive/hive.dart';
import 'package:get/get.dart';
import 'package:isar_community/isar.dart';
import 'package:path/path.dart' as p;

import '../contract/engine_ports.dart';
import '../contract/host.dart';
import '../engine/detector_ogkalu.dart';
import '../engine/model_assets.dart';
import '../engine/ocr_manga_ocr.dart';
import '../engine/ort_session_port.dart';
import '../native/device_condition_probe.dart';
import '../native/native_translate_bridge.dart';
import '../providers/provider_registry.dart';
import '../scheduler/lane_pool.dart';
import '../scheduler/translate_scheduler.dart';
import '../store/layer_repository.dart';
import '../store/patch_store.dart';
import '../store/secret_store.dart';
import '../store/settings_store.dart';
import 'image_translate_service.dart';

/// App-level DI entry point called from `lib/main.dart` after `Global.init()`
/// and `getinit()` so Hive, Isar, and GetX dependencies are ready.
///
/// Reads settings from the already-opened Hive `config_box` and runs expired
/// cache pruning in the background to avoid blocking cold start.
Future<ImageTranslateService> registerImageTranslate({
  Isar? isar,
  String? appSupportPath,
  String? cachePath,
  OrtSessionPort? ortPort,
  NativeTranslateBridge? nativeBridge,
  DeviceConditionProbe? deviceCondition,
  SecretStore? secretStore,
  SettingsStore? settingsStore,
  bool pruneInBackground = true,
}) => registerImageTranslateHost(
  isar: isar ?? isarHelper.isar,
  appSupportPath: appSupportPath ?? Global.appSupportPath,
  cachePath: cachePath ?? Global.tempPath,
  ortPort: ortPort,
  nativeBridge: nativeBridge,
  deviceCondition: deviceCondition,
  secretStore: secretStore,
  settingsStore: settingsStore ?? HiveSettingsStore(boxName: configBox),
  pruneInBackground: pruneInBackground,
);

/// Single-call wiring entry point for Step 3 integration in `lib/main.dart`.
///
/// Creates and initializes [ImageTranslateService] with platform bridges,
/// Isar persistence, Hive settings, secure keychain storage, and model asset
/// management, then registers it with GetX under [ImageTranslateHost].
Future<ImageTranslateService> registerImageTranslateHost({
  required Isar isar,
  required String appSupportPath,
  required String cachePath,
  OrtSessionPort? ortPort,
  NativeTranslateBridge? nativeBridge,
  DeviceConditionProbe? deviceCondition,
  SecretStore? secretStore,
  SettingsStore? settingsStore,
  bool pruneInBackground = false,
}) async {
  final resolvedSettingsStore = settingsStore ?? HiveSettingsStore();
  final resolvedSecretStore = secretStore ?? SecureSecretStore();
  final resolvedBridge = nativeBridge ?? PlatformNativeTranslateBridge();
  final resolvedCondition = deviceCondition ?? PlatformDeviceConditionProbe();
  final resolvedOrt = ortPort ?? FlutterOnnxRuntimePort();

  final repository = IsarLayerRepository(isar);
  final patchStore = PatchStore(p.join(cachePath, 'translate_patches'));
  final modelsDir = p.join(appSupportPath, 'translate_models');

  late final DetectorOgkalu detector;
  late final OcrMangaOcr ocr;

  final modelAssets = ModelAssetsManager(
    modelsDir: modelsDir,
    specs: ModelAssetsManager.defaultSpecs,
    deviceConditionProbe: resolvedCondition,
    onUnloadModels: () async {
      await detector.unload();
      await ocr.unload();
    },
  );

  detector = DetectorOgkalu(ortPort: resolvedOrt, assets: modelAssets);
  ocr = OcrMangaOcr(ortPort: resolvedOrt, assets: modelAssets);

  final registry = ProviderRegistry(
    nativeBridge: resolvedBridge,
    secretStore: resolvedSecretStore,
  );
  final lanes = TranslateLanePool();
  final scheduler = TranslateScheduler(
    lanes: lanes,
    repository: repository,
    patchStore: patchStore,
    detector: detector,
    ocr: ocr,
  );

  final service = ImageTranslateService(
    settingsStore: resolvedSettingsStore,
    secretStore: resolvedSecretStore,
    repository: repository,
    patchStore: patchStore,
    modelAssets: modelAssets,
    nativeBridge: resolvedBridge,
    deviceCondition: resolvedCondition,
    registry: registry,
    scheduler: scheduler,
  );

  ModelAssetsManager.registerModelLicenses();
  await service.initialize(pruneInBackground: pruneInBackground);

  if (Get.isRegistered<ImageTranslateHost>()) {
    await Get.delete<ImageTranslateHost>(force: true);
  }
  Get.put<ImageTranslateHost>(service, permanent: true);
  return service;
}
