import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/ai_credential_store.dart';
import 'data/message_store.dart';
import 'models/conversation.dart';
import 'proxy_providers.dart';
import 'services/ai_service.dart';
import 'services/proxy_http_client.dart';

/// Overridden in `main()` with SQLite-backed stores (in-memory in tests).
final conversationStoreProvider = Provider<ConversationStore>(
  (ref) =>
      throw UnimplementedError('conversationStoreProvider must be overridden'),
);

final messageStoreProvider = Provider<MessageStore>(
  (ref) => throw UnimplementedError('messageStoreProvider must be overridden'),
);

final autoReplyStoreProvider = Provider<AutoReplyStore>(
  (ref) =>
      throw UnimplementedError('autoReplyStoreProvider must be overridden'),
);

final aiCredentialStoreProvider = Provider<AiCredentialStore>(
  (ref) => throw UnimplementedError(
    'aiCredentialStoreProvider must be overridden',
  ),
);

/// Rebuilt whenever the proxy changes, so a saved proxy takes effect on the
/// next request without restarting the app. The old client is closed with the
/// old provider.
final aiServiceProvider = Provider<AiService>((ref) {
  final client = buildHttpClient(ref.watch(proxySettingsProvider));
  ref.onDispose(client.close);
  return AiService(client: client);
});

// ── Conversations ──

final conversationsProvider =
    NotifierProvider<ConversationsNotifier, List<Conversation>>(
      ConversationsNotifier.new,
    );

class ConversationsNotifier extends Notifier<List<Conversation>> {
  @override
  List<Conversation> build() =>
      ref.read(conversationStoreProvider).loadAll();

  // Conversation objects are mutated in place.
  @override
  bool updateShouldNotify(
    List<Conversation> previous,
    List<Conversation> next,
  ) => true;

  void _reload() => state = ref.read(conversationStoreProvider).loadAll();

  int save(Conversation conversation) {
    conversation.updatedAt = DateTime.now();
    final id = ref.read(conversationStoreProvider).save(conversation);
    _reload();
    return id;
  }

  void togglePinned(Conversation conversation) {
    conversation.isPinned = !conversation.isPinned;
    save(conversation);
  }

  /// Everything sent before now counts as read (clears the nav badge).
  void markRead(Conversation conversation) {
    conversation.lastReadAt = DateTime.now();
    ref.read(conversationStoreProvider).save(conversation);
    _reload();
  }

  void delete(Conversation conversation) {
    ref.read(messageStoreProvider).deleteForConversation(conversation.id);
    ref.read(conversationStoreProvider).delete(conversation.id);
    ref.invalidate(messagesProvider);
    _reload();
  }
}

// ── Messages ──

final messagesProvider = NotifierProvider<MessagesNotifier, List<Message>>(
  MessagesNotifier.new,
);

class MessagesNotifier extends Notifier<List<Message>> {
  @override
  List<Message> build() => ref.read(messageStoreProvider).loadAll();

  @override
  bool updateShouldNotify(List<Message> previous, List<Message> next) => true;

  void _reload() => state = ref.read(messageStoreProvider).loadAll();

  int save(Message message) {
    final id = ref.read(messageStoreProvider).save(message);
    // Bump the conversation so lists sort by recency.
    final conversation = ref
        .read(conversationsProvider)
        .where((c) => c.id == message.conversationId)
        .firstOrNull;
    if (conversation != null) {
      if (conversation.title.isEmpty) {
        conversation.title = titleFromFirstMessage(message.content);
      }
      ref.read(conversationsProvider.notifier).save(conversation);
    }
    _reload();
    return id;
  }

  void delete(int id) {
    ref.read(messageStoreProvider).delete(id);
    _reload();
  }
}

/// Messages of one conversation, oldest first.
List<Message> messagesFor(List<Message> all, int conversationId) =>
    all.where((m) => m.conversationId == conversationId).toList();

// ── Saved replies (Manual mode) ──

final autoRepliesProvider =
    NotifierProvider<AutoRepliesNotifier, List<AutoReply>>(
      AutoRepliesNotifier.new,
    );

class AutoRepliesNotifier extends Notifier<List<AutoReply>> {
  @override
  List<AutoReply> build() => ref.read(autoReplyStoreProvider).loadAll();

  @override
  bool updateShouldNotify(List<AutoReply> previous, List<AutoReply> next) =>
      true;

  void _reload() => state = ref.read(autoReplyStoreProvider).loadAll();

  int save(AutoReply reply) {
    final id = ref.read(autoReplyStoreProvider).save(reply);
    _reload();
    return id;
  }

  void toggleEnabled(AutoReply reply) {
    reply.isEnabled = !reply.isEnabled;
    save(reply);
  }

  void delete(int id) {
    ref.read(autoReplyStoreProvider).delete(id);
    _reload();
  }

  List<AutoReply> forPartner(int partnerId) =>
      state.where((r) => r.partnerId == partnerId).toList();
}

// ── BYOK credentials ──

final aiCredentialsProvider =
    NotifierProvider<AiCredentialsNotifier, Map<AiProvider, AiCredential>>(
      AiCredentialsNotifier.new,
    );

class AiCredentialsNotifier extends Notifier<Map<AiProvider, AiCredential>> {
  @override
  Map<AiProvider, AiCredential> build() => {
    for (final c in ref.read(aiCredentialStoreProvider).loadAll())
      c.provider: c,
  };

  void save(AiCredential credential) {
    ref.read(aiCredentialStoreProvider).save(credential);
    state = {...state, credential.provider: credential};
  }

  /// Deleting a key is always allowed — conversations that pointed at it
  /// simply fail over to Manual mode behavior until reconfigured.
  void delete(AiProvider provider) {
    ref.read(aiCredentialStoreProvider).delete(provider);
    state = {...state}..remove(provider);
  }
}

// ── Derived ──

/// Conversations sorted for lists: pinned first, then most recently updated.
List<Conversation> sortedConversations(List<Conversation> conversations) {
  final sorted = [...conversations]
    ..sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
  return sorted;
}

/// Partner messages sent after the conversation was last opened.
int unreadCount(Conversation conversation, List<Message> allMessages) {
  final since = conversation.lastReadAt;
  return allMessages
      .where(
        (m) =>
            m.conversationId == conversation.id &&
            m.sender == MessageSender.partner &&
            (since == null || m.sentAt.isAfter(since)),
      )
      .length;
}

/// Total unread across all conversations — the Messages tab badge.
final totalUnreadProvider = Provider<int>((ref) {
  final conversations = ref.watch(conversationsProvider);
  final messages = ref.watch(messagesProvider);
  var total = 0;
  for (final c in conversations) {
    total += unreadCount(c, messages);
  }
  return total;
});
