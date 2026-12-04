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
    this.sourceOrder = const ['system', 'google'],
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
        sourceOrder: (json['sourceOrder'] as List<Object?>?)
            ?.cast<String>()
            .toList(),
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
  final int schemaVersion;
  final bool showButton;
  final String targetLang;
  final OpenGalleryBehavior onOpen;
  final SourceErrorPolicy onSourceError;
  final List<String> sourceOrder;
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
    List<String>? sourceOrder,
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
    sourceOrder: sourceOrder ?? this.sourceOrder,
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
    'sourceOrder': sourceOrder,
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
}
