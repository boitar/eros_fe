import 'dart:async';
import 'dart:math' as math;

import 'package:eros_fe/component/setting/setting_menu.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/image_view/controller/view_controller.dart';
import 'package:eros_fe/pages/setting/image_translate/image_translate_setting_page.dart';
import 'package:eros_fe/route/routes.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Colors;
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'reader_translate_bridge.dart';

/// Where the floating translate menu pops relative to the button.
enum TranslateMenuDirection { topLeft, top }

/// Resolves a localized display name for built-in sources while preserving
/// user-defined names for custom sources.
String resolveTranslateSourceDisplayName(
  BuildContext context,
  TranslateSourceConfig config,
) => config.builtin
    ? defaultSourceDisplayName(context, config.id)
    : config.displayName;

/// Formats the source cost/tier summary for menus and settings.
String formatTranslateSourceTier(BuildContext context, SourceMenuEntry entry) {
  final l10n = L10n.of(context);
  final config = entry.config;
  final tier = switch (config.cost) {
    TranslateCostTier.offline => l10n.img_tr_cost_offline,
    TranslateCostTier.free => l10n.img_tr_cost_free,
    TranslateCostTier.paid => l10n.img_tr_cost_paid,
  };
  final est =
      entry.estimateCnyPerPage ??
      (config.priceCnyPer1kTokens != null
          ? config.priceCnyPer1kTokens! * 0.4
          : null);
  final parts = <String>[
    tier,
    if (config.model != null && config.model!.isNotEmpty) config.model!,
    if (est != null && config.cost == TranslateCostTier.paid)
      l10n.img_tr_api_estimate_per_page(est.toStringAsFixed(3)),
  ];
  return parts.join(' · ');
}

/// Formats a source's status on the currently visible page.
String formatSourcePageStatus(
  BuildContext context, {
  required SourceMenuEntry entry,
  required ReaderTranslateSnapshot snapshot,
}) {
  final l10n = L10n.of(context);
  final isActive = entry.config.id == snapshot.activeSourceId;
  if (!snapshot.enabled) {
    if (!isActive) {
      return '';
    }
    if (entry.pageStatus == SourcePageStatus.cached) {
      return '${l10n.img_tr_status_current_default} · ${l10n.img_tr_status_cached}';
    }
    return l10n.img_tr_status_current_default;
  }
  return switch (entry.pageStatus) {
    SourcePageStatus.showing => l10n.img_tr_status_showing,
    SourcePageStatus.cached => l10n.img_tr_status_cached,
    SourcePageStatus.failed => l10n.img_tr_status_failed_retry,
    SourcePageStatus.notYet =>
      isActive && snapshot.busy
          ? l10n.img_tr_status_translating_page
          : l10n.img_tr_status_not_yet,
  };
}

String? _formatEnableActionSubtitle(
  BuildContext context,
  ReaderTranslateSnapshot snap,
) {
  if (snap.enabled || snap.sources.isEmpty) {
    return null;
  }
  final activeEntry =
      snap.sources
          .where((entry) => entry.config.id == snap.activeSourceId)
          .firstOrNull ??
      snap.sources.first;
  final name = resolveTranslateSourceDisplayName(context, activeEntry.config);
  final tier = formatTranslateSourceTier(context, activeEntry);
  return L10n.of(context).img_tr_menu_default_source_subtitle(name, tier);
}

/// Navigates from the reader to the Image Translation settings page while
/// suspending volume-key navigation hooks.
Future<void> openImageTranslateSettings() async {
  final ViewExtController? reader = Get.isRegistered<ViewExtController>()
      ? Get.find<ViewExtController>()
      : null;
  reader?.cancelVolumeKeydownListen();
  await Get.toNamed(EHRoutes.imageTranslateSetting);
  reader?.addVolumeKeydownListen();
}

