import 'dart:async';

import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/component/setting/android_setting_group.dart';
import 'package:eros_fe/component/setting/setting_scaffold.dart';
import 'package:eros_fe/const/eh_palette.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/setting/setting_items/selector_Item.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:eros_fe/translate/engine/model_assets.dart';
import 'package:eros_fe/translate/providers/cancel_token_impl.dart';
import 'package:eros_fe/translate/service/image_translate_service.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:eros_fe/widget/cupertino/list_tile.dart';
import 'package:eros_fe/widget/cupertino/sliver_list_section.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Material, MaterialType;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:get/get.dart';
import 'package:sliver_tools/sliver_tools.dart';

import 'add_translate_api_page.dart';
import 'image_translate_preview.dart';

bool get _useAndroidSettingLayout =>
    PlatformCapabilities.hostPlatform == TargetPlatform.android;

/// Returns the short trailing summary for the 「图片翻译」 row in SettingTab:
/// the current default source name when enabled, or 「关」 / "Off" when disabled.
String imageTranslateSettingSummary(
  BuildContext context, {
  ImageTranslateSettings? settings,
}) {
  final l10n = L10n.of(context);
  final resolved =
      settings ??
      (Get.isRegistered<ImageTranslateHost>()
          ? Get.find<ImageTranslateHost>().settings.value
          : null);
  if (resolved == null || !resolved.showButton) {
    return l10n.img_tr_off;
  }
  final defaultId = resolved.sourceOrder.isNotEmpty
      ? resolved.sourceOrder.first
      : 'system';
  for (final custom in resolved.customSources) {
    if (custom.id == defaultId) {
      return custom.displayName;
    }
  }
  return defaultSourceDisplayName(context, defaultId);
}

/// Fallback display label for built-in source IDs including the reserved
/// `bili` (`TranslateSourceKind.biliIndex`) slot.
String defaultSourceDisplayName(BuildContext context, String id) {
  final zh = Localizations.localeOf(context).languageCode == 'zh';
  return switch (id) {
    'system' => zh ? '本机系统翻译' : 'System Translate',
    'google' => zh ? '谷歌翻译' : 'Google Translate',
    'bili' => zh ? '哔哩哔哩 Index' : 'Bilibili Index',
    _ => id,
  };
}

class ImageTranslateSettingPage extends StatefulWidget {
  const ImageTranslateSettingPage({super.key, this.hostOverride});

  /// Optional test injection override. Production resolves via GetX.
  final ImageTranslateHost? hostOverride;

  @override
  State<ImageTranslateSettingPage> createState() =>
      _ImageTranslateSettingPageState();
}

class _ImageTranslateSettingPageState extends State<ImageTranslateSettingPage> {
  ImageTranslateHost? get _host =>
      widget.hostOverride ??
      (Get.isRegistered<ImageTranslateHost>()
          ? Get.find<ImageTranslateHost>()
          : null);

  bool _editingSources = false;
  List<SourceMenuEntry> _sources = const <SourceMenuEntry>[];
  List<SourceMenuEntry> _lastCommittedSources = const <SourceMenuEntry>[];
  ImageTranslateHost? _boundHost;
  int _loadSeq = 0;
  int _mutationSeq = 0;
  int _pendingMutations = 0;
  Future<void> _mutationQueue = Future<void>.value();
  TranslateAvailability? _systemPack;
  CacheUsage _cacheUsage = const CacheUsage(0, 0);
  SimpleCancelToken? _modelDownloadCancel;

  void _bindHost(ImageTranslateHost? nextHost) {
    if (identical(_boundHost, nextHost)) {
      return;
    }
    _boundHost?.settings.removeListener(_onHostSettingsChanged);
    _boundHost = nextHost;
    _boundHost?.settings.addListener(_onHostSettingsChanged);
  }

  @override
  void initState() {
    super.initState();
    _bindHost(_host);
    unawaited(_reloadAsyncData());
  }

  @override
  void didUpdateWidget(ImageTranslateSettingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextHost = _host;
    if (!identical(_boundHost, nextHost)) {
      _bindHost(nextHost);
      _loadSeq++;
      _mutationSeq++;
      _pendingMutations = 0;
      _sources = const <SourceMenuEntry>[];
      _lastCommittedSources = const <SourceMenuEntry>[];
      unawaited(_reloadAsyncData());
    }
  }

  @override
  void dispose() {
    _boundHost?.settings.removeListener(_onHostSettingsChanged);
    _boundHost = null;
    super.dispose();
  }

  void _onHostSettingsChanged() {
    unawaited(_reloadAsyncData());
  }

  Future<void> _reloadAsyncData() async {
    final targetHost = _host;
    _bindHost(targetHost);
    if (targetHost == null) {
      return;
    }
    final loadSeq = ++_loadSeq;
    final mutAtStart = _mutationSeq;
    final targetLang = targetHost.settings.value.targetLang;
    final results = await Future.wait<Object?>(<Future<Object?>>[
      targetHost.listSources(),
      targetHost.languagePack('ja', targetLang),
      targetHost.cacheUsage(),
    ]);
    if (!mounted || loadSeq != _loadSeq || !identical(_boundHost, targetHost)) {
      return;
    }
    final loadedSources = List<SourceMenuEntry>.of(
      results[0] as List<SourceMenuEntry>,
    );
    final allowSourceOverwrite =
        _pendingMutations == 0 && mutAtStart == _mutationSeq;
    setState(() {
      if (allowSourceOverwrite) {
        _sources = loadedSources;
        _lastCommittedSources = loadedSources;
      }
      _systemPack = results[1] as TranslateAvailability;
      _cacheUsage = results[2] as CacheUsage;
    });
  }

  Future<void> _update(
    ImageTranslateSettings Function(ImageTranslateSettings) fn,
  ) async {
    final host = _host;
    if (host == null) {
      return;
    }
    await host.updateSettings(fn);
  }

  Future<void> _moveSource(int index, int delta) =>
      _reorderSource(index, index + delta);

  Future<void> _reorderSource(int oldIndex, int newIndex) async {
    final targetHost = _host;
    _bindHost(targetHost);
    if (targetHost == null ||
        oldIndex < 0 ||
        oldIndex >= _sources.length ||
        newIndex < 0 ||
        newIndex >= _sources.length ||
        oldIndex == newIndex) {
      return;
    }
    final next = List<SourceMenuEntry>.of(_sources);
    final moved = next.removeAt(oldIndex);
    next.insert(newIndex, moved);
    final ids = next.map((e) => e.config.id).toList(growable: false);
    final myMutSeq = ++_mutationSeq;
    _pendingMutations++;
    setState(() {
      _sources = next;
    });
    unawaited(HapticFeedback.selectionClick());

    final op = _mutationQueue.then((_) async {
      var succeeded = false;
      try {
        await targetHost.reorderSources(ids);
        succeeded = true;
        if (mounted && identical(_boundHost, targetHost)) {
          _lastCommittedSources = List<SourceMenuEntry>.of(next);
        }
      } catch (error, stack) {
        logger.w('Reorder sources failed: $error', stackTrace: stack);
        if (mounted &&
            identical(_boundHost, targetHost) &&
            myMutSeq == _mutationSeq) {
          _loadSeq++;
          setState(() {
            _sources = List<SourceMenuEntry>.of(_lastCommittedSources);
          });
        }
      } finally {
        if (identical(_boundHost, targetHost) && _pendingMutations > 0) {
          _pendingMutations--;
        }
        if (mounted &&
            identical(_boundHost, targetHost) &&
            succeeded &&
            _pendingMutations == 0 &&
            myMutSeq == _mutationSeq) {
          unawaited(_reloadAsyncData());
        }
      }
    });
    _mutationQueue = op.catchError((Object _, StackTrace _) {});
    await op;
  }

