/// App identity and the release-notes shown once per version.
///
/// [kAppVersion] is stamped into backup archives; keep it in step with
/// `version:` in pubspec.yaml. [kReleaseNotesVersion] gates the what's-new
/// popup — bump it (and the notes) whenever there's something worth surfacing;
/// the popup shows once and never again for that version, per profile.
library;

const kAppVersion = '0.4.0-beta';

const kReleaseNotesVersion = '0.4.0-beta';
const kReleaseNotesTitle = "What's new in Beta 0.4.0";

// Kept word-for-word in step with the GitHub release changelog.
//
// The package-name note leads deliberately. Anyone reading this popup on a
// 0.4.0 install either restored a backup from the old app or is arriving
// fresh, and the first group needs to know why they now have two Teras.
const kReleaseNotes = <String>[
  'Tera has a new package name — app.auriel.tera, matching its sibling apps. '
      'Android treats that as a different app, so 0.4.0 installs beside your '
      'old Tera rather than over it. If you have not moved your data across '
      'yet: export a .trbz from the old app, import it here, then uninstall '
      'the old one. Tera is still in beta and this is the kind of change that '
      'comes with it; the name is settled now and future updates install '
      'normally.',
  'Tera has an icon at last — two flowers grown into each other, one cool and '
      'one warm, on crossing stems.',
  'Move characters between apps — Settings → Characters → Transfer writes a '
      '.dexpack file that other character apps can read, and reads theirs. '
      'Only a partner’s avatar travels; galleries, conversations, and alarms '
      'stay here where they belong.',
  'Nothing an incoming file carries is thrown away. Other apps track things '
      'Tera has no field for — an element type, most often — and rather than '
      'drop them, they are written into the partner’s description as a short '
      'labelled list you can read and edit like anything else you wrote.',
  'Importing never replaces your roster. Partners are added; a name you '
      'already have stops and asks whether to skip it, update it, or file the '
      'incoming one alongside. Backups are unchanged — a .trbz still restores '
      'everything, exactly as before.',
  'Tap a .trbz or .dexpack in your file manager and Tera opens it. No hunting '
      'through a file picker for something you can already see.',
  'Everything you already had carries over untouched, as always.',
];
