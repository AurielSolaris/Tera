import 'package:sqlite3/sqlite3.dart';

import '../models/relationship_type.dart';

/// Owns the SQLite handle and schema. All stores share one instance.
class TeraDatabase {
  TeraDatabase._(this.db) {
    db.execute('PRAGMA foreign_keys = ON;');
    db.execute(_createProfiles);
    db.execute(_createRelationshipTypes);
    db.execute(_createPartners);
    db.execute(_createGallery);
    db.execute(_createLore);
    db.execute(_createWorlds);
    db.execute(_createAlarms);
    db.execute(_createAlarmLogs);
    db.execute(_createConversations);
    db.execute(_createMessages);
    db.execute(_createAutoReplies);
    db.execute(_createAiCredentials);
    _migrate();
    _seedRelationshipTypes();
  }

  /// Built-ins are re-inserted by fixed id if missing, so they survive even
  /// a hand-edited database. User rows (id > 6) are never touched.
  void _seedRelationshipTypes() {
    for (final t in builtinRelationshipTypes()) {
      db.execute(
        '''
        INSERT OR IGNORE INTO relationship_types
          (id, name, is_builtin, icon, color, description,
           anniversary_enabled, created_at)
        VALUES (?, ?, 1, ?, ?, ?, ?, ?)
        ''',
        [
          t.id,
          t.name,
          t.icon,
          t.colorKey,
          t.description,
          t.anniversaryEnabled ? 1 : 0,
          t.createdAt.millisecondsSinceEpoch,
        ],
      );
    }
  }

  /// Additive migrations for databases created before a column existed.
  void _migrate() {
    final columns = db
        .select('PRAGMA table_info(partners)')
        .map((row) => row['name'] as String)
        .toSet();
    if (!columns.contains('world_name')) {
      db.execute('ALTER TABLE partners ADD COLUMN world_name TEXT');
    }
    if (!columns.contains('relationship_type_id')) {
      db.execute(
        'ALTER TABLE partners ADD COLUMN relationship_type_id '
        'INTEGER NOT NULL DEFAULT 1',
      );
      db.execute('ALTER TABLE partners ADD COLUMN anniversary INTEGER');
      db.execute('ALTER TABLE partners ADD COLUMN relationship_label TEXT');
      db.execute('ALTER TABLE partners ADD COLUMN system_prompt TEXT');
    }

    final profileColumns = db
        .select('PRAGMA table_info(user_profiles)')
        .map((row) => row['name'] as String)
        .toSet();
    if (!profileColumns.contains('notifications_enabled')) {
      db.execute(
        'ALTER TABLE user_profiles '
        'ADD COLUMN notifications_enabled INTEGER NOT NULL DEFAULT 0',
      );
    }
    // Beta Finalizing § 1: relationship modes moved onto partners; the old
    // NOT NULL column would break inserts if left behind.
    if (profileColumns.contains('yume_type')) {
      db.execute('ALTER TABLE user_profiles DROP COLUMN yume_type');
    }
  }

  factory TeraDatabase.open(String path) {
    final db = sqlite3.open(path);
    db.execute('PRAGMA journal_mode = WAL;');
    return TeraDatabase._(db);
  }

  /// For tests and tooling.
  factory TeraDatabase.inMemory() => TeraDatabase._(sqlite3.openInMemory());

  final Database db;

  void close() => db.dispose();

  static const _createProfiles = '''
    CREATE TABLE IF NOT EXISTS user_profiles (
      id INTEGER PRIMARY KEY,
      uuid TEXT NOT NULL UNIQUE,
      username TEXT NOT NULL,
      age INTEGER,
      gender TEXT,
      pronouns TEXT,
      app_theme TEXT NOT NULL,
      sharing_mode TEXT NOT NULL,
      notifications_enabled INTEGER NOT NULL DEFAULT 0,
      onboarding_complete INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    );
  ''';

  /// Hybrid relationship-type registry: six seeded built-ins (fixed ids 1–6)
  /// plus user-defined rows. Partners reference by id — no FK constraint so
  /// a deleted custom type degrades gracefully to the Monogamy default.
  static const _createRelationshipTypes = '''
    CREATE TABLE IF NOT EXISTS relationship_types (
      id INTEGER PRIMARY KEY,
      name TEXT NOT NULL,
      is_builtin INTEGER NOT NULL DEFAULT 0,
      icon TEXT NOT NULL DEFAULT '',
      color TEXT NOT NULL DEFAULT 'textMuted',
      description TEXT NOT NULL DEFAULT '',
      anniversary_enabled INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL
    );
  ''';

  static const _createPartners = '''
    CREATE TABLE IF NOT EXISTS partners (
      id INTEGER PRIMARY KEY,
      user_uuid TEXT NOT NULL,
      name TEXT NOT NULL,
      display_name TEXT,
      age TEXT,
      race TEXT,
      gender TEXT,
      pronouns TEXT,
      description TEXT NOT NULL DEFAULT '',
      avatar BLOB,
      relationship_type_id INTEGER NOT NULL DEFAULT 1,
      anniversary INTEGER,
      relationship_label TEXT,
      system_prompt TEXT,
      is_favorite INTEGER NOT NULL DEFAULT 0,
      sort_order INTEGER NOT NULL DEFAULT 0,
      tags TEXT NOT NULL DEFAULT '[]',
      base_partner_id TEXT,
      variant_name TEXT,
      world_name TEXT,
      is_base_partner INTEGER NOT NULL DEFAULT 0,
      world_id TEXT,
      entity_id TEXT,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    );
  ''';

