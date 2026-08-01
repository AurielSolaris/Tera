import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../models/relationship_type.dart';

/// Owns the SQLite handle and schema. All stores share one instance and read
/// through the [db] getter, so a backup import can swap the underlying handle
/// out from under them without any store needing to know.
class TeraDatabase {
  TeraDatabase._(this._db, this.path) {
    _initialize();
  }

  /// Absolute path to the backing file, or ':memory:' for the test database.
  final String path;

  Database _db;

  /// The live handle. Read fresh on every access so it survives an import.
  Database get db => _db;

  /// Creates every table (idempotent), applies additive migrations, and
  /// re-seeds built-ins. Safe to call on both a brand-new file and an
  /// imported one — which is how an older backup gets upgraded in place.
  void _initialize() {
    _db.execute('PRAGMA foreign_keys = ON;');
    _db.execute(_createProfiles);
    _db.execute(_createRelationshipTypes);
    _db.execute(_createPartners);
    _db.execute(_createGalleryFolders);
    _db.execute(_createGallery);
    _db.execute(_createLore);
    _db.execute(_createWorlds);
    _db.execute(_createAlarms);
    _db.execute(_createAlarmLogs);
    _db.execute(_createConversations);
    _db.execute(_createMessages);
    _db.execute(_createAutoReplies);
    _db.execute(_createAiCredentials);
    _db.execute(_createProxySettings);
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

  /// Column names of [table], for guarding additive migrations.
  Set<String> _columnsOf(String table) => db
      .select('PRAGMA table_info($table)')
      .map((row) => row['name'] as String)
      .toSet();

  /// Additive migrations for databases created before a column existed.
  ///
  /// Every step here is additive by hard rule: an older database — including
  /// one restored from an older `.trbz` — is upgraded in place and keeps every
  /// row it already had. Nothing is dropped except columns the app can no
  /// longer satisfy (see yume_type below).
  void _migrate() {
    final columns = _columnsOf('partners');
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

    final profileColumns = _columnsOf('user_profiles');
    if (!profileColumns.contains('notifications_enabled')) {
      db.execute(
        'ALTER TABLE user_profiles '
        'ADD COLUMN notifications_enabled INTEGER NOT NULL DEFAULT 0',
      );
    }
    if (!profileColumns.contains('seen_release_notes')) {
      db.execute(
        "ALTER TABLE user_profiles "
        "ADD COLUMN seen_release_notes TEXT NOT NULL DEFAULT ''",
      );
    }
    // Beta Finalizing § 1: relationship modes moved onto partners; the old
    // NOT NULL column would break inserts if left behind.
    if (profileColumns.contains('yume_type')) {
      db.execute('ALTER TABLE user_profiles DROP COLUMN yume_type');
    }

    // 0.3.0 — gallery organization. Existing images land at the gallery root
    // with no tags, which is exactly how they behaved before folders existed.
    final galleryColumns = _columnsOf('gallery_images');
    if (!galleryColumns.contains('tags')) {
      db.execute(
        "ALTER TABLE gallery_images ADD COLUMN tags TEXT NOT NULL DEFAULT '[]'",
      );
    }
    if (!galleryColumns.contains('folder_id')) {
      // Deliberately not a foreign key: deleting a folder must never cascade
      // into deleting the pictures inside it. A dangling id reads as root.
      db.execute('ALTER TABLE gallery_images ADD COLUMN folder_id INTEGER');
    }

    // 0.3.0 — provenance for lore imported from a PDF or Markdown file.
    // Null on everything written by hand, before and after this release.
    if (!_columnsOf('lores').contains('source_file')) {
      db.execute('ALTER TABLE lores ADD COLUMN source_file TEXT');
    }
  }

  factory TeraDatabase.open(String path) {
    final db = sqlite3.open(path);
    db.execute('PRAGMA journal_mode = WAL;');
    return TeraDatabase._(db, path);
  }

  /// For tests and tooling.
  factory TeraDatabase.inMemory() =>
      TeraDatabase._(sqlite3.openInMemory(), ':memory:');

  void close() => _db.dispose();

  /// Writes a consistent single-file snapshot of the current data to
  /// [destinationPath] (no WAL sidecars), for backup export. Overwrites any
  /// existing file at that path.
  void exportSnapshot(String destinationPath) {
    final out = File(destinationPath);
    if (out.existsSync()) out.deleteSync();
    // VACUUM INTO won't bind a parameter, so quote the path as a literal.
    final quoted = destinationPath.replaceAll("'", "''");
    _db.execute("VACUUM INTO '$quoted'");
  }

  /// Replaces all live data with the database file at [sourcePath], then
  /// re-runs [_initialize] so an older backup is migrated up to the current
  /// schema in place. Callers must reload every provider afterward.
  void importReplace(String sourcePath) {
    if (path == ':memory:') {
      throw StateError('Cannot import into an in-memory database');
    }
    _db.dispose();
    // Drop WAL/SHM sidecars so the reopened DB reads only the imported file.
    for (final suffix in const ['-wal', '-shm']) {
      final sidecar = File('$path$suffix');
      if (sidecar.existsSync()) sidecar.deleteSync();
    }
    File(sourcePath).copySync(path);
    final fresh = sqlite3.open(path);
    fresh.execute('PRAGMA journal_mode = WAL;');
    _db = fresh;
    _initialize();
  }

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
      seen_release_notes TEXT NOT NULL DEFAULT '',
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

  /// Gallery subfolders, one tree per partner. [parent_id] is null at the
  /// root; a nested folder points at its parent and cascades with it, so
  /// deleting a branch never leaves unreachable folders behind. Images are
  /// re-parented rather than deleted — see [_createGallery].
  static const _createGalleryFolders = '''
    CREATE TABLE IF NOT EXISTS gallery_folders (
      id INTEGER PRIMARY KEY,
      partner_id INTEGER NOT NULL
        REFERENCES partners(id) ON DELETE CASCADE,
      parent_id INTEGER
        REFERENCES gallery_folders(id) ON DELETE CASCADE,
      name TEXT NOT NULL,
      created_at INTEGER NOT NULL
    );
  ''';

  /// [folder_id] has no foreign key on purpose: a picture must outlive the
  /// folder it sat in. An id pointing at a folder that no longer exists is
  /// treated as the gallery root.
  static const _createGallery = '''
    CREATE TABLE IF NOT EXISTS gallery_images (
      id INTEGER PRIMARY KEY,
      partner_id INTEGER NOT NULL
        REFERENCES partners(id) ON DELETE CASCADE,
      bytes BLOB NOT NULL,
      caption TEXT,
      tags TEXT NOT NULL DEFAULT '[]',
      folder_id INTEGER,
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
      source_file TEXT,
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

  /// A single row (id 1) holding the outbound HTTP proxy. Absent on every
  /// database written before 0.3.0, which reads back as "no proxy" — the
  /// behaviour those builds already had.
  static const _createProxySettings = '''
    CREATE TABLE IF NOT EXISTS proxy_settings (
      id INTEGER PRIMARY KEY CHECK (id = 1),
      is_enabled INTEGER NOT NULL DEFAULT 0,
      host TEXT NOT NULL DEFAULT '',
      port INTEGER NOT NULL DEFAULT 8080,
      username TEXT,
      password TEXT,
      bypass_local INTEGER NOT NULL DEFAULT 1,
      allow_bad_certificates INTEGER NOT NULL DEFAULT 0,
      updated_at INTEGER NOT NULL DEFAULT 0
    );
  ''';
}
