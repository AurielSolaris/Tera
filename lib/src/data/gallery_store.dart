import 'dart:typed_data';

import '../models/gallery_image.dart';
import 'tera_database.dart';

/// Persistence boundary for per-partner gallery images.
abstract class GalleryStore {
  List<GalleryImage> forPartner(int partnerId);
  int save(GalleryImage image);
  void delete(int id);
}

class SqliteGalleryStore implements GalleryStore {
  SqliteGalleryStore(this._db);

  final TeraDatabase _db;

  @override
  List<GalleryImage> forPartner(int partnerId) {
    final rows = _db.db.select(
      'SELECT * FROM gallery_images WHERE partner_id = ? ORDER BY id',
      [partnerId],
    );
    return [
      for (final row in rows)
        GalleryImage()
          ..id = row['id'] as int
          ..partnerId = row['partner_id'] as int
          ..bytes = row['bytes'] as Uint8List
          ..caption = row['caption'] as String?
          ..createdAt = DateTime.fromMillisecondsSinceEpoch(
            row['created_at'] as int,
          ),
    ];
  }

  @override
  int save(GalleryImage image) {
    if (image.id == 0) {
      _db.db.execute(
        'INSERT INTO gallery_images (partner_id, bytes, caption, created_at) '
        'VALUES (?, ?, ?, ?)',
        [
          image.partnerId,
          image.bytes,
          image.caption,
          image.createdAt.millisecondsSinceEpoch,
        ],
      );
      image.id = _db.db.lastInsertRowId;
    } else {
      _db.db.execute(
        'UPDATE gallery_images SET partner_id = ?, bytes = ?, caption = ?, '
        'created_at = ? WHERE id = ?',
        [
          image.partnerId,
          image.bytes,
          image.caption,
          image.createdAt.millisecondsSinceEpoch,
          image.id,
        ],
      );
    }
    return image.id;
  }

  @override
  void delete(int id) {
    _db.db.execute('DELETE FROM gallery_images WHERE id = ?', [id]);
  }
}

class InMemoryGalleryStore implements GalleryStore {
  final Map<int, GalleryImage> _images = {};
  int _nextId = 1;

  @override
  List<GalleryImage> forPartner(int partnerId) =>
      _images.values.where((i) => i.partnerId == partnerId).toList();

  @override
  int save(GalleryImage image) {
    if (image.id == 0) image.id = _nextId++;
    _images[image.id] = image;
    return image.id;
  }

  @override
  void delete(int id) => _images.remove(id);
}
