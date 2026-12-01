import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:eros_fe/adaptive/platform_capabilities.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/const/eh_palette.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/utils/gallery_byline.dart';
import 'package:eros_fe/utils/toast.dart';
import 'package:eros_fe/utils/vibrate.dart';
import 'package:eros_fe/widget/eh_sheet.dart';
import 'package:eros_fe/widget/eh_svg_icon.dart';
import 'package:eros_fe/widget/fav_rule_safe_area.dart';
import 'package:eros_fe/widget/liquid_glass_popup.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

const Key kBylinePopoverSurfaceKey =
    ValueKey<String>('byline-inspect-popover-surface');
const Key kBylinePopoverArrowKey =
    ValueKey<String>('byline-inspect-popover-arrow');
const Key kBylineCreatorsSheetKey =
    ValueKey<String>('byline-creators-sheet');

typedef BylineSearchCallback = void Function(
  String query, {
  String? fallbackKeyword,
});

bool _isZhLocale(BuildContext context) {
  final locale = Localizations.maybeLocaleOf(context);
  if (locale != null) {
    return locale.languageCode.toLowerCase().startsWith('zh');
  }
  return ui.PlatformDispatcher.instance.locale.languageCode
      .toLowerCase()
      .startsWith('zh');
}

String localizedBylineNamespace(BuildContext context, String namespace) {
  final ns = namespace.trim().toLowerCase();
  if (_isZhLocale(context)) {
    return EHConst.translateTagType[ns] ?? ns;
  }
  return switch (ns) {
    'artist' => 'Artist',
    'group' => 'Group',
    'cosplayer' => 'Cosplayer',
    _ => ns,
  };
}

String _roleSectionTitle(BuildContext context, GalleryBylineRole role) {
  final l10n = L10n.of(context);
  return switch (role) {
    GalleryBylineRole.group => localizedBylineNamespace(context, 'group'),
    GalleryBylineRole.artist => localizedBylineNamespace(context, 'artist'),
    GalleryBylineRole.cosplayer =>
      localizedBylineNamespace(context, 'cosplayer'),
    GalleryBylineRole.unknown => l10n.byline_badge_title,
  };
}

