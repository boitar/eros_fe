import 'dart:async';

import 'package:eros_fe/generated/l10n.dart';
import 'package:eros_fe/pages/image_view/controller/view_controller.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';

import 'reader_translate_bridge.dart';
import 'reader_translate_menu.dart';

/// Displays the per-bubble long-press action menu (peek original, switch source
/// for this bubble, retranslate, re-recognize OCR, manual edit, version
/// rollback, and restore to page source).
Future<void> showReaderBubbleMenu({
  required BuildContext context,
  required ReaderTranslateBridge bridge,
  required BubbleHit hit,
}) async {
  final ViewExtController? reader = Get.isRegistered<ViewExtController>()
      ? Get.find<ViewExtController>()
      : null;
  final suspendOwner = Object();
  reader?.setKeyboardShortcutsSuspended(suspendOwner, true);
  try {
    final l10n = L10n.of(context);
    final bubble = hit.bubble;
    final ser = hit.ser;
    final showingOriginal = bridge.isBubbleShowingOriginal(
      ser,
      bubble.bubbleId,
    );
    final sources = bridge.snapshot.sources;

    await showCupertinoModalPopup<void>(
      context: context,
      builder: (sheetContext) {
        return CupertinoTheme(
          data: const CupertinoThemeData(brightness: Brightness.dark),
          child: CupertinoActionSheet(
            title: Text(
              l10n.img_tr_bubble_original_prefix(bubble.sourceText),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            actions: <Widget>[
              CupertinoActionSheetAction(
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  bridge.toggleBubbleShowOriginal(ser, bubble.bubbleId);
                },
                child: Text(
                  showingOriginal
                      ? l10n.img_tr_bubble_show_translation
                      : l10n.img_tr_bubble_show_original,
                ),
              ),
              if (sources.length > 1)
                CupertinoActionSheetAction(
                  onPressed: () async {
                    Navigator.of(sheetContext).pop();
                    await _showBubbleSourcePicker(
                      context: context,
                      bridge: bridge,
                      hit: hit,
                    );
                  },
                  child: Text(l10n.img_tr_bubble_switch_source),
                ),
              CupertinoActionSheetAction(
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(
                    bridge.controller.retranslateBubble(ser, bubble.bubbleId),
                  );
                },
                child: Text(l10n.img_tr_bubble_retranslate),
              ),
              CupertinoActionSheetAction(
                onPressed: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(
                    bridge.controller.rerecognizeBubble(ser, bubble.bubbleId),
                  );
                },
                child: Text(l10n.img_tr_bubble_rerecognize),
              ),
              CupertinoActionSheetAction(
                onPressed: () async {
                  Navigator.of(sheetContext).pop();
                  await _showEditBubbleDialog(
                    context: context,
                    bridge: bridge,
                    hit: hit,
                  );
                },
                child: Text(l10n.img_tr_bubble_edit),
              ),
              if (bubble.versionCount > 1)
                CupertinoActionSheetAction(
                  onPressed: () async {
                    Navigator.of(sheetContext).pop();
                    await _showVersionPicker(
                      context: context,
                      bridge: bridge,
                      hit: hit,
                    );
                  },
                  child: Text(
                    l10n.img_tr_bubble_version_select(
                      bubble.version + 1,
                      bubble.versionCount,
                    ),
                  ),
                ),
              if (bubble.pinned)
                CupertinoActionSheetAction(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    unawaited(
                      bridge.controller.restoreBubble(ser, bubble.bubbleId),
                    );
                  },
                  child: Text(l10n.img_tr_bubble_restore_page),
                ),
            ],
            cancelButton: CupertinoActionSheetAction(
              isDefaultAction: true,
              onPressed: () => Navigator.of(sheetContext).pop(),
              child: Text(l10n.cancel),
            ),
          ),
        );
      },
    );
  } finally {
    reader?.setKeyboardShortcutsSuspended(suspendOwner, false);
  }
}

Future<void> _showBubbleSourcePicker({
  required BuildContext context,
  required ReaderTranslateBridge bridge,
  required BubbleHit hit,
}) async {
  final l10n = L10n.of(context);
  final sources = bridge.snapshot.sources;
  await showCupertinoModalPopup<void>(
    context: context,
    builder: (sheetContext) => CupertinoTheme(
      data: const CupertinoThemeData(brightness: Brightness.dark),
      child: CupertinoActionSheet(
        title: Text(l10n.img_tr_bubble_switch_source),
        actions: <Widget>[
          for (final entry in sources)
            CupertinoActionSheetAction(
              onPressed: () {
                Navigator.of(sheetContext).pop();
                unawaited(
                  bridge.controller.retranslateBubble(
                    hit.ser,
                    hit.bubble.bubbleId,
                    sourceId: entry.config.id,
                  ),
                );
              },
              child: Text(
                resolveTranslateSourceDisplayName(context, entry.config),
              ),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(sheetContext).pop(),
          child: Text(l10n.cancel),
        ),
      ),
    ),
  );
}

Future<void> _showVersionPicker({
  required BuildContext context,
  required ReaderTranslateBridge bridge,
  required BubbleHit hit,
}) async {
  final l10n = L10n.of(context);
  final bubble = hit.bubble;
  await showCupertinoModalPopup<void>(
    context: context,
    builder: (sheetContext) => CupertinoTheme(
      data: const CupertinoThemeData(brightness: Brightness.dark),
      child: CupertinoActionSheet(
        title: Text(
          l10n.img_tr_bubble_version_select(
            bubble.version + 1,
            bubble.versionCount,
          ),
        ),
        actions: <Widget>[
          for (var i = 0; i < bubble.versionCount; i++)
            CupertinoActionSheetAction(
              isDefaultAction: i == bubble.version,
              onPressed: () {
                Navigator.of(sheetContext).pop();
                unawaited(
                  bridge.controller.selectVersion(hit.ser, bubble.bubbleId, i),
                );
              },
              child: Text(l10n.img_tr_bubble_version_item(i + 1)),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(sheetContext).pop(),
          child: Text(l10n.cancel),
        ),
      ),
    ),
  );
}

Future<void> _showEditBubbleDialog({
  required BuildContext context,
  required ReaderTranslateBridge bridge,
  required BubbleHit hit,
}) async {
  final l10n = L10n.of(context);
  final textController = TextEditingController(text: hit.bubble.text);
  try {
    final result = await showCupertinoDialog<String>(
      context: context,
      builder: (dialogContext) => CupertinoTheme(
        data: const CupertinoThemeData(brightness: Brightness.dark),
        child: CupertinoAlertDialog(
          title: Text(l10n.img_tr_bubble_edit),
          content: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: CupertinoTextField(
              controller: textController,
              maxLines: 4,
              autofocus: true,
              style: const TextStyle(color: CupertinoColors.white),
            ),
          ),
          actions: <Widget>[
            CupertinoDialogAction(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.cancel),
            ),
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () =>
                  Navigator.of(dialogContext).pop(textController.text),
              child: Text(l10n.ok),
            ),
          ],
        ),
      ),
    );
    if (result != null && result.trim().isNotEmpty) {
      await bridge.controller.editBubble(
        hit.ser,
        hit.bubble.bubbleId,
        result.trim(),
      );
    }
  } finally {
    textController.dispose();
  }
}
