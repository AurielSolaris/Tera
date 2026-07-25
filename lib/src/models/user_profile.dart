class UserProfile {
  /// SQLite rowid. 0 means not yet persisted.
  int id = 0;

  /// Device-generated UUID. Not a login credential.
  late String uuid;

  // ── Page 1: You ──
  late String username;
  int? age;
  String? gender;
  String? pronouns;

  // ── Preferences ──
  // Relationship modes live on each Partner now (Beta Finalizing § 1) — no
  // global yume type gates anything.
  late AppTheme appTheme;
  late SharingMode sharingMode;

  // ── Notifications ──
  /// Whether the user granted Tera permission to wake them. Off until the
  /// dashboard banner's Enable (or the Settings toggle) turns it on; on
  /// Android this is also where the system permission request will hang.
  bool notificationsEnabled = false;

  // ── Meta ──
  bool onboardingComplete = false;

  /// Version key of the release-notes popup last shown to this user. When it
  /// differs from the current [kReleaseNotesVersion], the popup appears once.
  String seenReleaseNotes = '';

  DateTime createdAt = DateTime.now();
  DateTime updatedAt = DateTime.now();
}

enum AppTheme {
  roseQuartz, // Pink
  sapphireMist, // Blue
}

enum SharingMode { yes, partial, no }
