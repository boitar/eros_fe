import 'package:flutter/foundation.dart';

import 'source.dart';

enum OpenGalleryBehavior {
  rememberPerGallery,
  alwaysOriginal,
  autoWhenNotChinese,
}

enum SourceErrorPolicy { askToSwitch, autoNextFree }

enum FontSizePolicy { perBubble, unifyPage }

enum SfxPolicy { keepOriginal }

enum FreeTextPolicy { off, dialogueOnly, all }

enum HorizontalTextPolicy { followSource, alwaysHorizontal, alwaysVertical }

enum PrefetchPolicy { auto, p1, p2, p3, p5 }

enum RecognitionMode { onDevice, cloud }

enum CacheRetention { d7, d30, forever }

@immutable
class ImageTranslateSettings {
  const ImageTranslateSettings({
    this.schemaVersion = 1,
    this.showButton = true,
    this.targetLang = 'zh-Hans',
    this.onOpen = OpenGalleryBehavior.rememberPerGallery,
    this.onSourceError = SourceErrorPolicy.askToSwitch,
    this.requestTimeoutSeconds = defaultRequestTimeoutSeconds,
    this.fallbackOnTimeout = false,
    this.sourceOrder = const ['system', 'google', 'bili'],
    this.biliModel = defaultBiliModel,
    this.customSources = const [],
    this.fontFamily = 'system',
    this.fontSize = FontSizePolicy.perBubble,
    this.sfx = SfxPolicy.keepOriginal,
    this.freeText = FreeTextPolicy.dialogueOnly,
    this.horizontal = HorizontalTextPolicy.followSource,
    this.prefetch = PrefetchPolicy.auto,
    this.wifiOnly = false,
    this.pauseOnLowPower = true,
    this.recognition = RecognitionMode.onDevice,
    this.retention = CacheRetention.d30,
    this.longPressDiscovered = false,
  });

  factory ImageTranslateSettings.fromJson(Map<String, Object?> json) =>
      const ImageTranslateSettings().copyWith(
        schemaVersion: json['schemaVersion'] as int?,
        showButton: json['showButton'] as bool?,
        targetLang: json['targetLang'] as String?,
        onOpen: OpenGalleryBehavior.values.asNameMap()[json['onOpen']],
        onSourceError: SourceErrorPolicy.values
            .asNameMap()[json['onSourceError']],
        requestTimeoutSeconds: json.containsKey('requestTimeoutSeconds')
            ? normalizeRequestTimeoutSeconds(json['requestTimeoutSeconds'])
            : defaultRequestTimeoutSeconds,
        fallbackOnTimeout: json['fallbackOnTimeout'] as bool?,
        sourceOrder: (json['sourceOrder'] as List<Object?>?)
            ?.cast<String>()
            .toList(),
        biliModel: normalizeBiliModel(json['biliModel']),
        customSources: (json['customSources'] as List<Object?>?)
            ?.cast<Map<String, Object?>>()
            .map(TranslateSourceConfig.fromJson)
            .toList(),
        fontFamily: json['fontFamily'] as String?,
        fontSize: FontSizePolicy.values.asNameMap()[json['fontSize']],
        sfx: SfxPolicy.values.asNameMap()[json['sfx']],
        freeText: FreeTextPolicy.values.asNameMap()[json['freeText']],
        horizontal: HorizontalTextPolicy.values.asNameMap()[json['horizontal']],
        prefetch: PrefetchPolicy.values.asNameMap()[json['prefetch']],
        wifiOnly: json['wifiOnly'] as bool?,
        pauseOnLowPower: json['pauseOnLowPower'] as bool?,
        recognition: RecognitionMode.values.asNameMap()[json['recognition']],
        retention: CacheRetention.values.asNameMap()[json['retention']],
        longPressDiscovered: json['longPressDiscovered'] as bool?,
      );

  static const String hiveKey = 'image_translate_settings_v1';
  static const String defaultBiliModel = 'Index-Translate-9B';
  static const List<String> biliModelOptions = <String>[
    'Index-Translate-9B',
    'Index-Translate-35B-A3B',
  ];
  static const int defaultRequestTimeoutSeconds = 60;
  static const int maxRequestTimeoutSeconds = 3600;
  static const List<int> requestTimeoutOptions = <int>[
    30,
    45,
    60,
    120,
    180,
    300,
    0,
  ];

  /// Validates a serialized timeout value in seconds (`0` = unlimited,
  /// negatives/non-numeric fall back to [defaultRequestTimeoutSeconds],
  /// oversized values clamp to [maxRequestTimeoutSeconds]).
  static int normalizeRequestTimeoutSeconds(Object? raw) {
    if (raw is! num) {
      return defaultRequestTimeoutSeconds;
    }
    final value = raw.toInt();
    if (value < 0) {
      return defaultRequestTimeoutSeconds;
    }
    if (value > maxRequestTimeoutSeconds) {
      return maxRequestTimeoutSeconds;
    }
    return value;
  }

  /// Normalizes a serialized Bilibili Index model selection, falling back to
  /// [defaultBiliModel] for missing or unknown values.
  static String normalizeBiliModel(Object? raw) {
    if (raw is String && biliModelOptions.contains(raw)) {
      return raw;
    }
    return defaultBiliModel;
  }

  final int schemaVersion;
  final bool showButton;
  final String targetLang;
  final OpenGalleryBehavior onOpen;
  final SourceErrorPolicy onSourceError;

  /// Per-request HTTP timeout in seconds (`0` = unlimited wait).
  final int requestTimeoutSeconds;

