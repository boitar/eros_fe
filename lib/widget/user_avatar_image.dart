import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:eros_fe/common/controller/user_controller.dart';
import 'package:eros_fe/const/eh_palette.dart';
import 'package:eros_fe/debug/offline_avatar.dart';
import 'package:eros_fe/extension.dart';
import 'package:eros_fe/utils/avatar_store.dart';
import 'package:eros_fe/widget/eh_buttons.dart';
import 'package:eros_fe/widget/eh_svg_icon.dart';
import 'package:eros_fe/widget/image/eh_cached_network_image.dart';
import 'package:eros_fe/widget/image/eh_network_image.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';

/// 用户头像显示组件。
/// [url] 为 http(s) 地址时显示网络图，为本地绝对路径时显示文件，
/// 为空或加载失败时显示默认灰色头像图标。
///
/// 当展示的是当前登录用户的头像时，会自动订阅 [UserController.avatarVersion]
/// 以支持同 URL/同路径清除缓存后的即时强制重绘；同时通过 [AvatarImagePinCache]
/// 固定已解码位图，避免切回设置页或打开子页时闪现默认头像占位图标。
class UserAvatarImage extends StatelessWidget {
  const UserAvatarImage({
    super.key,
    required this.url,
    this.size = 40.0,
  });

  final String? url;
  final double size;

  Widget get _defAvatar => FaIcon(
        FontAwesomeIcons.solidCircleUser,
        size: size,
        color: CupertinoColors.systemGrey,
      );

  @override
  Widget build(BuildContext context) {
    final resolved = AvatarStore.resolveLocalPath(url?.trim() ?? '');
    if (resolved.isEmpty) {
      return offlineAvatarPreview(resolved, _defAvatar);
    }
    if (Get.isRegistered<UserController>()) {
      final userCtrl = Get.find<UserController>();
      final versionRx = UserController.maybeAvatarVersionRx(userCtrl);
      if (versionRx != null) {
        if (AvatarStore.isRemoteAvatarUrl(resolved)) {
          return Obx(() {
            final version = versionRx.value;
            final cacheKey =
                userCtrl.avatarCacheKeyFor(resolved, version: version);
            return offlineAvatarPreview(
              resolved,
              _buildNetworkAvatar(
                resolved,
                version: cacheKey != null ? version : 0,
                cacheKey: cacheKey,
              ),
            );
          });
        }
        return Obx(() {
          final version = versionRx.value;
          final activeLocal = AvatarStore.resolveLocalPath(
            UserController.maybeUserRx(userCtrl)?.value.avatarUrl?.trim() ?? '',
          );
          final ownVersion =
              activeLocal.isNotEmpty && activeLocal == resolved ? version : 0;
          return offlineAvatarPreview(
            resolved,
            _buildLocalAvatar(resolved, version: ownVersion),
          );
        });
      }
    }
    return offlineAvatarPreview(resolved, _buildAvatar(context, resolved));
  }

  Widget _buildNetworkAvatar(
    String url, {
    int version = 0,
    String? cacheKey,
  }) {
    return ClipOval(
      child: _PinnedNetworkAvatar(
        key: cacheKey != null
            ? ValueKey<String>('pinned-network-avatar:$cacheKey')
            : (version > 0
                ? ValueKey<String>('pinned-network-avatar:$url#$version')
                : null),
        url: url,
        size: size,
        version: version,
        cacheKey: cacheKey,
        errorWidget: _defAvatar,
      ),
    );
  }

  Widget _buildLocalAvatar(String path, {int version = 0}) {
    return ClipOval(
      child: _PinnedLocalAvatar(
        path: path,
        size: size,
        version: version,
        errorWidget: _defAvatar,
      ),
    );
  }

  Widget _buildAvatar(BuildContext context, String url) {
    if (url.isEmpty) {
      return _defAvatar;
    }

    if (AvatarStore.isRemoteAvatarUrl(url)) {
      return _buildNetworkAvatar(url);
    }

    return _buildLocalAvatar(url);
  }
}

