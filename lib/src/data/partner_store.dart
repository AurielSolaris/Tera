import 'dart:convert';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import '../models/partner.dart';
import 'tera_database.dart';

/// Persistence boundary for [Partner] records. Same pattern as ProfileStore:
/// SQLite-backed in the app, in-memory in widget tests.
abstract class PartnerStore {
  List<Partner> loadAll();
  int save(Partner partner);
  void deleteAll(List<int> ids);
}

class SqlitePartnerStore implements PartnerStore {
  SqlitePartnerStore(this._db);

  final TeraDatabase _db;

  @override
  List<Partner> loadAll() {
    final rows = _db.db.select('SELECT * FROM partners');
    return [for (final row in rows) _fromRow(row)];
  }

  @override
  int save(Partner p) {
    final values = [
      p.userUuid,
      p.name,
      p.displayName,
      p.age,
      p.race,
      p.gender,
      p.pronouns,
      p.description,
      p.avatar,
      p.relationshipTypeId,
      p.anniversary?.millisecondsSinceEpoch,
      p.relationshipLabel,
      p.systemPrompt,
      p.isFavorite ? 1 : 0,
      p.sortOrder,
      jsonEncode(p.tags),
      p.basePartnerId,
      p.variantName,
      p.worldName,
      p.isBasePartner ? 1 : 0,
      p.worldId,
      p.entityId,
      p.createdAt.millisecondsSinceEpoch,
      p.updatedAt.millisecondsSinceEpoch,
    ];
    if (p.id == 0) {
      _db.db.execute('''
        INSERT INTO partners
          (user_uuid, name, display_name, age, race, gender, pronouns,
           description, avatar, relationship_type_id, anniversary,
           relationship_label, system_prompt, is_favorite, sort_order, tags,
           base_partner_id, variant_name, world_name, is_base_partner,
           world_id, entity_id, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?,
                ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''', values);
      p.id = _db.db.lastInsertRowId;
    } else {
      _db.db.execute(
        '''
        UPDATE partners SET
          user_uuid = ?, name = ?, display_name = ?, age = ?, race = ?,
          gender = ?, pronouns = ?, description = ?, avatar = ?,
          relationship_type_id = ?, anniversary = ?, relationship_label = ?,
          system_prompt = ?,
          is_favorite = ?, sort_order = ?, tags = ?, base_partner_id = ?,
          variant_name = ?, world_name = ?, is_base_partner = ?,
          world_id = ?, entity_id = ?, created_at = ?, updated_at = ?
        WHERE id = ?
        ''',
        [...values, p.id],
      );
    }
    return p.id;
  }

  @override
  void deleteAll(List<int> ids) {
    if (ids.isEmpty) return;
    final placeholders = List.filled(ids.length, '?').join(', ');
    _db.db.execute('DELETE FROM partners WHERE id IN ($placeholders)', ids);
  }

  Partner _fromRow(Row row) {
    return Partner()
      ..id = row['id'] as int
      ..userUuid = row['user_uuid'] as String
      ..name = row['name'] as String
      ..displayName = row['display_name'] as String?
      ..age = row['age'] as String?
      ..race = row['race'] as String?
      ..gender = row['gender'] as String?
      ..pronouns = row['pronouns'] as String?
      ..description = row['description'] as String
      ..avatar = row['avatar'] as Uint8List?
      ..relationshipTypeId = row['relationship_type_id'] as int
      ..anniversary = row['anniversary'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(row['anniversary'] as int)
      ..relationshipLabel = row['relationship_label'] as String?
      ..systemPrompt = row['system_prompt'] as String?
      ..isFavorite = (row['is_favorite'] as int) != 0
      ..sortOrder = row['sort_order'] as int
      ..tags = (jsonDecode(row['tags'] as String) as List).cast<String>()
      ..basePartnerId = row['base_partner_id'] as String?
      ..variantName = row['variant_name'] as String?
      ..worldName = row['world_name'] as String?
      ..isBasePartner = (row['is_base_partner'] as int) != 0
      ..worldId = row['world_id'] as String?
      ..entityId = row['entity_id'] as String?
      ..createdAt = DateTime.fromMillisecondsSinceEpoch(
        row['created_at'] as int,
      )
      ..updatedAt = DateTime.fromMillisecondsSinceEpoch(
        row['updated_at'] as int,
      );
  }
}

class InMemoryPartnerStore implements PartnerStore {
  final Map<int, Partner> _partners = {};
  int _nextId = 1;

  @override
  List<Partner> loadAll() => _partners.values.toList();

  @override
  int save(Partner partner) {
    if (partner.id == 0) {
      partner.id = _nextId++;
    }
    _partners[partner.id] = partner;
    return partner.id;
  }

  @override
  void deleteAll(List<int> ids) {
    for (final id in ids) {
      _partners.remove(id);
    }
  }
}
