/// App identity and the release-notes shown once per version.
///
/// [kAppVersion] is stamped into backup archives; keep it in step with
/// `version:` in pubspec.yaml. [kReleaseNotesVersion] gates the what's-new
/// popup — bump it (and the notes) whenever there's something worth surfacing;
/// the popup shows once and never again for that version, per profile.
library;

const kAppVersion = '0.3.0-beta';

const kReleaseNotesVersion = '0.3.0-beta';
const kReleaseNotesTitle = "What's new in Beta 0.3.0";

// Kept word-for-word in step with the GitHub release changelog.
const kReleaseNotes = <String>[
  'Import lore from files — bring in Markdown, plain text, or a PDF. '
      'Headings, lists, quotes, and bold survive the trip and render '
      'properly, and a long document can be split into one entry per '
      'chapter or per page.',
  'Gallery folders, tags, and search — nest folders however you like, tag '
      'pictures, and search captions and tags across the whole gallery. '
      'Move or tag a picture you already had by right-clicking it, holding '
      'it, or using the ⋮ while it is open. Deleting a folder never deletes '
      'what is inside it.',
  'Proxy support — route AI requests through an HTTP proxy, with optional '
      'sign-in. Local servers are skipped by default. It’s in Settings under '
      'Network.',
  'More providers — DeepSeek, GLM, and Kimi join Anthropic, Gemini, OpenAI, '
      'OpenRouter, and llama.cpp, each with a region picker and an optional '
      'custom endpoint.',
  'Everything you already had carries over untouched, as always.',
];
