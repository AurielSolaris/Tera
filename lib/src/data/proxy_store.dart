import 'package:sqlite3/sqlite3.dart';

import '../models/proxy_settings.dart';
import 'tera_database.dart';

/// Persistence boundary for the outbound proxy. One row, id 1.
abstract class ProxyStore {
  ProxySettings load();
  void save(ProxySettings settings);
}

class SqliteProxyStore implements ProxyStore {
  SqliteProxyStore(this._db);

  final TeraDatabase _db;

  @override
  ProxySettings load() {
    final ResultSet rows;
    try {
      rows = _db.db.select('SELECT * FROM proxy_settings WHERE id = 1');
    } on SqliteException {
      // A database restored from a pre-0.3.0 backup that hasn't been through
      // _initialize yet. No table means no proxy.
      return const ProxySettings();
    }
    if (rows.isEmpty) return const ProxySettings();
    final row = rows.first;
    return ProxySettings(
      isEnabled: (row['is_enabled'] as int) != 0,
      host: row['host'] as String,
      port: row['port'] as int,
      username: row['username'] as String?,
      password: row['password'] as String?,
      bypassLocal: (row['bypass_local'] as int) != 0,
      allowBadCertificates: (row['allow_bad_certificates'] as int) != 0,
    );
  }

  @override
  void save(ProxySettings settings) {
    _db.db.execute(
      '''
      INSERT INTO proxy_settings
        (id, is_enabled, host, port, username, password, bypass_local,
         allow_bad_certificates, updated_at)
      VALUES (1, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        is_enabled = excluded.is_enabled,
        host = excluded.host,
        port = excluded.port,
        username = excluded.username,
        password = excluded.password,
        bypass_local = excluded.bypass_local,
        allow_bad_certificates = excluded.allow_bad_certificates,
        updated_at = excluded.updated_at
      ''',
      [
        settings.isEnabled ? 1 : 0,
        settings.host.trim(),
        settings.port,
        (settings.username ?? '').isEmpty ? null : settings.username,
        (settings.password ?? '').isEmpty ? null : settings.password,
        settings.bypassLocal ? 1 : 0,
        settings.allowBadCertificates ? 1 : 0,
        DateTime.now().millisecondsSinceEpoch,
      ],
    );
  }
}

class InMemoryProxyStore implements ProxyStore {
  InMemoryProxyStore([this._settings = const ProxySettings()]);

  ProxySettings _settings;

  @override
  ProxySettings load() => _settings;

  @override
  void save(ProxySettings settings) => _settings = settings;
}
