/// An alarm "sent" by a partner. Spec: Tera-Dashboard.md § Data Model: Alarm.
/// Max 5 per partner (enforced in UI), max 50 messages of 500 chars each.
class PartnerAlarm {
  /// SQLite rowid. 0 means not yet persisted.
  int id = 0;

  /// Links to UserProfile.uuid
  late String userUuid;

  /// The partner who "sends" this alarm (Partner.id).
  late int partnerId;

  // ── Time ──
  int hour = 8; // 0–23
  int minute = 0; // 0–59

  /// Mon–Sun. All false = one-time alarm (fires once, then disables itself).
  List<bool> repeatDays = List.filled(7, true);

  // ── Messages ──
  /// One is chosen at random when the alarm fires. If empty, falls back to
  /// "Good morning, beloved. — {name}".
  List<String> messages = [];

  // ── Behavior ──
  bool isEnabled = true;
  bool useDefaultFallback = true;
  String? label; // "Morning", "Nap", "Bedtime", "Prayer"

  // ── Meta ──
  DateTime createdAt = DateTime.now();
  DateTime updatedAt = DateTime.now();

  bool get isOneTime => repeatDays.every((day) => !day);
}

/// One firing of an alarm. Powers "Recent Wakes" and prevents message
/// repetition. Spec: Tera-Dashboard.md § Data Model: AlarmLog.
class AlarmLog {
  /// SQLite rowid. 0 means not yet persisted.
  int id = 0;

  late int alarmId;
  late int partnerId;
  late String messageSent;
  late DateTime firedAt;
  bool dismissed = false; // User swiped away
  bool snoozed = false; // User snoozed
  DateTime? snoozedUntil;
}
