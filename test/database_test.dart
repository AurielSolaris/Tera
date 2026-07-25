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
}