/// Shows an anchored Liquid Glass popover inspecting [item] on long-press:
/// displays its verified EH tag or title-extracted fallback, lets the user pick
/// exact-tag vs keyword search, copy the creator name, or jump to tag details.
Future<void> showGalleryBylinePopover(
  BuildContext context, {
  required GalleryBylineItem item,
  required BylineSearchCallback onSearch,
  Rect? anchorRect,
  VoidCallback? onOpenTagInfo,
}) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: true,
      barrierColor: const Color(0x00000000),
      transitionDuration: const Duration(milliseconds: 190),
      reverseTransitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (routeContext, animation, _) {
        final screenSize = MediaQuery.sizeOf(routeContext);
        final paneBounds = resolveSinglePaneSafeBounds(
          routeContext,
          preferredAnchor: anchorRect,
        );
        final effectiveAnchor = anchorRect ??
            Rect.fromCenter(
              center: Offset(
                paneBounds.center.dx,
                paneBounds.top + math.min(180.0, paneBounds.height * 0.28),
              ),
              width: 96,
              height: 30,
            );

        final maxAllowedWidth = math.max(0.0, paneBounds.width - 28.0);
        final cardWidth = maxAllowedWidth < 240.0
            ? maxAllowedWidth
            : math.min(354.0, maxAllowedWidth);
        final minLeft = paneBounds.left + 14.0;
        final maxLeft = math.max(minLeft, paneBounds.right - 14.0 - cardWidth);
        final cardLeft = (effectiveAnchor.center.dx - cardWidth / 2.0)
            .clamp(minLeft, maxLeft)
            .toDouble();

        final spaceBelow = paneBounds.bottom - effectiveAnchor.bottom;
        final spaceAbove = effectiveAnchor.top - paneBounds.top;
        final placeBelow = spaceBelow >= 260.0 || spaceBelow >= spaceAbove;

        final cardTop = placeBelow
            ? math.max(paneBounds.top + 10.0, effectiveAnchor.bottom + 8.0)
            : null;
        final cardBottom = placeBelow
            ? null
            : math.min(paneBounds.bottom - 10.0, effectiveAnchor.top - 8.0);

        final minArrowLeft = cardLeft + 22.0;
        final maxArrowLeft =
            math.max(minArrowLeft, cardLeft + cardWidth - 36.0);
        final arrowGlobalLeft = (effectiveAnchor.center.dx - 7.0)
            .clamp(minArrowLeft, maxArrowLeft)
            .toDouble();
        final arrowLocalLeft = arrowGlobalLeft - cardLeft;

        final alignX = cardWidth > 0
            ? (((arrowGlobalLeft + 7.0 - cardLeft) / cardWidth) * 2.0 - 1.0)
                .clamp(-0.85, 0.85)
                .toDouble()
            : 0.0;

        final scaleAnim = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInCubic,
        );
        final fadeAnim = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOut,
        );

        final l10n = L10n.of(routeContext);
        final palette = ehTheme.palette;
        final dark = CupertinoTheme.brightnessOf(routeContext) == Brightness.dark;
        final accent = EhPalette.accent.resolveFrom(routeContext);
        final accentSoft = EhPalette.accentSoft.resolveFrom(routeContext);
        final tileBg = palette.fill.resolveFrom(routeContext);
        final text1 = palette.text1.resolveFrom(routeContext);
        final text2 = palette.text2.resolveFrom(routeContext);
        final text3 = palette.text3.resolveFrom(routeContext);
        final hairline = palette.hairline.resolveFrom(routeContext);

        final glassActive = liquidGlassPopupsEnabled &&
            GlassMode.of(routeContext).forComponent(flutterImplemented: true) !=
                GlassMode.off;
        final raised = CupertinoDynamicColor.resolve(palette.raised, routeContext);
        final arrowColor = glassActive
            ? CupertinoDynamicColor.resolve(
                CupertinoColors.secondarySystemBackground,
                routeContext,
              ).withValues(alpha: dark ? 0.90 : 0.88)
            : raised;
        final arrowBorderColor = dark
            ? CupertinoDynamicColor.resolve(palette.edgeLight, routeContext)
            : hairline;

        final arrowStrip = SizedBox(
          width: cardWidth,
          height: 10.0,
          child: ClipRect(
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Positioned(
                  left: arrowLocalLeft,
                  top: placeBelow ? 3.0 : -7.0,
                  width: 14.0,
                  height: 14.0,
                  child: Transform.rotate(
                    angle: math.pi / 4,
                    child: Container(
                      key: kBylinePopoverArrowKey,
                      width: 14.0,
                      height: 14.0,
                      decoration: BoxDecoration(
                        color: arrowColor,
                        borderRadius: BorderRadius.circular(2),
                        border: Border.all(color: arrowBorderColor, width: 0.5),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

        final maxCardHeight = placeBelow
            ? math.max(120.0, paneBounds.bottom - 8.0 - cardTop!)
            : math.max(120.0, cardBottom! - (paneBounds.top + 8.0));

        final nsLabel = item.isVerifiedTag
            ? localizedBylineNamespace(routeContext, item.namespace!)
            : localizedBylineNamespace(
                routeContext,
                item.preferredNamespaceForTry,
              );
        final badgeText = item.isVerifiedTag
            ? l10n.byline_badge_tag(nsLabel)
            : l10n.byline_badge_title;
        final subtitleText = item.isVerifiedTag
            ? '${item.namespace}:${item.canonicalTag}'
            : l10n.byline_untagged_hint;

        final cardSurface = ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxCardHeight),
          child: buildFavRuleGlassOrCardSurface(
            key: kBylinePopoverSurfaceKey,
            context: routeContext,
            borderRadius: const BorderRadius.all(Radius.circular(26)),
            child: DefaultTextStyle(
              style: EhPopupTextStyles.body(routeContext),
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // Header: name + canonical tag/hint + status pill
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                item.displayLabel,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                  height: 1.2,
                                  color: text1,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                subtitleText,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.3,
                                  color: text2,
                                  fontFamilyFallback: item.isVerifiedTag
                                      ? EHConst.monoFontFamilyFallback
                                      : null,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: item.isVerifiedTag ? accentSoft : tileBg,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            badgeText,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              height: 1.1,
                              color: item.isVerifiedTag ? accent : text2,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Primary default tap search action
                    _BylineQueryRow(
                      key: const ValueKey<String>('byline-popover-primary'),
                      icon: CupertinoIcons.search,
                      label: item.isVerifiedTag
                          ? l10n.byline_search_by_tag
                          : l10n.byline_search_by_keyword,
                      defaultBadge: l10n.byline_tap_default,
                      queryPreview: item.primaryQuery,
                      highlighted: true,
                      accent: accent,
                      accentSoft: accentSoft,
                      tileBg: tileBg,
                      text1: text1,
                      text2: text2,
                      text3: text3,
                      onTap: () {
                        unawaited(vibrateUtil.light());
                        Navigator.of(routeContext).pop();
                        onSearch(
                          item.primaryQuery,
                          fallbackKeyword: item.searchFallbackKeyword,
                        );
                      },
                    ),

                    // Secondary mode: keyword search (for verified tag) OR
                    // ASCII-only tag override (for untagged ASCII title token).
                    if (item.isVerifiedTag && item.canSearchKeywordSeparately) ...[
                      const SizedBox(height: 8),
                      _BylineQueryRow(
                        key: const ValueKey<String>('byline-popover-keyword'),
                        icon: CupertinoIcons.textformat,
                        label: l10n.byline_search_by_title_keyword,
                        queryPreview: item.keywordQuery,
                        highlighted: false,
                        accent: accent,
                        accentSoft: accentSoft,
                        tileBg: tileBg,
                        text1: text1,
                        text2: text2,
                        text3: text3,
                        onTap: () {
                          unawaited(vibrateUtil.light());
                          Navigator.of(routeContext).pop();
                          onSearch(item.keywordQuery);
                        },
                      ),
                    ] else if (item.canTryAsTag) ...[
                      const SizedBox(height: 8),
                      _BylineQueryRow(
                        key: const ValueKey<String>('byline-popover-try-tag'),
                        icon: CupertinoIcons.tag,
                        label: l10n.byline_try_as_tag(nsLabel),
                        queryPreview: item.tryTagQuery!,
                        highlighted: false,
                        accent: accent,
                        accentSoft: accentSoft,
                        tileBg: tileBg,
                        text1: text1,
                        text2: text2,
                        text3: text3,
                        onTap: () {
                          unawaited(vibrateUtil.light());
                          Navigator.of(routeContext).pop();
                          onSearch(
                            item.tryTagQuery!,
                            fallbackKeyword: item.copyName,
                          );
                        },
                      ),
                    ],

                    // Footer quick utilities: copy name (+ tag details if verified)
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.only(top: 10),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(color: hairline, width: 0.5),
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: _BylineUtilityButton(
                              key: const ValueKey<String>('byline-popover-copy'),
                              icon: CupertinoIcons.doc_on_doc,
                              label: l10n.byline_copy_name,
                              fill: tileBg,
                              foreground: text1,
                              iconColor: text2,
                              onPressed: () {
                                unawaited(
                                  Clipboard.setData(
                                    ClipboardData(text: item.copyName),
                                  ),
                                );
                                unawaited(vibrateUtil.light());
                                Navigator.of(routeContext).pop();
                                showToast(l10n.copied_to_clipboard);
                              },
                            ),
                          ),
                          if (item.isVerifiedTag && onOpenTagInfo != null) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: _BylineUtilityButton(
                                key: const ValueKey<String>(
                                  'byline-popover-tag-info',
                                ),
                                icon: CupertinoIcons.info_circle,
                                label: l10n.byline_tag_details,
                                fill: tileBg,
                                foreground: text1,
                                iconColor: text2,
                                onPressed: () {
                                  unawaited(vibrateUtil.light());
                                  Navigator.of(routeContext).pop();
                                  onOpenTagInfo();
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        return Stack(
          children: <Widget>[
            Positioned.fill(
              child: AnimatedBuilder(
                animation: fadeAnim,
                builder: (context, child) {
                  final sigma = 8.0 * fadeAnim.value;
                  return BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                    child: Opacity(opacity: fadeAnim.value, child: child),
                  );
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(routeContext).pop(),
                  child: const ColoredBox(color: Color(0x26000000)),
                ),
              ),
            ),
            Positioned(
              left: cardLeft,
              top: placeBelow ? cardTop! - 10.0 : null,
              bottom: placeBelow
                  ? null
                  : (screenSize.height - cardBottom!) - 10.0,
              width: cardWidth,
              child: FadeTransition(
                opacity: fadeAnim,
                child: ScaleTransition(
                  scale:
                      Tween<double>(begin: 0.92, end: 1.0).animate(scaleAnim),
                  alignment: Alignment(alignX, placeBelow ? -1.0 : 1.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: placeBelow
                        ? <Widget>[arrowStrip, cardSurface]
                        : <Widget>[cardSurface, arrowStrip],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// Shows the grouped multi-creator sheet when a gallery has 3 or more creators.
/// Tapping a row searches immediately; long-pressing opens [showGalleryBylinePopover].
Future<void> showGalleryCreatorsSheet(
  BuildContext context, {
  required List<GalleryBylineItem> items,
  required ValueChanged<GalleryBylineItem> onSelect,
  required ValueChanged<GalleryBylineItem> onInspect,
}) {
  return showEhSheet<void>(
    context: context,
    builder: (sheetContext) {
      final l10n = L10n.of(sheetContext);
      final palette = ehTheme.palette;
      final text1 = palette.text1.resolveFrom(sheetContext);
      final text2 = palette.text2.resolveFrom(sheetContext);
      final fill = palette.fill.resolveFrom(sheetContext);
      final hairline = palette.hairline.resolveFrom(sheetContext);

      final grouped = <GalleryBylineRole, List<GalleryBylineItem>>{};
      for (final item in items) {
        grouped.putIfAbsent(item.role, () => <GalleryBylineItem>[]).add(item);
      }
      const order = <GalleryBylineRole>[
        GalleryBylineRole.group,
        GalleryBylineRole.artist,
        GalleryBylineRole.cosplayer,
        GalleryBylineRole.unknown,
      ];
      final sections = <MapEntry<GalleryBylineRole, List<GalleryBylineItem>>>[
        for (final role in order)
          if (grouped[role]?.isNotEmpty ?? false)
            MapEntry<GalleryBylineRole, List<GalleryBylineItem>>(
              role,
              grouped[role]!,
            ),
      ];

      return Column(
        key: kBylineCreatorsSheetKey,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          EhSheetHeader(title: l10n.byline_creators),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (var s = 0; s < sections.length; s++) ...<Widget>[
                    if (s > 0) const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 6),
                      child: Text(
                        '${_roleSectionTitle(sheetContext, sections[s].key)} (${sections[s].value.length})',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: text2,
                        ),
                      ),
                    ),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: ColoredBox(
                        color: fill,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            for (var i = 0;
                                i < sections[s].value.length;
                                i++) ...<Widget>[
                              if (i > 0)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: Container(height: 0.5, color: hairline),
                                ),
                              _CreatorSheetRow(
                                item: sections[s].value[i],
                                text1: text1,
                                text2: text2,
                                keywordLabel: l10n.byline_keyword_label,
                                onTap: () {
                                  unawaited(vibrateUtil.light());
                                  Navigator.of(sheetContext).pop();
                                  onSelect(sections[s].value[i]);
                                },
                                onLongPress: () {
                                  unawaited(vibrateUtil.medium());
                                  Navigator.of(sheetContext).pop();
                                  onInspect(sections[s].value[i]);
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _BylineQueryRow extends StatelessWidget {
  const _BylineQueryRow({
    super.key,
    required this.icon,
    required this.label,
    required this.queryPreview,
    required this.highlighted,
    required this.accent,
    required this.accentSoft,
    required this.tileBg,
    required this.text1,
    required this.text2,
    required this.text3,
    required this.onTap,
    this.defaultBadge,
  });

  final IconData icon;
  final String label;
  final String? defaultBadge;
  final String queryPreview;
  final bool highlighted;
  final Color accent;
  final Color accentSoft;
  final Color tileBg;
  final Color text1;
  final Color text2;
  final Color text3;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$label $queryPreview',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 54),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: highlighted ? accentSoft : tileBg,
            borderRadius: BorderRadius.circular(14),
            border: highlighted
                ? Border.all(color: accent.withValues(alpha: 0.40), width: 1)
                : null,
          ),
          child: Row(
            children: <Widget>[
              EhSvgIcon(
                icon,
                size: 16,
                color: highlighted ? accent : text2,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: highlighted ? accent : text1,
                            ),
                          ),
                        ),
                        if (defaultBadge != null) ...<Widget>[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.20),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              defaultBadge!,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                height: 1.1,
                                color: accent,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      queryPreview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: text2,
                        fontFamilyFallback: EHConst.monoFontFamilyFallback,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              EhSvgIcon(
                CupertinoIcons.chevron_forward,
                size: 13,
                color: text3,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BylineUtilityButton extends StatelessWidget {
  const _BylineUtilityButton({
    super.key,
    required this.icon,
    required this.label,
    required this.fill,
    required this.foreground,
    required this.iconColor,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final Color fill;
  final Color foreground;
  final Color iconColor;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onPressed,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              EhSvgIcon(icon, size: 15, color: iconColor),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: foreground,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreatorSheetRow extends StatelessWidget {
  const _CreatorSheetRow({
    required this.item,
    required this.text1,
    required this.text2,
    required this.keywordLabel,
    required this.onTap,
    required this.onLongPress,
  });

  final GalleryBylineItem item;
  final Color text1;
  final Color text2;
  final String keywordLabel;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final trailingText = item.isVerifiedTag
        ? '${item.namespace}:${item.canonicalTag}'
        : keywordLabel;
    return Semantics(
      button: true,
      label: '${item.displayLabel} $trailingText',
      excludeSemantics: true,
      onTap: onTap,
      onLongPress: onLongPress,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    item.displayLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      color: text1,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    trailingText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: text2,
                      fontFamilyFallback: item.isVerifiedTag
                          ? EHConst.monoFontFamilyFallback
                          : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