  Future<void> _removeSource(TranslateSourceConfig config) async {
    final targetHost = _host;
    _bindHost(targetHost);
    if (targetHost == null || config.builtin) {
      return;
    }
    final myMutSeq = ++_mutationSeq;
    _pendingMutations++;
    final op = _mutationQueue.then((_) async {
      try {
        await targetHost.removeCustomSource(config.id);
      } finally {
        if (identical(_boundHost, targetHost) && _pendingMutations > 0) {
          _pendingMutations--;
        }
        if (mounted &&
            identical(_boundHost, targetHost) &&
            _pendingMutations == 0 &&
            myMutSeq == _mutationSeq) {
          await _reloadAsyncData();
        }
      }
    });
    _mutationQueue = op.catchError((Object _, StackTrace _) {});
    await op;
  }

  bool _canCancelModelDownload(ImageTranslateHost host) {
    final local = _modelDownloadCancel;
    if (local != null && !local.isCancelled) {
      return true;
    }
    return host is ImageTranslateService && host.canCancelModelDownload;
  }

  void _startModelDownload(ImageTranslateHost host) {
    final cancel = SimpleCancelToken();
    setState(() {
      _modelDownloadCancel = cancel;
    });
    unawaited(
      host
          .downloadModels(cancel: cancel)
          .catchError((Object error, StackTrace stack) {
            if (error is TranslateCancelled) {
              return;
            }
            // ModelDownloadState already reflects ModelPhase.failed with error.
            logger.w('Model download failed: $error', stackTrace: stack);
          })
          .whenComplete(() {
            if (mounted && identical(_modelDownloadCancel, cancel)) {
              setState(() {
                _modelDownloadCancel = null;
              });
            }
          }),
    );
  }

  void _cancelModelDownload(ImageTranslateHost host) {
    _modelDownloadCancel?.cancel();
    if (host is ImageTranslateService) {
      host.cancelModelDownload();
    }
    if (mounted) {
      setState(() {
        _modelDownloadCancel = null;
      });
    }
  }

