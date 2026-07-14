import 'dart:convert';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import '../models/world.dart';
import 'tera_database.dart';

abstract class WorldStore {
  List<World> loadAll();
  int save(World world);
  void delete(int id);
}

class SqliteWorldStore implements WorldStore {
  SqliteWorldStore(this._db);

  final TeraDatabase _db;

  @override
  List<World> loadAll() {
    final rows = _db.db.select('SELECT * FROM worlds');
    return [for (final row in rows) _fromRow(row)];
  }

  @override
  int save(World w) {
    final values = [
      w.userUuid,
      w.name,
      w.subtitle,
      w.shorthand,
      w.worldType,
      w.creator,
      w.age,
      w.description,
      w.coverImage,
      w.notes,
      jsonEncode(w.linkedPartnerIds),
      jsonEncode(w.linkedEntityIds),
      jsonEncode(w.linkedLoreIds),
      jsonEncode(w.tags),
      w.isPinned ? 1 : 0,
      w.createdAt.millisecondsSinceEpoch,
      w.updatedAt.millisecondsSinceEpoch,
    ];
    if (w.id == 0) {
      _db.db.execute('''
        INSERT INTO worlds
          (user_uuid, name, subtitle, shorthand, world_type, creator, age,
           description, cover_image, notes, linked_partner_ids,
           linked_entity_ids, linked_lore_ids, tags, is_pinned,
           created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''', values);
      w.id = _db.db.lastInsertRowId;
    } else {
      _db.db.execute(
        '''
        UPDATE worlds SET
          user_uuid = ?, name = ?, subtitle = ?, shorthand = ?,
          world_type = ?, creator = ?, age = ?, description = ?,
          cover_image = ?, notes = ?, linked_partner_ids = ?,
          linked_entity_ids = ?, linked_lore_ids = ?, tags = ?,
          is_pinned = ?, created_at = ?, updated_at = ?
        WHERE id = ?
      ''',
        [...values, w.id],
      );
    }
    return w.id;
  }

  @override
  void delete(int id) =>
      _db.db.execute('DELETE FROM worlds WHERE id = ?', [id]);

  World _fromRow(Row row) {
    List<String> list(String column) =>
        (jsonDecode(row[column] as String) as List).cast<String>();
    return World()
      ..id = row['id'] as int
      ..userUuid = row['user_uuid'] as String
      ..name = row['name'] as String
      ..subtitle = row['subtitle'] as String?
      ..shorthand = row['shorthand'] as String?
      ..worldType = row['world_type'] as String?
      ..creator = row['creator'] as String?
      ..age = row['age'] as String?
      ..description = row['description'] as String
      ..coverImage = row['cover_image'] as Uint8List?
      ..notes = row['notes'] as String
      ..linkedPartnerIds = list('linked_partner_ids')
      ..linkedEntityIds = list('linked_entity_ids')
      ..linkedLoreIds = list('linked_lore_ids')
      ..tags = list('tags')
      ..isPinned = (row['is_pinned'] as int) != 0
      ..createdAt = DateTime.fromMillisecondsSinceEpoch(
        row['created_at'] as int,
      )
      ..updatedAt = DateTime.fromMillisecondsSinceEpoch(
        row['updated_at'] as int,
      );
  }
}

class InMemoryWorldStore implements WorldStore {
  final Map<int, World> _worlds = {};
  int _nextId = 1;

  @override
  List<World> loadAll() => _worlds.values.toList();

  @override
  int save(World world) {
    if (world.id == 0) world.id = _nextId++;
    _worlds[world.id] = world;
    return world.id;
  }

  @override
  void delete(int id) => _worlds.remove(id);
}
