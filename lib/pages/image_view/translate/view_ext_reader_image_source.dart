import 'dart:io';
import 'dart:typed_data';

import 'package:eros_fe/const/const.dart';
import 'package:eros_fe/models/base/eh_models.dart';
import 'package:eros_fe/pages/gallery/controller/gallery_page_controller.dart';
import 'package:eros_fe/pages/image_view/common.dart';
import 'package:eros_fe/pages/image_view/controller/view_controller.dart';
import 'package:eros_fe/translate/providers/cancel_token_impl.dart';
import 'package:eros_fe/translate/translate.dart';
import 'package:eros_fe/utils/saf_helper.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

/// Matches E-Hentai single-image hrefs such as `/s/<imgkey10>/<gid>-<ser>`.
final RegExp _kEhHrefKeyPattern = RegExp(r'/s/([0-9a-fA-F]{10,})/');

/// Normalizes gallery language metadata (e.g. `"Japanese"`, `"日语"`, `"Chinese"`)
/// into a compact BCP-47 tag suitable for [ImageTranslateHost] checks.
String? normalizeGalleryLanguageTag(String? raw) =>
    normalizeTranslateLanguageTag(raw);

/// Derives a stable [ImageKey] from an E-Hentai image href when available, or
/// falls back to `sha1:<40hex>` over [bytes].
ImageKey deriveTranslateImageKey({String? href, Uint8List? bytes}) {
  if (href != null && href.isNotEmpty) {
    final match = _kEhHrefKeyPattern.firstMatch(href);
    if (match != null) {
      final token = match.group(1)!.toLowerCase();
      return 'eh:${token.substring(0, 10)}';
    }
  }
  if (bytes != null) {
    return 'sha1:${_sha1Hex(bytes)}';
  }
  return 'sha1:${_sha1Hex(Uint8List(0))}';
}

/// Adapts [ViewExtController] to the frozen [ReaderImageSource] contract across
/// network gallery pages, downloaded files (including SAF), and archives.
class ViewExtReaderImageSource implements ReaderImageSource {
  ViewExtReaderImageSource(
    this.controller, {
    @visibleForTesting this.cachedFileResolver,
    @visibleForTesting this.networkBytesLoader,
  });

  final ViewExtController controller;
  @visibleForTesting
  final Future<File?> Function(String url, {String? cacheKey})?
  cachedFileResolver;
  @visibleForTesting
  final Future<Uint8List?> Function(String url, {String? cacheKey})?
  networkBytesLoader;

  @override
  int get fileCount => controller.vState.fileCount;

  /// Returns the 1-based page serials visible in the same spread/group as [ser],
  /// strictly ordered as `[primaryReadingPage, secondaryReadingPage]`.
  ///
  /// Both `leftToRight` and `rightToLeft` double-page views place the first item
  /// of `pagination.imagesForPage(pageIndex)` (the smaller page number) on the
  /// first-read side (`DoublePageView` + `ReaderSpreadLayout(reverse: viewMode
  /// == ViewMode.rightToLeft)` puts the smaller serial on the right screen in
  /// RTL and on the left screen in LTR). Therefore `[smallSer, largeSer]` is
  /// already in reading order under BOTH directions — NEVER reverse it for RTL.
  @override
  List<int> groupOf(int ser) {
    final total = fileCount;
    if (total <= 0) {
      return const <int>[];
    }
    final clampedIndex = (ser - 1).clamp(0, total - 1);
    if (controller.vState.viewMode == ViewMode.topToBottom) {
      return <int>[clampedIndex + 1];
    }
    final pagination = controller.vState.pagination;
    final pageIndex = pagination.pageForImage(clampedIndex);
    final images = pagination.imagesForPage(pageIndex);
    if (images.isEmpty) {
      return <int>[clampedIndex + 1];
    }
    return List<int>.unmodifiable(images.map((index) => index + 1));
  }

  @override
  Future<TranslateImageRef?> resolve(int ser, {CancelToken? cancel}) async {
    if (cancel?.isCancelled == true || ser < 1 || ser > fileCount) {
      return null;
    }
    final state = controller.vState;
    switch (state.loadFrom) {
      case LoadFrom.download:
        return _resolveDownload(ser, cancel: cancel);
      case LoadFrom.archiver:
        return _resolveArchive(ser, cancel: cancel);
      case LoadFrom.gallery:
        return _resolveGallery(ser, cancel: cancel);
    }
  }

