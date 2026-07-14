import 'partner.dart';

/// A relationship type — hybrid registry (Beta Finalizing § 1, revised).
///
/// Six built-ins are seeded with fixed ids and special behavior; users can
/// add their own types (name, icon, color, description) which get default
/// behavior. The partner owns its relationship type — not the app, not the
/// hub, not the user profile.
class RelationshipType {
  /// SQLite rowid. Built-ins occupy 1–6; 0 means not yet persisted.
  int id = 0;

  late String name;
  bool isBuiltin = false;

  /// Emoji badge prefix, e.g. '❤️', '⭐'.
  String icon = '\u{2728}';

  /// A [TeraColors] token key — see [relationshipColorKeys].
  String colorKey = 'textMuted';

  String description = '';

  /// Whether the Add Partner form offers the anniversary picker by default.
  /// (Editing can always set one, regardless.)
  bool anniversaryEnabled = false;

  DateTime createdAt = DateTime.now();

  // Fixed ids of the seeded built-ins.
  static const monogamyId = 1;
  static const monogamyDlcId = 2;
  static const polygamyId = 3;
  static const platonicId = 4;
  static const familialId = 5;
  static const idolId = 6;

  /// Idol partners get admiration stats (days admired, from createdAt).
  bool get isIdol => id == idolId;
}

/// Seed rows for the six built-ins. Applied when the registry is empty and
/// re-inserted (by fixed id) if a built-in ever goes missing.
List<RelationshipType> builtinRelationshipTypes() => [
  RelationshipType()
    ..id = RelationshipType.monogamyId
    ..name = 'Monogamy'
    ..isBuiltin = true
    ..icon = '\u{2764}\u{FE0F}' // ❤️
    ..colorKey = 'accent'
    ..description = 'One heart. One world.'
    ..anniversaryEnabled = true,
  RelationshipType()
    ..id = RelationshipType.monogamyDlcId
    ..name = 'Monogamy DLC'
    ..isBuiltin = true
    ..icon = '\u{1F496}' // 💖
    ..colorKey = 'primary'
    ..description = 'One partner, infinite selves.'
    ..anniversaryEnabled = true,
  RelationshipType()
    ..id = RelationshipType.polygamyId
    ..name = 'Polygamy'
    ..isBuiltin = true
    ..icon = '\u{1F49E}' // 💞
    ..colorKey = 'primaryContainer'
    ..description = 'A constellation of loves.'
    ..anniversaryEnabled = true,
  RelationshipType()
    ..id = RelationshipType.platonicId
    ..name = 'Platonic'
    ..isBuiltin = true
    ..icon = '\u{1F91D}' // 🤝
    ..colorKey = 'secondary'
    ..description = 'Found family. Best friends.'
    ..anniversaryEnabled = false,
  RelationshipType()
    ..id = RelationshipType.familialId
    ..name = 'Familial'
    ..isBuiltin = true
    ..icon = '\u{1F3E0}' // 🏠
    ..colorKey = 'success'
    ..description = 'Siblings, parents, found kin.'
    ..anniversaryEnabled = false,
  RelationshipType()
    ..id = RelationshipType.idolId
    ..name = 'Idol'
    ..isBuiltin = true
    ..icon = '\u{2B50}' // ⭐
    ..colorKey = 'secondaryContainer'
    ..description = 'The one you look up to.'
    ..anniversaryEnabled = false,
];

/// Token keys custom types may pick from. Resolved against TeraColors in the
/// widget layer so both palettes tint correctly.
const relationshipColorKeys = [
  'primary',
  'primaryContainer',
  'secondary',
  'secondaryContainer',
  'accent',
  'success',
  'error',
  'textMuted',
];

/// The label shown on cards, alarms, and messages: the partner's custom
/// override when set, otherwise the type's name.
String relationshipLabelOf(Partner partner, RelationshipType? type) {
  final custom = partner.relationshipLabel?.trim();
  if (custom != null && custom.isNotEmpty) return custom;
  return type?.name ?? 'Partner';
}
