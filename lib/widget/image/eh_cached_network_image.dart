import 'dart:async';
import 'dart:io' as io;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:blurhash_ffi/blurhash_ffi.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:eros_fe/common/controller/image_block_controller.dart';
import 'package:eros_fe/index.dart';
import 'package:eros_fe/network/app_dio/dio_file_service.dart';
import 'package:eros_fe/widget/image/rect_image_provider.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/retry.dart' as retry;
import 'package:octo_image/octo_image.dart';

/// Dedicated small in-memory cache of decoded user avatar [ImageInfo] handles.
///
/// Kept independent from Flutter's global [ImageCache] so gallery browsing,
/// reader `clearMemoryImageCache()`, or `RetainedTab` offstage transitions
/// never force the signed-in user's avatar to fall back to a default icon and
/// fade in again when switching to Settings or opening sub-pages.
abstract final class AvatarImagePinCache {
  static const int _capacity = 4;
  static const int _maxEvictedTombstones = 64;
  static final Map<String, ImageInfo> _entries = <String, ImageInfo>{};
  static final Map<String, int> _keyGeneration = <String, int>{};
  static final Set<String> _mirroredVersionedKeys = <String>{};
  static final Map<String, Future<void>> _diskOps = <String, Future<void>>{};
  static final Map<String, int> _activeEvictions = <String, int>{};
  static final Set<String> _evictedVersionedKeys = <String>{};
  static int _generation = 0;
  static int _clearedGeneration = 0;

  static void _markVersionedKeyEvicted(String key) {
    if (key.isEmpty) {
      return;
    }
    _evictedVersionedKeys.remove(key);
    _evictedVersionedKeys.add(key);
    while (_evictedVersionedKeys.length > _maxEvictedTombstones) {
      _evictedVersionedKeys.remove(_evictedVersionedKeys.first);
    }
  }

  static bool contains(String key) => _entries.containsKey(key);

  /// Returns a cloned [ImageInfo] the caller owns and must dispose when done,
  /// or `null` if [key] has not been decoded yet.
  static ImageInfo? acquire(String key) {
    final existing = _entries.remove(key);
    if (existing == null) {
      return null;
    }
    // Refresh LRU order.
    _entries[key] = existing;
    return existing.clone();
  }

  /// Stores a cloned [ImageInfo] under [key], disposing any replaced or evicted
  /// cache-owned handle. Mounted widgets hold their own independent clones.
  static void remember(String key, ImageInfo info) {
    if (key.isEmpty) {
      return;
    }
    final previous = _entries.remove(key);
    previous?.dispose();
    _entries[key] = info.clone();
    while (_entries.length > _capacity) {
      final oldestKey = _entries.keys.first;
      _entries.remove(oldestKey)?.dispose();
    }
  }

  /// Captures a decoded [ImageInfo] from [provider] into [key] without keeping
  /// any lingering stream listeners.
  static void captureFromProvider(String key, ImageProvider provider) {
    if (key.isEmpty) {
      return;
    }
    final startGen = _generation;
    final startKeyGen = _keyGeneration[key] ?? 0;
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    var finished = false;
    void detach() {
      if (finished) {
        return;
      }
      finished = true;
      stream.removeListener(listener);
    }

    listener = ImageStreamListener(
      (ImageInfo info, bool _) {
        detach();
        try {
          final currentKeyGen = _keyGeneration[key] ?? 0;
          if (_clearedGeneration > startGen || currentKeyGen > startKeyGen) {
            return;
          }
          remember(key, info);
        } finally {
          info.dispose();
        }
      },
      onError: (_, _) {
        detach();
      },
    );
    stream.addListener(listener);
  }

