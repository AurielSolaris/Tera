import 'dart:convert';
import 'dart:typed_data';

import 'markdown_converter.dart';
import 'pdf_text_extractor.dart';

/// Where an imported document came from.
enum LoreSourceKind {
  markdown,
  plainText,
  pdf;

  String get label => switch (this) {
    markdown => 'Markdown',
    plainText => 'Text',
    pdf => 'PDF',
  };
}

/// File extensions the importer accepts, for the file picker.
const loreImportExtensions = ['md', 'markdown', 'mdown', 'txt', 'text', 'pdf'];

/// Largest file the importer will open. Big enough for a novel's worth of
/// notes, small enough that parsing stays quick on a phone.
const maxLoreImportBytes = 20 * 1024 * 1024;

/// How a document is cut into lore entries.
enum LoreSplitMode {
  /// The whole document becomes one entry.
  single,

  /// A new entry at every top-level heading.
  byHeading1,

  /// A new entry at every top-level or second-level heading.
  byHeading2,

  /// One entry per page. PDFs only.
  byPage;

  String get label => switch (this) {
    single => 'One entry',
    byHeading1 => 'Split at #',
    byHeading2 => 'Split at # and ##',
    byPage => 'One per page',
  };

  String get description => switch (this) {
    single => 'The whole document becomes a single lore entry.',
    byHeading1 => 'Every top-level heading starts a new entry.',
    byHeading2 => 'Every top-level and second-level heading starts an entry.',
    byPage => 'Each page of the PDF becomes its own entry.',
  };
}

/// Raised when a file cannot be turned into lore.
class LoreImportException implements Exception {
  const LoreImportException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// One lore entry waiting to be saved.
class LoreDraft {
  LoreDraft({
    required this.title,
    required this.delta,
    this.subtitle,
    this.tags = const [],
  });

  String title;
  String? subtitle;

  /// Quill Delta operations — the same shape the rich-text editor writes, so
  /// an imported entry renders as formatted text and stays editable.
  final List<DeltaOp> delta;

  List<String> tags;

  /// The Delta as it is stored on `Lore.content`.
  String get content => jsonEncode(delta);

  int get wordCount => deltaWordCount(delta);

  /// Plain-text opening for the confirmation list.
  String get preview {
    final text = delta
        .map((op) => op['insert'])
        .whereType<String>()
        .join()
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return text.length <= 160 ? text : '${text.substring(0, 160)}…';
  }
}

/// A parsed document, ready to be cut into drafts.
class ParsedLoreSource {
  ParsedLoreSource({
    required this.kind,
    required this.fileName,
    required this.body,
    this.documentTitle,
    this.subtitle,
    this.world,
    this.timeline,
    this.tags = const [],
    this.pages = const [],
  });

  final LoreSourceKind kind;
  final String fileName;

  /// The whole document as Markdown (PDFs arrive as reflowed plain text,
  /// which is valid Markdown).
  final String body;

  /// From front matter or the first heading; the import form pre-fills with
  /// it and the user can overwrite it.
  final String? documentTitle;
  final String? subtitle;
  final String? world;
  final String? timeline;
  final List<String> tags;

  /// Per-page text. PDFs only.
  final List<PdfPageText> pages;

  int get wordCount => body
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .length;

  List<LoreSplitMode> get availableModes => switch (kind) {
    LoreSourceKind.pdf => [
      LoreSplitMode.single,
      if (pages.length > 1) LoreSplitMode.byPage,
      if (_hasHeading(1)) LoreSplitMode.byHeading1,
      if (_hasHeading(2)) LoreSplitMode.byHeading2,
    ],
    _ => [
      LoreSplitMode.single,
      if (_hasHeading(1)) LoreSplitMode.byHeading1,
      if (_hasHeading(2)) LoreSplitMode.byHeading2,
    ],
  };

  bool _hasHeading(int level) {
    final pattern = RegExp('^\\s{0,3}#{$level}\\s+\\S', multiLine: true);
    if (!pattern.hasMatch(body)) return false;
    // A single heading at the very top isn't a split — it's the title.
    return splitMarkdownSections(body, level: level).length > 1;
  }