  Future<TranslateImageRef?> _resolveDownload(
    int ser, {
    CancelToken? cancel,
  }) async {
    final paths = controller.vState.imagePathList;
    if (ser - 1 < 0 || ser - 1 >= paths.length) {
      return null;
    }
    final path = paths[ser - 1];
    if (path.isEmpty) {
      return null;
    }
    final bytes = await _readLocalPathBytes(path, cancel: cancel);
    if (bytes == null || cancel?.isCancelled == true) {
      return null;
    }
    final size = controller.vState.imageSizeMap[ser];
    return TranslateImageRef(
      ser: ser,
      imageKey: deriveTranslateImageKey(bytes: bytes),
      loadBytes: () async => bytes,
      width: size?.width.round(),
      height: size?.height.round(),
    );
  }

  Future<TranslateImageRef?> _resolveArchive(
    int ser, {
    CancelToken? cancel,
  }) async {
    controller.initArchiveFuture(ser);
    final future = controller.imageArchiveFutureMap[ser];
    if (future == null) {
      return null;
    }
    final File? file = await future;
    if (file == null || cancel?.isCancelled == true || !await file.exists()) {
      return null;
    }
    final bytes = await file.readAsBytes();
    if (cancel?.isCancelled == true) {
      return null;
    }
    final size = controller.vState.imageSizeMap[ser];
    return TranslateImageRef(
      ser: ser,
      imageKey: deriveTranslateImageKey(bytes: bytes),
      loadBytes: () async => bytes,
      width: size?.width.round(),
      height: size?.height.round(),
    );
  }

  Future<TranslateImageRef?> _resolveGallery(
    int ser, {
    CancelToken? cancel,
  }) async {
    GalleryImage? image = controller.vState.imageMap?[ser];
    final bool hasLocalOnCachedMeta =
        image != null &&
        ((image.filePath?.isNotEmpty ?? false) ||
            (image.tempPath?.isNotEmpty ?? false));
    if (image == null ||
        (!hasLocalOnCachedMeta && (image.imageUrl?.isEmpty ?? true))) {
      await controller.initFuture(ser);
      image =
          await (controller.imageFutureMap[ser] ?? controller.fetchImage(ser));
    }
    if (image == null || cancel?.isCancelled == true) {
      return null;
    }

    final localPath = (image.filePath?.isNotEmpty ?? false)
        ? image.filePath!
        : (image.tempPath?.isNotEmpty ?? false)
        ? image.tempPath!
        : null;

    if (localPath != null) {
      final keyFromHref = _tryEhKey(image.href);
      if (keyFromHref != null) {
        return TranslateImageRef(
          ser: ser,
          imageKey: keyFromHref,
          loadBytes: () async {
            final data = await _readLocalPathBytes(localPath);
            if (data == null) {
              throw StateError('Failed to read local image for ser $ser');
            }
            return data;
          },
          width: image.imageWidth?.round(),
          height: image.imageHeight?.round(),
        );
      }
      final bytes = await _readLocalPathBytes(localPath, cancel: cancel);
      if (bytes == null || cancel?.isCancelled == true) {
        return null;
      }
      return TranslateImageRef(
        ser: ser,
        imageKey: deriveTranslateImageKey(bytes: bytes),
        loadBytes: () async => bytes,
        width: image.imageWidth?.round(),
        height: image.imageHeight?.round(),
      );
    }

    final url = image.imageUrl;
    if (url == null || url.isEmpty) {
      return null;
    }
    // Metadata already carries an imageUrl (hot entry / precached): still honor
    // the reader's current-page priority gate before prefetching network bytes.
    final Future<void>? cancelFuture =
        cancel is SimpleCancelToken ? cancel.whenCancelled : null;
    final bool slotAllowed = await controller.waitForPriorityNetworkSlot(
      ser,
      isCancelled: () => cancel?.isCancelled ?? false,
      cancelFuture: cancelFuture,
    );
    if (!slotAllowed || cancel?.isCancelled == true) {
      return null;
    }
    final cacheKey = image.cacheKey;
    final keyFromHref = _tryEhKey(image.href);

    Future<Uint8List> loadNetworkBytes() async {
      if (cancel?.isCancelled == true) {
        throw const TranslateCancelled();
      }
      final File? cached = cachedFileResolver != null
          ? await cachedFileResolver!(url, cacheKey: cacheKey)
          : await getCachedImageFile(url, cacheKey: cacheKey);
      if (cancel?.isCancelled == true) {
        throw const TranslateCancelled();
      }
      if (cached != null && await cached.exists()) {
        if (cancel?.isCancelled == true) {
          throw const TranslateCancelled();
        }
        final bytes = await cached.readAsBytes();
        if (cancel?.isCancelled == true) {
          throw const TranslateCancelled();
        }
        if (bytes.isNotEmpty) {
          return bytes;
        }
      }
      final bool networkAllowed = await controller.waitForPriorityNetworkSlot(
        ser,
        isCancelled: () => cancel?.isCancelled ?? false,
        cancelFuture: cancelFuture,
      );
      if (!networkAllowed || cancel?.isCancelled == true) {
        throw const TranslateCancelled();
      }
      final data = networkBytesLoader != null
          ? await networkBytesLoader!(url, cacheKey: cacheKey)
          : await ExtendedNetworkImageProvider(
              url,
              cache: true,
              cacheKey: cacheKey,
              retries: 2,
              timeRetry: const Duration(seconds: 2),
              timeLimit: const Duration(seconds: 15),
            ).getNetworkImageData();
      if (data == null || data.isEmpty) {
        throw LocalRecognitionFailed(
          'Failed to load network image for page $ser',
        );
      }
      return data;
    }

    if (keyFromHref != null) {
      return TranslateImageRef(
        ser: ser,
        imageKey: keyFromHref,
        loadBytes: loadNetworkBytes,
        width: image.imageWidth?.round(),
        height: image.imageHeight?.round(),
      );
    }

    final bytes = await loadNetworkBytes();
    if (cancel?.isCancelled == true) {
      return null;
    }
    return TranslateImageRef(
      ser: ser,
      imageKey: deriveTranslateImageKey(bytes: bytes),
      loadBytes: () async => bytes,
      width: image.imageWidth?.round(),
      height: image.imageHeight?.round(),
    );
  }

