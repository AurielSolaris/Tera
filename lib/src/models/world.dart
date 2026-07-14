import 'dart:typed_data';

class World {
  /// SQLite rowid. 0 means not yet persisted.
  int id = 0;

  /// Links to UserProfile.uuid
  late String userUuid;

  // ── Identity ──
  late String name;
  String? subtitle;

  /// For quick reference in tags/chips, e.g. "APC".
  String? shorthand;

  // ── Classification ──
  String? worldType;
  String? creator;
  String? age;

  // ── The Soul ──
  /// Quill Delta JSON. Max 1000 words — the polished summary.
  String description = '';

  /// Processed cover bytes (1024×512 PNG, landscape).
  Uint8List? coverImage;

  /// Quill Delta JSON. Max 5000 words — the messy scratchpad.
  String notes = '';

  // ── Linking ──
  // Snapshots for export/forward-compat. Queries derive membership from
  // partner.worldId / lore.worldId, which are the source of truth.
  List<String> linkedPartnerIds = [];
  List<String> linkedEntityIds = [];
  List<String> linkedLoreIds = [];

  // ── Organization ──
  List<String> tags = [];
  bool isPinned = false;

  // ── Meta ──
  DateTime createdAt = DateTime.now();
  DateTime updatedAt = DateTime.now();
}