  Widget _buildModelsTopSection(
    BuildContext context, {
    required ImageTranslateHost host,
    required ModelDownloadState modelState,
  }) {
    final l10n = L10n.of(context);
    final phase = modelState.phase;
    final isReady = phase == ModelPhase.ready;
    final isBusy =
        phase == ModelPhase.downloading || phase == ModelPhase.verifying;
    final isFailed = phase == ModelPhase.failed;
    final progress = modelState.total > 0
        ? (modelState.received / modelState.total).clamp(0.0, 1.0)
        : 0.0;
    final pct = (progress * 100).round();

    final Color badgeColor = isReady
        ? CupertinoColors.systemGreen
        : isFailed
        ? CupertinoColors.systemRed
        : isBusy
        ? CupertinoTheme.of(context).primaryColor
        : CupertinoColors.systemOrange;

    final String badgeText = isReady
        ? l10n.img_tr_set_models_ready_badge
        : isFailed
        ? l10n.img_tr_set_models_failed_badge
        : isBusy
        ? '${l10n.img_tr_phase_model} $pct%'
        : l10n.img_tr_set_models_required_badge;

    final errorDetail = isFailed && modelState.error != null
        ? modelState.error.toString().replaceAll(RegExp(r'\s+'), ' ').trim()
        : null;

    return _section(
      header: l10n.img_tr_set_models_section_header,
      children: <Widget>[
        EhCupertinoListTile(
          key: const ValueKey<String>('img-tr-models-row'),
          title: Row(
            children: <Widget>[
              Text(l10n.img_tr_set_models),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ),
          subtitle: isReady
              ? Text(l10n.img_tr_set_models_details)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const SizedBox(height: 2),
                    Text(l10n.img_tr_set_models_desc),
                    if (errorDetail != null &&
                        errorDetail.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        errorDetail,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: CupertinoColors.systemRed,
                        ),
                      ),
                    ],
                    if (isBusy) ...<Widget>[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: SizedBox(
                          height: 5,
                          child: LayoutBuilder(
                            builder: (context, constraints) => Stack(
                              children: <Widget>[
                                Container(
                                  color: CupertinoColors.systemGrey4
                                      .resolveFrom(context),
                                ),
                                Container(
                                  width: constraints.maxWidth * progress,
                                  color: CupertinoTheme.of(context)
                                      .primaryColor,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        modelState.total > 0
                            ? '${_formatBytes(modelState.received)} / ${_formatBytes(modelState.total)} ($pct%)'
                            : l10n.img_tr_phase_model,
                        style: TextStyle(
                          fontSize: 12,
                          color: CupertinoColors.secondaryLabel.resolveFrom(
                            context,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
          trailing: isBusy
              ? (_canCancelModelDownload(host)
                    ? CupertinoButton(
                        key: const ValueKey<String>(
                          'img-tr-inline-cancel-models-btn',
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        minimumSize: const Size(44, 28),
                        onPressed: () => _cancelModelDownload(host),
                        child: Text(
                          l10n.cancel,
                          style: const TextStyle(
                            fontSize: 13,
                            color: CupertinoColors.systemRed,
                          ),
                        ),
                      )
                    : const CupertinoActivityIndicator(
                        key: ValueKey<String>(
                          'img-tr-inline-downloading-indicator',
                        ),
                      ))
              : !isReady
              ? CupertinoButton.filled(
                  key: const ValueKey<String>(
                    'img-tr-inline-download-models-btn',
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  minimumSize: const Size(44, 30),
                  borderRadius: BorderRadius.circular(8),
                  onPressed: () => _startModelDownload(host),
                  child: Text(
                    isFailed
                        ? l10n.img_tr_notice_retry
                        : l10n.img_tr_set_models_download_now,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
              : const CupertinoListTileChevron(),
          onTap: () => _openModelsPage(context, host),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final host = _host;

    if (host == null) {
      return SettingScaffold(
        title: l10n.img_tr_title,
        child: CustomScrollView(
          slivers: <Widget>[
            SliverSafeArea(
              sliver: MultiSliver(
                children: <Widget>[
                  const SliverSettingCategoryHero(
                    route: EHRoutes.imageTranslateSetting,
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.all(24),
                    sliver: SliverToBoxAdapter(
                      child: Text(
                        l10n.img_tr_service_unavailable,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          color: CupertinoColors.secondaryLabel.resolveFrom(
                            context,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return SettingScaffold(
      title: l10n.img_tr_title,
      child: ValueListenableBuilder<ImageTranslateSettings>(
        valueListenable: host.settings,
        builder: (context, settings, _) {
          return ValueListenableBuilder<ModelDownloadState>(
            valueListenable: host.modelState,
            builder: (context, modelState, _) {
              final defaultId = _sources.isNotEmpty
                  ? _sources.first.config.id
                  : (settings.sourceOrder.isNotEmpty
                        ? settings.sourceOrder.first
                        : 'system');
              final defaultName = _sources.isNotEmpty
                  ? (_sources.first.config.builtin
                        ? defaultSourceDisplayName(
                            context,
                            _sources.first.config.id,
                          )
                        : _sources.first.config.displayName)
                  : defaultSourceDisplayName(context, defaultId);
              final fontLabels = _fontLabels(l10n);

              return SlidableAutoCloseBehavior(
                child: CustomScrollView(
                  slivers: <Widget>[
                    SliverSafeArea(
                      sliver: MultiSliver(
                        children: <Widget>[
                          const SliverSettingCategoryHero(
                            route: EHRoutes.imageTranslateSetting,
                          ),
                          // 1. Master switch.
                          _section(
                            footer: l10n.img_tr_set_show_button_footer,
                            children: <Widget>[
                              _switchTile(
                                key: const ValueKey<String>(
                                  'img-tr-show-button-switch',
                                ),
                                title: l10n.img_tr_set_show_button,
                                value: settings.showButton,
                                onChanged: (v) => unawaited(
                                  _update((old) => old.copyWith(showButton: v)),
                                ),
                              ),
                            ],
                          ),

                          // 2. On-device recognition models (required offline
                          // pack, elevated right below master switch so status
                          // and one-tap download are immediately visible).
                          _buildModelsTopSection(
                            context,
                            host: host,
                            modelState: modelState,
                          ),

                          // 3. Target language & open-gallery behavior.
                          _section(
                            footer: l10n.img_tr_set_on_open_footer,
                            children: <Widget>[
                              SelectorCupertinoListTile<String>(
                                title: l10n.img_tr_set_target_lang,
                                actionMap: const <String, String>{
                                  'zh-Hans': '简体中文',
                                  'zh-Hant': '繁體中文',
                                  'en': 'English',
                                  'ko': '한국어',
                                },
                                initVal: settings.targetLang,
                                onValueChanged: (v) => unawaited(
                                  _update((old) => old.copyWith(targetLang: v)),
                                ),
                              ),
                              SelectorCupertinoListTile<OpenGalleryBehavior>(
                                title: l10n.img_tr_set_on_open,
                                actionMap: <OpenGalleryBehavior, String>{
                                  OpenGalleryBehavior.rememberPerGallery:
                                      l10n.img_tr_set_on_open_remember,
                                  OpenGalleryBehavior.alwaysOriginal:
                                      l10n.img_tr_set_on_open_original,
                                  OpenGalleryBehavior.autoWhenNotChinese:
                                      l10n.img_tr_set_on_open_auto,
                                },
                                initVal: settings.onOpen,
                                onValueChanged: (v) => unawaited(
                                  _update((old) => old.copyWith(onOpen: v)),
                                ),
                              ),
                            ],
                          ),

                          // 3. Sortable translation sources (drag-to-reorder + swipe-to-delete).
                          _buildSourcesSection(
                            context,
                            host: host,
                            settings: settings,
                          ),

                          // Source error & timeout policy.
                          _section(
                            footer: settings.requestTimeoutSeconds == 0
                                ? l10n.img_tr_set_timeout_unlimited_footer
                                : l10n.img_tr_set_timeout_footer,
                            children: <Widget>[
                              SelectorCupertinoListTile<SourceErrorPolicy>(
                                title: l10n.img_tr_set_on_error,
                                actionMap: <SourceErrorPolicy, String>{
                                  SourceErrorPolicy.askToSwitch:
                                      l10n.img_tr_set_on_error_ask,
                                  SourceErrorPolicy.autoNextFree:
                                      l10n.img_tr_set_on_error_free,
                                },
                                initVal: settings.onSourceError,
                                onValueChanged: (v) => unawaited(
                                  _update(
                                    (old) => old.copyWith(onSourceError: v),
                                  ),
                                ),
                              ),
                              SelectorCupertinoListTile<int>(
                                key: const ValueKey<String>(
                                  'img-tr-timeout-selector',
                                ),
                                title: l10n.img_tr_set_timeout,
                                actionMap: <int, String>{
                                  for (final sec
                                      in ImageTranslateSettings
                                          .requestTimeoutOptions)
                                    sec: sec == 0
                                        ? l10n.img_tr_set_timeout_unlimited
                                        : l10n.img_tr_set_timeout_seconds(sec),
                                  if (!ImageTranslateSettings
                                      .requestTimeoutOptions
                                      .contains(settings.requestTimeoutSeconds))
                                    settings.requestTimeoutSeconds: l10n
                                        .img_tr_set_timeout_seconds(
                                          settings.requestTimeoutSeconds,
                                        ),
                                },
                                initVal: settings.requestTimeoutSeconds,
                                onValueChanged: (v) => unawaited(
                                  _update(
                                    (old) =>
                                        old.copyWith(requestTimeoutSeconds: v),
                                  ),
                                ),
                              ),
                              if (settings.requestTimeoutSeconds > 0)
                                _switchTile(
                                  key: const ValueKey<String>(
                                    'img-tr-fallback-on-timeout-switch',
                                  ),
                                  title: l10n.img_tr_set_fallback_on_timeout,
                                  value: settings.fallbackOnTimeout,
                                  onChanged: (v) => unawaited(
                                    _update(
                                      (old) =>
                                          old.copyWith(fallbackOnTimeout: v),
                                    ),
                                  ),
                                ),
                            ],
                          ),

                          // 5. Typesetting + live preview.
                          _section(
                            header: l10n.img_tr_set_typeset_header,
                            children: <Widget>[
                              Padding(
                                padding: const EdgeInsets.all(12),
                                child: ImageTranslatePreviewCard(
                                  host: host,
                                  fontFamily: settings.fontFamily,
                                  sourceId: defaultId,
                                  sourceDisplayName: defaultName,
                                  fontLabel:
                                      fontLabels[settings.fontFamily] ??
                                      l10n.img_tr_set_font_system,
                                  fontSizePolicy: settings.fontSize,
                                  horizontalPolicy: settings.horizontal,
                                  targetLang: settings.targetLang,
                                ),
                              ),
                              SelectorCupertinoListTile<String>(
                                title: l10n.img_tr_set_font,
                                actionMap: fontLabels,
                                initVal: settings.fontFamily,
                                onValueChanged: (v) => unawaited(
                                  _update((old) => old.copyWith(fontFamily: v)),
                                ),
                              ),
                              SelectorCupertinoListTile<FontSizePolicy>(
                                title: l10n.img_tr_set_font_size,
                                actionMap: <FontSizePolicy, String>{
                                  FontSizePolicy.perBubble:
                                      l10n.img_tr_set_font_size_bubble,
                                  FontSizePolicy.unifyPage:
                                      l10n.img_tr_set_font_size_page,
                                },
                                initVal: settings.fontSize,
                                onValueChanged: (v) => unawaited(
                                  _update((old) => old.copyWith(fontSize: v)),
                                ),
                              ),
                              SelectorCupertinoListTile<FreeTextPolicy>(
                                key: const ValueKey<String>(
                                  'img-tr-free-text-row',
                                ),
                                title: l10n.img_tr_set_free_text,
                                actionMap: <FreeTextPolicy, String>{
                                  FreeTextPolicy.off:
                                      l10n.img_tr_set_free_text_off,
                                  FreeTextPolicy.dialogueOnly:
                                      l10n.img_tr_set_free_text_dialogue,
                                  FreeTextPolicy.all:
                                      l10n.img_tr_set_free_text_all,
                                },
                                initVal: settings.freeText,
                                onValueChanged: (v) => unawaited(
                                  _update((old) => old.copyWith(freeText: v)),
                                ),
                              ),
                              // v1 SFX policy locked to keepOriginal only.
                              EhCupertinoListTile(
                                key: const ValueKey<String>('img-tr-sfx-row'),
                                title: Text(l10n.img_tr_set_sfx),
                                additionalInfo: Text(l10n.img_tr_set_sfx_keep),
                              ),
                              SelectorCupertinoListTile<HorizontalTextPolicy>(
                                title: l10n.img_tr_set_horizontal,
                                actionMap: <HorizontalTextPolicy, String>{
                                  HorizontalTextPolicy.followSource:
                                      l10n.img_tr_set_horizontal_follow,
                                  HorizontalTextPolicy.alwaysHorizontal:
                                      l10n.img_tr_set_horizontal_h,
                                  HorizontalTextPolicy.alwaysVertical:
                                      l10n.img_tr_set_horizontal_v,
                                },
                                initVal: settings.horizontal,
                                onValueChanged: (v) => unawaited(
                                  _update((old) => old.copyWith(horizontal: v)),
                                ),
                              ),
                            ],
                          ),

                          // 5. Pre-translation.
                          _section(
                            header: l10n.img_tr_set_prefetch_header,
                            footer: l10n.img_tr_set_prefetch_footer,
                            children: <Widget>[
                              SelectorCupertinoListTile<PrefetchPolicy>(
                                title: l10n.img_tr_set_prefetch_ahead,
                                actionMap: <PrefetchPolicy, String>{
                                  PrefetchPolicy.auto:
                                      l10n.img_tr_set_prefetch_auto,
                                  PrefetchPolicy.p1: l10n
                                      .img_tr_set_prefetch_pages(1),
                                  PrefetchPolicy.p2: l10n
                                      .img_tr_set_prefetch_pages(2),
                                  PrefetchPolicy.p3: l10n
                                      .img_tr_set_prefetch_pages(3),
                                  PrefetchPolicy.p5: l10n
                                      .img_tr_set_prefetch_pages(5),
                                },
                                initVal: settings.prefetch,
                                onValueChanged: (v) => unawaited(
                                  _update((old) => old.copyWith(prefetch: v)),
                                ),
                              ),
                              _switchTile(
                                title: l10n.img_tr_set_wifi_only,
                                value: settings.wifiOnly,
                                onChanged: (v) => unawaited(
                                  _update((old) => old.copyWith(wifiOnly: v)),
                                ),
                              ),
                              _switchTile(
                                title: l10n.img_tr_set_low_power,
                                value: settings.pauseOnLowPower,
                                onChanged: (v) => unawaited(
                                  _update(
                                    (old) => old.copyWith(pauseOnLowPower: v),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          // 7. Recognition mode & Storage.
                          _section(
                            header: l10n.img_tr_set_recog_header,
                            footer:
                                settings.recognition == RecognitionMode.cloud
                                ? '${l10n.img_tr_set_recog_cloud_warning}\n${l10n.img_tr_set_privacy_footer}'
                                : l10n.img_tr_set_privacy_footer,
                            children: <Widget>[
                              SelectorCupertinoListTile<RecognitionMode>(
                                key: const ValueKey<String>(
                                  'img-tr-recognition-row',
                                ),
                                title: l10n.img_tr_set_recog_mode,
                                actionMap: <RecognitionMode, String>{
                                  RecognitionMode.onDevice:
                                      l10n.img_tr_set_recog_on_device,
                                  RecognitionMode.cloud:
                                      l10n.img_tr_set_recog_cloud,
                                },
                                initVal: settings.recognition,
                                onValueChanged: (v) => unawaited(
                                  _update(
                                    (old) => old.copyWith(recognition: v),
                                  ),
                                ),
                              ),
                              if (settings.recognition == RecognitionMode.cloud)
                                EhCupertinoListTile(
                                  key: const ValueKey<String>(
                                    'img-tr-cloud-upload-warning',
                                  ),
                                  leading: const Icon(
                                    CupertinoIcons
                                        .exclamationmark_triangle_fill,
                                    color: CupertinoColors.systemOrange,
                                    size: 20,
                                  ),
                                  title: Text(
                                    l10n.img_tr_set_recog_cloud_warning,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: CupertinoColors.systemOrange,
                                    ),
                                  ),
                                ),
                              EhCupertinoListTile(
                                key: const ValueKey<String>('img-tr-cache-row'),
                                title: Text(l10n.img_tr_set_cache),
                                additionalInfo: Text(
                                  l10n.img_tr_set_cache_summary(
                                    _cacheUsage.galleries,
                                    _formatBytes(_cacheUsage.bytes),
                                  ),
                                ),
                                trailing: const CupertinoListTileChevron(),
                                onTap: () =>
                                    _openCachePage(context, host, settings),
                              ),
                            ],
                          ),
                          const SliverToBoxAdapter(child: SizedBox(height: 24)),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _section({
    String? header,
    Widget? headerWidget,
    String? footer,
    required List<Widget> children,
  }) {
    if (_useAndroidSettingLayout) {
      return SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (headerWidget != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 16, 4),
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: CupertinoColors.secondaryLabel.resolveFrom(context),
                  ),
                  child: headerWidget,
                ),
              ),
            AndroidSettingGroup(
              header: headerWidget == null ? header : null,
              children: children,
            ),
            if (footer != null && footer.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
                child: Text(
                  footer,
                  style: TextStyle(
                    fontSize: 12,
                    color: CupertinoColors.secondaryLabel.resolveFrom(context),
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return SliverCupertinoListSection.listInsetGrouped(
      header: headerWidget ?? (header == null ? null : Text(header)),
      footer: footer == null || footer.isEmpty ? null : Text(footer),
      children: children,
    );
  }

  Widget _switchTile({
    Key? key,
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return EhCupertinoListTile(
      key: key,
      title: Text(title),
      trailing: CupertinoSwitch(value: value, onChanged: onChanged),
    );
  }

  Widget _buildSourcesSection(
    BuildContext context, {
    required ImageTranslateHost host,
    required ImageTranslateSettings settings,
  }) {
    final l10n = L10n.of(context);
    final isAndroid = _useAndroidSettingLayout;
    final hasTheme = Get.isRegistered<ThemeService>();
    final Color surfaceColor = hasTheme
        ? CupertinoDynamicColor.resolve(ehTheme.palette.surface, context)
        : CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context);
    final Color raisedColor = hasTheme
        ? CupertinoDynamicColor.resolve(ehTheme.palette.raised, context)
        : CupertinoColors.tertiarySystemGroupedBackground.resolveFrom(context);
    final Color headerFooterColor = hasTheme
        ? ehTheme.palette.text2.resolveFrom(context)
        : CupertinoColors.secondaryLabel.resolveFrom(context);
    final Color hairlineColor = EhPalette.separator.resolveFrom(context);
    final double hairlineHeight = 1.0 / MediaQuery.devicePixelRatioOf(context);
    final double sectionRadius = isAndroid ? 16.0 : kInsetGroupedSectionRadius;

    final headerRow = Row(
      children: <Widget>[
        Text(
          l10n.img_tr_set_sources_header,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isAndroid ? FontWeight.w600 : FontWeight.w400,
            color: headerFooterColor,
          ),
        ),
        const Spacer(),
        CupertinoButton(
          key: const ValueKey<String>('img-tr-edit-sources-btn'),
          padding: EdgeInsets.zero,
          minimumSize: const Size(44, 24),
          onPressed: () => setState(() => _editingSources = !_editingSources),
          child: Text(
            _editingSources ? l10n.done : l10n.edit,
            style: const TextStyle(fontSize: 13),
          ),
        ),
      ],
    );

    final addApiRow = EhCupertinoListTile(
      key: const ValueKey<String>('img-tr-add-api-row'),
      title: Text(
        l10n.img_tr_set_add_api,
        style: TextStyle(color: CupertinoTheme.of(context).primaryColor),
      ),
      trailing: const CupertinoListTileChevron(),
      onTap: () async {
        final added = await Navigator.of(context).push<bool>(
          CupertinoPageRoute<bool>(
            builder: (_) => AddTranslateApiPage(host: host),
          ),
        );
        if (added == true) {
          await _reloadAsyncData();
        }
      },
    );

    final BorderRadius allRadius = BorderRadius.all(
      Radius.circular(sectionRadius),
    );
    final BorderRadius topRadius = BorderRadius.only(
      topLeft: Radius.circular(sectionRadius),
      topRight: Radius.circular(sectionRadius),
    );
    final BorderRadius bottomRadius = BorderRadius.only(
      bottomLeft: Radius.circular(sectionRadius),
      bottomRight: Radius.circular(sectionRadius),
    );

    Widget clipCorners(BorderRadius radius, Widget child) {
      if (radius == BorderRadius.zero) {
        return child;
      }
      return isAndroid
          ? ClipRRect(borderRadius: radius, child: child)
          : ClipRSuperellipse(borderRadius: radius, child: child);
    }

    final showDeleteGutter =
        _editingSources && _sources.any((e) => !e.config.builtin);

    final Widget cardSliver = SliverPadding(
      padding: isAndroid
          ? const EdgeInsets.symmetric(horizontal: 16)
          : const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
      sliver: DecoratedSliver(
        decoration: isAndroid
            ? BoxDecoration(color: surfaceColor, borderRadius: allRadius)
            : ShapeDecoration(
                color: surfaceColor,
                shape: RoundedSuperellipseBorder(borderRadius: allRadius),
              ),
        sliver: MultiSliver(
          children: <Widget>[
            if (_sources.isNotEmpty)
              SliverReorderableList(
                key: const ValueKey<String>('img-tr-sources-reorderable'),
                itemCount: _sources.length,
                onReorderStart: (_) => unawaited(HapticFeedback.lightImpact()),
                onReorderItem: (oldIndex, newIndex) =>
                    unawaited(_reorderSource(oldIndex, newIndex)),
                proxyDecorator: (child, index, animation) {
                  final dragRadius = BorderRadius.circular(18);
                  return AnimatedBuilder(
                    animation: animation,
                    builder: (ctx, itemChild) {
                      final t = Curves.easeInOut.transform(animation.value);
                      final scale = 1.0 + 0.02 * t;
                      return Transform.scale(
                        scale: scale,
                        child: Material(
                          type: MaterialType.transparency,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: raisedColor,
                              borderRadius: dragRadius,
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: Color.fromRGBO(0, 0, 0, 0.18 * t),
                                  blurRadius: 16 * t + 4,
                                  offset: Offset(0, 6 * t),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: dragRadius,
                              child: CupertinoTheme(
                                data: CupertinoTheme.of(context),
                                child: itemChild ?? const SizedBox.shrink(),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                    child: child,
                  );
                },
                itemBuilder: (ctx, index) {
                  final entry = _sources[index];
                  final config = entry.config;
                  final row = ReorderableDelayedDragStartListener(
                    index: index,
                    child: _buildSourceRow(
                      ctx,
                      entry: entry,
                      index: index,
                      total: _sources.length,
                      host: host,
                      targetLang: settings.targetLang,
                      showDeleteGutter: showDeleteGutter,
                    ),
                  );
                  final Widget content = !config.builtin
                      ? Material(
                          type: MaterialType.transparency,
                          child: Slidable(
                            key: ValueKey<String>('slidable-${config.id}'),
                            endActionPane: ActionPane(
                              extentRatio: 0.24,
                              motion: const ScrollMotion(),
                              children: <Widget>[
                                SlidableAction(
                                  onPressed: (_) =>
                                      unawaited(_removeSource(config)),
                                  backgroundColor:
                                      CupertinoDynamicColor.resolve(
                                        CupertinoColors.systemRed,
                                        ctx,
                                      ),
                                  foregroundColor: CupertinoColors.white,
                                  icon: CupertinoIcons.delete,
                                  label: l10n.delete,
                                ),
                              ],
                            ),
                            child: row,
                          ),
                        )
                      : row;
                  return Column(
                    key: ValueKey<String>(config.id),
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (index > 0)
                        Container(
                          height: hairlineHeight,
                          margin: EdgeInsetsDirectional.only(
                            start: showDeleteGutter ? 56 : 16,
                          ),
                          color: hairlineColor,
                        ),
                      clipCorners(
                        index == 0 ? topRadius : BorderRadius.zero,
                        content,
                      ),
                    ],
                  );
                },
              ),
            SliverToBoxAdapter(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (_sources.isNotEmpty)
                    Container(
                      height: hairlineHeight,
                      margin: const EdgeInsetsDirectional.only(start: 16),
                      color: hairlineColor,
                    ),
                  clipCorners(
                    _sources.isEmpty ? allRadius : bottomRadius,
                    addApiRow,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return MultiSliver(
      children: <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: isAndroid
                ? const EdgeInsets.fromLTRB(20, 14, 16, 4)
                : const EdgeInsetsDirectional.fromSTEB(32, 20, 32, 8),
            child: headerRow,
          ),
        ),
        cardSliver,
        SliverToBoxAdapter(
          child: Padding(
            padding: isAndroid
                ? const EdgeInsets.fromLTRB(20, 6, 20, 4)
                : const EdgeInsetsDirectional.fromSTEB(32, 0, 32, 8),
            child: Text(
              l10n.img_tr_set_sources_footer,
              style: TextStyle(fontSize: 12.5, color: headerFooterColor),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDragHandle(
    BuildContext context, {
    required int index,
    required String id,
    required bool prominent,
  }) {
    final color = prominent
        ? CupertinoColors.secondaryLabel.resolveFrom(context)
        : CupertinoColors.tertiaryLabel.resolveFrom(context);
    return ReorderableDragStartListener(
      index: index,
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: SizedBox(
          key: ValueKey<String>('img-tr-drag-$id'),
          width: 28,
          height: 36,
          child: Center(
            child: Icon(
              CupertinoIcons.line_horizontal_3,
              size: 16,
              color: color,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompactStepCapsule(
    BuildContext context, {
    required String id,
    required int index,
    required int total,
  }) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          CupertinoButton(
            key: ValueKey<String>('img-tr-up-$id'),
            padding: EdgeInsets.zero,
            minimumSize: const Size(26, 26),
            onPressed: index == 0
                ? null
                : () => unawaited(_moveSource(index, -1)),
            child: const Icon(CupertinoIcons.chevron_up, size: 13.5),
          ),
          Container(
            width: 0.5,
            height: 14,
            color: CupertinoColors.separator.resolveFrom(context),
          ),
          CupertinoButton(
            key: ValueKey<String>('img-tr-down-$id'),
            padding: EdgeInsets.zero,
            minimumSize: const Size(26, 26),
            onPressed: index == total - 1
                ? null
                : () => unawaited(_moveSource(index, 1)),
            child: const Icon(CupertinoIcons.chevron_down, size: 13.5),
          ),
        ],
      ),
    );
  }

  Widget _buildSourceRow(
    BuildContext context, {
    required SourceMenuEntry entry,
    required int index,
    required int total,
    required ImageTranslateHost host,
    required String targetLang,
    required bool showDeleteGutter,
  }) {
    final l10n = L10n.of(context);
    final config = entry.config;
    final isSystem = config.kind == TranslateSourceKind.system;
    final isGoogle = config.kind == TranslateSourceKind.google;
    final isBili = config.kind == TranslateSourceKind.biliIndex;
    final subtitleParts = <String>[
      switch (config.cost) {
        TranslateCostTier.offline => l10n.img_tr_cost_offline,
        TranslateCostTier.free => l10n.img_tr_cost_free,
        TranslateCostTier.paid => l10n.img_tr_cost_paid,
      },
      if (isSystem && _systemPack != null)
        _packStatusLabel(l10n, _systemPack!.status),
      if (config.model != null && config.model!.isNotEmpty) config.model!,
    ];

    return EhCupertinoListTile(
      key: ValueKey<String>('img-tr-source-${config.id}'),
      leadingToTitle: 12,
      leading: showDeleteGutter
          ? (!config.builtin
                ? CupertinoButton(
                    key: ValueKey<String>('img-tr-delete-${config.id}'),
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(28, 28),
                    onPressed: () => unawaited(_removeSource(config)),
                    child: const Icon(
                      CupertinoIcons.minus_circle_fill,
                      color: CupertinoColors.systemRed,
                      size: 22,
                    ),
                  )
                : const SizedBox.shrink())
          : null,
      title: Row(
        children: <Widget>[
          Flexible(
            child: Text(
              config.builtin
                  ? defaultSourceDisplayName(context, config.id)
                  : config.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (index == 0) ...<Widget>[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: CupertinoTheme.of(context).primaryColor
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                l10n.img_tr_set_default_badge,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: CupertinoTheme.of(context).primaryColor,
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: Text(subtitleParts.join(' · ')),
      trailing: AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        child: _editingSources
            ? Row(
                key: ValueKey<String>('editing-${config.id}'),
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _buildCompactStepCapsule(
                    context,
                    id: config.id,
                    index: index,
                    total: total,
                  ),
                  const SizedBox(width: 6),
                  _buildDragHandle(
                    context,
                    index: index,
                    id: config.id,
                    prominent: true,
                  ),
                ],
              )
            : Row(
                key: ValueKey<String>('normal-${config.id}'),
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (isSystem || isGoogle || isBili || !config.builtin)
                    const CupertinoListTileChevron(),
                  const SizedBox(width: 6),
                  _buildDragHandle(
                    context,
                    index: index,
                    id: config.id,
                    prominent: false,
                  ),
                ],
              ),
      ),
      onTap: _editingSources
          ? null
          : isSystem
          ? () async {
              await Navigator.of(context).push<void>(
                CupertinoPageRoute<void>(
                  builder: (_) => _SystemLanguagePackPage(
                    host: host,
                    from: 'ja',
                    to: targetLang,
                  ),
                ),
              );
              await _reloadAsyncData();
            }
          : isGoogle
          ? () async {
              await Navigator.of(context).push<void>(
                CupertinoPageRoute<void>(
                  builder: (_) =>
                      _GoogleSourceTestPage(host: host, to: targetLang),
                ),
              );
            }
          : isBili
          ? () async {
              await Navigator.of(context).push<void>(
                CupertinoPageRoute<void>(
                  builder: (_) =>
                      _BiliIndexSourcePage(host: host, to: targetLang),
                ),
              );
              await _reloadAsyncData();
            }
          : !config.builtin
          ? () async {
              final changed = await Navigator.of(context).push<bool>(
                CupertinoPageRoute<bool>(
                  builder: (_) =>
                      AddTranslateApiPage(host: host, initialConfig: config),
                ),
              );
              if (changed == true) {
                await _reloadAsyncData();
              }
            }
          : null,
    );
  }

  Map<String, String> _fontLabels(L10n l10n) => <String, String>{
    'system': l10n.img_tr_set_font_system,
    'song': l10n.img_tr_set_font_song,
    'kai': l10n.img_tr_set_font_kai,
  };

  String _packStatusLabel(L10n l10n, TranslateAvailabilityStatus status) =>
      switch (status) {
        TranslateAvailabilityStatus.ready => l10n.img_tr_pack_ready,
        TranslateAvailabilityStatus.needsLanguagePack =>
          l10n.img_tr_pack_missing,
        TranslateAvailabilityStatus.downloading => l10n.img_tr_pack_downloading,
        TranslateAvailabilityStatus.unsupported ||
        TranslateAvailabilityStatus.unavailable => l10n.img_tr_pack_unsupported,
        TranslateAvailabilityStatus.needsKey => l10n.img_tr_api_key,
      };

  String _formatBytes(int bytes) {
    if (bytes <= 0) {
      return '0 MB';
    }
    final mb = bytes / (1024 * 1024);
    if (mb < 1) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${mb.toStringAsFixed(1)} MB';
  }

  Future<void> _openModelsPage(
    BuildContext context,
    ImageTranslateHost host,
  ) async {
    await Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(
        builder: (_) => _TranslateModelsPage(host: host),
      ),
    );
  }

  Future<void> _openCachePage(
    BuildContext context,
    ImageTranslateHost host,
    ImageTranslateSettings settings,
  ) async {
    await Navigator.of(context).push<void>(
      CupertinoPageRoute<void>(builder: (_) => _TranslateCachePage(host: host)),
    );
    await _reloadAsyncData();
  }
}

class _SystemLanguagePackPage extends StatefulWidget {
  const _SystemLanguagePackPage({
    required this.host,
    required this.from,
    required this.to,
  });

  final ImageTranslateHost host;
  final String from;
  final String to;

  @override
  State<_SystemLanguagePackPage> createState() =>
      _SystemLanguagePackPageState();
}

class _SystemLanguagePackPageState extends State<_SystemLanguagePackPage> {
  TranslateAvailability? _availability;
  bool _requesting = false;
  bool _testing = false;
  SourceTestResult? _testResult;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final avail = await widget.host.languagePack(widget.from, widget.to);
    if (mounted) {
      setState(() => _availability = avail);
    }
  }

  Future<void> _download() async {
    setState(() => _requesting = true);
    try {
      await widget.host.requestLanguagePack(widget.from, widget.to);
      await _refresh();
    } finally {
      if (mounted) {
        setState(() => _requesting = false);
      }
    }
  }

  Future<void> _runTest() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    try {
      final res = await widget.host.testSource(
        TranslateSourceDraft(
          kind: TranslateSourceKind.system,
          displayName: 'System',
          endpoint: Uri.parse('system://local'),
        ),
      );
      if (mounted) {
        setState(() => _testResult = res);
      }
    } finally {
      if (mounted) {
        setState(() => _testing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final status = _availability?.status;
    final ready = status == TranslateAvailabilityStatus.ready;
    final unsupported =
        status == TranslateAvailabilityStatus.unsupported ||
        status == TranslateAvailabilityStatus.unavailable;

    return SettingScaffold(
      title: defaultSourceDisplayName(context, 'system'),
      child: CustomScrollView(
        slivers: <Widget>[
          SliverSafeArea(
            sliver: MultiSliver(
              children: <Widget>[
                SliverCupertinoListSection.listInsetGrouped(
                  children: <Widget>[
                    EhCupertinoListTile(
                      title: Text('${widget.from} → ${widget.to}'),
                      additionalInfo: Text(
                        ready
                            ? l10n.img_tr_pack_ready
                            : unsupported
                            ? l10n.img_tr_pack_unsupported
                            : l10n.img_tr_pack_missing,
                      ),
                    ),
                    if (!ready && !unsupported)
                      EhCupertinoListTile(
                        key: const ValueKey<String>('img-tr-download-pack-btn'),
                        title: Text(
                          _requesting
                              ? l10n.img_tr_pack_downloading
                              : l10n.img_tr_notice_download,
                          style: TextStyle(
                            color: CupertinoTheme.of(context).primaryColor,
                          ),
                        ),
                        trailing: _requesting
                            ? const CupertinoActivityIndicator()
                            : null,
                        onTap: _requesting
                            ? null
                            : () => unawaited(_download()),
                      ),
                  ],
                ),
                _buildTestTranslateSection(
                  context,
                  from: widget.from,
                  to: widget.to,
                  testing: _testing,
                  result: _testResult,
                  onRun: _runTest,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GoogleSourceTestPage extends StatefulWidget {
  const _GoogleSourceTestPage({required this.host, required this.to});

  final ImageTranslateHost host;
  final String to;

  @override
  State<_GoogleSourceTestPage> createState() => _GoogleSourceTestPageState();
}

class _GoogleSourceTestPageState extends State<_GoogleSourceTestPage> {
  bool _testing = false;
  SourceTestResult? _testResult;

  Future<void> _runTest() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    try {
      final res = await widget.host.testSource(
        TranslateSourceDraft(
          kind: TranslateSourceKind.google,
          displayName: 'Google',
          endpoint: Uri.parse('https://translate.googleapis.com'),
        ),
      );
      if (mounted) {
        setState(() => _testResult = res);
      }
    } finally {
      if (mounted) {
        setState(() => _testing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SettingScaffold(
      title: defaultSourceDisplayName(context, 'google'),
      child: CustomScrollView(
        slivers: <Widget>[
          SliverSafeArea(
            sliver: MultiSliver(
              children: <Widget>[
                _buildTestTranslateSection(
                  context,
                  from: 'ja',
                  to: widget.to,
                  testing: _testing,
                  result: _testResult,
                  onRun: _runTest,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BiliIndexSourcePage extends StatefulWidget {
  const _BiliIndexSourcePage({required this.host, required this.to});

  final ImageTranslateHost host;
  final String to;

  @override
  State<_BiliIndexSourcePage> createState() => _BiliIndexSourcePageState();
}

class _BiliIndexSourcePageState extends State<_BiliIndexSourcePage> {
  late String _selectedModel;
  bool _testing = false;
  SourceTestResult? _testResult;
  String? _saveError;
  int _testSeq = 0;
  int _saveSeq = 0;
  int _selectorResetSeq = 0;
  Future<void>? _pendingSave;

  @override
  void initState() {
    super.initState();
    _selectedModel = ImageTranslateSettings.normalizeBiliModel(
      widget.host.settings.value.biliModel,
    );
    widget.host.settings.addListener(_onHostSettingsChanged);
  }

  @override
  void didUpdateWidget(_BiliIndexSourcePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.host, widget.host)) {
      oldWidget.host.settings.removeListener(_onHostSettingsChanged);
      widget.host.settings.addListener(_onHostSettingsChanged);
      if (_pendingSave == null) {
        _selectedModel = ImageTranslateSettings.normalizeBiliModel(
          widget.host.settings.value.biliModel,
        );
      }
    }
  }

  @override
  void dispose() {
    widget.host.settings.removeListener(_onHostSettingsChanged);
    super.dispose();
  }

  void _onHostSettingsChanged() {
    if (!mounted || _pendingSave != null) {
      return;
    }
    final next = ImageTranslateSettings.normalizeBiliModel(
      widget.host.settings.value.biliModel,
    );
    if (next != _selectedModel) {
      setState(() {
        _selectedModel = next;
        _selectorResetSeq++;
        _testSeq++;
        _testing = false;
        _testResult = null;
      });
    }
  }

  Future<void> _onModelChanged(String value) async {
    final normalized = ImageTranslateSettings.normalizeBiliModel(value);
    if (normalized == _selectedModel && _saveError == null) {
      return;
    }
    final saveSeq = ++_saveSeq;
    _testSeq++;
    setState(() {
      _selectedModel = normalized;
      _testing = false;
      _testResult = null;
      _saveError = null;
    });

    final previousSave = _pendingSave;
    final saveFuture = () async {
      if (previousSave != null) {
        try {
          await previousSave;
        } catch (_) {}
      }
      await widget.host.updateSettings(
        (old) => old.copyWith(biliModel: normalized),
      );
    }();
    _pendingSave = saveFuture;

    try {
      await saveFuture;
    } catch (error) {
      if (mounted && saveSeq == _saveSeq) {
        setState(() {
          _selectedModel = ImageTranslateSettings.normalizeBiliModel(
            widget.host.settings.value.biliModel,
          );
          _selectorResetSeq++;
          _saveError = error.toString();
        });
      }
    } finally {
      if (identical(_pendingSave, saveFuture)) {
        _pendingSave = null;
      }
    }
  }

  Future<void> _runTest() async {
    if (_testing) {
      return;
    }
    final seq = ++_testSeq;
    setState(() {
      _testing = true;
      _testResult = null;
    });

    final pending = _pendingSave;
    if (pending != null) {
      try {
        await pending;
      } catch (_) {}
      if (!mounted || seq != _testSeq) {
        return;
      }
    }

    final testedModel = _selectedModel;
    try {
      final res = await widget.host.testSource(
        TranslateSourceDraft(
          kind: TranslateSourceKind.biliIndex,
          displayName: 'Bilibili Index',
          endpoint: Uri.parse(BiliIndexProvider.defaultBaseUrl),
          model: testedModel,
        ),
      );
      if (mounted && seq == _testSeq && testedModel == _selectedModel) {
        setState(() {
          _testResult = res;
          _testing = false;
        });
      }
    } catch (error) {
      if (mounted && seq == _testSeq && testedModel == _selectedModel) {
        setState(() {
          _testResult = SourceTestResult(
            ok: false,
            failure: error is TranslateFailure
                ? error
                : SourceUnavailable(error.toString()),
          );
          _testing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return SettingScaffold(
      title: defaultSourceDisplayName(context, BiliIndexProvider.sourceId),
      child: CustomScrollView(
        slivers: <Widget>[
          SliverSafeArea(
            sliver: MultiSliver(
              children: <Widget>[
                SliverCupertinoListSection.listInsetGrouped(
                  footer: _saveError != null
                      ? Text(
                          _saveError!,
                          style: const TextStyle(
                            color: CupertinoColors.systemRed,
                          ),
                        )
                      : Text(l10n.img_tr_bili_footer),
                  children: <Widget>[
                    KeyedSubtree(
                      key: ValueKey<int>(_selectorResetSeq),
                      child: SelectorCupertinoListTile<String>(
                        key: const ValueKey<String>(
                          'img-tr-bili-model-selector',
                        ),
                        title: l10n.img_tr_bili_model,
                        actionMap: <String, String>{
                          BiliIndexProvider.defaultModel:
                              l10n.img_tr_bili_model_9b,
                          BiliIndexProvider.largeModel:
                              l10n.img_tr_bili_model_35b,
                        },
                        simpleActionMap: const <String, String>{
                          BiliIndexProvider.defaultModel: '9B',
                          BiliIndexProvider.largeModel: '35B-A3B',
                        },
                        initVal: _selectedModel,
                        onValueChanged: (value) =>
                            unawaited(_onModelChanged(value)),
                      ),
                    ),
                  ],
                ),
                _buildTestTranslateSection(
                  context,
                  from: 'ja',
                  to: widget.to,
                  testing: _testing,
                  result: _testResult,
                  onRun: _runTest,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Widget _buildTestTranslateSection(
  BuildContext context, {
  required String from,
  required String to,
  required bool testing,
  required SourceTestResult? result,
  required Future<void> Function() onRun,
}) {
  final l10n = L10n.of(context);
  final resultText = result == null
      ? null
      : result.ok
      ? l10n.img_tr_set_test_translate_ok(result.translated ?? '')
      : l10n.img_tr_set_test_translate_fail(
          result.failure != null
              ? describeTranslateFailure(result.failure!)
              : l10n.img_tr_api_test_fail,
        );
  final latencyStr = result?.latency != null
      ? ' (${result!.latency!.inMilliseconds} ms)'
      : '';

  return SliverCupertinoListSection.listInsetGrouped(
    header: Text(l10n.img_tr_set_test_translate),
    footer: Text('今日はいい天気ですね ($from → $to)'),
    children: <Widget>[
      EhCupertinoListTile(
        key: const ValueKey<String>('img-tr-run-test-translate-btn'),
        title: Text(
          testing ? l10n.img_tr_api_testing : l10n.img_tr_set_test_translate,
          style: TextStyle(color: CupertinoTheme.of(context).primaryColor),
        ),
        trailing: testing ? const CupertinoActivityIndicator() : null,
        onTap: testing ? null : () => unawaited(onRun()),
      ),
      if (resultText != null)
        EhCupertinoListTile(
          key: const ValueKey<String>('img-tr-test-translate-result'),
          title: Text(
            '$resultText$latencyStr',
            style: TextStyle(
              fontSize: 13.5,
              color: result!.ok
                  ? CupertinoColors.systemGreen
                  : CupertinoColors.systemRed,
            ),
          ),
        ),
    ],
  );
}

class _TranslateModelsPage extends StatelessWidget {
  const _TranslateModelsPage({required this.host});

  final ImageTranslateHost host;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return SettingScaffold(
      title: l10n.img_tr_set_models,
      child: ValueListenableBuilder<ModelDownloadState>(
        valueListenable: host.modelState,
        builder: (context, state, _) {
          final isBusy =
              state.phase == ModelPhase.downloading ||
              state.phase == ModelPhase.verifying;
          return CustomScrollView(
            slivers: <Widget>[
              SliverSafeArea(
                sliver: MultiSliver(
                  children: <Widget>[
                    SliverCupertinoListSection.listInsetGrouped(
                      footer: Text(l10n.img_tr_set_models_desc),
                      children: <Widget>[
                        EhCupertinoListTile(
                          title: Text(l10n.img_tr_set_models),
                          additionalInfo: Text(
                            state.phase == ModelPhase.ready
                                ? l10n.img_tr_set_models_ready
                                : isBusy
                                ? l10n.img_tr_phase_model
                                : state.phase == ModelPhase.failed
                                ? l10n.img_tr_set_models_failed_badge
                                : l10n.img_tr_set_models_not_downloaded,
                          ),
                        ),
                        if (state.phase != ModelPhase.ready)
                          EhCupertinoListTile(
                            key: const ValueKey<String>(
                              'img-tr-download-models-btn',
                            ),
                            title: Text(
                              state.phase == ModelPhase.failed
                                  ? l10n.img_tr_notice_retry
                                  : l10n.img_tr_notice_download,
                              style: TextStyle(
                                color: CupertinoTheme.of(context).primaryColor,
                              ),
                            ),
                            trailing: isBusy
                                ? const CupertinoActivityIndicator()
                                : null,
                            onTap: isBusy
                                ? null
                                : () => unawaited(
                                    host.downloadModels().catchError((
                                      Object error,
                                      StackTrace stack,
                                    ) {
                                      if (error is TranslateCancelled) {
                                        return;
                                      }
                                      logger.w(
                                        'Model download failed: $error',
                                        stackTrace: stack,
                                      );
                                    }),
                                  ),
                          )
                        else
                          EhCupertinoListTile(
                            key: const ValueKey<String>(
                              'img-tr-delete-models-btn',
                            ),
                            title: Text(
                              l10n.img_tr_set_models_delete,
                              style: const TextStyle(
                                color: CupertinoColors.systemRed,
                              ),
                            ),
                            onTap: () => unawaited(host.deleteModels()),
                          ),
                      ],
                    ),
                    SliverCupertinoListSection.listInsetGrouped(
                      header: Text(l10n.img_tr_set_models_details),
                      children: <Widget>[
                        for (final spec in ModelAssetsManager.platformSpecs)
                          EhCupertinoListTile(
                            title: Text(
                              spec.displayName,
                              style: const TextStyle(fontSize: 13.5),
                            ),
                            subtitle: Text(spec.license),
                            additionalInfo: Text(
                              spec.expectedBytes >= 1024 * 1024
                                  ? '${(spec.expectedBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
                                  : '${(spec.expectedBytes / 1024).toStringAsFixed(0)} KB',
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TranslateCachePage extends StatefulWidget {
  const _TranslateCachePage({required this.host});

  final ImageTranslateHost host;

  @override
  State<_TranslateCachePage> createState() => _TranslateCachePageState();
}

class _TranslateCachePageState extends State<_TranslateCachePage> {
  CacheUsage _usage = const CacheUsage(0, 0);

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final usage = await widget.host.cacheUsage();
    if (mounted) {
      setState(() => _usage = usage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return SettingScaffold(
      title: l10n.img_tr_set_cache,
      child: ValueListenableBuilder<ImageTranslateSettings>(
        valueListenable: widget.host.settings,
        builder: (context, settings, _) {
          final sizeStr = _usage.bytes <= 0
              ? '0 MB'
              : '${(_usage.bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
          return CustomScrollView(
            slivers: <Widget>[
              SliverSafeArea(
                sliver: MultiSliver(
                  children: <Widget>[
                    SliverCupertinoListSection.listInsetGrouped(
                      children: <Widget>[
                        EhCupertinoListTile(
                          title: Text(l10n.img_tr_set_cache),
                          additionalInfo: Text(
                            l10n.img_tr_set_cache_summary(
                              _usage.galleries,
                              sizeStr,
                            ),
                          ),
                        ),
                        SelectorCupertinoListTile<CacheRetention>(
                          title: l10n.img_tr_set_cache_retention,
                          actionMap: <CacheRetention, String>{
                            CacheRetention.d7: l10n.img_tr_set_cache_7d,
                            CacheRetention.d30: l10n.img_tr_set_cache_30d,
                            CacheRetention.forever:
                                l10n.img_tr_set_cache_forever,
                          },
                          initVal: settings.retention,
                          onValueChanged: (v) => unawaited(
                            widget.host.updateSettings(
                              (old) => old.copyWith(retention: v),
                            ),
                          ),
                        ),
                      ],
                    ),
                    SliverCupertinoListSection.listInsetGrouped(
                      children: <Widget>[
                        EhCupertinoListTile(
                          key: const ValueKey<String>('img-tr-clear-cache-btn'),
                          title: Text(
                            l10n.img_tr_set_cache_clear,
                            style: const TextStyle(
                              color: CupertinoColors.systemRed,
                            ),
                          ),
                          onTap: () async {
                            await widget.host.clearCache();
                            await _refresh();
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