/// Presents the iOS native UIMenu via [NativeSettingMenu.show] (`eros/menu`).
/// Returns `true` if UIKit showed the menu, `false` when the caller should
/// fall back to Flutter's `CupertinoMenuAnchor`.
Future<bool> showNativeReaderTranslateMenu({
  required BuildContext context,
  required Rect anchorRect,
  required ReaderTranslateBridge bridge,
}) async {
  final l10n = L10n.of(context);
  final snap = bridge.snapshot;
  final currentSer = snap.currentSers.isNotEmpty ? snap.currentSers.first : 1;

  final items = <Map<String, Object?>>[];
  final actions = <Future<void> Function()>[];

  final enableSubtitle = _formatEnableActionSubtitle(context, snap);
  items.add(<String, Object?>{
    'title': snap.enabled
        ? l10n.img_tr_menu_disable_gallery
        : l10n.img_tr_menu_enable_gallery,
    if (enableSubtitle != null) 'subtitle': enableSubtitle,
    'symbol': snap.enabled ? 'xmark.circle' : 'translate',
  });
  actions.add(() => bridge.controller.toggle());

  for (final entry in snap.sources) {
    final status = formatSourcePageStatus(
      context,
      entry: entry,
      snapshot: snap,
    );
    final tier = formatTranslateSourceTier(context, entry);
    final subtitle = status.isEmpty ? tier : '$tier · $status';
    items.add(<String, Object?>{
      'title': resolveTranslateSourceDisplayName(context, entry.config),
      'subtitle': subtitle,
      'checked': entry.config.id == snap.activeSourceId,
    });
    actions.add(() => _selectSource(bridge, entry.config.id));
  }

  items.add(<String, Object?>{
    'title': l10n.img_tr_action_retranslate_page,
    'symbol': 'arrow.clockwise',
  });
  actions.add(() => bridge.controller.retranslatePage(currentSer));

  items.add(<String, Object?>{
    'title': l10n.img_tr_action_retranslate_gallery,
    'symbol': 'arrow.triangle.2.circlepath',
  });
  actions.add(() => bridge.controller.retranslateGallery());

  items.add(<String, Object?>{
    'title': l10n.img_tr_action_settings,
    'symbol': 'gearshape',
  });
  actions.add(openImageTranslateSettings);

  return NativeSettingMenu.show(
    rect: anchorRect,
    items: items,
    onSelected: (index) {
      if (index >= 0 && index < actions.length) {
        unawaited(actions[index]());
      }
    },
  );
}

/// Builds `CupertinoMenuItem` children for the iOS < 17.4 `CupertinoMenuAnchor`
/// fallback.
List<Widget> buildCupertinoTranslateMenuChildren({
  required BuildContext context,
  required ReaderTranslateBridge bridge,
}) {
  final l10n = L10n.of(context);
  final snap = bridge.snapshot;
  final currentSer = snap.currentSers.isNotEmpty ? snap.currentSers.first : 1;
  final enableSubtitle = _formatEnableActionSubtitle(context, snap);
  return <Widget>[
    CupertinoMenuItem(
      subtitle: enableSubtitle != null ? Text(enableSubtitle) : null,
      onPressed: () => unawaited(bridge.controller.toggle()),
      child: Text(
        snap.enabled
            ? l10n.img_tr_menu_disable_gallery
            : l10n.img_tr_menu_enable_gallery,
      ),
    ),
    for (final entry in snap.sources)
      CupertinoMenuItem(
        leading: entry.config.id == snap.activeSourceId
            ? const Icon(CupertinoIcons.checkmark_alt, size: 16)
            : null,
        subtitle: Text(
          [
            formatTranslateSourceTier(context, entry),
            formatSourcePageStatus(context, entry: entry, snapshot: snap),
          ].where((s) => s.isNotEmpty).join(' · '),
          style: entry.config.cost == TranslateCostTier.paid
              ? TextStyle(
                  color: const CupertinoDynamicColor.withBrightness(
                    color: Color(0xFFC2780A),
                    darkColor: Color(0xFFFFC168),
                  ).resolveFrom(context),
                )
              : null,
        ),
        onPressed: () => unawaited(_selectSource(bridge, entry.config.id)),
        child: Text(resolveTranslateSourceDisplayName(context, entry.config)),
      ),
    CupertinoMenuItem(
      onPressed: () => unawaited(bridge.controller.retranslatePage(currentSer)),
      child: Text(l10n.img_tr_action_retranslate_page),
    ),
    CupertinoMenuItem(
      onPressed: () => unawaited(bridge.controller.retranslateGallery()),
      child: Text(l10n.img_tr_action_retranslate_gallery),
    ),
    CupertinoMenuItem(
      onPressed: () => unawaited(openImageTranslateSettings()),
      child: Text(l10n.img_tr_action_settings),
    ),
  ];
}