  /// Warms [resolvedUrl] from local disk cache (never hits the network) so the
  /// first visit to Settings renders the user's avatar synchronously on frame 0.
  static Future<void> prewarmFromDisk(
    String resolvedUrl, {
    String? cacheKey,
    Future<Uint8List?> Function(String key)? readCachedBytes,
  }) async {
    final trimmed = resolvedUrl.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final isRemote =
        trimmed.startsWith('http://') || trimmed.startsWith('https://');
    final pinKey = isRemote ? (cacheKey ?? trimmed.handleUrl) : 'file:$trimmed';
    if (_entries.containsKey(pinKey)) {
      return;
    }
    final startGen = _generation;
    final startKeyGen = _keyGeneration[pinKey] ?? 0;
    try {
      final Uint8List? bytes;
      if (isRemote) {
        if (readCachedBytes != null) {
          bytes = await readCachedBytes(pinKey);
        } else {
          if (Global.tempPath.isEmpty) {
            return;
          }
          final fileInfo = await imageCacheManager().getFileFromCache(pinKey);
          if (fileInfo == null || !await fileInfo.file.exists()) {
            return;
          }
          bytes = await fileInfo.file.readAsBytes();
        }
      } else {
        final file = io.File(trimmed);
        if (!await file.exists()) {
          return;
        }
        bytes = await file.readAsBytes();
      }
      if (bytes == null || bytes.isEmpty) {
        return;
      }
      final currentKeyGen = _keyGeneration[pinKey] ?? 0;
      if (_clearedGeneration > startGen || currentKeyGen > startKeyGen) {
        return;
      }
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        final frame = await codec.getNextFrame();
        final info = ImageInfo(image: frame.image);
        try {
          final latestKeyGen = _keyGeneration[pinKey] ?? 0;
          if (_clearedGeneration <= startGen && latestKeyGen <= startKeyGen) {
            remember(pinKey, info);
          }
        } finally {
          info.dispose();
        }
      } finally {
        codec.dispose();
      }
    } catch (_) {}
  }

  static Future<void> _enqueueDiskOp(
    String stableKey,
    Future<void> Function() action,
  ) {
    final prev = _diskOps[stableKey] ?? Future<void>.value();
    late final Future<void> next;
    next = prev.catchError((Object _) {}).then((_) => action()).whenComplete(() {
      if (identical(_diskOps[stableKey], next)) {
        _diskOps.remove(stableKey);
      }
    });
    _diskOps[stableKey] = next;
    return next;
  }

  /// Runs a disk cache eviction for [stableKey] (and all related [keys]) inside
  /// the per-key serialized queue while marking [stableKey] as actively
  /// evicting, so no mirror scheduled before or during eviction can write a
  /// stale entry back to [stableKey].
  static Future<void> runDiskEviction({
    required String stableKey,
    required Iterable<String> keys,
    required Future<void> Function() deleteFromDisk,
  }) async {
    keys.forEach(forget);
    for (final key in keys) {
      if (key.isNotEmpty && key != stableKey) {
        _markVersionedKeyEvicted(key);
      }
    }
    _activeEvictions[stableKey] = (_activeEvictions[stableKey] ?? 0) + 1;
    try {
      await _enqueueDiskOp(stableKey, () async {
        await deleteFromDisk();
        keys.forEach(forget);
      });
    } finally {
      final remaining = (_activeEvictions[stableKey] ?? 1) - 1;
      if (remaining <= 0) {
        _activeEvictions.remove(stableKey);
      } else {
        _activeEvictions[stableKey] = remaining;
      }
    }
  }

  /// Retires an obsolete versioned avatar disk key (e.g. from a previous
  /// account session) without touching the stable unversioned entry, and
  /// removes its temporary file from the disk cache if present.
  static Future<void> removeObsoleteVersionedDiskKey(
    String versionedCacheKey, {
    Future<void> Function(String key)? removeEntry,
  }) async {
    final trimmed = versionedCacheKey.trim();
    if (trimmed.isEmpty) {
      return;
    }
    forget(trimmed);
    _markVersionedKeyEvicted(trimmed);
    if (removeEntry == null && Global.tempPath.isEmpty) {
      return;
    }
    final hashIdx = trimmed.lastIndexOf('#v');
    final stableKey = hashIdx > 0 ? trimmed.substring(0, hashIdx) : trimmed;
    if (stableKey == trimmed) {
      return;
    }
    await _enqueueDiskOp(stableKey, () async {
      try {
        if (removeEntry != null) {
          await removeEntry(trimmed);
        } else {
          await imageCacheManager().removeFile(trimmed);
        }
      } catch (_) {}
    });
  }

  /// Mirrors a freshly downloaded versioned avatar entry ([versionedCacheKey],
  /// e.g. `url#v1`) back onto the stable unversioned disk cache key
  /// (`resolvedUrl.handleUrl`) so cold restarts and account switches can
  /// prewarm and render the latest avatar from disk without re-downloading.
  static Future<void> mirrorVersionedDiskEntry({
    required String resolvedUrl,
    required String versionedCacheKey,
    Future<(Uint8List, String)?> Function(String key)? readEntry,
    Future<void> Function(String key, Uint8List bytes, String ext)? writeEntry,
    Future<void> Function(String key)? removeEntry,
  }) async {
    final trimmed = resolvedUrl.trim();
    if (trimmed.isEmpty ||
        (!trimmed.startsWith('http://') && !trimmed.startsWith('https://'))) {
      return;
    }
    final stableKey = trimmed.handleUrl;
    if (versionedCacheKey.isEmpty || versionedCacheKey == stableKey) {
      return;
    }
    if ((_activeEvictions[stableKey] ?? 0) > 0 ||
        _evictedVersionedKeys.contains(versionedCacheKey)) {
      return;
    }
    final useDefaultStore =
        readEntry == null && writeEntry == null && removeEntry == null;
    if (useDefaultStore && Global.tempPath.isEmpty) {
      return;
    }
    if (!_mirroredVersionedKeys.add(versionedCacheKey)) {
      return;
    }
    final startGen = _generation;
    final startVersionKeyGen = _keyGeneration[versionedCacheKey] ?? 0;
    final startStableKeyGen = _keyGeneration[stableKey] ?? 0;

    bool isInvalidated() =>
        (_activeEvictions[stableKey] ?? 0) > 0 ||
        _evictedVersionedKeys.contains(versionedCacheKey) ||
        _clearedGeneration > startGen ||
        (_keyGeneration[versionedCacheKey] ?? 0) > startVersionKeyGen ||
        (_keyGeneration[stableKey] ?? 0) > startStableKeyGen;

    await _enqueueDiskOp(stableKey, () async {
      try {
        if (isInvalidated()) {
          _mirroredVersionedKeys.remove(versionedCacheKey);
          return;
        }
        final (Uint8List, String)? entry;
        if (readEntry != null) {
          entry = await readEntry(versionedCacheKey);
        } else {
          final fileInfo =
              await imageCacheManager().getFileFromCache(versionedCacheKey);
          if (fileInfo == null || !await fileInfo.file.exists()) {
            entry = null;
          } else {
            final bytes = await fileInfo.file.readAsBytes();
            final dot = fileInfo.file.path.lastIndexOf('.');
            final ext = (dot > 0 && dot < fileInfo.file.path.length - 1)
                ? fileInfo.file.path.substring(dot + 1)
                : 'jpg';
            entry = (bytes, ext);
          }
        }
        if (entry == null || entry.$1.isEmpty || isInvalidated()) {
          _mirroredVersionedKeys.remove(versionedCacheKey);
          return;
        }
        if (writeEntry != null) {
          await writeEntry(stableKey, entry.$1, entry.$2);
        } else {
          await imageCacheManager().putFile(
            stableKey,
            entry.$1,
            key: stableKey,
            fileExtension: entry.$2,
          );
        }
        // Re-check after awaiting the write: if forget()/clear()/evict ran while
        // the write was in flight, roll back the stale stable entry immediately.
        // Because _enqueueDiskOp serializes per stableKey, no newer mirror could
        // have written to stableKey yet.
        if (isInvalidated()) {
          _mirroredVersionedKeys.remove(versionedCacheKey);
          if (removeEntry != null) {
            await removeEntry(stableKey);
          } else {
            await imageCacheManager().removeFile(stableKey);
          }
        }
      } catch (_) {
        _mirroredVersionedKeys.remove(versionedCacheKey);
      }
    });
  }

  static void forget(String key) {
    if (key.isEmpty) {
      return;
    }
    _generation++;
    _keyGeneration[key] = _generation;
    _mirroredVersionedKeys.remove(key);
    _entries.remove(key)?.dispose();
  }

  static void forgetPrefix(String prefix) {
    if (prefix.isEmpty) {
      return;
    }
    _generation++;
    final matching =
        _entries.keys.where((k) => k == prefix || k.startsWith(prefix)).toList();
    for (final k in matching) {
      _keyGeneration[k] = _generation;
      _mirroredVersionedKeys.remove(k);
      _entries.remove(k)?.dispose();
    }
    _mirroredVersionedKeys
        .removeWhere((k) => k == prefix || k.startsWith(prefix));
    _keyGeneration[prefix] = _generation;
  }

  static void clear() {
    _generation++;
    _clearedGeneration = _generation;
    _keyGeneration.clear();
    _mirroredVersionedKeys.clear();
    for (final info in _entries.values) {
      info.dispose();
    }
    _entries.clear();
  }

  /// Full state reset including evicted-key tombstones, intended only for
  /// unit test isolation between independent test cases.
  @visibleForTesting
  static void resetForTest() {
    clear();
    _evictedVersionedKeys.clear();
  }
}