void _disposeImageInfoAfterFrame(ImageInfo? info) {
  if (info == null) {
    return;
  }
  SchedulerBinding.instance.addPostFrameCallback((Duration _) {
    info.dispose();
  });
}

Widget _neutralAvatarLoadingSurface(BuildContext context, double size) {
  return SizedBox.square(
    dimension: size,
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: CupertinoDynamicColor.resolve(EhPalette.graphite.fill, context),
      ),
    ),
  );
}

class _PinnedNetworkAvatar extends StatefulWidget {
  const _PinnedNetworkAvatar({
    super.key,
    required this.url,
    required this.size,
    required this.version,
    required this.cacheKey,
    required this.errorWidget,
  });

  final String url;
  final double size;
  final int version;
  final String? cacheKey;
  final Widget errorWidget;

  @override
  State<_PinnedNetworkAvatar> createState() => _PinnedNetworkAvatarState();
}

class _PinnedNetworkAvatarState extends State<_PinnedNetworkAvatar> {
  ImageInfo? _pinnedInfo;

  String get _pinKey => widget.cacheKey ?? widget.url.handleUrl;

  @override
  void initState() {
    super.initState();
    _pinnedInfo = AvatarImagePinCache.acquire(_pinKey);
  }

  @override
  void didUpdateWidget(covariant _PinnedNetworkAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldKey = oldWidget.cacheKey ?? oldWidget.url.handleUrl;
    if (oldKey != _pinKey) {
      final next = AvatarImagePinCache.acquire(_pinKey);
      _replacePinnedInfo(next);
    } else {
      _pinnedInfo ??= AvatarImagePinCache.acquire(_pinKey);
    }
  }

  void _replacePinnedInfo(ImageInfo? next) {
    final previous = _pinnedInfo;
    _pinnedInfo = next;
    _disposeImageInfoAfterFrame(previous);
  }

  bool _isCurrentVersionedKey(String versionedKey) {
    if (!Get.isRegistered<UserController>()) {
      return true;
    }
    try {
      final userCtrl = Get.find<UserController>();
      return userCtrl.avatarCacheKeyFor(widget.url) == versionedKey;
    } catch (_) {
      return false;
    }
  }

  void _handleProviderShown(ImageProvider provider) {
    final pinKey = _pinKey;
    final versionedKey = widget.cacheKey;
    if (versionedKey != null &&
        versionedKey.isNotEmpty &&
        _isCurrentVersionedKey(versionedKey)) {
      unawaited(
        AvatarImagePinCache.mirrorVersionedDiskEntry(
          resolvedUrl: widget.url,
          versionedCacheKey: versionedKey,
        ),
      );
    }
    if (_pinnedInfo != null && AvatarImagePinCache.contains(pinKey)) {
      return;
    }
    if (!AvatarImagePinCache.contains(pinKey)) {
      AvatarImagePinCache.captureFromProvider(pinKey, provider);
    }
    if (_pinnedInfo == null) {
      final acquired = AvatarImagePinCache.acquire(pinKey);
      if (acquired != null && mounted) {
        _pinnedInfo = acquired;
      } else {
        _disposeImageInfoAfterFrame(acquired);
      }
    }
  }

  @override
  void dispose() {
    _replacePinnedInfo(null);
    super.dispose();
  }

  Widget _buildPlaceholder(BuildContext context, String _) {
    final pinned = _pinnedInfo ?? AvatarImagePinCache.acquire(_pinKey);
    if (pinned != null && !identical(pinned, _pinnedInfo)) {
      _pinnedInfo = pinned;
    }
    if (pinned != null) {
      return RawImage(
        image: pinned.image,
        scale: pinned.scale,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.cover,
      );
    }
    return _neutralAvatarLoadingSurface(context, widget.size);
  }

