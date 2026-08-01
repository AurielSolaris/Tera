import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import '../models/lore.dart';
import 'tera_database.dart';

abstract class LoreStore {
  List<Lore> loadAll();
  int save(Lore lore);
  void delete(int id);
}

class SqliteLoreStore implements LoreStore {
  SqliteLoreStore(this._db);

  final TeraDatabase _db;

  @override
  List<Lore> loadAll() {
    final rows = _db.db.select('SELECT * FROM lores');
    return [for (final row in rows) _fromRow(row)];
  }

  @override
  int save(Lore lore) {
    final values = [
      lore.userUuid,
      lore.title,
      lore.subtitle,
      lore.content,
      lore.format.name,
      lore.entityId,
      lore.partnerId,
      lore.variantPartnerId,
      lore.scope.name,
      lore.worldId,
      lore.timelineDate,
      lore.chronologicalOrder?.millisecondsSinceEpoch,
      jsonEncode(lore.tags),
      lore.isPinned ? 1 : 0,
      lore.sourceFile,
      lore.createdAt.millisecondsSinceEpoch,
      lore.updatedAt.millisecondsSinceEpoch,
    ];
    if (lore.id == 0) {
      _db.db.execute('''
        INSERT INTO lores
          (user_uuid, title, subtitle, content, format, entity_id, partner_id,
           variant_partner_id, scope, world_id, timeline_date,
           chronological_order, tags, is_pinned, source_file, created_at,
           updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''', values);
      lore.id = _db.db.lastInsertRowId;
    } else {
      _db.db.execute(
        '''
        UPDATE lores SET
          user_uuid = ?, title = ?, subtitle = ?, content = ?, format = ?,
          entity_id = ?, partner_id = ?, variant_partner_id = ?, scope = ?,
          world_id = ?, timeline_date = ?, chronological_order = ?, tags = ?,
          is_pinned = ?, source_file = ?, created_at = ?, updated_at = ?
        WHERE id = ?
      ''',
        [...values, lore.id],
      );
    }
    return lore.id;
  }

  @override
  void delete(int id) => _db.db.execute('DELETE FROM lores WHERE id = ?', [id]);

  Lore _fromRow(Row row) {
    final chronologicalOrder = row['chronological_order'] as int?;
    return Lore()
      ..id = row['id'] as int
      ..userUuid = row['user_uuid'] as String
      ..title = row['title'] as String
      ..subtitle = row['subtitle'] as String?
      ..content = row['content'] as String
      ..format = LoreFormat.values.byName(row['format'] as String)
      ..entityId = row['entity_id'] as String?
      ..partnerId = row['partner_id'] as String?
      ..variantPartnerId = row['variant_partner_id'] as String?
      ..scope = LoreScope.values.byName(row['scope'] as String)
      ..worldId = row['world_id'] as String?
      ..timelineDate = row['timeline_date'] as String?
      ..chronologicalOrder = chronologicalOrder == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(chronologicalOrder)
      ..tags = (jsonDecode(row['tags'] as String) as List).cast<String>()
      ..isPinned = (row['is_pinned'] as int) != 0
      ..sourceFile = row['source_file'] as String?
      ..createdAt = DateTime.fromMillisecondsSinceEpoch(
        row['created_at'] as int,
      )
      ..updatedAt = DateTime.fromMillisecondsSinceEpoch(
        row['updated_at'] as int,
      );
  }
}

class InMemoryLoreStore implements LoreStore {
  final Map<int, Lore> _lores = {};
  int _nextId = 1;

  @override
  List<Lore> loadAll() => _lores.values.toList();

  @override
  int save(Lore lore) {
    if (lore.id == 0) lore.id = _nextId++;
    _lores[lore.id] = lore;
    return lore.id;
  }

  @override
  void delete(int id) => _lores.remove(id);
}