Future<void> _selectSource(
  ReaderTranslateBridge bridge,
  String sourceId,
) async {
  if (!bridge.snapshot.enabled) {
    await bridge.controller.setEnabled(true, sourceId: sourceId);
  } else {
    await bridge.controller.switchSource(sourceId);
  }
}

/// Tracks an interactive Flutter translate menu overlay (Android / Desktop)
/// supporting press-and-slide item selection via `onLongPressMoveUpdate`.
class ReaderTranslateOverlayMenuHandle {
  ReaderTranslateOverlayMenuHandle({
    required this.bridge,
    required this.anchorRect,
    required this.direction,
    required this.onDismissed,
  });

  final ReaderTranslateBridge bridge;
  final Rect anchorRect;
  final TranslateMenuDirection direction;
  final VoidCallback onDismissed;

  final Map<String, GlobalKey> _itemKeys = <String, GlobalKey>{};
  final Map<String, VoidCallback> _itemActions = <String, VoidCallback>{};
  final ValueNotifier<String?> hoveredItemId = ValueNotifier<String?>(null);

  OverlayEntry? _entry;
  bool _closed = false;

  bool get isOpen => _entry != null && !_closed;

  void show(BuildContext context) {
    if (_entry != null) {
      return;
    }
    if (Get.isRegistered<ViewExtController>()) {
      Get.find<ViewExtController>().setKeyboardShortcutsSuspended(this, true);
    }
    _entry = OverlayEntry(
      builder: (overlayContext) =>
          _ReaderTranslateOverlayMenuWidget(handle: this),
    );
    Overlay.of(context, rootOverlay: true).insert(_entry!);
  }

  /// Called on `onLongPressMoveUpdate` to track slide-to-select hover.
  void updateSlidePosition(Offset globalPosition) {
    if (!isOpen) {
      return;
    }
    String? hit;
    for (final entry in _itemKeys.entries) {
      final ctx = entry.value.currentContext;
      final box = ctx?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) {
        continue;
      }
      final rect = box.localToGlobal(Offset.zero) & box.size;
      if (rect.contains(globalPosition)) {
        hit = entry.key;
        break;
      }
    }
    if (hit != hoveredItemId.value) {
      hoveredItemId.value = hit;
      if (hit != null) {
        unawaited(HapticFeedback.selectionClick());
      }
    }
  }

  /// Called on `onLongPressEnd`. If the pointer released on a highlighted item,
  /// invokes its action and closes the menu; otherwise keeps the menu open for
  /// tap selection.
  bool completeSlide() {
    final hit = hoveredItemId.value;
    hoveredItemId.value = null;
    if (hit != null) {
      final action = _itemActions[hit];
      close();
      action?.call();
      return true;
    }
    return false;
  }

  GlobalKey registerItem(String id, VoidCallback action) {
    _itemActions[id] = action;
    return _itemKeys.putIfAbsent(
      id,
      () => GlobalKey(debugLabel: 'tr-menu-$id'),
    );
  }

  void close() {
    if (_closed) {
      return;
    }
    _closed = true;
    _entry?.remove();
    _entry = null;
    hoveredItemId.dispose();
    if (Get.isRegistered<ViewExtController>()) {
      Get.find<ViewExtController>().setKeyboardShortcutsSuspended(this, false);
    }
    onDismissed();
  }
}

class _ReaderTranslateOverlayMenuWidget extends StatelessWidget {
  const _ReaderTranslateOverlayMenuWidget({required this.handle});

  final ReaderTranslateOverlayMenuHandle handle;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final media = MediaQuery.of(context);
    final screen = media.size;
    const double menuWidth = 264;
    final bridge = handle.bridge;

