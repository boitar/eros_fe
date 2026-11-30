import 'dart:async';

import 'package:eros_fe/common/controller/update_controller.dart';
import 'package:eros_fe/common/model/app_version_info.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/const/eh_palette.dart';
import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/widget/app_update_badge.dart';
import 'package:eros_fe/widget/eh_sheet.dart';
import 'package:eros_fe/widget/eh_svg_icon.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:url_launcher/url_launcher_string.dart';

typedef UpdateUrlLauncher = Future<bool> Function(String url);

/// Returns `true` only for valid HTTP/HTTPS external links (rejecting
/// `javascript:`, `file:`, `data:`, `tel:`, and other unsafe schemes).
bool isAllowedExternalHttpUrl(String rawUrl) {
  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null) {
    return false;
  }
  final scheme = uri.scheme.toLowerCase();
  return (scheme == 'https' || scheme == 'http') && uri.host.isNotEmpty;
}

Future<bool> _defaultLaunchExternalUrl(String url) {
  return launchUrlString(url, mode: LaunchMode.externalApplication);
}

/// Presents the structured release details sheet (Scheme A) using [showEhSheet],
/// automatically adapting across phones (bottom floating sheet), wide/desktop
/// windows (centered modal), and unfolded iPhone Duo (fold-avoiding half-pane).
Future<void> showUpdateReleaseSheet(
  BuildContext context, {
  required UpdateReleaseInfo release,
  UpdateController? controller,
  UpdateUrlLauncher? urlLauncher,
}) {
  return showEhSheet<void>(
    context: context,
    builder: (sheetContext) => UpdateReleaseSheet(
      release: release,
      controller: controller,
      urlLauncher: urlLauncher,
    ),
  );
}

class UpdateReleaseSheet extends StatelessWidget {
  const UpdateReleaseSheet({
    super.key,
    required this.release,
    this.controller,
    this.urlLauncher,
  });

  final UpdateReleaseInfo release;
  final UpdateController? controller;
  final UpdateUrlLauncher? urlLauncher;

