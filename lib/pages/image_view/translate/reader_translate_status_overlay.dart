import 'dart:async';

import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/image_view/controller/view_controller.dart';
import 'package:eros_fe/pages/setting/image_translate/image_translate_setting_page.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:eros_fe/utils/logger.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';

import 'reader_translate_bridge.dart';
import 'reader_translate_menu.dart';

/// Floating reader chrome for translation:
/// - Top-right status capsule while toolbars are hidden and translation is busy
///   (or briefly after completing).
/// - Actionable notice banner (rate-limit one-tap switch to Google, model
///   download, language pack, cloud OCR suggestion, paid bulk confirmation).
/// - Transient status hint toast.
class ReaderTranslateStatusOverlay extends StatelessWidget {
  const ReaderTranslateStatusOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<ViewExtController>()) {
      return const SizedBox.shrink();
    }
    final reader = Get.find<ViewExtController>();
    final bridge = reader.translateBridge;
    if (bridge == null) {
      return const SizedBox.shrink();
    }
    final padding = MediaQuery.paddingOf(context);

    return GetBuilder<ViewExtController>(
      id: idViewBar,
      builder: (logic) {
        final barsVisible = logic.vState.showBar;
        return ListenableBuilder(
          listenable: Listenable.merge(<Listenable>[
            bridge.controller.snapshot,
            bridge.recentlyCompleted,
            bridge.transientHint,
            bridge,
          ]),
          builder: (context, _) {
            final snap = bridge.snapshot;
            if (!snap.available) {
              return const SizedBox.shrink();
            }
            final pageState = _selectStatusPageState(bridge, snap);

            final showCapsule =
                !barsVisible &&
                snap.enabled &&
                (snap.busy ||
                    _isInProgressPhase(pageState.phase) ||
                    bridge.recentlyCompleted.value);

            final notice = snap.notice;
            final showNotice =
                notice != null && notice is! FirstUseLongPressHint;
            final hint = bridge.transientHint.value;
            final thumbOpen = barsVisible && logic.vState.showThumbList;
            final bottomOffset =
                padding.bottom + (barsVisible ? (thumbOpen ? 216 : 128) : 24);

            if (!showCapsule && !showNotice && hint == null) {
              return const SizedBox.shrink();
            }

            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (showCapsule)
                  Positioned(
                    top: padding.top + 12,
                    right: padding.right + 14,
                    child: IgnorePointer(
                      child: _StatusCapsule(
                        text: _phaseText(
                          context,
                          snap: snap,
                          pageState: pageState,
                        ),
                      ),
                    ),
                  ),
                if (showNotice)
                  Positioned(
                    left: padding.left + 16,
                    right: padding.right + 16,
                    bottom: bottomOffset,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: _NoticeCard(bridge: bridge, notice: notice),
                      ),
                    ),
                  ),
                if (hint != null)
                  Positioned(
                    left: 24,
                    right: 24,
                    top: padding.top + 64,
                    child: IgnorePointer(
                      child: Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0xD91A1C22),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: const Color(0x22FFFFFF),
                              width: 0.5,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            child: Text(
                              hint,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: CupertinoColors.white,
                                decoration: TextDecoration.none,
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

  static bool _isInProgressPhase(PageTranslatePhase phase) =>
      phase == PageTranslatePhase.detecting ||
      phase == PageTranslatePhase.recognizing ||
      phase == PageTranslatePhase.translating ||
      phase == PageTranslatePhase.rendering;

  /// Picks the first in-progress page state in reading order (`snap.currentSers`)
  /// so a spread never shows "ready" prematurely while the second page is still
  /// translating; falls back to the primary page when all pages are settled.
  static PageTranslateState _selectStatusPageState(
    ReaderTranslateBridge bridge,
    ReaderTranslateSnapshot snap,
  ) {
    final sers = snap.currentSers;
    if (sers.isEmpty) {
      return bridge.controller.page(1).value;
    }
    for (final ser in sers) {
      final st = bridge.controller.page(ser).value;
      if (_isInProgressPhase(st.phase)) {
        return st;
      }
    }
    return bridge.controller.page(sers.first).value;
  }

  String _phaseText(
    BuildContext context, {
    required ReaderTranslateSnapshot snap,
    required PageTranslateState pageState,
  }) {
    final l10n = L10n.of(context);
    if (snap.modelState.phase == ModelPhase.downloading ||
        snap.modelState.phase == ModelPhase.verifying) {
      if (snap.modelState.total > 0) {
        final pct = ((snap.modelState.received / snap.modelState.total) * 100)
            .clamp(0, 100)
            .round();
        return '${l10n.img_tr_phase_model} $pct%';
      }
      return l10n.img_tr_phase_model;
    }
    return switch (pageState.phase) {
      PageTranslatePhase.detecting => l10n.img_tr_phase_detecting,
      PageTranslatePhase.recognizing => l10n.img_tr_phase_recognizing,
      PageTranslatePhase.translating => l10n.img_tr_phase_translating,
      PageTranslatePhase.rendering => l10n.img_tr_phase_rendering,
      PageTranslatePhase.ready => l10n.img_tr_phase_ready,
      PageTranslatePhase.failed => l10n.img_tr_phase_failed,
      PageTranslatePhase.idle =>
        snap.busy ? l10n.img_tr_phase_queued : l10n.img_tr_phase_ready,
    };
  }
}

class _StatusCapsule extends StatelessWidget {
  const _StatusCapsule({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      key: const ValueKey<String>('reader-translate-status-capsule'),
      decoration: BoxDecoration(
        color: const Color(0xCC181B22),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x2E69B4FF), width: 0.75),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: Color(0xFF69B4FF),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 7),
            Text(
              text,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: CupertinoColors.white,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.bridge, required this.notice});

  final ReaderTranslateBridge bridge;
  final ReaderTranslateNotice notice;

  static String _formatCnyPerPage(double estimateCny) {
    final fixed = estimateCny.toStringAsFixed(3);
    if (fixed.endsWith('0')) {
      return estimateCny.toStringAsFixed(2);
    }
    return fixed;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    late final String message;
    late final String actionLabel;
    late final VoidCallback onAction;
    String? secondaryActionLabel;
    VoidCallback? onSecondaryAction;

    switch (notice) {
      case SuggestSwitchSource(
        :final failedSourceId,
        :final suggestedSourceId,
        :final reason,
      ):
        final suggested = bridge.snapshot.sources
            .where((s) => s.config.id == suggestedSourceId)
            .firstOrNull;
        final name = suggested != null
            ? resolveTranslateSourceDisplayName(context, suggested.config)
            : defaultSourceDisplayName(context, suggestedSourceId);
        final failed = bridge.snapshot.sources
            .where((s) => s.config.id == failedSourceId)
            .firstOrNull;
        final failedName = failed != null
            ? resolveTranslateSourceDisplayName(context, failed.config)
            : defaultSourceDisplayName(context, failedSourceId);
        message = (reason != null && reason.isNotEmpty)
            ? l10n.img_tr_notice_switch_reason(failedName, reason)
            : l10n.img_tr_notice_switch_source;
        actionLabel = l10n.img_tr_notice_switch_action(name);
        onAction = () {
          bridge.controller.dismissNotice(notice.id);
          unawaited(bridge.controller.switchSource(suggestedSourceId));
        };
      case TranslateErrorNotice(
        :final isLocalRecognition,
        :final reason,
        :final sourceId,
        :final canOpenSettings,
      ):
        if (isLocalRecognition) {
          message = l10n.img_tr_notice_recog_failed(reason);
        } else {
          final srcEntry = sourceId == null
              ? null
              : bridge.snapshot.sources
                    .where((s) => s.config.id == sourceId)
                    .firstOrNull;
          final srcName = srcEntry != null
              ? resolveTranslateSourceDisplayName(context, srcEntry.config)
              : (sourceId == null
                    ? l10n.img_tr_title
                    : defaultSourceDisplayName(context, sourceId));
          message = l10n.img_tr_notice_source_failed(srcName, reason);
        }
        actionLabel = canOpenSettings
            ? l10n.img_tr_action_settings
            : l10n.img_tr_notice_retry;
        onAction = () {
          bridge.controller.dismissNotice(notice.id);
          if (canOpenSettings) {
            unawaited(openImageTranslateSettings());
          } else {
            final currentSer = bridge.snapshot.currentSers.isNotEmpty
                ? bridge.snapshot.currentSers.first
                : 1;
            unawaited(bridge.controller.retranslatePage(currentSer));
          }
        };
      case ModelDownloadRequired(:final bytes):
        final mb = (bytes / (1024 * 1024)).toStringAsFixed(0);
        message = l10n.img_tr_notice_model_required('${mb}MB');
        actionLabel = l10n.img_tr_notice_download;
        onAction = () {
          bridge.controller.dismissNotice(notice.id);
          unawaited(
            bridge.host.downloadModels().catchError((
              Object error,
              StackTrace stack,
            ) {
              if (error is TranslateCancelled) {
                return;
              }
              logger.w(
                'Model download from reader notice failed: $error',
                stackTrace: stack,
              );
            }),
          );
        };
      case LanguagePackRequired(:final from, :final to):
        message = l10n.img_tr_notice_lang_pack(from, to);
        actionLabel = l10n.img_tr_notice_download;
        onAction = () {
          bridge.controller.dismissNotice(notice.id);
          unawaited(bridge.host.requestLanguagePack(from, to));
        };
      case CloudRecognitionSuggested():
        message = l10n.img_tr_notice_cloud_ocr;
        actionLabel = l10n.img_tr_action_settings;
        onAction = () {
          bridge.controller.dismissNotice(notice.id);
          unawaited(openImageTranslateSettings());
        };
      case ConfirmPaidBulkRetranslate(:final estimateCny):
        message = estimateCny != null
            ? l10n.img_tr_notice_confirm_paid(
                '¥${estimateCny.toStringAsFixed(2)}',
              )
            : l10n.img_tr_notice_confirm_paid_unknown;
        actionLabel = l10n.ok;
        onAction = () {
          bridge.controller.dismissNotice(notice.id);
          unawaited(bridge.controller.retranslateGallery(confirmed: true));
        };
      case ConfirmPaidTranslate(
        :final sourceId,
        :final estimateCnyPerPage,
        :final suggestedFreeSourceId,
        :final action,
        :final ser,
        :final bubbleId,
      ):
        final srcEntry = bridge.snapshot.sources
            .where((s) => s.config.id == sourceId)
            .firstOrNull;
        final srcName = srcEntry != null
            ? resolveTranslateSourceDisplayName(context, srcEntry.config)
            : defaultSourceDisplayName(context, sourceId);
        final fallbackSer = bridge.snapshot.currentSers.isNotEmpty
            ? bridge.snapshot.currentSers.first
            : 1;
        final targetSer = ser ?? fallbackSer;
        message = estimateCnyPerPage != null && estimateCnyPerPage > 0
            ? l10n.img_tr_notice_confirm_paid_enable(
                srcName,
                '¥${_formatCnyPerPage(estimateCnyPerPage)}',
              )
            : l10n.img_tr_notice_confirm_paid_enable_unknown(srcName);
        actionLabel = l10n.img_tr_notice_continue_translate;
        onAction = () {
          bridge.controller.dismissNotice(notice.id);
          switch (action) {
            case PaidConfirmAction.enable:
              unawaited(
                bridge.controller.setEnabled(
                  true,
                  sourceId: sourceId,
                  confirmed: true,
                ),
              );
            case PaidConfirmAction.switchSource:
              unawaited(
                bridge.controller.switchSource(sourceId, confirmed: true),
              );
            case PaidConfirmAction.retranslatePage:
              unawaited(
                bridge.controller.retranslatePage(
                  targetSer,
                  sourceId: sourceId,
                  confirmed: true,
                ),
              );
            case PaidConfirmAction.retranslateBubble:
              if (bubbleId != null) {
                unawaited(
                  bridge.controller.retranslateBubble(
                    targetSer,
                    bubbleId,
                    sourceId: sourceId,
                    confirmed: true,
                  ),
                );
              }
            case PaidConfirmAction.rerecognizeBubble:
              if (bubbleId != null) {
                unawaited(
                  bridge.controller.rerecognizeBubble(
                    targetSer,
                    bubbleId,
                    sourceId: sourceId,
                    confirmed: true,
                  ),
                );
              }
          }
        };
        if (suggestedFreeSourceId != null) {
          final freeEntry = bridge.snapshot.sources
              .where((s) => s.config.id == suggestedFreeSourceId)
              .firstOrNull;
          final freeName = freeEntry != null
              ? resolveTranslateSourceDisplayName(context, freeEntry.config)
              : defaultSourceDisplayName(context, suggestedFreeSourceId);
          secondaryActionLabel = l10n.img_tr_notice_use_free_source(freeName);
          onSecondaryAction = () {
            bridge.controller.dismissNotice(notice.id);
            switch (action) {
              case PaidConfirmAction.enable:
                unawaited(
                  bridge.controller.setEnabled(
                    true,
                    sourceId: suggestedFreeSourceId,
                  ),
                );
              case PaidConfirmAction.switchSource:
                unawaited(
                  bridge.controller.switchSource(suggestedFreeSourceId),
                );
              case PaidConfirmAction.retranslatePage:
                unawaited(
                  bridge.controller.retranslatePage(
                    targetSer,
                    sourceId: suggestedFreeSourceId,
                  ),
                );
              case PaidConfirmAction.retranslateBubble:
                if (bubbleId != null) {
                  unawaited(
                    bridge.controller.retranslateBubble(
                      targetSer,
                      bubbleId,
                      sourceId: suggestedFreeSourceId,
                    ),
                  );
                }
              case PaidConfirmAction.rerecognizeBubble:
                if (bubbleId != null) {
                  unawaited(
                    bridge.controller.rerecognizeBubble(
                      targetSer,
                      bubbleId,
                      sourceId: suggestedFreeSourceId,
                    ),
                  );
                }
            }
          };
        }
      case FirstUseLongPressHint():
        return const SizedBox.shrink();
    }

    final primaryButton = CupertinoButton(
      key: ValueKey<String>('reader-translate-notice-primary-${notice.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      minimumSize: const Size(32, 32),
      color: const Color(0xFF2F6FE0),
      borderRadius: BorderRadius.circular(8),
      onPressed: onAction,
      child: Text(
        actionLabel,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: CupertinoColors.white,
        ),
      ),
    );

    final closeButton = CupertinoButton(
      key: ValueKey<String>('reader-translate-notice-close-${notice.id}'),
      padding: const EdgeInsets.all(4),
      minimumSize: const Size(28, 28),
      onPressed: () => bridge.controller.dismissNotice(notice.id),
      child: const Icon(
        CupertinoIcons.xmark,
        size: 15,
        color: Color(0x99FFFFFF),
      ),
    );

    return DecoratedBox(
      key: ValueKey<String>('reader-translate-notice-${notice.id}'),
      decoration: BoxDecoration(
        color: const Color(0xEB1B1E26),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x2EFFFFFF), width: 0.5),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: secondaryActionLabel != null && onSecondaryAction != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          message,
                          style: const TextStyle(
                            fontSize: 13,
                            color: CupertinoColors.white,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      closeButton,
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.end,
                    children: <Widget>[
                      CupertinoButton(
                        key: ValueKey<String>(
                          'reader-translate-notice-secondary-${notice.id}',
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        minimumSize: const Size(32, 32),
                        color: const Color(0x29FFFFFF),
                        borderRadius: BorderRadius.circular(8),
                        onPressed: onSecondaryAction,
                        child: Text(
                          secondaryActionLabel,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: CupertinoColors.white,
                          ),
                        ),
                      ),
                      primaryButton,
                    ],
                  ),
                ],
              )
            : Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      message,
                      style: const TextStyle(
                        fontSize: 13,
                        color: CupertinoColors.white,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  primaryButton,
                  const SizedBox(width: 4),
                  closeButton,
                ],
              ),
      ),
    );
  }
}
