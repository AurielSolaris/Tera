/// Messages system (spec: Tera-Beta-Finalizing.md § 2).
///
/// A [Conversation] belongs to one partner and holds [Message]s. Two modes:
/// Manual (the user writes both sides — a structured roleplay journal) and
/// BYOK AI (the partner replies through a user-supplied API key).
library;

/// Message length cap (plain text).
const maxMessageChars = 2000;

/// System prompt cap.
const maxSystemPromptChars = 2000;

class Conversation {
  /// SQLite rowid. 0 means not yet persisted.
  int id = 0;

  /// Links to UserProfile.uuid
  late String userUuid;

  /// The partner this conversation belongs to (Partner.id).
  late int partnerId;

  /// Auto-generated from the first message, or user-editable.
  String title = '';

  // ── AI mode ──
  bool isAiMode = false;

  /// [AiProvider.name] — null until AI mode is configured.
  String? aiProvider;
  String? aiModel;

  /// Per-conversation system prompt override. Falls back to
  /// partner.systemPrompt (or a generated default) when null.
  String? systemPrompt;

  /// Creativity vs consistency, 0.0–1.0.
  double temperature = 0.7;

  /// Max response length in tokens.
  int maxResponseTokens = 300;

  // ── Organization ──
  List<String> tags = [];
  bool isPinned = false;

  /// Everything sent by the partner after this moment counts as unread.
  DateTime? lastReadAt;

  DateTime createdAt = DateTime.now();
  DateTime updatedAt = DateTime.now();
}

enum MessageSender {
  user,
  partner,
  system, // OOC notes, scene breaks, narration
}

class Message {
  /// SQLite rowid. 0 means not yet persisted.
  int id = 0;

  late int conversationId;
  late MessageSender sender;

  /// Plain text, max [maxMessageChars] chars.
  late String content;

  /// Set on AI-generated partner messages, for user awareness.
  int? aiTokensUsed;

  DateTime sentAt = DateTime.now();
}

/// A saved reply the user prepared for a partner (Manual mode).
///
/// With a [trigger], the reply fires automatically when a sent user message
/// contains the trigger (case-insensitive). Without one, it is a quick reply
/// the user can insert by hand when they tire of typing both sides.
class AutoReply {
  /// SQLite rowid. 0 means not yet persisted.
  int id = 0;

  late int partnerId;

  /// Case-insensitive substring matched against outgoing user messages.
  /// Null/empty = manual quick reply only.
  String? trigger;

  late String reply;
  bool isEnabled = true;

  DateTime createdAt = DateTime.now();
}

/// Picks the auto-reply triggered by [userMessage], or null. When several
/// triggers match, the longest (most specific) wins.
AutoReply? matchAutoReply(List<AutoReply> replies, String userMessage) {
  final text = userMessage.toLowerCase();
  AutoReply? best;
  var bestLength = 0;
  for (final reply in replies) {
    final trigger = reply.trigger?.trim().toLowerCase();
    if (!reply.isEnabled || trigger == null || trigger.isEmpty) continue;
    if (text.contains(trigger) && trigger.length > bestLength) {
      best = reply;
      bestLength = trigger.length;
    }
  }
  return best;
}

/// Conversation title from its first message: first 40 chars, single line.
String titleFromFirstMessage(String content) {
  final line = content.trim().split('\n').first.trim();
  if (line.length <= 40) return line.isEmpty ? 'New conversation' : line;
  return '${line.substring(0, 40).trimRight()}…';
}