  static Future<Uint8List?> _readLocalPathBytes(
    String path, {
    CancelToken? cancel,
  }) async {
    if (cancel?.isCancelled == true) {
      return null;
    }
    if (path.isContentUri) {
      final cached = await safCacheSingle(Uri.parse(path));
      final cachePath = cached.cachePath;
      if (cachePath == null || cachePath.isEmpty) {
        return null;
      }
      final file = File(cachePath);
      if (!await file.exists()) {
        return null;
      }
      return file.readAsBytes();
    }
    final file = File(path);
    if (!await file.exists()) {
      return null;
    }
    return file.readAsBytes();
  }
}

/// Builds a lazy first-page [GalleryPrewarmRequest] for [GalleryPageController].
///
/// The actual image bytes are only fetched inside `loadBytes` if
/// [ImageTranslateHost.prewarmGallery] decides the gallery qualifies.
GalleryPrewarmRequest? buildGalleryPrewarmRequest(
  GalleryPageController galleryController,
) {
  final provider = galleryController.gState.galleryProvider;
  final gid = provider?.gid;
  if (gid == null || gid.isEmpty) {
    return null;
  }
  final first =
      galleryController.gState.imageMap[1] ??
      (galleryController.gState.images.isNotEmpty
          ? galleryController.gState.images.first
          : null);
  if (first == null) {
    return null;
  }
  final ser = first.ser > 0 ? first.ser : 1;
  final hrefKey = _tryEhKey(first.href);
  if (hrefKey == null &&
      (first.filePath?.isEmpty ?? true) &&
      (first.tempPath?.isEmpty ?? true) &&
      (first.imageUrl?.isEmpty ?? true)) {
    return null;
  }

  Future<Uint8List> loadFirstPageBytes() async {
    GalleryImage? resolved = galleryController.gState.imageMap[ser] ?? first;
    if ((resolved.filePath?.isEmpty ?? true) &&
        (resolved.tempPath?.isEmpty ?? true) &&
        (resolved.imageUrl?.isEmpty ?? true)) {
      resolved = await galleryController.fetchAndParserImageInfo(ser);
    }
    if (resolved == null) {
      throw StateError('Unable to resolve page $ser metadata for prewarm');
    }
    final localPath = (resolved.filePath?.isNotEmpty ?? false)
        ? resolved.filePath!
        : (resolved.tempPath?.isNotEmpty ?? false)
        ? resolved.tempPath!
        : null;
    if (localPath != null) {
      final bytes = await ViewExtReaderImageSource._readLocalPathBytes(
        localPath,
      );
      if (bytes != null) {
        return bytes;
      }
    }
    final url = resolved.imageUrl;
    if (url == null || url.isEmpty) {
      throw StateError('No URL available for page $ser prewarm');
    }
    final File? cached = await getCachedImageFile(
      url,
      cacheKey: resolved.cacheKey,
    );
    if (cached != null && await cached.exists()) {
      return cached.readAsBytes();
    }
    final data = await ExtendedNetworkImageProvider(
      url,
      cache: true,
      cacheKey: resolved.cacheKey,
    ).getNetworkImageData();
    if (data == null) {
      throw StateError('Failed to fetch page $ser bytes for prewarm');
    }
    return data;
  }

  return GalleryPrewarmRequest(
    gid: gid,
    galleryLanguage: normalizeGalleryLanguageTag(provider?.language),
    firstImage: TranslateImageRef(
      ser: ser,
      imageKey: hrefKey ?? 'eh:${gid.padLeft(10, '0').substring(0, 10)}',
      loadBytes: loadFirstPageBytes,
      width: first.imageWidth?.round(),
      height: first.imageHeight?.round(),
    ),
  );
}

