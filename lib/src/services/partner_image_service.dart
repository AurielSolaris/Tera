import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

class SizeExceededError implements Exception {
  const SizeExceededError();
}

class InvalidImageError implements Exception {
  const InvalidImageError();
}

/// Avatar import pipeline: validate → center-weighted square crop →
/// resize to 512×512 → re-encode.
///
/// Deviation from spec: `package:image` can decode WebP but not encode it,
/// so processed avatars are stored as PNG (keeps transparency).
class PartnerImageService {
  static const allowedExtensions = ['png', 'jpg', 'jpeg', 'webp'];
  static const int maxBytes = 10 * 1024 * 1024; // 10 MB

  static Future<Uint8List> process(Uint8List bytes) {
    if (bytes.length > maxBytes) throw const SizeExceededError();
    // Decode/encode off the UI thread; a 10 MB image takes a while.
    return compute(_processSync, bytes);
  }

  static Uint8List _processSync(Uint8List bytes) {
    final image = img.decodeImage(bytes);
    if (image == null) throw const InvalidImageError();

    // Smart square crop: center-weighted.
    final size = min(image.width, image.height);
    final cropped = img.copyCrop(
      image,
      x: (image.width - size) ~/ 2,
      y: (image.height - size) ~/ 2,
      width: size,
      height: size,
    );

    final resized = size > 512
        ? img.copyResize(cropped, width: 512, height: 512)
        : cropped;

    return img.encodePng(resized);
  }

  /// Gallery pipeline: validate → cap the long side at 1600px (keeping
  /// aspect) → PNG. Everything Tera stores is PNG.
  static Future<Uint8List> processGallery(Uint8List bytes) {
    if (bytes.length > maxBytes) throw const SizeExceededError();
    return compute(_processGallerySync, bytes);
  }

  static Uint8List _processGallerySync(Uint8List bytes) {
    final image = img.decodeImage(bytes);
    if (image == null) throw const InvalidImageError();

    const maxSide = 1600;
    final img.Image resized;
    if (max(image.width, image.height) <= maxSide) {
      resized = image;
    } else if (image.width >= image.height) {
      resized = img.copyResize(image, width: maxSide);
    } else {
      resized = img.copyResize(image, height: maxSide);
    }

    return img.encodePng(resized);
  }
}
