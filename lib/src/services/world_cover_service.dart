import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'partner_image_service.dart';

/// Cover pipeline: validate → center-crop to 2:1 landscape → 1024×512 PNG.
class WorldCoverService {
  static const allowedExtensions = PartnerImageService.allowedExtensions;
  static const int maxBytes = PartnerImageService.maxBytes;
  static const int targetWidth = 1024;
  static const int targetHeight = 512;

  static Future<Uint8List> process(Uint8List bytes) {
    if (bytes.length > maxBytes) throw const SizeExceededError();
    return compute(_processSync, bytes);
  }

  static Uint8List _processSync(Uint8List bytes) {
    final image = img.decodeImage(bytes);
    if (image == null) throw const InvalidImageError();

    // Center-weighted crop to the 2:1 target ratio, whatever the source
    // orientation, so nothing gets distorted.
    const ratio = targetWidth / targetHeight;
    img.Image cropped;
    if (image.width / image.height > ratio) {
      final cropWidth = (image.height * ratio).round();
      cropped = img.copyCrop(
        image,
        x: (image.width - cropWidth) ~/ 2,
        y: 0,
        width: cropWidth,
        height: image.height,
      );
    } else {
      final cropHeight = (image.width / ratio).round();
      cropped = img.copyCrop(
        image,
        x: 0,
        y: (image.height - cropHeight) ~/ 2,
        width: image.width,
        height: cropHeight,
      );
    }

    final resized = cropped.width > targetWidth
        ? img.copyResize(cropped, width: targetWidth, height: targetHeight)
        : cropped;
    return img.encodePng(resized);
  }
}
