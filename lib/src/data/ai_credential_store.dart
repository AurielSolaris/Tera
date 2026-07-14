import '../services/ai_service.dart';
import 'tera_database.dart';

/// One saved credential per provider. [apiKey] may be empty for providers
/// that don't require one (a local llama.cpp server).
class AiCredential {
  AiCredential({required this.provider, this.apiKey = '', this.baseUrl});

  final AiProvider provider;
  String apiKey;

  /// Only meaningful for llama.cpp (any OpenAI-compatible local server).
  String? baseUrl;
}

/// Persistence boundary for BYOK credentials. Keys live only in the local
/// database — Tera has no servers and never transmits them anywhere except
/// directly to the provider the user chose.
abstract class AiCredentialStore {
  List<AiCredential> loadAll();
  void save(AiCredential credential);
  void delete(AiProvider provider);
}

class SqliteAiCredentialStore implements AiCredentialStore {
  SqliteAiCredentialStore(this._db);

  final TeraDatabase _db;

  @override
  List<AiCredential> loadAll() {
    final rows = _db.db.select('SELECT * FROM ai_credentials');
    final result = <AiCredential>[];
    for (final row in rows) {
      final provider = AiProvider.values
          .where((p) => p.name == row['provider'] as String)
          .firstOrNull;
      if (provider == null) continue;
      result.add(
        AiCredential(
          provider: provider,
          apiKey: row['api_key'] as String,
          baseUrl: row['base_url'] as String?,
        ),
      );
    }
    return result;
  }

  @override
  void save(AiCredential c) {
    _db.db.execute(
      '''
      INSERT INTO ai_credentials (provider, api_key, base_url, updated_at)
      VALUES (?, ?, ?, ?)
      ON CONFLICT(provider) DO UPDATE SET
        api_key = excluded.api_key,
        base_url = excluded.base_url,
        updated_at = excluded.updated_at
      ''',
      [
        c.provider.name,
        c.apiKey,
        c.baseUrl,
        DateTime.now().millisecondsSinceEpoch,
      ],
    );
  }

  @override
  void delete(AiProvider provider) {
    _db.db.execute('DELETE FROM ai_credentials WHERE provider = ?', [
      provider.name,
    ]);
  }
}

class InMemoryAiCredentialStore implements AiCredentialStore {
  final Map<AiProvider, AiCredential> _items = {};

  @override
  List<AiCredential> loadAll() => _items.values.toList();

  @override
  void save(AiCredential credential) => _items[credential.provider] =
      credential;

  @override
  void delete(AiProvider provider) => _items.remove(provider);
}
