import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:tera/src/data/tera_database.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('tera_db_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  String p(String name) => '${dir.path}${Platform.pathSeparator}$name';

  test('exportSnapshot + importReplace round-trips data', () {
    final src = TeraDatabase.open(p('src.db'));
    src.db.execute(
      "INSERT INTO user_profiles (uuid, username, app_theme, sharing_mode, "
      "onboarding_complete, created_at, updated_at) "
      "VALUES ('u1','Auriel','sapphireMist','partial',1,0,0)",
    );
    src.db.execute(
      "INSERT INTO partners (user_uuid, name, created_at, updated_at) "
      "VALUES ('u1','Seraph',0,0)",
    );
    src.exportSnapshot(p('snap.db'));
    src.close();

    // A fresh, empty database receives the import.
    final dest = TeraDatabase.open(p('dest.db'));
    expect(dest.db.select('SELECT COUNT(*) AS n FROM partners').first['n'], 0);

    dest.importReplace(p('snap.db'));
    expect(dest.db.select('SELECT name FROM partners').single['name'], 'Seraph');
    expect(
      dest.db.select('SELECT username FROM user_profiles').single['username'],
      'Auriel',
    );
    // Built-ins remain seeded after an import.
    expect(
      dest.db.select('SELECT COUNT(*) AS n FROM relationship_types').first['n']
          as int,
      greaterThanOrEqualTo(6),
    );
    dest.close();
  });

  test('opening a pre-migration database keeps old rows and adds columns', () {
    final oldPath = p('old.db');
    // A database from before the relationship/world columns existed.
    final raw = sqlite3.open(oldPath);
    raw.execute(
      'CREATE TABLE user_profiles (id INTEGER PRIMARY KEY, uuid TEXT NOT NULL '
      'UNIQUE, username TEXT NOT NULL, app_theme TEXT NOT NULL, sharing_mode '
      'TEXT NOT NULL, onboarding_complete INTEGER NOT NULL DEFAULT 0, '
      'created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
    );
    raw.execute(
      'CREATE TABLE partners (id INTEGER PRIMARY KEY, user_uuid TEXT NOT NULL, '
      'name TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER '
      'NOT NULL)',
    );
    raw.execute(
      "INSERT INTO partners (user_uuid, name, created_at, updated_at) "
      "VALUES ('u','Old One',0,0)",
    );
    raw.dispose();

    // Opening through TeraDatabase must migrate additively, not lose the row.
    final db = TeraDatabase.open(oldPath);
    final row = db.db.select('SELECT * FROM partners').single;
    expect(row['name'], 'Old One');
    // Columns added by _migrate now exist with their defaults.
    expect(row['relationship_type_id'], 1);
    expect(row.keys, contains('world_name'));
    expect(row.keys, contains('anniversary'));
    db.close();
  });

  group('0.3.0 migrations are additive', () {
    /// A 0.2.0-shaped database: the tables as they were before gallery
    /// folders, image tags, lore provenance, and the proxy existed.
    String seedPreV3Database(String path) {
      final raw = sqlite3.open(path);
      raw
        ..execute(
          'CREATE TABLE user_profiles (id INTEGER PRIMARY KEY, uuid TEXT NOT '
          'NULL UNIQUE, username TEXT NOT NULL, app_theme TEXT NOT NULL, '
          'sharing_mode TEXT NOT NULL, notifications_enabled INTEGER NOT NULL '
          "DEFAULT 0, onboarding_complete INTEGER NOT NULL DEFAULT 0, "
          "seen_release_notes TEXT NOT NULL DEFAULT '', created_at INTEGER "
          'NOT NULL, updated_at INTEGER NOT NULL)',
        )
        ..execute(
          'CREATE TABLE partners (id INTEGER PRIMARY KEY, user_uuid TEXT NOT '
          'NULL, name TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at '
          'INTEGER NOT NULL)',
        )
        ..execute(
          'CREATE TABLE gallery_images (id INTEGER PRIMARY KEY, partner_id '
          'INTEGER NOT NULL, bytes BLOB NOT NULL, caption TEXT, created_at '
          'INTEGER NOT NULL)',
        )
        ..execute(
          'CREATE TABLE lores (id INTEGER PRIMARY KEY, user_uuid TEXT NOT '
          'NULL, title TEXT NOT NULL, subtitle TEXT, content TEXT NOT NULL '
          "DEFAULT '', format TEXT NOT NULL, entity_id TEXT, partner_id TEXT, "
          'variant_partner_id TEXT, scope TEXT NOT NULL, world_id TEXT, '
          'timeline_date TEXT, chronological_order INTEGER, tags TEXT NOT '
          "NULL DEFAULT '[]', is_pinned INTEGER NOT NULL DEFAULT 0, "
          'created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
        )
        ..execute(
          "INSERT INTO partners (user_uuid, name, created_at, updated_at) "
          "VALUES ('u','Seraph',0,0)",
        )
        ..execute(
          "INSERT INTO gallery_images (partner_id, bytes, caption, created_at) "
          "VALUES (1, X'89504E47', 'An old picture', 0)",
        )
        ..execute(
          "INSERT INTO lores (user_uuid, title, content, format, scope, "
          "created_at, updated_at) "
          "VALUES ('u','An old lore','{}','paragraph','freestanding',0,0)",
        );
      raw.dispose();
      return path;
    }

    test('a 0.2.0 database keeps every row and gains the new columns', () {
      final db = TeraDatabase.open(seedPreV3Database(p('v2.db')));
      addTearDown(db.close);

      // Nothing was lost.
      expect(db.db.select('SELECT name FROM partners').single['name'],
          'Seraph');
      final image = db.db.select('SELECT * FROM gallery_images').single;
      expect(image['caption'], 'An old picture');
      final lore = db.db.select('SELECT * FROM lores').single;
      expect(lore['title'], 'An old lore');

      // The new columns exist, defaulted to how those rows already behaved:
      // no tags, no folder, no source file.
      expect(image['tags'], '[]');
      expect(image['folder_id'], isNull);
      expect(lore['source_file'], isNull);
    });

    test('the new tables appear on an upgraded database', () {
      final db = TeraDatabase.open(seedPreV3Database(p('v2-tables.db')));
      addTearDown(db.close);
      for (final table in ['gallery_folders', 'proxy_settings']) {
        expect(
          db.db
              .select(
                "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
                [table],
              )
              .length,
          1,
          reason: table,
        );
      }
      // An upgraded database has no proxy, which is what it was running with.
      expect(
        db.db.select('SELECT COUNT(*) AS n FROM proxy_settings').first['n'],
        0,
      );
    });

    test('opening twice does not re-apply a migration', () {
      final path = seedPreV3Database(p('twice.db'));
      TeraDatabase.open(path).close();
      final db = TeraDatabase.open(path);
      addTearDown(db.close);
      expect(db.db.select('SELECT COUNT(*) AS n FROM partners').first['n'], 1);
      expect(
        db.db.select('SELECT * FROM gallery_images').single['caption'],
        'An old picture',
      );
    });

    test('importing a 0.2.0 backup upgrades it in place', () {
      // The path a restore takes: an old snapshot replaces a current database.
      final oldSnapshot = seedPreV3Database(p('old-backup.db'));

      final live = TeraDatabase.open(p('live.db'));
      addTearDown(live.close);
      live.importReplace(oldSnapshot);

      // The imported rows are there…
      expect(
        live.db.select('SELECT name FROM partners').single['name'],
        'Seraph',
      );
      // …and the schema has been brought up to 0.3.0 around them.
      final image = live.db.select('SELECT * FROM gallery_images').single;
      expect(image['tags'], '[]');
      expect(image.keys, contains('folder_id'));
      expect(
        live.db.select('SELECT * FROM lores').single.keys,
        contains('source_file'),
      );
      expect(
        live.db
            .select('SELECT COUNT(*) AS n FROM gallery_folders')
            .first['n'],
        0,
      );
    });

    test('a 0.3.0 export still opens as a 0.3.0 database', () {
      final db = TeraDatabase.open(p('round.db'));
      db.db.execute(
        "INSERT INTO partners (user_uuid, name, created_at, updated_at) "
        "VALUES ('u','Seraph',0,0)",
      );
      db.db.execute(
        "INSERT INTO gallery_folders (partner_id, name, created_at) "
        "VALUES (1,'Portraits',0)",
      );
      db.db.execute(
        "INSERT INTO gallery_images (partner_id, bytes, tags, folder_id, "
        "created_at) VALUES (1, X'89504E47', '[\"snow\"]', 1, 0)",
      );
      db.exportSnapshot(p('round-snap.db'));
      db.close();

      final restored = TeraDatabase.open(p('round-dest.db'));
      addTearDown(restored.close);
      restored.importReplace(p('round-snap.db'));

      final image = restored.db.select('SELECT * FROM gallery_images').single;
      expect(image['tags'], '["snow"]');
      expect(image['folder_id'], 1);
      expect(
        restored.db.select('SELECT name FROM gallery_folders').single['name'],
        'Portraits',
      );
    });
  });
}
