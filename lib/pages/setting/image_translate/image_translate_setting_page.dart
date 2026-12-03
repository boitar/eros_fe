import 'dart:async';

import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/component/setting/android_setting_group.dart';
import 'package:eros_fe/component/setting/setting_scaffold.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/setting/setting_items/selector_Item.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:eros_fe/widget/cupertino/list_tile.dart';
import 'package:eros_fe/widget/cupertino/sliver_list_section.dart';
import 'package:flutter/cupertino.dart';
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
  TranslateAvailability? _systemPack;
  CacheUsage _cacheUsage = const CacheUsage(0, 0);

  @override
  void initState() {
    super.initState();
    _host?.settings.addListener(_onHostSettingsChanged);
    unawaited(_reloadAsyncData());
  }

  @override
  void didUpdateWidget(ImageTranslateSettingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hostOverride != widget.hostOverride) {
      oldWidget.hostOverride?.settings.removeListener(_onHostSettingsChanged);
      _host?.settings.addListener(_onHostSettingsChanged);
      unawaited(_reloadAsyncData());
    }
  }

  @override
  void dispose() {
    _host?.settings.removeListener(_onHostSettingsChanged);
    super.dispose();
  }

  void _onHostSettingsChanged() {
    unawaited(_reloadAsyncData());
  }

  Future<void> _reloadAsyncData() async {
    final host = _host;
    if (host == null) {
      return;
    }
    final targetLang = host.settings.value.targetLang;
    final results = await Future.wait<Object?>(<Future<Object?>>[
      host.listSources(),
      host.languagePack('ja', targetLang),
      host.cacheUsage(),
    ]);
    if (!mounted) {
      return;
    }
    setState(() {
      _sources = results[0] as List<SourceMenuEntry>;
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

  Future<void> _moveSource(int index, int delta) async {
    final host = _host;
    if (host == null) {
      return;
    }
    final nextIndex = index + delta;
    if (nextIndex < 0 || nextIndex >= _sources.length) {
      return;
    }
    final ids = _sources.map((e) => e.config.id).toList();
    final item = ids.removeAt(index);
    ids.insert(nextIndex, item);
    await host.reorderSources(ids);
    await _reloadAsyncData();
  }

  Future<void> _removeSource(TranslateSourceConfig config) async {
    final host = _host;
    if (host == null || config.builtin) {
      return;
    }
    await host.removeCustomSource(config.id);
    await _reloadAsyncData();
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

              return CustomScrollView(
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

                        // 2. Target language & open-gallery behavior.
                        _section(
                          footer: l10n.img_tr_set_on_open_footer,
                          children: <Widget>[
                            SelectorCupertinoListTile<String>(
                              title: l10n.img_tr_set_target_lang,
                              actionMap: const <String, String>{
                                'zh-Hans': '简体中文',
                                'zh-Hant': '繁體中文',
                                'en': 'English',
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

                        // 3. Sortable translation sources.
                        _section(
                          headerWidget: Row(
                            children: <Widget>[
                              Text(l10n.img_tr_set_sources_header),
                              const Spacer(),
                              CupertinoButton(
                                key: const ValueKey<String>(
                                  'img-tr-edit-sources-btn',
                                ),
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(44, 24),
                                onPressed: () => setState(
                                  () => _editingSources = !_editingSources,
                                ),
                                child: Text(
                                  _editingSources ? l10n.done : l10n.edit,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                          footer: l10n.img_tr_set_sources_footer,
                          children: <Widget>[
                            for (var i = 0; i < _sources.length; i++)
                              _buildSourceRow(
                                context,
                                entry: _sources[i],
                                index: i,
                                total: _sources.length,
                                host: host,
                                targetLang: settings.targetLang,
                              ),
                            EhCupertinoListTile(
                              key: const ValueKey<String>('img-tr-add-api-row'),
                              title: Text(
                                l10n.img_tr_set_add_api,
                                style: TextStyle(
                                  color: CupertinoTheme.of(context)
                                      .primaryColor,
                                ),
                              ),
                              trailing: const CupertinoListTileChevron(),
                              onTap: () async {
                                final added = await Navigator.of(context)
                                    .push<bool>(
                                      CupertinoPageRoute<bool>(
                                        builder: (_) =>
                                            AddTranslateApiPage(host: host),
                                      ),
                                    );
                                if (added == true) {
                                  await _reloadAsyncData();
                                }
                              },
                            ),
                          ],
                        ),

                        // Source error policy.
                        _section(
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
                          ],
                        ),

                        // 4. Typesetting + live preview.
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

                        // 6. Recognition & Storage.
                        _section(
                          header: l10n.img_tr_set_recog_header,
                          footer: settings.recognition == RecognitionMode.cloud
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
                                _update((old) => old.copyWith(recognition: v)),
                              ),
                            ),
                            if (settings.recognition == RecognitionMode.cloud)
                              EhCupertinoListTile(
                                key: const ValueKey<String>(
                                  'img-tr-cloud-upload-warning',
                                ),
                                leading: const Icon(
                                  CupertinoIcons.exclamationmark_triangle_fill,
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
                              key: const ValueKey<String>('img-tr-models-row'),
                              title: Text(l10n.img_tr_set_models),
                              additionalInfo: Text(
                                _modelStatusLabel(l10n, modelState),
                              ),
                              trailing: const CupertinoListTileChevron(),
                              onTap: () => _openModelsPage(context, host),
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

  Widget _buildSourceRow(
    BuildContext context, {
    required SourceMenuEntry entry,
    required int index,
    required int total,
    required ImageTranslateHost host,
    required String targetLang,
  }) {
    final l10n = L10n.of(context);
    final config = entry.config;
    final isSystem = config.kind == TranslateSourceKind.system;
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
      leading: _editingSources && !config.builtin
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
      trailing: _editingSources
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                CupertinoButton(
                  key: ValueKey<String>('img-tr-up-${config.id}'),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: const Size(32, 32),
                  onPressed: index == 0
                      ? null
                      : () => unawaited(_moveSource(index, -1)),
                  child: const Icon(CupertinoIcons.chevron_up, size: 18),
                ),
                CupertinoButton(
                  key: ValueKey<String>('img-tr-down-${config.id}'),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: const Size(32, 32),
                  onPressed: index == total - 1
                      ? null
                      : () => unawaited(_moveSource(index, 1)),
                  child: const Icon(CupertinoIcons.chevron_down, size: 18),
                ),
              ],
            )
          : isSystem
          ? const CupertinoListTileChevron()
          : null,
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

  String _modelStatusLabel(L10n l10n, ModelDownloadState state) {
    return switch (state.phase) {
      ModelPhase.ready => l10n.img_tr_set_models_ready,
      ModelPhase.notDownloaded => l10n.img_tr_set_models_not_downloaded,
      ModelPhase.downloading || ModelPhase.verifying =>
        state.total > 0
            ? '${((state.received / state.total) * 100).round()}%'
            : l10n.img_tr_phase_model,
      ModelPhase.failed => l10n.img_tr_phase_failed,
    };
  }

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
              ],
            ),
          ),
        ],
      ),
    );
  }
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
                      children: <Widget>[
                        EhCupertinoListTile(
                          title: Text(l10n.img_tr_set_models),
                          additionalInfo: Text(
                            state.phase == ModelPhase.ready
                                ? l10n.img_tr_set_models_ready
                                : isBusy
                                ? l10n.img_tr_phase_model
                                : l10n.img_tr_set_models_not_downloaded,
                          ),
                        ),
                        if (state.phase != ModelPhase.ready)
                          EhCupertinoListTile(
                            key: const ValueKey<String>(
                              'img-tr-download-models-btn',
                            ),
                            title: Text(
                              l10n.img_tr_notice_download,
                              style: TextStyle(
                                color: CupertinoTheme.of(context).primaryColor,
                              ),
                            ),
                            trailing: isBusy
                                ? const CupertinoActivityIndicator()
                                : null,
                            onTap: isBusy
                                ? null
                                : () => unawaited(host.downloadModels()),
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