  @override
  Widget build(BuildContext context) {
    final updateCtrl = controller ?? UpdateController.ensure();
    final l10n = L10n.of(context);
    final palette = ehTheme.palette;
    final dark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final currentInfo = updateCtrl.currentVersionInfo;
    final isIgnored = updateCtrl.isCurrentUpdateIgnored &&
        updateCtrl.latestRelease.value?.tagName == release.tagName;
    final channel = release.isPrerelease
        ? AppReleaseChannel.nightly
        : AppReleaseChannel.stable;
    final surfaceColor = palette.surface.resolveFrom(context);
    final hairline = palette.hairline.resolveFrom(context);
    final text1 = palette.text1.resolveFrom(context);
    final text2 = palette.text2.resolveFrom(context);
    final accent = EhPalette.accent.resolveFrom(context);
    final onAccent = EhPalette.onAccent.resolveFrom(context);
    final fill = palette.fill.resolveFrom(context);
    final baseStyle = CupertinoTheme.of(context).textTheme.textStyle;
    final launchUrl = urlLauncher ?? _defaultLaunchExternalUrl;
    final publishedDate = release.formattedPublishedDate;
    final markdownData = release.body.trim().isNotEmpty
        ? release.body.trim()
        : l10n.update_no_release_notes;

    return Column(
      key: const ValueKey<String>('update-release-sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        EhSheetHeader(
          title: isIgnored
              ? l10n.update_sheet_ignored_title
              : l10n.update_sheet_title,
          subtitle: '$kGithubRepoOwner/$kGithubRepoName · GitHub Releases',
        ),
        Flexible(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Version delta summary card
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: surfaceColor,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: hairline, width: 0.5),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6,
                                runSpacing: 4,
                                children: <Widget>[
                                  Text(
                                    currentInfo.displayVersion,
                                    style: baseStyle.copyWith(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w500,
                                      color: text2,
                                      fontFeatures: const <FontFeature>[
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  ExcludeSemantics(
                                    child: EhSvgIcon(
                                      CupertinoIcons.arrow_right,
                                      size: 13.5,
                                      color: text2,
                                    ),
                                  ),
                                  Text(
                                    release.version,
                                    key: const ValueKey<String>(
                                      'update-sheet-target-version',
                                    ),
                                    style: baseStyle.copyWith(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: text1,
                                      fontFeatures: const <FontFeature>[
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                publishedDate != null
                                    ? '${l10n.update_published_on(publishedDate)} · $kGithubRepoOwner/$kGithubRepoName'
                                    : '$kGithubRepoOwner/$kGithubRepoName',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: baseStyle.copyWith(
                                  fontSize: 12,
                                  color: text2,
                                  fontFeatures: const <FontFeature>[
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        AppChannelPill(channel: channel),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                // Scrollable Markdown release notes container
                Flexible(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: surfaceColor,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: hairline, width: 0.5),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: 88,
                          maxHeight: 280,
                        ),
                        child: CupertinoScrollbar(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(14),
                            child: MarkdownBody(
                              data: markdownData,
                              selectable: true,
                              onTapLink: (_, href, _) {
                                final link = href?.trim() ?? '';
                                if (isAllowedExternalHttpUrl(link)) {
                                  unawaited(launchUrl(link));
                                }
                              },
                              styleSheetTheme:
                                  MarkdownStyleSheetBaseTheme.cupertino,
                              styleSheet: MarkdownStyleSheet(
                                a: baseStyle.copyWith(
                                  fontSize: 13.5,
                                  color: accent,
                                  decoration: TextDecoration.underline,
                                ),
                                p: baseStyle.copyWith(
                                  fontSize: 13.5,
                                  height: 1.5,
                                  color: text1,
                                ),
                                h1: baseStyle.copyWith(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                  color: text1,
                                ),
                                h2: baseStyle.copyWith(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: text1,
                                ),
                                h3: baseStyle.copyWith(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: text2,
                                ),
                                listBullet: baseStyle.copyWith(
                                  fontSize: 13.5,
                                  color: text2,
                                ),
                                blockquote: baseStyle.copyWith(
                                  fontSize: 13,
                                  color: text2,
                                ),
                                blockquoteDecoration: BoxDecoration(
                                  color: fill,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border(
                                    left: BorderSide(color: accent, width: 3),
                                  ),
                                ),
                                code: baseStyle.copyWith(
                                  fontSize: 12,
                                  color: accent,
                                  backgroundColor: dark
                                      ? const Color(0x14FFFFFF)
                                      : const Color(0x144A5BD8),
                                  fontFamilyFallback:
                                      EHConst.monoFontFamilyFallback,
                                ),
                                codeblockDecoration: BoxDecoration(
                                  color: fill,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        // Action footer: 46pt primary CTA + 44pt secondary row
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                height: 46,
                child: CupertinoButton(
                  key: const ValueKey<String>('update-sheet-download-button'),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  borderRadius: BorderRadius.circular(16),
                  color: accent,
                  onPressed: () {
                    Navigator.of(context).pop();
                    unawaited(
                      launchUrl(sanitizeReleaseHtmlUrl(release.htmlUrl)),
                    );
                  },
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      ExcludeSemantics(
                        child: EhSvgIcon(
                          CupertinoIcons.arrow_up_right_square,
                          size: 16,
                          color: onAccent,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          l10n.update_download_github,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: baseStyle.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: onAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: CupertinoButton(
                        key: const ValueKey<String>(
                          'update-sheet-ignore-button',
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        borderRadius: BorderRadius.circular(14),
                        color: fill,
                        onPressed: () {
                          if (isIgnored) {
                            updateCtrl.clearIgnoredRelease();
                          } else {
                            updateCtrl.ignoreRelease(release);
                          }
                          Navigator.of(context).pop();
                        },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            ExcludeSemantics(
                              child: EhSvgIcon(
                                CupertinoIcons.bell_slash,
                                size: 15,
                                color: text2,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                isIgnored
                                    ? l10n.update_unignore_version
                                    : l10n.update_ignore_this_version,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: baseStyle.copyWith(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  color: text2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: CupertinoButton(
                        key: const ValueKey<String>(
                          'update-sheet-later-button',
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        borderRadius: BorderRadius.circular(14),
                        color: fill,
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(
                          l10n.update_later,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: baseStyle.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: text1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