    return ValueListenableBuilder<ReaderTranslateSnapshot>(
      valueListenable: bridge.controller.snapshot,
      builder: (context, snap, _) {
        return ValueListenableBuilder<ImageTranslateSettings>(
          valueListenable: bridge.host.settings,
          builder: (context, settings, _) {
            final currentSer = snap.currentSers.isNotEmpty
                ? snap.currentSers.first
                : 1;
            final anchor = handle.anchorRect;
            final double maxMenuHeight = math.min(
              screen.height - media.padding.vertical - 24,
              460,
            );

            double left;
            if (handle.direction == TranslateMenuDirection.top) {
              left = anchor.center.dx - menuWidth / 2;
            } else {
              left = anchor.right - menuWidth;
            }
            left = left.clamp(8.0, math.max(8.0, screen.width - menuWidth - 8));

            final double bottomFromScreenBottom =
                (screen.height - anchor.top + 10).clamp(
                  8.0,
                  math.max(8.0, screen.height - 60),
                );

            return Stack(
              children: <Widget>[
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: handle.close,
                    onSecondaryTap: handle.close,
                  ),
                ),
                Positioned(
                  left: left,
                  bottom: bottomFromScreenBottom,
                  width: menuWidth,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: maxMenuHeight),
                    child: CupertinoTheme(
                      data: const CupertinoThemeData(
                        brightness: Brightness.dark,
                      ),
                      child: DecoratedBox(
                        key: const ValueKey<String>('reader-translate-menu'),
                        decoration: BoxDecoration(
                          color: const Color(0xF01C1D22),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: const Color(0x24FFFFFF),
                            width: 0.5,
                          ),
                          boxShadow: const <BoxShadow>[
                            BoxShadow(
                              color: Color(0x88000000),
                              blurRadius: 28,
                              offset: Offset(0, 10),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: ValueListenableBuilder<String?>(
                              valueListenable: handle.hoveredItemId,
                              builder: (context, hovered, _) {
                                return Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    _menuItem(
                                      id: 'toggle',
                                      hovered: hovered,
                                      title: snap.enabled
                                          ? l10n.img_tr_menu_disable_gallery
                                          : l10n.img_tr_menu_enable_gallery,
                                      subtitle: _formatEnableActionSubtitle(
                                        context,
                                        snap,
                                      ),
                                      onTap: () {
                                        handle.close();
                                        unawaited(bridge.controller.toggle());
                                      },
                                    ),
                                    _divider(),
                                    _sectionHeader(
                                      snap.enabled
                                          ? l10n.img_tr_menu_sources_header
                                          : l10n.img_tr_menu_pick_source_start,
                                    ),
                                    for (final entry in snap.sources)
                                      _sourceItem(
                                        context,
                                        entry: entry,
                                        snap: snap,
                                        hovered: hovered,
                                      ),
                                    _menuItem(
                                      id: 'settings',
                                      hovered: hovered,
                                      title: l10n.img_tr_action_settings,
                                      trailing: const Icon(
                                        CupertinoIcons.chevron_right,
                                        size: 14,
                                        color: Color(0x88FFFFFF),
                                      ),
                                      onTap: () {
                                        handle.close();
                                        unawaited(openImageTranslateSettings());
                                      },
                                    ),
                                    _divider(),
                                    Row(
                                      children: <Widget>[
                                        Expanded(
                                          child: _menuItem(
                                            id: 'retranslate-page',
                                            hovered: hovered,
                                            title: l10n
                                                .img_tr_action_retranslate_page,
                                            center: true,
                                            onTap: () {
                                              handle.close();
                                              unawaited(
                                                bridge.controller
                                                    .retranslatePage(
                                                      currentSer,
                                                    ),
                                              );
                                            },
                                          ),
                                        ),
                                        Container(
                                          width: 0.5,
                                          height: 28,
                                          color: const Color(0x1FFFFFFF),
                                        ),
                                        Expanded(
                                          child: _menuItem(
                                            id: 'retranslate-gallery',
                                            hovered: hovered,
                                            title: l10n
                                                .img_tr_action_retranslate_gallery,
                                            center: true,
                                            onTap: () {
                                              handle.close();
                                              unawaited(
                                                bridge.controller
                                                    .retranslateGallery(),
                                              );
                                            },
                                          ),
                                        ),
                                      ],
                                    ),
                                    _divider(),
                                    _sectionHeader(
                                      l10n.img_tr_set_prefetch_ahead,
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      child: Row(
                                        children: <Widget>[
                                          for (final policy
                                              in PrefetchPolicy.values)
                                            Expanded(
                                              child: _prefetchChip(
                                                context,
                                                policy: policy,
                                                selected:
                                                    settings.prefetch == policy,
                                                hovered: hovered,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    _divider(),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 8,
                                      ),
                                      child: Row(
                                        children: <Widget>[
                                          Text(
                                            l10n.img_tr_set_sfx,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: Color(0xB3FFFFFF),
                                            ),
                                          ),
                                          const Spacer(),
                                          Text(
                                            l10n.img_tr_set_sfx_keep,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: Color(0x80FFFFFF),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    _divider(),
                                    _menuItem(
                                      id: 'done',
                                      hovered: hovered,
                                      title: l10n.done,
                                      center: true,
                                      onTap: handle.close,
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _divider() => Container(
    height: 0.5,
    margin: const EdgeInsets.symmetric(vertical: 4),
    color: const Color(0x1EFFFFFF),
  );

  Widget _sectionHeader(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: Color(0x8CFFFFFF),
      ),
    ),
  );

  Widget _menuItem({
    required String id,
    required String? hovered,
    required String title,
    String? subtitle,
    Widget? trailing,
    bool center = false,
    required VoidCallback onTap,
  }) {
    final key = handle.registerItem(id, onTap);
    final active = hovered == id;
    return GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        color: active ? const Color(0x3D4E8CFF) : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          mainAxisAlignment: center
              ? MainAxisAlignment.center
              : MainAxisAlignment.start,
          children: <Widget>[
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: center
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Color(0xFFF2F3F6),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null && subtitle.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0x99FFFFFF),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...<Widget>[const Spacer(), trailing],
          ],
        ),
      ),
    );
  }

  Widget _sourceItem(
    BuildContext context, {
    required SourceMenuEntry entry,
    required ReaderTranslateSnapshot snap,
    required String? hovered,
  }) {
    final id = 'src:${entry.config.id}';
    final selected = entry.config.id == snap.activeSourceId;
    final status = formatSourcePageStatus(
      context,
      entry: entry,
      snapshot: snap,
    );
    final tier = formatTranslateSourceTier(context, entry);
    void onSelect() {
      handle.close();
      unawaited(_selectSource(handle.bridge, entry.config.id));
    }

    final key = handle.registerItem(id, onSelect);
    final active = hovered == id;
    final Color statusColor = !snap.enabled
        ? const Color(0xFF69B4FF)
        : switch (entry.pageStatus) {
            SourcePageStatus.failed => const Color(0xFFFF6B6B),
            SourcePageStatus.showing ||
            SourcePageStatus.cached => const Color(0xFF69B4FF),
            SourcePageStatus.notYet => const Color(0x88FFFFFF),
          };
    final Color tierColor = entry.config.cost == TranslateCostTier.paid
        ? const Color(0xFFFFC168)
        : const Color(0x8AFFFFFF);

    return GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onTap: onSelect,
      child: Container(
        color: active ? const Color(0x3D4E8CFF) : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    resolveTranslateSourceDisplayName(context, entry.config),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFFF2F3F6),
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    tier,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: tierColor),
                  ),
                  if (status.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 1),
                    Text(
                      status,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: statusColor),
                    ),
                  ],
                ],
              ),
            ),
            if (selected)
              const Padding(
                padding: EdgeInsetsDirectional.only(start: 8),
                child: Icon(
                  CupertinoIcons.checkmark_alt,
                  size: 16,
                  color: Color(0xFF69B4FF),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _prefetchChip(
    BuildContext context, {
    required PrefetchPolicy policy,
    required bool selected,
    required String? hovered,
  }) {
    final l10n = L10n.of(context);
    final label = switch (policy) {
      PrefetchPolicy.auto => l10n.img_tr_set_prefetch_auto,
      PrefetchPolicy.p1 => '1',
      PrefetchPolicy.p2 => '2',
      PrefetchPolicy.p3 => '3',
      PrefetchPolicy.p5 => '5',
    };
    final id = 'pf:${policy.name}';
    void onTap() {
      unawaited(
        handle.bridge.host.updateSettings(
          (old) => old.copyWith(prefetch: policy),
        ),
      );
      handle.close();
    }

    final key = handle.registerItem(id, onTap);
    final active = hovered == id;
    return GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(vertical: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active
              ? const Color(0x554E8CFF)
              : selected
              ? const Color(0x334E8CFF)
              : const Color(0x14FFFFFF),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? const Color(0xFF8EC5FF) : const Color(0xCCFFFFFF),
          ),
        ),
      ),
    );
  }
}
