import 'dart:io' as io;

import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/common/service/theme_service.dart';
import 'package:eros_fe/component/exception/error.dart';
import 'package:eros_fe/const/eh_palette.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/pages/setting/webview/cf_verify_in.dart';
import 'package:eros_fe/utils/avatar_store.dart';
import 'package:eros_fe/utils/avatar_upload_retry.dart';
import 'package:eros_fe/utils/cf_verification.dart';
import 'package:eros_fe/widget/app_modal.dart';
import 'package:eros_fe/widget/eh_buttons.dart';
import 'package:eros_fe/widget/eh_sheet.dart';
import 'package:eros_fe/widget/liquid_glass_popup.dart';
import 'package:eros_fe/widget/user_avatar_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';

/// 头像图片来源
enum AvatarSource { album, file, url }

/// 头像用途
enum AvatarTarget { forum, local }

/// 统一「管理头像」流程：
/// 1. 弹出分组 [EhSheet]（顶部实时头像预览与来源徽标 + 「同步论坛头像」与「更换新头像」双分组）；
/// 2. 选择「从论坛重新加载头像」时在面板内联承接 Loading / 论坛无头像防误清空 / 网络重试 / CF 验证自动重试；
/// 3. 选择「相册 / 文件 / 图片 URL」时继续完成图片选取、用途选择（上传论坛 / 仅本机）与执行。
Future<void> showAvatarManageFlow(
  BuildContext context, {
  @visibleForTesting Future<CfVerification?> Function()? verifyCf,
  @visibleForTesting Future<void> Function(CfVerification)? syncCf,
}) async {
  final UserController controller = Get.find();
  try {
    final account = controller.captureAvatarAccount();
    await _manageAvatar(
      context,
      controller,
      account,
      verifyCf: verifyCf,
      syncCf: syncCf,
    );
  } catch (error) {
    showToast('$error');
  }
}

Future<void> _manageAvatar(
  BuildContext context,
  UserController userController,
  AvatarAccountToken account, {
  Future<CfVerification?> Function()? verifyCf,
  Future<void> Function(CfVerification)? syncCf,
}) async {
  final L10n l10n = L10n.of(context);
  final initialReloading =
      UserController.maybeAvatarReloadingRx(userController)?.value ?? false;
  final dismissible = ValueNotifier<bool>(!initialReloading);
  var dismissibleDisposed = false;
  void setDismissible(bool value) {
    if (!dismissibleDisposed && dismissible.value != value) {
      dismissible.value = value;
    }
  }

  // 1. 统一分组管理面板（内联支持从论坛重载；选择替换来源时返回 AvatarSource）
  final AvatarSource? source;
  try {
    source = await showEhSheet<AvatarSource>(
      context: context,
      dismissibleListenable: dismissible,
      builder: (sheetCtx) => _AvatarManageSheet(
        controller: userController,
        account: account,
        onDismissibleChanged: setDismissible,
        verifyCf: verifyCf,
        syncCf: syncCf,
      ),
    );
  } finally {
    dismissibleDisposed = true;
    dismissible.dispose();
  }
  if (source == null || !context.mounted) {
    return;
  }

  userController.checkAvatarAccount(account);

  // 2. 获取图片来源
  String? filePath;
  String? urlText;
  switch (source) {
    case AvatarSource.album:
      final XFile? picked =
          await ImagePicker().pickImage(source: ImageSource.gallery);
      filePath = picked?.path;
    case AvatarSource.file:
      try {
        final FilePickerResult? result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['jpg', 'jpeg', 'png', 'gif', 'webp'],
        );
        filePath = result?.files.single.path;
      } on Exception catch (e) {
        logger.e('Pick file failed', error: e);
        rethrow;
      }
    case AvatarSource.url:
      if (!context.mounted) {
        return;
      }
      urlText = await _inputAvatarUrl(context);
  }
  if (source == AvatarSource.url && (urlText == null || urlText.isEmpty)) {
    return;
  }
  if (filePath == null && urlText == null) {
    return;
  }

  if (!context.mounted) {
    return;
  }
  userController.checkAvatarAccount(account);
  if (urlText != null) {
    AvatarStore.imageUri(urlText);
  }

  // 3. 选择用途（沿用同一套 EhSheet 面板语言，自动适配 iPhone Duo 折痕避让）
  final AvatarTarget? target = await showEhSheet<AvatarTarget>(
    context: context,
    builder: (sheetCtx) => _AvatarTargetSheet(l10n: l10n),
  );
  if (target == null || !context.mounted) {
    return;
  }

  // 4. 执行
  userController.checkAvatarAccount(account);
  switch (target) {
    case AvatarTarget.forum:
      String localFile = filePath ?? '';
      if (localFile.isEmpty) {
        // URL 来源：先落地为临时文件再上传
        _showLoading();
        try {
          localFile = await AvatarStore.downloadToTemp(urlText!,
              memberId: account.memberId);
        } finally {
          _hideLoading();
        }
      }
      try {
        if (!context.mounted) {
          return;
        }
        userController.checkAvatarAccount(account);
        await _uploadForumWithCfFallback(
          context,
          localFile,
          userController,
          account,
          verifyCf: verifyCf,
          syncCf: syncCf,
        );
      } finally {
        if (filePath == null && localFile.isNotEmpty) {
          await io.File(localFile).parent.delete(recursive: true);
        }
      }
    case AvatarTarget.local:
      _showLoading();
      String savedPath;
      try {
        savedPath = filePath != null
            ? await AvatarStore.saveFromFile(filePath,
                memberId: account.memberId)
            : await AvatarStore.saveFromUrl(urlText!,
                memberId: account.memberId);
      } finally {
        _hideLoading();
      }
      userController.setLocalAvatarPath(savedPath, account: account);
      showToast(l10n.avatar_local_success);
  }
}

