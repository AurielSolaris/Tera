import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import '../models/conversation.dart';
import 'tera_database.dart';

/// Persistence boundary for [Conversation] records.
abstract class ConversationStore {
  List<Conversation> loadAll();
  int save(Conversation conversation);
  void delete(int id);
}

/// Persistence boundary for [Message] records.
abstract class MessageStore {
  List<Message> loadForConversation(int conversationId);

  /// Newest message per conversation, for list previews. Keyed by
  /// conversation id; the value list holds the last two messages
  /// (newest last) plus the total count.
  List<Message> loadAll();
  int save(Message message);
  void delete(int id);
  void deleteForConversation(int conversationId);
}

/// Persistence boundary for [AutoReply] records (saved replies).
abstract class AutoReplyStore {
  List<AutoReply> loadAll();
  int save(AutoReply reply);
  void delete(int id);
}

class SqliteConversationStore implements ConversationStore {
  SqliteConversationStore(this._db);

  final TeraDatabase _db;

  @override
  List<Conversation> loadAll() {
    final rows = _db.db.select('SELECT * FROM conversations');
    return [for (final row in rows) _fromRow(row)];
  }

  @override
  int save(Conversation c) {
    final values = [
      c.userUuid,
      c.partnerId,
      c.title,
      c.isAiMode ? 1 : 0,
      c.aiProvider,
      c.aiModel,
      c.systemPrompt,
      c.temperature,
      c.maxResponseTokens,
      jsonEncode(c.tags),
      c.isPinned ? 1 : 0,
      c.lastReadAt?.millisecondsSinceEpoch,
      c.createdAt.millisecondsSinceEpoch,
      c.updatedAt.millisecondsSinceEpoch,
    ];
    if (c.id == 0) {
      _db.db.execute('''
        INSERT INTO conversations
          (user_uuid, partner_id, title, is_ai_mode, ai_provider, ai_model,
           system_prompt, temperature, max_response_tokens, tags, is_pinned,
           last_read_at, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''', values);
      c.id = _db.db.lastInsertRowId;
    } else {
      _db.db.execute(
        '''
        UPDATE conversations SET
          user_uuid = ?, partner_id = ?, title = ?, is_ai_mode = ?,
          ai_provider = ?, ai_model = ?, system_prompt = ?, temperature = ?,
          max_response_tokens = ?, tags = ?, is_pinned = ?, last_read_at = ?,
          created_at = ?, updated_at = ?
        WHERE id = ?
        ''',
        [...values, c.id],
      );
    }
    return c.id;
  }

  @override
  void delete(int id) {
    _db.db.execute('DELETE FROM conversations WHERE id = ?', [id]);
  }

  Conversation _fromRow(Row row) {
    return Conversation()
      ..id = row['id'] as int
      ..userUuid = row['user_uuid'] as String
      ..partnerId = row['partner_id'] as int
      ..title = row['title'] as String
      ..isAiMode = (row['is_ai_mode'] as int) != 0
      ..aiProvider = row['ai_provider'] as String?
      ..aiModel = row['ai_model'] as String?
      ..systemPrompt = row['system_prompt'] as String?
      ..temperature = (row['temperature'] as num).toDouble()
      ..maxResponseTokens = row['max_response_tokens'] as int
      ..tags = (jsonDecode(row['tags'] as String) as List).cast<String>()
      ..isPinned = (row['is_pinned'] as int) != 0
      ..lastReadAt = row['last_read_at'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(row['last_read_at'] as int)
      ..createdAt = DateTime.fromMillisecondsSinceEpoch(
        row['created_at'] as int,
      )
      ..updatedAt = DateTime.fromMillisecondsSinceEpoch(
        row['updated_at'] as int,
      );
  }
}

class SqliteMessageStore implements MessageStore {
  SqliteMessageStore(this._db);

  final TeraDatabase _db;

  @override
  List<Message> loadForConversation(int conversationId) {
    final rows = _db.db.select(
      'SELECT * FROM messages WHERE conversation_id = ? ORDER BY sent_at, id',
      [conversationId],
    );
    return [for (final row in rows) _fromRow(row)];
  }

  @override
  List<Message> loadAll() {
    final rows = _db.db.select('SELECT * FROM messages ORDER BY sent_at, id');
    return [for (final row in rows) _fromRow(row)];
  }

  @override
  int save(Message m) {
    if (m.id == 0) {
      _db.db.execute(
        '''
        INSERT INTO messages
          (conversation_id, sender, content, ai_tokens_used, sent_at)
        VALUES (?, ?, ?, ?, ?)
        ''',
        [
          m.conversationId,
          m.sender.name,
          m.content,
          m.aiTokensUsed,
          m.sentAt.millisecondsSinceEpoch,
        ],
      );
      m.id = _db.db.lastInsertRowId;
    } else {
      _db.db.execute(
        '''
        UPDATE messages SET
          conversation_id = ?, sender = ?, content = ?, ai_tokens_used = ?,
          sent_at = ?
        WHERE id = ?
        ''',
        [
          m.conversationId,
          m.sender.name,
          m.content,
          m.aiTokensUsed,
          m.sentAt.millisecondsSinceEpoch,
          m.id,
        ],
      );
    }
    return m.id;
  }