  /// The entries [mode] would produce. Falls back to a single entry whenever
  /// a split yields nothing usable.
  List<LoreDraft> drafts(LoreSplitMode mode) {
    final fallbackTitle = documentTitle?.trim().isNotEmpty == true
        ? documentTitle!.trim()
        : _titleFromFileName(fileName);

    List<LoreDraft> made;
    switch (mode) {
      case LoreSplitMode.single:
        made = [
          LoreDraft(
            title: fallbackTitle,
            subtitle: subtitle,
            delta: markdownToDelta(body),
            tags: List.of(tags),
          ),
        ];
      case LoreSplitMode.byPage:
        made = [
          for (final page in pages)
            if (!page.isEmpty)
              LoreDraft(
                title: '$fallbackTitle — page ${page.pageNumber}',
                subtitle: subtitle,
                delta: markdownToDelta(reflowExtractedText(page.text)),
                tags: List.of(tags),
              ),
        ];
      case LoreSplitMode.byHeading1 || LoreSplitMode.byHeading2:
        final level = mode == LoreSplitMode.byHeading1 ? 1 : 2;
        made = [
          for (final section in splitMarkdownSections(body, level: level))
            if (section.title != null || section.body.trim().isNotEmpty)
              LoreDraft(
                title: section.title ?? fallbackTitle,
                subtitle: subtitle,
                delta: markdownToDelta(section.body),
                tags: List.of(tags),
              ),
        ];
    }

    made = made.where((draft) => draft.wordCount > 0).toList();
    if (made.isEmpty) {
      made = [
        LoreDraft(
          title: fallbackTitle,
          subtitle: subtitle,
          delta: markdownToDelta(body),
          tags: List.of(tags),
        ),
      ];
    }
    return made;
  }
}

/// Reads [bytes] as [fileName] and parses it.
///
/// Throws [LoreImportException] with a message meant for the user when the
/// file is too large, of an unknown type, empty, or unreadable.
ParsedLoreSource parseLoreSource(String fileName, Uint8List bytes) {
  if (bytes.length > maxLoreImportBytes) {
    throw LoreImportException(
      'That file is ${_megabytes(bytes.length)} MB. The importer takes files '
      'up to ${maxLoreImportBytes ~/ (1024 * 1024)} MB.',
    );
  }
  if (bytes.isEmpty) throw const LoreImportException('That file is empty.');

  final extension = fileName.contains('.')
      ? fileName.split('.').last.toLowerCase()
      : '';

  switch (extension) {
    case 'pdf':
      return _parsePdf(fileName, bytes);
    case 'md' || 'markdown' || 'mdown':
      return _parseMarkdown(fileName, bytes, LoreSourceKind.markdown);
    case 'txt' || 'text' || '':
      return _parseMarkdown(fileName, bytes, LoreSourceKind.plainText);
    default:
      throw LoreImportException(
        'Tera can import Markdown (.md), plain text (.txt), and PDF files. '
        'It cannot read .$extension.',
      );
  }
}

ParsedLoreSource _parseMarkdown(
  String fileName,
  Uint8List bytes,
  LoreSourceKind kind,
) {
  final text = _decodeText(bytes);
  if (text.trim().isEmpty) {
    throw const LoreImportException('There is no text in that file.');
  }
  final document = parseMarkdownDocument(text);
  return ParsedLoreSource(
    kind: kind,
    fileName: fileName,
    body: document.body,
    documentTitle: document.title,
    subtitle: document.subtitle,
    world: document.world,
    timeline: document.timeline,
    tags: document.tags,
  );
}

ParsedLoreSource _parsePdf(String fileName, Uint8List bytes) {
  final List<PdfPageText> pages;
  try {
    pages = extractPdfText(bytes);
  } on PdfExtractionException catch (e) {
    throw LoreImportException(e.message);
  } catch (e) {
    throw LoreImportException('That PDF could not be read — $e');
  }
  final body = pages
      .map((page) => reflowExtractedText(page.text))
      .join('\n\n');
  return ParsedLoreSource(
    kind: LoreSourceKind.pdf,
    fileName: fileName,
    body: body,
    documentTitle: _titleFromFileName(fileName),
    pages: pages,
  );
}

/// Text from a PDF arrives one visual line per line. This rejoins the lines
/// that were only broken because the page ran out of width, so paragraphs
/// read as paragraphs instead of as a column of fragments.
String reflowExtractedText(String raw) {
  final lines = raw.split('\n').map((line) => line.trimRight()).toList();
  final paragraphs = <String>[];
  final current = StringBuffer();

  void flush() {
    final text = current.toString().trim();
    if (text.isNotEmpty) paragraphs.add(text);
    current.clear();
  }

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty) {
      flush();
      continue;
    }

    // A word split across the line break rejoins without the hyphen.
    if (current.isNotEmpty) {
      final buffered = current.toString();
      if (buffered.endsWith('-') && !buffered.endsWith('--')) {
        current.clear();
        current.write(buffered.substring(0, buffered.length - 1));
      } else {
        current.write(' ');
      }
    }
    current.write(line);

    final next = i + 1 < lines.length ? lines[i + 1].trim() : '';
    if (_endsParagraph(line, next)) flush();
  }
  flush();

  return paragraphs.join('\n\n');
}

/// Whether [line] closes a paragraph, given what comes [next].
bool _endsParagraph(String line, String next) {
  if (next.isEmpty) return true;
  // A short line that ends in sentence punctuation is the end of something.
  final terminated = RegExp(r'[.!?:;”"\)]$').hasMatch(line);
  if (terminated && line.length < 200) return true;
  // A line well short of the others didn't wrap — it ended.
  if (line.length < 45) return true;
  // The next line starting a new sentence after an unterminated one is
  // usually a heading or a list; keep them apart.
  if (!terminated && RegExp(r'^[•\-\*\d]').hasMatch(next)) return true;
  return false;
}

/// UTF-8 where possible, latin1 where not, minus any byte-order mark.
String _decodeText(Uint8List bytes) {
  String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    text = latin1.decode(bytes, allowInvalid: true);
  }
  return text.startsWith('\u{FEFF}') ? text.substring(1) : text;
}

/// `my-world-notes.md` → `My World Notes`.
String _titleFromFileName(String fileName) {
  var name = fileName.split(RegExp(r'[/\\]')).last;
  final dot = name.lastIndexOf('.');
  if (dot > 0) name = name.substring(0, dot);
  name = name.replaceAll(RegExp(r'[_\-]+'), ' ').trim();
  if (name.isEmpty) return 'Imported Lore';
  return name
      .split(RegExp(r'\s+'))
      .map(
        (word) => word.length <= 1
            ? word.toUpperCase()
            : word[0].toUpperCase() + word.substring(1),
      )
      .join(' ');
}

String _megabytes(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);