  /// Whether a [RequestTimedOut] failure automatically switches to a free
  /// fallback source. Defaults to `false` so slow high-quality sources stay
  /// selected unless the user explicitly opts in.
  final bool fallbackOnTimeout;
  final List<String> sourceOrder;

  /// Selected cloud model for the built-in Bilibili Index-Translate provider.
  final String biliModel;
  final List<TranslateSourceConfig> customSources;
  final String fontFamily;
  final FontSizePolicy fontSize;
  final SfxPolicy sfx;
  final FreeTextPolicy freeText;
  final HorizontalTextPolicy horizontal;
  final PrefetchPolicy prefetch;
  final bool wifiOnly;
  final bool pauseOnLowPower;
  final RecognitionMode recognition;
  final CacheRetention retention;
  final bool longPressDiscovered;

  ImageTranslateSettings copyWith({
    int? schemaVersion,
    bool? showButton,
    String? targetLang,
    OpenGalleryBehavior? onOpen,
    SourceErrorPolicy? onSourceError,
    int? requestTimeoutSeconds,
    bool? fallbackOnTimeout,
    List<String>? sourceOrder,
    String? biliModel,
    List<TranslateSourceConfig>? customSources,
    String? fontFamily,
    FontSizePolicy? fontSize,
    SfxPolicy? sfx,
    FreeTextPolicy? freeText,
    HorizontalTextPolicy? horizontal,
    PrefetchPolicy? prefetch,
    bool? wifiOnly,
    bool? pauseOnLowPower,
    RecognitionMode? recognition,
    CacheRetention? retention,
    bool? longPressDiscovered,
  }) => ImageTranslateSettings(
    schemaVersion: schemaVersion ?? this.schemaVersion,
    showButton: showButton ?? this.showButton,
    targetLang: targetLang ?? this.targetLang,
    onOpen: onOpen ?? this.onOpen,
    onSourceError: onSourceError ?? this.onSourceError,
    requestTimeoutSeconds: requestTimeoutSeconds == null
        ? this.requestTimeoutSeconds
        : normalizeRequestTimeoutSeconds(requestTimeoutSeconds),
    fallbackOnTimeout: fallbackOnTimeout ?? this.fallbackOnTimeout,
    sourceOrder: sourceOrder ?? this.sourceOrder,
    biliModel: biliModel == null
        ? this.biliModel
        : normalizeBiliModel(biliModel),
    customSources: customSources ?? this.customSources,
    fontFamily: fontFamily ?? this.fontFamily,
    fontSize: fontSize ?? this.fontSize,
    sfx: sfx ?? this.sfx,
    freeText: freeText ?? this.freeText,
    horizontal: horizontal ?? this.horizontal,
    prefetch: prefetch ?? this.prefetch,
    wifiOnly: wifiOnly ?? this.wifiOnly,
    pauseOnLowPower: pauseOnLowPower ?? this.pauseOnLowPower,
    recognition: recognition ?? this.recognition,
    retention: retention ?? this.retention,
    longPressDiscovered: longPressDiscovered ?? this.longPressDiscovered,
  );

  Map<String, Object?> toJson() => {
    'schemaVersion': schemaVersion,
    'showButton': showButton,
    'targetLang': targetLang,
    'onOpen': onOpen.name,
    'onSourceError': onSourceError.name,
    'requestTimeoutSeconds': requestTimeoutSeconds,
    'fallbackOnTimeout': fallbackOnTimeout,
    'sourceOrder': sourceOrder,
    'biliModel': biliModel,
    'customSources': customSources.map((source) => source.toJson()).toList(),
    'fontFamily': fontFamily,
    'fontSize': fontSize.name,
    'sfx': sfx.name,
    'freeText': freeText.name,
    'horizontal': horizontal.name,
    'prefetch': prefetch.name,
    'wifiOnly': wifiOnly,
    'pauseOnLowPower': pauseOnLowPower,
    'recognition': recognition.name,
    'retention': retention.name,
    'longPressDiscovered': longPressDiscovered,
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is ImageTranslateSettings &&
        other.schemaVersion == schemaVersion &&
        other.showButton == showButton &&
        other.targetLang == targetLang &&
        other.onOpen == onOpen &&
        other.onSourceError == onSourceError &&
        other.requestTimeoutSeconds == requestTimeoutSeconds &&
        other.fallbackOnTimeout == fallbackOnTimeout &&
        listEquals(other.sourceOrder, sourceOrder) &&
        other.biliModel == biliModel &&
        listEquals(other.customSources, customSources) &&
        other.fontFamily == fontFamily &&
        other.fontSize == fontSize &&
        other.sfx == sfx &&
        other.freeText == freeText &&
        other.horizontal == horizontal &&
        other.prefetch == prefetch &&
        other.wifiOnly == wifiOnly &&
        other.pauseOnLowPower == pauseOnLowPower &&
        other.recognition == recognition &&
        other.retention == retention &&
        other.longPressDiscovered == longPressDiscovered;
  }

  @override
  int get hashCode => Object.hashAll(<Object?>[
    schemaVersion,
    showButton,
    targetLang,
    onOpen,
    onSourceError,
    requestTimeoutSeconds,
    fallbackOnTimeout,
    Object.hashAll(sourceOrder),
    biliModel,
    Object.hashAll(customSources),
    fontFamily,
    fontSize,
    sfx,
    freeText,
    horizontal,
    prefetch,
    wifiOnly,
    pauseOnLowPower,
    recognition,
    retention,
    longPressDiscovered,
  ]);
}