/// Images already drawn somewhere, by address. A page that opens on the
/// same picture, like a gallery's detail opened from its list card, can show
/// it in its first frame while its own copy is still decoding.
abstract final class ShownImages {
  static const int _capacity = 48;
  static final Map<String, ImageProvider> _providers = <String, ImageProvider>{};

  static void remember(String url, ImageProvider provider) {
    _providers.remove(url);
    _providers[url] = provider;
    if (_providers.length > _capacity) {
      _providers.remove(_providers.keys.first);
    }
  }

  static ImageProvider? of(String url) => _providers[url];

  static void forget(String url) {
    _providers.remove(url);
  }
}

/// [url] as it is already drawn elsewhere, or nothing.
class ShownImage extends StatelessWidget {
  const ShownImage(
    this.url, {
    super.key,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
  });

  final String url;
  final BoxFit fit;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final provider = ShownImages.of(url.handleUrl);
    if (provider == null) {
      return const SizedBox.expand();
    }
    return Image(
      image: provider,
      fit: fit,
      alignment: alignment,
      width: double.infinity,
      height: double.infinity,
      gaplessPlayback: true,
    );
  }
}

class EhCachedNetworkImage extends StatelessWidget {
  EhCachedNetworkImage({
    super.key,
    required this.imageUrl,
    this.height,
    this.width,
    this.fit,
    this.placeholder,
    this.errorWidget,
    this.progressIndicatorBuilder,
    this.httpHeaders,
    this.onLoadCompleted,
    this.checkPHashHide = false,
    this.checkQRCodeHide = false,
    this.onHideFlagChanged,
    this.ser,
    this.blurHash = false,
    this.sourceRect,
    this.alignment = Alignment.center,
    this.decodeWidth,
    this.fadeInDuration,
    this.fadeOutDuration,
    this.placeholderWhileDecoding = false,
    this.useOldImageOnUrlChange = false,
    this.onImageProviderShown,
    this.cacheKey,
  });