  @override
  Widget build(BuildContext context) {
    return EhNetworkImage(
      key: widget.cacheKey != null
          ? ValueKey<String>('user-avatar:${widget.cacheKey}')
          : (widget.version > 0
              ? ValueKey<String>('user-avatar:${widget.url}#${widget.version}')
              : null),
      imageUrl: widget.url,
      cacheKey: widget.cacheKey,
      httpHeaders: widget.version > 0
          ? const <String, String>{
              'Cache-Control': 'no-cache',
              'Pragma': 'no-cache',
            }
          : null,
      width: widget.size,
      height: widget.size,
      fit: BoxFit.cover,
      fadeInDuration: Duration.zero,
      fadeOutDuration: Duration.zero,
      placeholderWhileDecoding: true,
      useOldImageOnUrlChange: true,
      onImageProviderShown: _handleProviderShown,
      errorWidget: (_, _, _) => widget.errorWidget,
      placeholder: _buildPlaceholder,
    );
  }
}

class _PinnedLocalAvatar extends StatefulWidget {
  const _PinnedLocalAvatar({
    required this.path,
    required this.size,
    required this.version,
    required this.errorWidget,
  });

  final String path;
  final double size;
  final int version;
  final Widget errorWidget;

  @override
  State<_PinnedLocalAvatar> createState() => _PinnedLocalAvatarState();
}

class _PinnedLocalAvatarState extends State<_PinnedLocalAvatar> {
  ImageInfo? _pinnedInfo;

  String get _pinKey =>
      widget.version > 0 ? 'file:${widget.path}#v${widget.version}' : 'file:${widget.path}';

  @override
  void initState() {
    super.initState();
    _pinnedInfo = AvatarImagePinCache.acquire(_pinKey);
  }

  @override
  void didUpdateWidget(covariant _PinnedLocalAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldKey = oldWidget.version > 0
        ? 'file:${oldWidget.path}#v${oldWidget.version}'
        : 'file:${oldWidget.path}';
    if (oldKey != _pinKey) {
      final next = AvatarImagePinCache.acquire(_pinKey);
      _replacePinnedInfo(next);
    } else {
      _pinnedInfo ??= AvatarImagePinCache.acquire(_pinKey);
    }
  }

  void _replacePinnedInfo(ImageInfo? next) {
    final previous = _pinnedInfo;
    _pinnedInfo = next;
    _disposeImageInfoAfterFrame(previous);
  }

  @override
  void dispose() {
    _replacePinnedInfo(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExtendedImage(
      key: widget.version > 0
          ? ValueKey<String>('local-avatar:${widget.path}#${widget.version}')
          : null,
      width: widget.size,
      height: widget.size,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      image: ExtendedFileImageProvider(File(widget.path)),
      loadStateChanged: (ExtendedImageState state) {
        switch (state.extendedImageLoadState) {
          case LoadState.loading:
            final pinned = _pinnedInfo ?? AvatarImagePinCache.acquire(_pinKey);
            if (pinned != null && !identical(pinned, _pinnedInfo)) {
              _pinnedInfo = pinned;
            }
            if (pinned != null) {
              return RawImage(
                image: pinned.image,
                scale: pinned.scale,
                width: widget.size,
                height: widget.size,
                fit: BoxFit.cover,
              );
            }
            return _neutralAvatarLoadingSurface(context, widget.size);
          case LoadState.completed:
            final info = state.extendedImageInfo;
            if (info != null && !AvatarImagePinCache.contains(_pinKey)) {
              AvatarImagePinCache.remember(_pinKey, info);
            }
            _pinnedInfo ??= AvatarImagePinCache.acquire(_pinKey);
            return null;
          case LoadState.failed:
            return widget.errorWidget;
        }
      },
    );
  }
}

/// 可直接点击触发头像管理的纯净头像交互组件：
/// - 常态下完全不叠加角标，保持头像画面纯净（截图友好）；
/// - 触控热区始终 ≥ 44×44pt，按压给出柔和缩放反馈；
/// - 桌面端（[enableHoverOverlay] = true）仅在鼠标悬停或键盘聚焦时显现轻暗罩；
/// - 仅在 [reloading] 为 true 时于头像边缘短暂绘制加载进度环。
class InteractiveUserAvatar extends StatefulWidget {
  const InteractiveUserAvatar({
    super.key,
    required this.url,
    required this.size,
    required this.onPressed,
    required this.semanticLabel,
    this.reloading = false,
    this.ringPadding = 0,
    this.ringColor,
    this.enableHoverOverlay = false,
  });

