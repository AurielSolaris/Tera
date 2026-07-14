import 'dart:typed_data';

class GalleryImage {
  /// SQLite rowid. 0 means not yet persisted.
  int id = 0;

  /// Owning Partner.id. Rows cascade-delete with the partner.
  late int partnerId;

  /// Processed image bytes (max 1600px long side).
  late Uint8List bytes;

  String? caption;

  DateTime createdAt = DateTime.now();
}
