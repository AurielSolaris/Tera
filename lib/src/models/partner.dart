import 'dart:typed_data';

class Partner {
  /// SQLite rowid. 0 means not yet persisted.
  int id = 0;

  /// Links to UserProfile.uuid
  late String userUuid;

  // ── Core Identity ──
  late String name;
  String? displayName;
  String? age;
  String? race;
  String? gender;
  String? pronouns;

  // ── The Soul ──
  /// Quill Delta JSON. Max 5000 words of plain text.
  String description = '';

  /// Processed avatar bytes (512×512 PNG).
  Uint8List? avatar;

  // ── Relationship ──
  /// Points into the relationship_types registry (RelationshipType.id).
  /// Defaults to the seeded Monogamy built-in.
  int relationshipTypeId = 1;

  /// Nullable — not all relationships have one.
  DateTime? anniversary;

  /// Custom override, e.g. "Wife", "Guardian", "Sworn Sister". Max 30 chars.
  String? relationshipLabel;

  // ── AI Personality (BYOK mode) ──
  /// Character-specific system prompt. Max 2000 chars. When null, one is
  /// generated from the profile at request time.
  String? systemPrompt;

  // ── Yume Context ──
  bool isFavorite = false;
  int sortOrder = 0;
  List<String> tags = [];

  // ── Alt-Self System (Monogamy DLC) ──
  /// If this IS an alt, points to base partner (Partner.id as string).
  String? basePartnerId;
  String? variantName;

  /// The world this self belongs to (free text; alt selves mainly).
  String? worldName;
  bool isBasePartner = false;

  // ── Worldbuilding Links ──
  String? worldId;
  String? entityId;

  // ── Meta ──
  DateTime createdAt = DateTime.now();
  DateTime updatedAt = DateTime.now();

  bool get isAlt => basePartnerId != null;
}

/// Days from [now] until the next occurrence of [anniversary]'s month/day,
/// wrapping Dec → Jan. 0 means it is today. Null when no anniversary is set.
int? daysUntilAnniversary(DateTime? anniversary, DateTime now) {
  if (anniversary == null) return null;
  final today = DateTime(now.year, now.month, now.day);
  var next = DateTime(now.year, anniversary.month, anniversary.day);
  if (next.isBefore(today)) {
    next = DateTime(now.year + 1, anniversary.month, anniversary.day);
  }
  return next.difference(today).inDays;
}