  final String? url;
  final double size;
  final VoidCallback? onPressed;
  final String semanticLabel;
  final bool reloading;
  final double ringPadding;
  final Color? ringColor;
  final bool enableHoverOverlay;

  @override
  State<InteractiveUserAvatar> createState() => _InteractiveUserAvatarState();
}

class _InteractiveUserAvatarState extends State<InteractiveUserAvatar>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  bool _focused = false;
  late final AnimationController _spinController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
  }

  @override
  void didUpdateWidget(covariant InteractiveUserAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reloading != widget.reloading) {
      _syncSpin();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncSpin();
  }

  void _syncSpin() {
    final disableAnimations =
        mounted && (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (widget.reloading && !disableAnimations) {
      if (!_spinController.isAnimating) {
        _spinController.repeat();
      }
    } else {
      if (_spinController.isAnimating) {
        _spinController.stop();
      }
      _spinController.value = 0;
    }
  }

  @override
  void dispose() {
    _spinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = EhPalette.accent.resolveFrom(context);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final enabled = widget.onPressed != null && !widget.reloading;
    final showOverlay =
        widget.enableHoverOverlay && (_hovered || _focused) && enabled;
    final double visualDiameter = widget.size + widget.ringPadding * 2;
    final double targetDiameter = math.max(44.0, visualDiameter);

    Widget avatarStack = SizedBox.square(
      dimension: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          UserAvatarImage(url: widget.url, size: widget.size),
          if (widget.enableHoverOverlay)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedOpacity(
                  key: const ValueKey<String>('interactive-avatar-hover-overlay'),
                  duration: disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 130),
                  opacity: showOverlay ? 1 : 0,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0x750E0F12),
                    ),
                    child: Center(
                      child: EhSvgIcon(
                        CupertinoIcons.pencil,
                        size: math.max(15, widget.size * 0.30),
                        color: CupertinoColors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (widget.reloading)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _spinController,
                  builder: (_, _) => CustomPaint(
                    painter: _AvatarReloadRingPainter(
                      progress: _spinController.value,
                      color: accent,
                      staticRing: disableAnimations,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    if (widget.ringPadding > 0 || _focused) {
      avatarStack = Container(
        padding: EdgeInsets.all(widget.ringPadding),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: widget.ringColor,
          border: _focused ? Border.all(color: accent, width: 2) : null,
        ),
        child: avatarStack,
      );
    }

    Widget interactive = ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: targetDiameter,
        minHeight: targetDiameter,
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: EhPressable(
          onPressed: enabled ? widget.onPressed : null,
          borderRadius: BorderRadius.circular(999),
          child: avatarStack,
        ),
      ),
    );

    if (widget.enableHoverOverlay) {
      interactive = FocusableActionDetector(
        enabled: enabled,
        onShowFocusHighlight: (focused) {
          if (_focused != focused) {
            setState(() => _focused = focused);
          }
        },
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (enabled) {
                widget.onPressed?.call();
              }
              return null;
            },
          ),
        },
        child: MouseRegion(
          cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: interactive,
        ),
      );
    }

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel,
      excludeSemantics: true,
      onTap: enabled ? widget.onPressed : null,
      child: interactive,
    );
  }
}

class _AvatarReloadRingPainter extends CustomPainter {
  const _AvatarReloadRingPainter({
    required this.progress,
    required this.color,
    required this.staticRing,
  });

  final double progress;
  final Color color;
  final bool staticRing;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 2.5;
    final rect = Offset.zero & size;
    final deflated = rect.deflate(strokeWidth / 2);
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = color.withValues(alpha: 0.22);
    canvas.drawOval(deflated, trackPaint);

    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = color;
    if (staticRing) {
      canvas.drawArc(deflated, -math.pi / 2, math.pi * 1.5, false, arcPaint);
    } else {
      final start = progress * math.pi * 2 - math.pi / 2;
      canvas.drawArc(deflated, start, math.pi * 1.15, false, arcPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _AvatarReloadRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.staticRing != staticRing;
}