  final String imageUrl;
  final String? cacheKey;
  final double? height;
  final double? width;
  final BoxFit? fit;
  final Map<String, String>? httpHeaders;

  final PlaceholderWidgetBuilder? placeholder;
  final LoadingErrorWidgetBuilder? errorWidget;
  final ProgressIndicatorBuilder? progressIndicatorBuilder;
  final VoidCallback? onLoadCompleted;
  final bool checkPHashHide;
  final bool checkQRCodeHide;
  final ValueChanged<bool>? onHideFlagChanged;

  final bool blurHash;

  final int? ser;

  final Rect? sourceRect;

  final Alignment alignment;

  /// Decode at this width in physical pixels instead of the source size,
  /// so a card-sized cover does not keep a full-size bitmap in memory.
  /// Ignored with [sourceRect], whose crop is in source pixels.
  final int? decodeWidth;

  /// Placeholder-to-image fade; the package default (500ms) when null.
  final Duration? fadeInDuration;

  /// Placeholder fade-out duration; the package default (1000ms) when null.
  final Duration? fadeOutDuration;

  /// Keeps [placeholder] up until the image has decoded, not only until its
  /// file is found. Otherwise nothing is drawn in between, for a frame or
  /// more, and the image pops in.
  ///
  /// The placeholder is taken to be a [ShownImage] of the same address.
  /// When that picture is already drawn somewhere, the image goes in under
  /// it at once and only the placeholder fades: fading both ways would let
  /// the background show through halfway, a dip that reads as a flicker.
  final bool placeholderWhileDecoding;
  final bool useOldImageOnUrlChange;
  final ValueChanged<ImageProvider>? onImageProviderShown;

