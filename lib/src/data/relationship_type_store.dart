import '../models/relationship_type.dart';
import 'tera_database.dart';

/// Persistence boundary for the relationship-type registry.
abstract class RelationshipTypeStore {
  List<RelationshipType> loadAll();
  int save(RelationshipType type);
  void delete(int id);
}

class SqliteRelationshipTypeStore implements RelationshipTypeStore {
  SqliteRelationshipTypeStore(this._db);

  final TeraDatabase _db;

  @override
  List<RelationshipType> loadAll() {
    final rows = _db.db.select('SELECT * FROM relationship_types ORDER BY id');
    return [
      for (final row in rows)
        RelationshipType()
          ..id = row['id'] as int
          ..name = row['name'] as String
          ..isBuiltin = (row['is_builtin'] as int) != 0
          ..icon = row['icon'] as String
          ..colorKey = row['color'] as String
          ..description = row['description'] as String
          ..anniversaryEnabled = (row['anniversary_enabled'] as int) != 0
          ..createdAt = DateTime.fromMillisecondsSinceEpoch(
            row['created_at'] as int,
          ),
    ];
  }

  @override
  int save(RelationshipType t) {
    if (t.id == 0) {
      _db.db.execute(
        '''
        INSERT INTO relationship_types
          (name, is_builtin, icon, color, description, anniversary_enabled,
           created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          t.name,
          t.isBuiltin ? 1 : 0,
          t.icon,
          t.colorKey,
          t.description,
          t.anniversaryEnabled ? 1 : 0,
          t.createdAt.millisecondsSinceEpoch,
        ],
      );
      t.id = _db.db.lastInsertRowId;
    } else {
      _db.db.execute(
        '''
        UPDATE relationship_types SET
          name = ?, is_builtin = ?, icon = ?, color = ?, description = ?,
          anniversary_enabled = ?, created_at = ?
        WHERE id = ?
        ''',
        [
          t.name,
          t.isBuiltin ? 1 : 0,
          t.icon,
          t.colorKey,
          t.description,
          t.anniversaryEnabled ? 1 : 0,
          t.createdAt.millisecondsSinceEpoch,
          t.id,
        ],
      );
    }
    return t.id;
  }

  @override
  void delete(int id) {
    _db.db.execute(
      'DELETE FROM relationship_types WHERE id = ? AND is_builtin = 0',
      [id],
    );
  }
}

/// Pre-seeded with the built-ins, matching what TeraDatabase does.
class InMemoryRelationshipTypeStore implements RelationshipTypeStore {
  InMemoryRelationshipTypeStore() {
    for (final t in builtinRelationshipTypes()) {
      _items[t.id] = t;
    }
  }

  final Map<int, RelationshipType> _items = {};
  int _nextId = 7;

  @override
  List<RelationshipType> loadAll() =>
      _items.values.toList()..sort((a, b) => a.id.compareTo(b.id));

  @override
  int save(RelationshipType type) {
    if (type.id == 0) type.id = _nextId++;
    _items[type.id] = type;
    return type.id;
  }

  @override
  void delete(int id) {
    final type = _items[id];
    if (type != null && !type.isBuiltin) _items.remove(id);
  }
}
