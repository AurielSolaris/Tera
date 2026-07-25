/// App identity and the release-notes shown once per version.
///
/// [kAppVersion] is stamped into backup archives; keep it in step with
/// `version:` in pubspec.yaml. [kReleaseNotesVersion] gates the what's-new
/// popup — bump it (and the notes) whenever there's something worth surfacing;
/// the popup shows once and never again for that version, per profile.
library;

const kAppVersion = '0.2.0-beta';

const kReleaseNotesVersion = '0.2.0-beta';
const kReleaseNotesTitle = "What's new in Beta 0.2.0";

// Kept word-for-word in step with the GitHub release changelog.
const kReleaseNotes = <String>[
  'Journey — track how many days you’ve spent with each F/O, and collect '
      'badges for clearing calendar months and reaching milestones '
      '(1 month → 10 years).',
  'Backup & Restore — export everything (partners, worlds, lore, alarms, '
      'messages, images) to a single .trbz file, and restore it on any '
      'device. It’s in Settings.',
  'More reliable AI messaging — BYOK requests now reach OpenRouter and other '
      'gateways that used to reject them, and the app surfaces the provider’s '
      'real error when a request fails.',
  'Safer updates — the local database migrates cleanly on upgrade, so your '
      'data carries over untouched.',
];
