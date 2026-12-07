import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../contract/models.dart';

/// Utilities for computing canonical [ImageKey] values.
///
/// Prefers `eh:<imgkey10>` parsed from `/s/<imgkey>/<gid>-<ser>` (invariant to
/// E-Hentai resampling), falling back to `sha1:<40hex>` of decoded/raw bytes.
abstract final class ImageKeyUtil {
  static final RegExp _ehHrefPattern = RegExp(
    r'/s/([0-9a-fA-F]{10})/(\d+)-(\d+)',
  );

  static ImageKey? fromHref(String? href) {
    if (href == null || href.isEmpty) {
      return null;
    }
    final match = _ehHrefPattern.firstMatch(href);
    if (match == null) {
      return null;
    }
    final imgKey = match.group(1)!.toLowerCase();
    return 'eh:$imgKey';
  }

  static ImageKey fromBytes(Uint8List bytes) {
    final digest = sha1.convert(bytes);
    return 'sha1:$digest';
  }

  static ImageKey resolve({String? href, Uint8List? bytes}) {
    final fromLink = fromHref(href);
    if (fromLink != null) {
      return fromLink;
    }
    if (bytes != null) {
      return fromBytes(bytes);
    }
    throw ArgumentError(
      'Either a valid EH href or image bytes must be provided',
    );
  }
}