  final ImageBlockController imageHideController = Get.find();

  bool get _holdsPlaceholder => placeholderWhileDecoding && placeholder != null;

  String get _effectiveCacheKey => cacheKey ?? imageUrl.handleUrl;

  /// The fade of the image under the placeholder.
  Duration? get _imageFadeIn =>
      _holdsPlaceholder && ShownImages.of(_effectiveCacheKey) != null
          ? Duration.zero
          : fadeInDuration;

  Future<bool> _future() async {
    // if (checkPHashHide && checkQRCodeHide) {
    //   return await imageHideController.checkPHashHide(
    //         imageUrl,
    //         sourceRect: sourceRect,
    //       ) ||
    //       await imageHideController.checkQRCodeHide(
    //         imageUrl,
    //         sourceRect: sourceRect,
    //       );
    // }
    // if (checkPHashHide) {
    //   return await imageHideController.checkPHashHide(imageUrl,
    //       sourceRect: sourceRect);
    // } else {
    //   return await imageHideController.checkQRCodeHide(imageUrl,
    //       sourceRect: sourceRect);
    // }
    bool result = false;
    if (checkPHashHide) {
      result = await imageHideController.checkPHashHide(imageUrl,
          sourceRect: sourceRect);
    }
    if (checkQRCodeHide) {
      result = await imageHideController.checkQRCodeHide(imageUrl,
          sourceRect: sourceRect);
    }
    return result;
  }

  ImageWidgetBuilder get imageWidgetBuilder => (context, imageProvider) {
        if (decodeWidth != null && sourceRect == null) {
          imageProvider = ResizeImage(imageProvider,
              width: decodeWidth, allowUpscaling: false);
        }

        if (blurHash) {
          imageProvider = BlurhashTheImage(imageProvider);
        }

        if (sourceRect != null) {
          logger.t('sourceRect $sourceRect');
          imageProvider = RectImageProvider(
            imageProvider,
            sourceRect!,
          );
        }

        final shown = imageProvider;
        final remembers =
            sourceRect == null && !checkPHashHide && !checkQRCodeHide;
        final holdsPlaceholder = _holdsPlaceholder;
        final octoImage = OctoImage(
          image: shown,
          width: width,
          height: height,
          fit: fit,
          alignment: alignment,
          // Called once the picture is drawn, so only decoded images are
          // offered to other pages.
          imageBuilder: (remembers || onImageProviderShown != null)
              ? (context, child) {
                  if (remembers) {
                    ShownImages.remember(_effectiveCacheKey, shown);
                  }
                  onImageProviderShown?.call(shown);
                  return child;
                }
              : null,
          placeholderBuilder: holdsPlaceholder
              ? (context) => placeholder!(context, imageUrl)
              : null,
          fadeInDuration: holdsPlaceholder ? _imageFadeIn : null,
          fadeOutDuration: holdsPlaceholder
              ? (fadeOutDuration ?? fadeInDuration)
              : null,
        );
        if (checkPHashHide || checkQRCodeHide) {
          return FutureBuilder<bool>(
              future: _future(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.done) {
                  if (snapshot.hasError) {
                    return octoImage;
                  }
                  final showHidePlaceWidget = snapshot.data ?? false;
                  onHideFlagChanged?.call(showHidePlaceWidget);
                  return showHidePlaceWidget
                      ? Center(
                          child: EhSvgIcon(
                            CupertinoIcons.xmark_shield_fill,
                            size: 32,
                            color: CupertinoDynamicColor.resolve(
                                CupertinoColors.systemGrey3, context),
                          ),
                        )
                      : octoImage;
                } else {
                  return placeholder?.call(context, imageUrl) ??
                      Container(
                        alignment: Alignment.center,
                        child: const CupertinoActivityIndicator(),
                      );
                  // return octoImage;
                }
              });
        } else {
          return octoImage;
        }
      };

  @override
  Widget build(BuildContext context) {
    final imgHttpHeaders = {
      'Cookie': Global.profile.user.cookie,
      'Host': Uri.parse(imageUrl).host,
      'User-Agent': EHConst.CHROME_USER_AGENT,
      'Accept-Encoding': 'gzip, deflate, br'
    };
    if (httpHeaders != null) {
      imgHttpHeaders.addAll(httpHeaders!);
    }

    final image = CachedNetworkImage(
      cacheManager: imageCacheManager(ser: ser),
      cacheKey: cacheKey,
      imageBuilder: imageWidgetBuilder,
      httpHeaders: imgHttpHeaders,
      width: width,
      height: height,
      fit: fit,
      imageUrl: imageUrl.handleUrl,
      alignment: alignment,
      placeholder: placeholder,
      errorWidget: errorWidget,
      progressIndicatorBuilder: progressIndicatorBuilder,
      fadeInDuration: _imageFadeIn ?? const Duration(milliseconds: 500),
      fadeOutDuration: fadeOutDuration ?? const Duration(milliseconds: 1000),
      useOldImageOnUrlChange: useOldImageOnUrlChange,
    );

    return image;
  }
}