ImageKey? _tryEhKey(String? href) {
  if (href == null || href.isEmpty) {
    return null;
  }
  final match = _kEhHrefKeyPattern.firstMatch(href);
  if (match == null) {
    return null;
  }
  return 'eh:${match.group(1)!.toLowerCase().substring(0, 10)}';
}

/// Pure-Dart FIPS 180-4 SHA-1 implementation (avoids touching `pubspec.yaml`
/// dependencies while matching `sha1:<40hex>` contract exactly).
String _sha1Hex(Uint8List data) {
  var h0 = 0x67452301;
  var h1 = 0xEFCDAB89;
  var h2 = 0x98BADCFE;
  var h3 = 0x10325476;
  var h4 = 0xC3D2E1F0;

  final bitLen = data.length * 8;
  final padLen = ((56 - (data.length + 1) % 64) + 64) % 64;
  final totalLen = data.length + 1 + padLen + 8;
  final padded = Uint8List(totalLen);
  padded.setRange(0, data.length, data);
  padded[data.length] = 0x80;

  final bd = ByteData.sublistView(padded);
  // Write 64-bit big-endian bit length safely across web/native ints.
  bd.setUint32(totalLen - 8, (bitLen ~/ 0x100000000) & 0xFFFFFFFF);
  bd.setUint32(totalLen - 4, bitLen & 0xFFFFFFFF);

  final w = Uint32List(80);
  int rotl(int x, int n) => ((x << n) | (x >>> (32 - n))) & 0xFFFFFFFF;

  for (var offset = 0; offset < totalLen; offset += 64) {
    for (var i = 0; i < 16; i++) {
      w[i] = bd.getUint32(offset + i * 4);
    }
    for (var i = 16; i < 80; i++) {
      w[i] = rotl(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
    }

    var a = h0;
    var b = h1;
    var c = h2;
    var d = h3;
    var e = h4;

    for (var i = 0; i < 80; i++) {
      int f;
      int k;
      if (i < 20) {
        f = (b & c) | ((~b & 0xFFFFFFFF) & d);
        k = 0x5A827999;
      } else if (i < 40) {
        f = b ^ c ^ d;
        k = 0x6ED9EBA1;
      } else if (i < 60) {
        f = (b & c) | (b & d) | (c & d);
        k = 0x8F1BBCDC;
      } else {
        f = b ^ c ^ d;
        k = 0xCA62C1D6;
      }
      final temp = (rotl(a, 5) + f + e + k + w[i]) & 0xFFFFFFFF;
      e = d;
      d = c;
      c = rotl(b, 30);
      b = a;
      a = temp;
    }

    h0 = (h0 + a) & 0xFFFFFFFF;
    h1 = (h1 + b) & 0xFFFFFFFF;
    h2 = (h2 + c) & 0xFFFFFFFF;
    h3 = (h3 + d) & 0xFFFFFFFF;
    h4 = (h4 + e) & 0xFFFFFFFF;
  }

  final out = StringBuffer();
  for (final h in <int>[h0, h1, h2, h3, h4]) {
    out.write(h.toRadixString(16).padLeft(8, '0'));
  }
  return out.toString();
}
