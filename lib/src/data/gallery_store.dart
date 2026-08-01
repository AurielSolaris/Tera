import 'dart:convert';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import '../models/gallery_folder.dart';
import '../models/gallery_image.dart';
import 'tera_database.dart';

/// Persistence boundary for per-partner gallery images.
abstract class GalleryStore {
  List<GalleryImage> forPartner(int partnerId);
  int save(GalleryImage image);
  void delete(int id);

  /// Moves every image currently in [folderId] to [destinationFolderId].
  /// Used when a folder is deleted so its contents survive it.
  void moveAll(int folderId, int? destinationFolderId);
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
    return [for (final row in rows) _fromRow(row)];
  }

  @override
  int save(GalleryImage image) {
    final values = [
      image.partnerId,
      image.bytes,
      image.caption,
      jsonEncode(image.tags),
      image.folderId,
      image.createdAt.millisecondsSinceEpoch,
    ];
    if (image.id == 0) {
      _db.db.execute(
        'INSERT INTO gallery_images '
        '(partner_id, bytes, caption, tags, folder_id, created_at) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        values,
      );
      image.id = _db.db.lastInsertRowId;
    } else {
      _db.db.execute(
        'UPDATE gallery_images SET partner_id = ?, bytes = ?, caption = ?, '
        'tags = ?, folder_id = ?, created_at = ? WHERE id = ?',
        [...values, image.id],
      );
    }
    return image.id;
  }

  @override
  void delete(int id) {
    _db.db.execute('DELETE FROM gallery_images WHERE id = ?', [id]);
  }

  @override
  void moveAll(int folderId, int? destinationFolderId) {
    _db.db.execute(
      'UPDATE gallery_images SET folder_id = ? WHERE folder_id = ?',
      [destinationFolderId, folderId],
    );
  }

  GalleryImage _fromRow(Row row) {
    return GalleryImage()
      ..id = row['id'] as int
      ..partnerId = row['partner_id'] as int
      ..bytes = row['bytes'] as Uint8List
      ..caption = row['caption'] as String?
      ..tags = _decodeTags(row['tags'])
      ..folderId = row['folder_id'] as int?
      ..createdAt = DateTime.fromMillisecondsSinceEpoch(
        row['created_at'] as int,
      );
  }
}

/// Tolerant of anything a hand-edited or pre-0.3.0 row might hold.
List<String> _decodeTags(Object? raw) {
  if (raw is! String || raw.isEmpty) return [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is List) return decoded.whereType<String>().toList();
  } catch (_) {}
  return [];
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

  @override
  void moveAll(int folderId, int? destinationFolderId) {
    for (final image in _images.values) {
      if (image.folderId == folderId) image.folderId = destinationFolderId;
    }
  }
}

/// Persistence boundary for gallery subfolders.
abstract class GalleryFolderStore {
  List<GalleryFolder> forPartner(int partnerId);
  int save(GalleryFolder folder);

  /// Removes the folder row only. Callers re-parent its children and images
  /// first — nothing inside a folder is ever deleted with it.
  void delete(int id);

  /// Re-parents the direct subfolders of [folderId] to [destinationParentId].
  void reparentChildren(int folderId, int? destinationParentId);
}

class SqliteGalleryFolderStore implements GalleryFolderStore {
  SqliteGalleryFolderStore(this._db);

  final TeraDatabase _db;

  @override
  List<GalleryFolder> forPartner(int partnerId) {
    final rows = _db.db.select(
      'SELECT * FROM gallery_folders WHERE partner_id = ? ORDER BY name',
      [partnerId],
    );
    return [
      for (final row in rows)
        GalleryFolder()
          ..id = row['id'] as int
          ..partnerId = row['partner_id'] as int
          ..parentId = row['parent_id'] as int?
          ..name = row['name'] as String
          ..createdAt = DateTime.fromMillisecondsSinceEpoch(
            row['created_at'] as int,
          ),
    ];
  }

  @override
  int save(GalleryFolder folder) {
    final values = [
      folder.partnerId,
      folder.parentId,
      folder.name,
      folder.createdAt.millisecondsSinceEpoch,
    ];
    if (folder.id == 0) {
      _db.db.execute(
        'INSERT INTO gallery_folders (partner_id, parent_id, name, created_at) '
        'VALUES (?, ?, ?, ?)',
        values,
      );
      folder.id = _db.db.lastInsertRowId;
    } else {
      _db.db.execute(
        'UPDATE gallery_folders SET partner_id = ?, parent_id = ?, name = ?, '
        'created_at = ? WHERE id = ?',
        [...values, folder.id],
      );
    }
    return folder.id;
  }

  @override
  void delete(int id) {
    _db.db.execute('DELETE FROM gallery_folders WHERE id = ?', [id]);
  }

  @override
  void reparentChildren(int folderId, int? destinationParentId) {
    _db.db.execute(
      'UPDATE gallery_folders SET parent_id = ? WHERE parent_id = ?',
      [destinationParentId, folderId],
    );
  }
}

class InMemoryGalleryFolderStore implements GalleryFolderStore {
  final Map<int, GalleryFolder> _folders = {};
  int _nextId = 1;

  @override
  List<GalleryFolder> forPartner(int partnerId) =>
      _folders.values.where((f) => f.partnerId == partnerId).toList();

  @override
  int save(GalleryFolder folder) {
    if (folder.id == 0) folder.id = _nextId++;
    _folders[folder.id] = folder;
    return folder.id;
  }

  @override
  void delete(int id) => _folders.remove(id);

  @override
  void reparentChildren(int folderId, int? destinationParentId) {
    for (final folder in _folders.values) {
      if (folder.parentId == folderId) folder.parentId = destinationParentId;
    }
  }
}