  static const _createGallery = '''
    CREATE TABLE IF NOT EXISTS gallery_images (
      id INTEGER PRIMARY KEY,
      partner_id INTEGER NOT NULL
        REFERENCES partners(id) ON DELETE CASCADE,
      bytes BLOB NOT NULL,
      caption TEXT,
      created_at INTEGER NOT NULL
    );
  ''';

  static const _createLore = '''
    CREATE TABLE IF NOT EXISTS lores (
      id INTEGER PRIMARY KEY,
      user_uuid TEXT NOT NULL,
      title TEXT NOT NULL,
      subtitle TEXT,
      content TEXT NOT NULL DEFAULT '',
      format TEXT NOT NULL,
      entity_id TEXT,
      partner_id TEXT,
      variant_partner_id TEXT,
      scope TEXT NOT NULL,
      world_id TEXT,
      timeline_date TEXT,
      chronological_order INTEGER,
      tags TEXT NOT NULL DEFAULT '[]',
      is_pinned INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    );
  ''';

  static const _createWorlds = '''
    CREATE TABLE IF NOT EXISTS worlds (
      id INTEGER PRIMARY KEY,
      user_uuid TEXT NOT NULL,
      name TEXT NOT NULL,
      subtitle TEXT,
      shorthand TEXT,
      world_type TEXT,
      creator TEXT,
      age TEXT,
      description TEXT NOT NULL DEFAULT '',
      cover_image BLOB,
      notes TEXT NOT NULL DEFAULT '',
      linked_partner_ids TEXT NOT NULL DEFAULT '[]',
      linked_entity_ids TEXT NOT NULL DEFAULT '[]',
      linked_lore_ids TEXT NOT NULL DEFAULT '[]',
      tags TEXT NOT NULL DEFAULT '[]',
      is_pinned INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    );
  ''';

  static const _createAlarms = '''
    CREATE TABLE IF NOT EXISTS partner_alarms (
      id INTEGER PRIMARY KEY,
      user_uuid TEXT NOT NULL,
      partner_id INTEGER NOT NULL
        REFERENCES partners(id) ON DELETE CASCADE,
      hour INTEGER NOT NULL,
      minute INTEGER NOT NULL,
      repeat_days TEXT NOT NULL DEFAULT '[true,true,true,true,true,true,true]',
      messages TEXT NOT NULL DEFAULT '[]',
      is_enabled INTEGER NOT NULL DEFAULT 1,
      use_default_fallback INTEGER NOT NULL DEFAULT 1,
      label TEXT,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    );
  ''';

  /// alarm_id is not a foreign key on purpose: deleting an alarm keeps its
  /// wake history. Deleting a partner removes both.
  static const _createAlarmLogs = '''
    CREATE TABLE IF NOT EXISTS alarm_logs (
      id INTEGER PRIMARY KEY,
      alarm_id INTEGER NOT NULL,
      partner_id INTEGER NOT NULL
        REFERENCES partners(id) ON DELETE CASCADE,
      message_sent TEXT NOT NULL,
      fired_at INTEGER NOT NULL,
      dismissed INTEGER NOT NULL DEFAULT 0,
      snoozed INTEGER NOT NULL DEFAULT 0,
      snoozed_until INTEGER
    );
  ''';

  static const _createConversations = '''
    CREATE TABLE IF NOT EXISTS conversations (
      id INTEGER PRIMARY KEY,
      user_uuid TEXT NOT NULL,
      partner_id INTEGER NOT NULL
        REFERENCES partners(id) ON DELETE CASCADE,
      title TEXT NOT NULL DEFAULT '',
      is_ai_mode INTEGER NOT NULL DEFAULT 0,
      ai_provider TEXT,
      ai_model TEXT,
      system_prompt TEXT,
      temperature REAL NOT NULL DEFAULT 0.7,
      max_response_tokens INTEGER NOT NULL DEFAULT 300,
      tags TEXT NOT NULL DEFAULT '[]',
      is_pinned INTEGER NOT NULL DEFAULT 0,
      last_read_at INTEGER,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    );
  ''';

  static const _createMessages = '''
    CREATE TABLE IF NOT EXISTS messages (
      id INTEGER PRIMARY KEY,
      conversation_id INTEGER NOT NULL
        REFERENCES conversations(id) ON DELETE CASCADE,
      sender TEXT NOT NULL,
      content TEXT NOT NULL,
      ai_tokens_used INTEGER,
      sent_at INTEGER NOT NULL
    );
  ''';

  static const _createAutoReplies = '''
    CREATE TABLE IF NOT EXISTS auto_replies (
      id INTEGER PRIMARY KEY,
      partner_id INTEGER NOT NULL
        REFERENCES partners(id) ON DELETE CASCADE,
      trigger_text TEXT,
      reply_text TEXT NOT NULL,
      is_enabled INTEGER NOT NULL DEFAULT 1,
      created_at INTEGER NOT NULL
    );
  ''';

  /// BYOK keys, one row per provider. Local-only: this database never
  /// leaves the device and Tera has no servers.
  static const _createAiCredentials = '''
    CREATE TABLE IF NOT EXISTS ai_credentials (
      provider TEXT PRIMARY KEY,
      api_key TEXT NOT NULL DEFAULT '',
      base_url TEXT,
      updated_at INTEGER NOT NULL
    );
  ''';
}