enum _ReloadNoticeTone { warning, error, cfBlocked }

class _ReloadNotice {
  const _ReloadNotice({
    required this.tone,
    required this.title,
    this.detail,
    this.canRetry = false,
  });

  final _ReloadNoticeTone tone;
  final String title;
  final String? detail;
  final bool canRetry;
}

class _AvatarManageSheet extends StatefulWidget {
  const _AvatarManageSheet({
    required this.controller,
    required this.account,
    required this.onDismissibleChanged,
    this.verifyCf,
    this.syncCf,
  });

  final UserController controller;
  final AvatarAccountToken account;
  final ValueChanged<bool> onDismissibleChanged;
  final Future<CfVerification?> Function()? verifyCf;
  final Future<void> Function(CfVerification)? syncCf;

  @override
  State<_AvatarManageSheet> createState() => _AvatarManageSheetState();
}

class _AvatarManageSheetState extends State<_AvatarManageSheet> {
  bool _reloading = false;
  bool _verifyingCf = false;
  bool _closingForAccountChange = false;
  _ReloadNotice? _notice;
  Worker? _userWorker;
  Worker? _reloadingWorker;

  bool get _ctrlReloading =>
      UserController.maybeAvatarReloadingRx(widget.controller)?.value ?? false;

  bool get _busy => _reloading || _verifyingCf || _ctrlReloading;

  @override
  void initState() {
    super.initState();
    final userRx = UserController.maybeUserRx(widget.controller);
    if (userRx != null) {
      _userWorker = ever<User>(userRx, (_) => _handleAccountMutation());
    }
    final reloadingRx =
        UserController.maybeAvatarReloadingRx(widget.controller);
    if (reloadingRx != null) {
      _reloadingWorker = ever<bool>(reloadingRx, (_) => _syncDismissible());
    }
  }

  @override
  void dispose() {
    _userWorker?.dispose();
    _userWorker = null;
    _reloadingWorker?.dispose();
    _reloadingWorker = null;
    super.dispose();
  }

  bool _isAccountStillValid() {
    try {
      widget.controller.checkAvatarAccount(widget.account);
      return true;
    } catch (_) {
      return false;
    }
  }