  @override
  void delete(int id) {
    _db.db.execute('DELETE FROM messages WHERE id = ?', [id]);
  }

  @override
  void deleteForConversation(int conversationId) {
    _db.db.execute('DELETE FROM messages WHERE conversation_id = ?', [
      conversationId,
    ]);
  }

  Message _fromRow(Row row) {
    return Message()
      ..id = row['id'] as int
      ..conversationId = row['conversation_id'] as int
      ..sender = MessageSender.values.byName(row['sender'] as String)
      ..content = row['content'] as String
      ..aiTokensUsed = row['ai_tokens_used'] as int?
      ..sentAt = DateTime.fromMillisecondsSinceEpoch(row['sent_at'] as int);
  }
}

class SqliteAutoReplyStore implements AutoReplyStore {
  SqliteAutoReplyStore(this._db);

  final TeraDatabase _db;

  @override
  List<AutoReply> loadAll() {
    final rows = _db.db.select('SELECT * FROM auto_replies ORDER BY id');
    return [
      for (final row in rows)
        AutoReply()
          ..id = row['id'] as int
          ..partnerId = row['partner_id'] as int
          ..trigger = row['trigger_text'] as String?
          ..reply = row['reply_text'] as String
          ..isEnabled = (row['is_enabled'] as int) != 0
          ..createdAt = DateTime.fromMillisecondsSinceEpoch(
            row['created_at'] as int,
          ),
    ];
  }

  @override
  int save(AutoReply r) {
    if (r.id == 0) {
      _db.db.execute(
        '''
        INSERT INTO auto_replies
          (partner_id, trigger_text, reply_text, is_enabled, created_at)
        VALUES (?, ?, ?, ?, ?)
        ''',
        [
          r.partnerId,
          r.trigger,
          r.reply,
          r.isEnabled ? 1 : 0,
          r.createdAt.millisecondsSinceEpoch,
        ],
      );
      r.id = _db.db.lastInsertRowId;
    } else {
      _db.db.execute(
        '''
        UPDATE auto_replies SET
          partner_id = ?, trigger_text = ?, reply_text = ?, is_enabled = ?,
          created_at = ?
        WHERE id = ?
        ''',
        [
          r.partnerId,
          r.trigger,
          r.reply,
          r.isEnabled ? 1 : 0,
          r.createdAt.millisecondsSinceEpoch,
          r.id,
        ],
      );
    }
    return r.id;
  }

  @override
  void delete(int id) {
    _db.db.execute('DELETE FROM auto_replies WHERE id = ?', [id]);
  }
}

// ── In-memory variants for widget tests ──

class InMemoryConversationStore implements ConversationStore {
  final Map<int, Conversation> _items = {};
  int _nextId = 1;

  @override
  List<Conversation> loadAll() => _items.values.toList();

  @override
  int save(Conversation conversation) {
    if (conversation.id == 0) conversation.id = _nextId++;
    _items[conversation.id] = conversation;
    return conversation.id;
  }

  @override
  void delete(int id) => _items.remove(id);
}

class InMemoryMessageStore implements MessageStore {
  final Map<int, Message> _items = {};
  int _nextId = 1;

  @override
  List<Message> loadAll() {
    final all = _items.values.toList()
      ..sort((a, b) {
        final byTime = a.sentAt.compareTo(b.sentAt);
        return byTime != 0 ? byTime : a.id.compareTo(b.id);
      });
    return all;
  }

  @override
  List<Message> loadForConversation(int conversationId) =>
      loadAll().where((m) => m.conversationId == conversationId).toList();

  @override
  int save(Message message) {
    if (message.id == 0) message.id = _nextId++;
    _items[message.id] = message;
    return message.id;
  }

  @override
  void delete(int id) => _items.remove(id);

  @override
  void deleteForConversation(int conversationId) =>
      _items.removeWhere((_, m) => m.conversationId == conversationId);
}

class InMemoryAutoReplyStore implements AutoReplyStore {
  final Map<int, AutoReply> _items = {};
  int _nextId = 1;

  @override
  List<AutoReply> loadAll() => _items.values.toList();

  @override
  int save(AutoReply reply) {
    if (reply.id == 0) reply.id = _nextId++;
    _items[reply.id] = reply;
    return reply.id;
  }

  @override
  void delete(int id) => _items.remove(id);
}
