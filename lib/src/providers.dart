import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'app_info.dart';
import 'data/profile_store.dart';
import 'models/user_profile.dart';

/// Overridden in `main()` with an Isar-backed store (in-memory in tests).
final profileStoreProvider = Provider<ProfileStore>(
  (ref) => throw UnimplementedError('profileStoreProvider must be overridden'),
);

/// The saved profile, or null until onboarding finishes.
final profileProvider = NotifierProvider<ProfileNotifier, UserProfile?>(
  ProfileNotifier.new,
);

class ProfileNotifier extends Notifier<UserProfile?> {
  @override
  UserProfile? build() => ref.read(profileStoreProvider).load();

  // The Isar object is mutated in place, so identity-based change detection
  // would swallow updates.
  @override
  bool updateShouldNotify(UserProfile? previous, UserProfile? next) => true;

  void completeOnboarding(OnboardingDraft draft) {
    final now = DateTime.now();
    final profile = UserProfile()
      ..uuid = const Uuid().v4()
      ..username = draft.username.trim()
      ..age = draft.age
      ..gender = draft.resolvedGender
      ..pronouns = draft.pronouns
      ..appTheme = draft.appTheme
      ..sharingMode = draft.sharingMode
      ..onboardingComplete = true
      // Fresh installs have no "old" to catch up on — skip the what's-new
      // popup for this version so only upgrading users see it.
      ..seenReleaseNotes = kReleaseNotesVersion
      ..createdAt = now
      ..updatedAt = now;
    ref.read(profileStoreProvider).save(profile);
    state = profile;
  }

  void setTheme(AppTheme theme) {
    final profile = state;
    if (profile == null) return;
    profile
      ..appTheme = theme
      ..updatedAt = DateTime.now();
    ref.read(profileStoreProvider).save(profile);
    state = profile;
  }

  /// Records that the release-notes popup for [version] has been shown, so it
  /// never appears again for this profile.
  void markReleaseNotesSeen(String version) {
    final profile = state;
    if (profile == null || profile.seenReleaseNotes == version) return;
    profile
      ..seenReleaseNotes = version
      ..updatedAt = DateTime.now();
    ref.read(profileStoreProvider).save(profile);
    state = profile;
  }

  /// Grants or revokes Tera's permission to wake the user. On desktop this
  /// is app-level; on Android it will additionally trigger the system
  /// POST_NOTIFICATIONS / exact-alarm requests.
  void setNotificationsEnabled(bool enabled) {
    final profile = state;
    if (profile == null) return;
    profile
      ..notificationsEnabled = enabled
      ..updatedAt = DateTime.now();
    ref.read(profileStoreProvider).save(profile);
    state = profile;
  }
}

/// Gender dropdown presets (spec: Page 1 fields).
const genderPresets = [
  'Female',
  'Male',
  'Non-binary',
  'Genderfluid',
  'Agender',
  'Prefer not to say',
  'Custom',
];

/// In-flight onboarding answers. Held in memory only — written as a
/// [UserProfile] when the user taps Finish (single-page onboarding; the old
/// "How You Love" page is gone — relationship modes live on partners now).
class OnboardingDraft {
  const OnboardingDraft({
    this.username = '',
    this.age,
    this.gender,
    this.customGender,
    this.pronouns,
    this.appTheme = AppTheme.sapphireMist,
    this.sharingMode = SharingMode.partial,
  });

  final String username;
  final int? age;

  /// One of [genderPresets], or null if untouched.
  final String? gender;

  /// Free text, only meaningful when [gender] == 'Custom'.
  final String? customGender;
  final String? pronouns;
  final AppTheme appTheme;
  final SharingMode sharingMode;

  String? get resolvedGender {
    if (gender == 'Custom') {
      final custom = customGender?.trim();
      return (custom == null || custom.isEmpty) ? null : custom;
    }
    return gender;
  }

  OnboardingDraft copyWith({
    String? username,
    int? Function()? age,
    String? Function()? gender,
    String? Function()? customGender,
    String? Function()? pronouns,
    AppTheme? appTheme,
    SharingMode? sharingMode,
  }) {
    return OnboardingDraft(
      username: username ?? this.username,
      age: age != null ? age() : this.age,
      gender: gender != null ? gender() : this.gender,
      customGender: customGender != null ? customGender() : this.customGender,
      pronouns: pronouns != null ? pronouns() : this.pronouns,
      appTheme: appTheme ?? this.appTheme,
      sharingMode: sharingMode ?? this.sharingMode,
    );
  }
}

final onboardingDraftProvider =
    NotifierProvider<OnboardingDraftNotifier, OnboardingDraft>(
      OnboardingDraftNotifier.new,
    );

class OnboardingDraftNotifier extends Notifier<OnboardingDraft> {
  @override
  OnboardingDraft build() => const OnboardingDraft();

  void saveYou({
    required String username,
    int? age,
    String? gender,
    String? customGender,
    String? pronouns,
  }) {
    state = state.copyWith(
      username: username,
      age: () => age,
      gender: () => gender,
      customGender: () => customGender,
      pronouns: () => pronouns,
    );
  }

  void setTheme(AppTheme theme) => state = state.copyWith(appTheme: theme);

  void setSharingMode(SharingMode mode) =>
      state = state.copyWith(sharingMode: mode);
}

/// Theme driving the whole app: the saved profile's palette once one exists,
/// otherwise the onboarding draft's — this is what makes Page 2's palette
/// picker re-tint the page in real time.
final activeThemeProvider = Provider<AppTheme>((ref) {
  final profile = ref.watch(profileProvider);
  if (profile != null) return profile.appTheme;
  return ref.watch(onboardingDraftProvider.select((d) => d.appTheme));
});