  void _dismissOwnSheet() {
    if (!mounted) {
      return;
    }
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) {
      return;
    }
    widget.onDismissibleChanged(true);
    final navigator = Navigator.of(context);
    if (route.isCurrent) {
      navigator.pop();
    } else {
      navigator.removeRoute(route);
    }
  }

  void _handleAccountMutation() {
    if (!mounted || _closingForAccountChange || _isAccountStillValid()) {
      return;
    }
    _closingForAccountChange = true;
    _reloading = false;
    _verifyingCf = false;
    _dismissOwnSheet();
  }

  void _syncDismissible() {
    if (!mounted) {
      return;
    }
    widget.onDismissibleChanged(!_busy || _closingForAccountChange);
  }

  void _setReloading(bool value) {
    if (!mounted) {
      return;
    }
    setState(() => _reloading = value);
    _syncDismissible();
  }

  void _setVerifyingCf(bool value) {
    if (!mounted) {
      return;
    }
    setState(() => _verifyingCf = value);
    _syncDismissible();
  }

  Future<void> _handleReloadFromForum() async {
    if (_busy || _closingForAccountChange) {
      return;
    }
    final l10n = L10n.of(context);
    setState(() => _notice = null);
    _setReloading(true);

    try {
      widget.controller.checkAvatarAccount(widget.account);
      final result =
          await widget.controller.reloadForumAvatar(account: widget.account);
      if (!mounted || _closingForAccountChange) {
        if (mounted && !_isAccountStillValid()) {
          _dismissOwnSheet();
        }
        return;
      }
      _applyReloadResult(result, l10n);
    } on EhError catch (error) {
      if (!mounted || _closingForAccountChange) {
        if (mounted && !_isAccountStillValid()) {
          _dismissOwnSheet();
        }
        return;
      }
      if (error.type == EhErrorType.cfBlocked) {
        setState(() {
          _notice = _ReloadNotice(
            tone: _ReloadNoticeTone.cfBlocked,
            title: l10n.avatar_cf_verify_title,
            detail: l10n.avatar_reload_cf_message,
          );
        });
      } else if (_isAccountChangedError(error)) {
        _closingForAccountChange = true;
        _setReloading(false);
        _dismissOwnSheet();
        showToast('$error');
        return;
      } else {
        setState(() {
          _notice = _ReloadNotice(
            tone: _ReloadNoticeTone.error,
            title: l10n.avatar_reload_failed,
            canRetry: true,
          );
        });
      }
    } catch (error) {
      if (!mounted || _closingForAccountChange) {
        if (mounted && !_isAccountStillValid()) {
          _dismissOwnSheet();
        }
        return;
      }
      if (isCfBlockedError(error)) {
        setState(() {
          _notice = _ReloadNotice(
            tone: _ReloadNoticeTone.cfBlocked,
            title: l10n.avatar_cf_verify_title,
            detail: l10n.avatar_reload_cf_message,
          );
        });
      } else {
        setState(() {
          _notice = _ReloadNotice(
            tone: _ReloadNoticeTone.error,
            title: l10n.avatar_reload_failed,
            canRetry: true,
          );
        });
      }
    } finally {
      _setReloading(false);
    }
  }

  Future<void> _handleCfVerifyAndRetry() async {
    if (_busy || _closingForAccountChange) {
      return;
    }
    final l10n = L10n.of(context);
    try {
      widget.controller.checkAvatarAccount(widget.account);
    } catch (error) {
      if (mounted && !_closingForAccountChange) {
        _closingForAccountChange = true;
        _dismissOwnSheet();
        showToast('$error');
      }
      return;
    }

    _setVerifyingCf(true);
    CfVerification? verification;
    try {
      final verifyFn =
          widget.verifyCf ?? () => openCfVerification(acquireExSession: false);
      verification = await verifyFn();
    } catch (_) {
      if (mounted && !_closingForAccountChange && _isAccountStillValid()) {
        setState(() {
          _notice = _ReloadNotice(
            tone: _ReloadNoticeTone.error,
            title: l10n.avatar_reload_failed,
            canRetry: true,
          );
        });
      } else if (mounted && !_isAccountStillValid()) {
        _closingForAccountChange = true;
        _dismissOwnSheet();
      }
      return;
    } finally {
      _setVerifyingCf(false);
    }

    if (!mounted) {
      return;
    }
    if (_closingForAccountChange || !_isAccountStillValid()) {
      _closingForAccountChange = true;
      _dismissOwnSheet();
      return;
    }
    if (verification == null || !verification.isComplete) {
      return;
    }

    setState(() => _notice = null);
    _setReloading(true);
    try {
      final syncFn = widget.syncCf ??
          (CfVerification proof) => applyCfVerification(
                proof,
                checkAccount: () =>
                    widget.controller.checkAvatarAccount(widget.account),
              );
      await syncFn(verification);
      widget.controller.checkAvatarAccount(widget.account);
      final result =
          await widget.controller.reloadForumAvatar(account: widget.account);
      if (!mounted || _closingForAccountChange) {
        if (mounted && !_isAccountStillValid()) {
          _dismissOwnSheet();
        }
        return;
      }
      _applyReloadResult(result, l10n);
    } on EhError catch (error) {
      if (!mounted || _closingForAccountChange) {
        if (mounted && !_isAccountStillValid()) {
          _dismissOwnSheet();
        }
        return;
      }
      if (error.type == EhErrorType.cfBlocked) {
        setState(() {
          _notice = _ReloadNotice(
            tone: _ReloadNoticeTone.error,
            title: l10n.cf_verify_still_blocked,
            canRetry: true,
          );
        });
      } else if (_isAccountChangedError(error)) {
        _closingForAccountChange = true;
        _setReloading(false);
        _dismissOwnSheet();
        showToast('$error');
        return;
      } else {
        setState(() {
          _notice = _ReloadNotice(
            tone: _ReloadNoticeTone.error,
            title: l10n.avatar_reload_failed,
            canRetry: true,
          );
        });
      }
    } catch (error) {
      if (!mounted || _closingForAccountChange) {
        if (mounted && !_isAccountStillValid()) {
          _dismissOwnSheet();
        }
        return;
      }
      setState(() {
        _notice = _ReloadNotice(
          tone: _ReloadNoticeTone.error,
          title: isCfBlockedError(error)
              ? l10n.cf_verify_still_blocked
              : l10n.avatar_reload_failed,
          canRetry: true,
        );
      });
    } finally {
      _setReloading(false);
    }
  }

  void _applyReloadResult(AvatarReloadResult result, L10n l10n) {
    switch (result.status) {
      case AvatarReloadStatus.updated:
        _reloading = false;
        _dismissOwnSheet();
        showToast(l10n.avatar_reload_success);
      case AvatarReloadStatus.forumEmptyKeptLocal:
        setState(() {
          _notice = _ReloadNotice(
            tone: _ReloadNoticeTone.warning,
            title: l10n.avatar_reload_empty_kept_local,
          );
        });
      case AvatarReloadStatus.forumEmptyCleared:
        setState(() {
          _notice = _ReloadNotice(
            tone: _ReloadNoticeTone.warning,
            title: l10n.avatar_reload_empty_cleared,
          );
        });
      case AvatarReloadStatus.superseded:
        break;
    }
  }

  bool _isAccountChangedError(EhError error) {
    final msg = error.message.toLowerCase();
    return msg.contains('account changed') || msg.contains('not logged in');
  }

  Widget _buildBody(
    BuildContext context, {
    required User user,
    required bool isReloading,
  }) {
    final l10n = L10n.of(context);
    final palette = ehTheme.palette;
    final dark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final accent = EhPalette.accent.resolveFrom(context);
    final avatarUrl = user.avatarUrl?.trim() ?? '';
    final isLocal = AvatarStore.isLocalAvatarPath(avatarUrl);
    final isRemote = AvatarStore.isRemoteAvatarUrl(avatarUrl);
    final displayName = (user.nickName?.trim().isNotEmpty ?? false)
        ? user.nickName!.trim()
        : (user.username?.trim().isNotEmpty ?? false)
            ? user.username!.trim()
            : 'E-Hentai';

    final String sourceBadgeText;
    final Color sourceBadgeBg;
    final Color sourceBadgeFg;
    final String previewDesc;
    if (isLocal) {
      sourceBadgeText = l10n.avatar_source_badge_local;
      sourceBadgeBg =
          dark ? const Color(0x29E39A2A) : const Color(0x21E89614);
      sourceBadgeFg =
          dark ? const Color(0xFFF0AE42) : const Color(0xFFB26A00);
      previewDesc = l10n.avatar_preview_desc_local;
    } else if (isRemote) {
      sourceBadgeText = l10n.avatar_source_badge_forum;
      sourceBadgeBg = EhPalette.accentSoft.resolveFrom(context);
      sourceBadgeFg = accent;
      previewDesc = l10n.avatar_preview_desc_forum;
    } else {
      sourceBadgeText = l10n.avatar_source_badge_empty;
      sourceBadgeBg = palette.fill.resolveFrom(context);
      sourceBadgeFg = palette.text2.resolveFrom(context);
      previewDesc = l10n.avatar_preview_desc_empty;
    }

    return PopScope(
      canPop: !isReloading || _closingForAccountChange,
      child: Column(
        key: const ValueKey<String>('avatar-manage-sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
        EhSheetHeader(
          title: l10n.avatar_manage_title,
          canClose: !isReloading,
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // 当前头像预览与来源卡
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: EhSheetGroup.trayColor(context),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: palette.hairline.resolveFrom(context),
                      width: 0.5,
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      SizedBox.square(
                        dimension: 48,
                        child: Stack(
                          alignment: Alignment.center,
                          children: <Widget>[
                            UserAvatarImage(url: avatarUrl, size: 48),
                            if (isReloading)
                              Positioned.fill(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: const Color(0x660E0F12),
                                    border: Border.all(
                                      color: accent,
                                      width: 2,
                                    ),
                                  ),
                                  child: const Center(
                                    child: CupertinoActivityIndicator(
                                      radius: 9,
                                      color: CupertinoColors.white,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: <Widget>[
                                Text(
                                  displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: palette.text1.resolveFrom(context),
                                  ),
                                ),
                                Container(
                                  key: const ValueKey<String>(
                                      'avatar-source-badge'),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: sourceBadgeBg,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    sourceBadgeText,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: sourceBadgeFg,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              isReloading ? l10n.avatar_reloading : previewDesc,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.35,
                                color: palette.text2.resolveFrom(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                if (_notice != null)
                  _ReloadNoticeBanner(
                    notice: _notice!,
                    enabled: !isReloading,
                    onRetry: _handleReloadFromForum,
                    onVerifyCf: _handleCfVerifyAndRetry,
                  ),

                // 分组 1：同步论坛头像
                EhSheetSectionLabel(l10n.avatar_section_sync),
                EhSheetGroup(
                  dividerIndent: 58,
                  children: <Widget>[
                    _AvatarSheetActionRow(
                      key: const ValueKey<String>('avatar-reload-forum-row'),
                      icon: CupertinoIcons.arrow_2_circlepath,
                      label: isReloading
                          ? l10n.avatar_reloading
                          : l10n.avatar_reload_from_forum,
                      subtitle: isLocal
                          ? l10n.avatar_reload_desc_local
                          : l10n.avatar_reload_desc_forum,
                      accentIcon: true,
                      loading: isReloading,
                      enabled: !isReloading,
                      showChevron: !isReloading,
                      onPressed: _handleReloadFromForum,
                    ),
                  ],
                ),

                // 分组 2：更换新头像
                EhSheetSectionLabel(l10n.avatar_section_replace),
                EhSheetGroup(
                  dividerIndent: 58,
                  children: <Widget>[
                    _AvatarSheetActionRow(
                      key: const ValueKey<String>('avatar-source-album-row'),
                      icon: CupertinoIcons.photo_on_rectangle,
                      label: l10n.avatar_from_album,
                      enabled: !isReloading,
                      showChevron: true,
                      onPressed: () =>
                          Navigator.of(context).pop(AvatarSource.album),
                    ),
                    _AvatarSheetActionRow(
                      key: const ValueKey<String>('avatar-source-file-row'),
                      icon: CupertinoIcons.folder,
                      label: l10n.avatar_from_file,
                      enabled: !isReloading,
                      showChevron: true,
                      onPressed: () =>
                          Navigator.of(context).pop(AvatarSource.file),
                    ),
                    _AvatarSheetActionRow(
                      key: const ValueKey<String>('avatar-source-url-row'),
                      icon: CupertinoIcons.link,
                      label: l10n.avatar_from_url,
                      enabled: !isReloading,
                      showChevron: true,
                      onPressed: () =>
                          Navigator.of(context).pop(AvatarSource.url),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userRx = UserController.maybeUserRx(widget.controller);
    final reloadingRx = UserController.maybeAvatarReloadingRx(widget.controller);
    if (userRx == null && reloadingRx == null) {
      return _buildBody(
        context,
        user: kDefUser,
        isReloading: _busy,
      );
    }
    return Obx(() {
      final user = userRx?.value ?? kDefUser;
      final ctrlReloading = reloadingRx?.value ?? false;
      return _buildBody(
        context,
        user: user,
        isReloading: _busy || ctrlReloading,
      );
    });
  }
}

class _ReloadNoticeBanner extends StatelessWidget {
  const _ReloadNoticeBanner({
    required this.notice,
    required this.enabled,
    required this.onRetry,
    required this.onVerifyCf,
  });

  final _ReloadNotice notice;
  final bool enabled;
  final VoidCallback onRetry;
  final VoidCallback onVerifyCf;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final palette = ehTheme.palette;
    final dark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final accent = EhPalette.accent.resolveFrom(context);
    final onAccent = EhPalette.onAccent.resolveFrom(context);

    final Color bg;
    final Color border;
    final Color iconColor;
    final IconData icon;
    switch (notice.tone) {
      case _ReloadNoticeTone.warning:
        bg = dark ? const Color(0x29E39A2A) : const Color(0x1FE89614);
        border = dark ? const Color(0x57E39A2A) : const Color(0x42B26A00);
        iconColor = dark ? const Color(0xFFF0AE42) : const Color(0xFFB26A00);
        icon = CupertinoIcons.exclamationmark_triangle;
      case _ReloadNoticeTone.cfBlocked:
        bg = dark ? const Color(0x29E39A2A) : const Color(0x1FE89614);
        border = dark ? const Color(0x57E39A2A) : const Color(0x42B26A00);
        iconColor = dark ? const Color(0xFFF0AE42) : const Color(0xFFB26A00);
        icon = CupertinoIcons.shield_lefthalf_fill;
      case _ReloadNoticeTone.error:
        bg = dark ? const Color(0x29C9353B) : const Color(0x1CC9353B);
        border = dark ? const Color(0x57E5484D) : const Color(0x42C9353B);
        iconColor = dark ? const Color(0xFFF27478) : const Color(0xFFC9353B);
        icon = CupertinoIcons.exclamationmark_circle;
    }

    return Container(
      key: const ValueKey<String>('avatar-manage-status-banner'),
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 2),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: 0.75),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: EhSvgIcon(icon, size: 17, color: iconColor),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      notice.title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                        color: palette.text1.resolveFrom(context),
                      ),
                    ),
                    if (notice.detail != null &&
                        notice.detail!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 3),
                      Text(
                        notice.detail!,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: palette.text2.resolveFrom(context),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (notice.tone == _ReloadNoticeTone.cfBlocked) ...<Widget>[
            const SizedBox(height: 10),
            Opacity(
              opacity: enabled ? 1 : 0.45,
              child: EhPressable(
                key: const ValueKey<String>('avatar-manage-cf-verify-button'),
                onPressed: enabled ? onVerifyCf : null,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      EhSvgIcon(
                        CupertinoIcons.shield_lefthalf_fill,
                        size: 15,
                        color: onAccent,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          l10n.avatar_verify_and_retry,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: onAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ] else if (notice.canRetry) ...<Widget>[
            const SizedBox(height: 10),
            Opacity(
              opacity: enabled ? 1 : 0.45,
              child: EhPressable(
                key: const ValueKey<String>('avatar-manage-retry-button'),
                onPressed: enabled ? onRetry : null,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      EhSvgIcon(
                        CupertinoIcons.arrow_2_circlepath,
                        size: 15,
                        color: onAccent,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        l10n.avatar_retry,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: onAccent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AvatarTargetSheet extends StatelessWidget {
  const _AvatarTargetSheet({required this.l10n});

  final L10n l10n;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        EhSheetHeader(title: l10n.avatar_target),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 18),
          child: EhSheetGroup(
            dividerIndent: 58,
            children: <Widget>[
              _AvatarSheetActionRow(
                icon: CupertinoIcons.globe,
                label: l10n.avatar_use_forum,
                accentIcon: true,
                showChevron: true,
                onPressed: () =>
                    Navigator.of(context).pop(AvatarTarget.forum),
              ),
              _AvatarSheetActionRow(
                icon: CupertinoIcons.person_crop_circle,
                label: l10n.avatar_use_local,
                showChevron: true,
                onPressed: () =>
                    Navigator.of(context).pop(AvatarTarget.local),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AvatarSheetActionRow extends StatelessWidget {
  const _AvatarSheetActionRow({
    super.key,
    required this.icon,
    required this.label,
    this.subtitle,
    this.accentIcon = false,
    this.loading = false,
    this.enabled = true,
    this.showChevron = false,
    this.onPressed,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final bool accentIcon;
  final bool loading;
  final bool enabled;
  final bool showChevron;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = ehTheme.palette;
    final accent = EhPalette.accent.resolveFrom(context);
    final base = CupertinoTheme.of(context)
        .textTheme
        .textStyle
        .copyWith(letterSpacing: 0);
    final interactive = enabled && !loading && onPressed != null;

    final Widget content = Opacity(
      opacity: enabled || loading ? 1 : 0.42,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: <Widget>[
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: accentIcon
                      ? EhPalette.accentSoft.resolveFrom(context)
                      : palette.fill.resolveFrom(context),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: loading
                    ? CupertinoActivityIndicator(radius: 8, color: accent)
                    : EhSvgIcon(
                        icon,
                        size: 17,
                        color: accentIcon
                            ? accent
                            : palette.text2.resolveFrom(context),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      label,
                      style: base.copyWith(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w500,
                        color: palette.text1.resolveFrom(context),
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: base.copyWith(
                          fontSize: 12,
                          height: 1.35,
                          color: palette.text2.resolveFrom(context),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (showChevron && enabled && !loading) ...<Widget>[
                const SizedBox(width: 8),
                EhSvgIcon(
                  CupertinoIcons.chevron_forward,
                  size: 14,
                  color: palette.text3.resolveFrom(context),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: interactive,
      label: subtitle != null ? '$label, $subtitle' : label,
      excludeSemantics: true,
      onTap: interactive ? onPressed : null,
      child: EhPressable(
        onPressed: interactive ? onPressed : null,
        child: content,
      ),
    );
  }
}

/// 上传头像到论坛；被 Cloudflare 拦截时引导用户在应用内 WebView 完成验证后重试一次
Future<void> _uploadForumWithCfFallback(
  BuildContext context,
  String filePath,
  UserController controller,
  AvatarAccountToken account, {
  Future<CfVerification?> Function()? verifyCf,
  Future<void> Function(CfVerification)? syncCf,
}) async {
  final l10n = L10n.of(context);
  final confirmed = await uploadAvatarWithVerification(
    checkAccount: () => controller.checkAvatarAccount(account),
    upload: () async {
      _showLoading();
      try {
        await controller.uploadForumAvatar(filePath, account: account);
      } finally {
        _hideLoading();
      }
    },
    verify: () async {
      if (!context.mounted) {
        return null;
      }
      final confirmed = await showCupertinoDialog<bool>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) => EhAlertDialog(
          title: Text(l10n.avatar_cf_verify_title),
          content: Text(l10n.avatar_cf_verify_message),
          actions: <CupertinoDialogAction>[
            CupertinoDialogAction(
              child: Text(l10n.cancel),
              onPressed: () => Navigator.pop(dialogContext),
            ),
            CupertinoDialogAction(
              isDefaultAction: true,
              child: Text(l10n.ok),
              onPressed: () => Navigator.pop(dialogContext, true),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) {
        return null;
      }
      controller.checkAvatarAccount(account);
      return (verifyCf ?? () => openCfVerification(acquireExSession: false))();
    },
    synchronize: (verification) => (syncCf ??
        (CfVerification proof) => applyCfVerification(
              proof,
              checkAccount: () => controller.checkAvatarAccount(account),
            ))(verification),
  );
  if (confirmed) {
    showToast(l10n.avatar_upload_success);
  }
}

/// URL 输入弹窗
Future<String?> _inputAvatarUrl(BuildContext context) {
  return showCupertinoDialog<String>(
    context: context,
    barrierDismissible: true,
    builder: (_) => const _AvatarUrlDialog(),
  );
}

class _AvatarUrlDialog extends StatefulWidget {
  const _AvatarUrlDialog();
  @override
  State<_AvatarUrlDialog> createState() => _AvatarUrlDialogState();
}

class _AvatarUrlDialogState extends State<_AvatarUrlDialog> {
  final _textController = TextEditingController();
  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return EhAlertDialog(
      title: Text(l10n.avatar_from_url),
      content: Padding(
        padding: const EdgeInsets.only(top: 14),
        child: CupertinoTextField(
          controller: _textController,
          autofocus: true,
          placeholder: 'https://',
          minLines: 1,
          maxLines: 3,
        ),
      ),
      actions: [
        CupertinoDialogAction(
            child: Text(l10n.cancel), onPressed: () => Navigator.pop(context)),
        CupertinoDialogAction(
            isDefaultAction: true,
            child: Text(l10n.ok),
            onPressed: () =>
                Navigator.pop(context, _textController.text.trim())),
      ],
    );
  }
}

void _showLoading() {
  AppModal.showLoading(
    builder: (_) => Center(
      child: CupertinoPopupSurface(
        child: Container(
          height: 80,
          width: 80,
          alignment: Alignment.center,
          child: const CupertinoActivityIndicator(radius: 20),
        ),
      ),
    ),
  );
}

void _hideLoading() {
  SmartDialog.dismiss(status: SmartStatus.loading);
}
