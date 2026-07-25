import 'package:sqlite3/sqlite3.dart';

import '../models/user_profile.dart';
import 'tera_database.dart';

/// Persistence boundary for the single local [UserProfile].
///
/// Abstracted so widget tests can run against [InMemoryProfileStore] without
/// native SQLite binaries.
abstract class ProfileStore {
  UserProfile? load();
  void save(UserProfile profile);
}

class SqliteProfileStore implements ProfileStore {
  SqliteProfileStore(this._db);

  final TeraDatabase _db;

  @override
  UserProfile? load() {
    final rows = _db.db.select(
      'SELECT * FROM user_profiles ORDER BY id LIMIT 1',
    );
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  @override
  void save(UserProfile p) {
    if (p.id == 0) {
      _db.db.execute(
        '''
        INSERT INTO user_profiles
          (uuid, username, age, gender, pronouns, app_theme,
           sharing_mode, notifications_enabled, onboarding_complete,
           seen_release_notes, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          p.uuid,
          p.username,
          p.age,
          p.gender,
          p.pronouns,
          p.appTheme.name,
          p.sharingMode.name,
          p.notificationsEnabled ? 1 : 0,
          p.onboardingComplete ? 1 : 0,
          p.seenReleaseNotes,
          p.createdAt.millisecondsSinceEpoch,
          p.updatedAt.millisecondsSinceEpoch,
        ],
      );
      p.id = _db.db.lastInsertRowId;
    } else {
      _db.db.execute(
        '''
        UPDATE user_profiles SET
          uuid = ?, username = ?, age = ?, gender = ?, pronouns = ?,
          app_theme = ?, sharing_mode = ?,
          notifications_enabled = ?, onboarding_complete = ?,
          seen_release_notes = ?, created_at = ?, updated_at = ?
        WHERE id = ?
        ''',
        [
          p.uuid,
          p.username,
          p.age,
          p.gender,
          p.pronouns,
          p.appTheme.name,
          p.sharingMode.name,
          p.notificationsEnabled ? 1 : 0,
          p.onboardingComplete ? 1 : 0,
          p.seenReleaseNotes,
          p.createdAt.millisecondsSinceEpoch,
          p.updatedAt.millisecondsSinceEpoch,
          p.id,
        ],
      );
    }
  }

  UserProfile _fromRow(Row row) {
    return UserProfile()
      ..id = row['id'] as int
      ..uuid = row['uuid'] as String
      ..username = row['username'] as String
      ..age = row['age'] as int?
      ..gender = row['gender'] as String?
      ..pronouns = row['pronouns'] as String?
      ..appTheme = AppTheme.values.byName(row['app_theme'] as String)
      ..sharingMode = SharingMode.values.byName(row['sharing_mode'] as String)
      ..notificationsEnabled = (row['notifications_enabled'] as int) != 0
      ..onboardingComplete = (row['onboarding_complete'] as int) != 0
      ..seenReleaseNotes = (row['seen_release_notes'] as String?) ?? ''
      ..createdAt = DateTime.fromMillisecondsSinceEpoch(
        row['created_at'] as int,
      )
      ..updatedAt = DateTime.fromMillisecondsSinceEpoch(
        row['updated_at'] as int,
      );
  }
}

class InMemoryProfileStore implements ProfileStore {
  InMemoryProfileStore([this._profile]);

  UserProfile? _profile;

  @override
  UserProfile? load() => _profile;

  @override
  void save(UserProfile profile) {
    if (profile.id == 0) profile.id = 1;
    _profile = profile;
  }
}