/// Clears in-memory ([ShownImages], [AvatarImagePinCache], Flutter
/// [ImageCache]) and disk cache entries for [url] (and an optional [cacheKey])
/// so reloading a remote image with the same URL fetches fresh bytes
/// immediately.
Future<void> evictEhCachedImage(
  String url, {
  String? cacheKey,
  int? ser,
}) async {
  final trimmed = url.trim();
  if (trimmed.isEmpty ||
      (!trimmed.startsWith('http://') && !trimmed.startsWith('https://'))) {
    return;
  }
  final resolved = trimmed.handleUrl;
  final keys = <String>{
    trimmed,
    resolved,
    if (cacheKey != null && cacheKey.isNotEmpty) cacheKey,
  };
  keys.forEach(ShownImages.forget);
  final manager = imageCacheManager(ser: ser);
  await AvatarImagePinCache.runDiskEviction(
    stableKey: resolved,
    keys: keys,
    deleteFromDisk: () async {
      for (final key in keys) {
        try {
          await manager.removeFile(key);
        } catch (e) {
          logger.d('evictEhCachedImage removeFile($key) ignored: $e');
        }
        try {
          await CachedNetworkImageProvider(
            resolved,
            cacheKey: key == resolved ? null : key,
            cacheManager: manager,
          ).evict();
        } catch (e) {
          logger.d('evictEhCachedImage provider.evict($key) ignored: $e');
        }
      }
    },
  );
}

final client = retry.RetryClient(
  http.Client(),
);

final imageCacheManagerOld = CacheManager(
  Config(
    'CachedNetworkImage',
    fileService: HttpFileService(
      httpClient: client,
    ),
    // fileService: DioFileService(),
  ),
);

CacheManager? _defaultEhImageCacheManager;

CacheManager imageCacheManager({int? ser}) {
  if (ser == null) {
    return _defaultEhImageCacheManager ??= CacheManager(
      Config(
        'CachedNetworkImage',
        fileService: DioFileService(),
      ),
    );
  }
  return CacheManager(
    Config(
      'CachedNetworkImage',
      fileService: DioFileService(ser: ser),
    ),
  );
}

ImageProvider getEhImageProvider(String url, {int? ser}) {
  return CachedNetworkImageProvider(
    url,
    cacheManager: imageCacheManager(ser: ser),
    // cacheKey: buildImageCacheKey(url),
  );
}
