/// Markdown → Quill Delta.
///
/// Lore already stores paragraph content as a Quill Delta, and the lore detail
/// page renders that Delta read-only. Converting Markdown into the same Delta
/// means an imported document renders as real headings, lists, quotes, and
/// bold — not as a wall of text with asterisks in it — and stays fully
/// editable in the same rich-text editor afterwards.
///
/// This is a pragmatic CommonMark subset: ATX and setext headings, fenced and
/// indented code, blockquotes, ordered and unordered lists (nested), thematic
/// breaks, and the usual inline run of emphasis, code, strikethrough, links,
/// and images. Anything it doesn't recognise survives as plain text rather
/// than being dropped.
library;

/// Quill supports three heading levels; deeper Markdown headings land on H3
/// and keep their weight through bold.
const _maxHeaderLevel = 3;

/// How deep list nesting is carried into Delta's `indent` attribute.
const _maxListIndent = 4;

/// One Delta operation, ready for `jsonEncode`.
typedef DeltaOp = Map<String, dynamic>;

/// Builds a well-formed Delta: text never carries a newline, block attributes
/// always ride on the newline that closes their line, and the document always
/// ends with one.
class DeltaBuilder {
  final List<DeltaOp> _ops = [];

  /// Appends [text], splitting on newlines so block attributes stay correct.
  void write(String text, [Map<String, dynamic>? attributes]) {
    if (text.isEmpty) return;
    final segments = text.split('\n');
    for (var i = 0; i < segments.length; i++) {
      if (i > 0) newline();
      if (segments[i].isEmpty) continue;
      _push(segments[i], attributes);
    }
  }

  /// Closes the current line, optionally attributing it as a block.
  void newline([Map<String, dynamic>? attributes]) =>
      _push('\n', attributes);

  void _push(String insert, Map<String, dynamic>? attributes) {
    final attrs = (attributes == null || attributes.isEmpty)
        ? null
        : attributes;
    // Merge into the previous op when the attributes match, which keeps the
    // stored JSON small and diff-friendly.
    if (_ops.isNotEmpty && insert != '\n') {
      final last = _ops.last;
      final lastInsert = last['insert'];
      if (lastInsert is String &&
          !lastInsert.endsWith('\n') &&
          _sameAttributes(last['attributes'] as Map<String, dynamic>?, attrs)) {
        last['insert'] = lastInsert + insert;
        return;
      }
    }
    _ops.add({'insert': insert, 'attributes': ?attrs});
  }

  static bool _sameAttributes(
    Map<String, dynamic>? a,
    Map<String, dynamic>? b,
  ) {
    if (a == null || a.isEmpty) return b == null || b.isEmpty;
    if (b == null || b.length != a.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  bool get isEmpty => _ops.isEmpty;

  /// The finished Delta. Quill rejects a document whose last op isn't a
  /// newline, so one is added when the content doesn't already end in one.
  List<DeltaOp> build() {
    if (_ops.isEmpty) {
      return [
        {'insert': '\n'},
      ];
    }
    final last = _ops.last['insert'];
    if (last is! String || !last.endsWith('\n')) {
      _ops.add({'insert': '\n'});
    }
    return _ops;
  }
}

/// A document's front matter and body, split apart.
class MarkdownDocument {
  const MarkdownDocument({
    required this.body,
    this.title,
    this.subtitle,
    this.world,
    this.timeline,
    this.tags = const [],
  });

  final String body;

  /// From `title:` front matter, else the first H1 in the body.
  final String? title;
  final String? subtitle;
  final String? world;
  final String? timeline;
  final List<String> tags;
}

/// Splits leading YAML-ish front matter off [source] and reads the handful of
/// keys that map onto a lore entry. Anything else in the block is ignored,
/// not an error.
MarkdownDocument parseMarkdownDocument(String source) {
  final normalized = source.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final lines = normalized.split('\n');

  var body = normalized;
  final meta = <String, String>{};

  if (lines.isNotEmpty && lines.first.trim() == '---') {
    final end = lines.indexWhere((line) => line.trim() == '---', 1);
    if (end > 0) {
      for (final line in lines.sublist(1, end)) {
        final colon = line.indexOf(':');
        if (colon <= 0) continue;
        final key = line.substring(0, colon).trim().toLowerCase();
        final value = line.substring(colon + 1).trim();
        if (value.isNotEmpty) meta[key] = _unquote(value);
      }
      body = lines.sublist(end + 1).join('\n');
    }
  }

  final title = meta['title'] ?? _firstHeading(body);
  return MarkdownDocument(
    body: body,
    title: title,
    subtitle: meta['subtitle'] ?? meta['description'],
    world: meta['world'],
    timeline: meta['timeline'] ?? meta['date'] ?? meta['when'],
    tags: _parseTagList(meta['tags']),
  );
}

String _unquote(String value) {
  if (value.length >= 2 &&
      ((value.startsWith('"') && value.endsWith('"')) ||
          (value.startsWith("'") && value.endsWith("'")))) {
    return value.substring(1, value.length - 1);
  }
  return value;
}

/// Accepts `[a, b]`, `a, b`, and `#a #b`. Inline YAML lists only — a
/// multi-line `- item` list is uncommon in the notes people actually write.
List<String> _parseTagList(String? raw) {
  if (raw == null || raw.isEmpty) return const [];
  var value = raw.trim();
  if (value.startsWith('[') && value.endsWith(']')) {
    value = value.substring(1, value.length - 1);
  }
  return value
      .split(RegExp(r'[,\s]+'))
      .map((tag) => _unquote(tag.trim()).replaceFirst(RegExp(r'^#+'), ''))
      .where((tag) => tag.isNotEmpty)
      .toList();
}

String? _firstHeading(String body) {
  for (final line in body.split('\n')) {
    final match = RegExp(r'^\s{0,3}(#{1,6})\s+(.+?)\s*#*\s*$').firstMatch(line);
    if (match != null) return stripInlineMarkdown(match.group(2)!);
  }
  return null;
}

/// A slice of a document that becomes one lore entry.
class MarkdownSection {
  const MarkdownSection({required this.title, required this.body});

  /// Null when the document opens with content before any heading.
  final String? title;
  final String body;
}

/// Cuts [body] at every heading of level [level] or shallower.
///
/// Content that appears before the first heading becomes an untitled leading
/// section rather than being thrown away.
List<MarkdownSection> splitMarkdownSections(String body, {required int level}) {
  final lines = body.split('\n');
  final sections = <MarkdownSection>[];
  String? currentTitle;
  var current = <String>[];
  var inFence = false;

  void flush() {
    final text = current.join('\n').trim();
    if (currentTitle == null && text.isEmpty) return;
    sections.add(MarkdownSection(title: currentTitle, body: text));
  }

  for (final line in lines) {
    if (_fenceMarker(line) != null) inFence = !inFence;
    final heading = inFence ? null : _atxHeading(line);
    if (heading != null && heading.level <= level) {
      flush();
      currentTitle = heading.text;
      current = [];
      continue;
    }
    current.add(line);
  }
  flush();
  return sections.isEmpty
      ? [MarkdownSection(title: null, body: body.trim())]
      : sections;
}

({int level, String text})? _atxHeading(String line) {
  final match = RegExp(r'^\s{0,3}(#{1,6})\s+(.*?)\s*#*\s*$').firstMatch(line);
  if (match == null) return null;
  return (
    level: match.group(1)!.length,
    text: stripInlineMarkdown(match.group(2)!.trim()),
  );
}

String? _fenceMarker(String line) {
  final match = RegExp(r'^\s{0,3}(`{3,}|~{3,})').firstMatch(line);
  return match?.group(1);
}

/// Converts Markdown [source] into Quill Delta operations.
List<DeltaOp> markdownToDelta(String source) {
  final delta = DeltaBuilder();
  final lines = source
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split('\n');

  // Paragraph lines are buffered so soft wraps inside a paragraph join into
  // one flowing line, the way Markdown means them.
  var paragraph = <String>[];

  void flushParagraph() {
    if (paragraph.isEmpty) return;
    final text = paragraph.join(' ').trim();
    paragraph = [];
    if (text.isEmpty) return;
    _writeInline(delta, text);
    delta.newline();
  }

  var index = 0;
  while (index < lines.length) {
    final line = lines[index];
    final trimmed = line.trim();

    // ── Fenced code ──
    final fence = _fenceMarker(line);
    if (fence != null) {
      flushParagraph();
      index++;
      while (index < lines.length && _fenceMarker(lines[index]) == null) {
        delta.write(lines[index]);
        delta.newline({'code-block': true});
        index++;
      }
      index++; // closing fence, or end of document
      continue;
    }

    // ── Blank line ──
    if (trimmed.isEmpty) {
      flushParagraph();
      index++;
      continue;
    }

    // ── Thematic break ──
    if (RegExp(r'^\s{0,3}([-*_])(\s*\1){2,}\s*$').hasMatch(line)) {
      flushParagraph();
      // Quill has no horizontal rule in a plain Delta; an em-dash row reads
      // as the same beat and survives a round trip through the editor.
      delta.write('\u{2014}\u{2014}\u{2014}');
      delta.newline();
      index++;
      continue;
    }

    // ── ATX heading ──
    final heading = _atxHeading(line);
    if (heading != null) {
      flushParagraph();
      _writeHeading(delta, heading.level, heading.text);
      index++;
      continue;
    }

    // ── Setext heading ──
    if (index + 1 < lines.length && paragraph.isEmpty) {
      final underline = lines[index + 1].trim();
      if (RegExp(r'^=+$').hasMatch(underline)) {
        _writeHeading(delta, 1, trimmed);
        index += 2;
        continue;
      }
      if (RegExp(r'^-{2,}$').hasMatch(underline)) {
        _writeHeading(delta, 2, trimmed);
        index += 2;
        continue;
      }
    }

    // ── Blockquote ──
    if (RegExp(r'^\s{0,3}>').hasMatch(line)) {
      flushParagraph();
      final text = line.replaceFirst(RegExp(r'^\s{0,3}>\s?'), '');
      _writeInline(delta, text);
      delta.newline({'blockquote': true});
      index++;
      continue;
    }

    // ── List item ──
    final item = _listItem(line);
    if (item != null) {
      flushParagraph();
      _writeInline(delta, item.text);
      delta.newline({
        'list': item.ordered ? 'ordered' : 'bullet',
        if (item.indent > 0) 'indent': item.indent,
      });
      index++;
      continue;
    }

    // ── Indented code ──
    if (RegExp(r'^(\t| {4})').hasMatch(line) && paragraph.isEmpty) {
      flushParagraph();
      delta.write(line.replaceFirst(RegExp(r'^(\t| {4})'), ''));
      delta.newline({'code-block': true});
      index++;
      continue;
    }

    // ── Paragraph ──
    // Two trailing spaces is Markdown's hard line break.
    if (line.endsWith('  ')) {
      paragraph.add(trimmed);
      flushParagraph();
    } else {
      paragraph.add(trimmed);
    }
    index++;
  }
  flushParagraph();

  return delta.build();
}

void _writeHeading(DeltaBuilder delta, int level, String text) {
  if (text.isEmpty) return;
  // H4–H6 have no Quill equivalent; they render as H3 in bold so the
  // hierarchy is still visible.
  final capped = level > _maxHeaderLevel ? _maxHeaderLevel : level;
  _writeInline(delta, text, base: level > _maxHeaderLevel ? {'bold': true} : null);
  delta.newline({'header': capped});
}

({bool ordered, int indent, String text})? _listItem(String line) {
  final bullet = RegExp(r'^(\s*)([-*+])\s+(.*)$').firstMatch(line);
  if (bullet != null) {
    return (
      ordered: false,
      indent: _indentLevel(bullet.group(1)!),
      text: bullet.group(3)!,
    );
  }
  final ordered = RegExp(r'^(\s*)(\d{1,9})[.)]\s+(.*)$').firstMatch(line);
  if (ordered != null) {
    return (
      ordered: true,
      indent: _indentLevel(ordered.group(1)!),
      text: ordered.group(3)!,
    );
  }
  return null;
}

int _indentLevel(String leading) {
  final width = leading.replaceAll('\t', '  ').length;
  final level = width ~/ 2;
  return level > _maxListIndent ? _maxListIndent : level;
}

// ── Inline ──

/// Writes [text] with emphasis, code, links, and images resolved.
/// [base] attributes (used for demoted headings) apply to every run.
void _writeInline(
  DeltaBuilder delta,
  String text, {
  Map<String, dynamic>? base,
}) {
  for (final run in parseInlineMarkdown(text)) {
    delta.write(run.text, {...?base, ...run.attributes});
  }
}

/// A stretch of text sharing one set of inline attributes.
class InlineRun {
  const InlineRun(this.text, [this.attributes = const {}]);

  final String text;
  final Map<String, dynamic> attributes;
}

/// Splits [text] into attributed runs. Unclosed markers are emitted verbatim,
/// so a lone asterisk in prose stays a lone asterisk.
List<InlineRun> parseInlineMarkdown(String text) {
  final runs = <InlineRun>[];
  final buffer = StringBuffer();
  final active = <String, dynamic>{};

  void flush() {
    if (buffer.isEmpty) return;
    runs.add(InlineRun(buffer.toString(), Map.of(active)));
    buffer.clear();
  }

  var i = 0;
  while (i < text.length) {
    final rest = text.substring(i);

    // Backslash escape.
    if (text[i] == r'\' && i + 1 < text.length) {
      buffer.write(text[i + 1]);
      i += 2;
      continue;
    }

    // Inline code — wins over every other marker, as in CommonMark.
    if (text[i] == '`') {
      final ticks = RegExp(r'^`+').firstMatch(rest)!.group(0)!;
      final close = text.indexOf(ticks, i + ticks.length);
      if (close > 0) {
        flush();
        runs.add(
          InlineRun(text.substring(i + ticks.length, close).trim(), {
            ...active,
            'code': true,
          }),
        );
        i = close + ticks.length;
        continue;
      }
    }

    // Image — nothing to embed, so the alt text carries it in italics.
    final image = RegExp(r'^!\[([^\]]*)\]\(([^)\s]*)[^)]*\)').firstMatch(rest);
    if (image != null) {
      flush();
      final alt = image.group(1)!;
      runs.add(
        InlineRun(alt.isEmpty ? '[image]' : '[$alt]', {
          ...active,
          'italic': true,
        }),
      );
      i += image.group(0)!.length;
      continue;
    }

    // Link.
    final link = RegExp(r'^\[([^\]]+)\]\(([^)\s]+)[^)]*\)').firstMatch(rest);
    if (link != null) {
      flush();
      runs.add(
        InlineRun(link.group(1)!, {...active, 'link': link.group(2)!}),
      );
      i += link.group(0)!.length;
      continue;
    }

    // Autolink.
    final autolink = RegExp(r'^<((?:https?|mailto):[^>\s]+)>').firstMatch(rest);
    if (autolink != null) {
      flush();
      final url = autolink.group(1)!;
      runs.add(InlineRun(url, {...active, 'link': url}));
      i += autolink.group(0)!.length;
      continue;
    }

    final toggled = _emphasisMarker(text, i, active);
    if (toggled != null) {
      flush();
      if (active.containsKey(toggled.attribute)) {
        active.remove(toggled.attribute);
      } else {
        active[toggled.attribute] = true;
      }
      i += toggled.length;
      continue;
    }

    buffer.write(text[i]);
    i++;
  }
  flush();
  return runs;
}

/// The emphasis marker at [index], if one opens or closes there.
///
/// An opening marker must have a matching closer later in the line, otherwise
/// the character is ordinary text. Intra-word `_` is ignored so `snake_case`
/// survives.
({String attribute, int length})? _emphasisMarker(
  String text,
  int index,
  Map<String, dynamic> active,
) {
  const markers = <String, String>{
    '~~': 'strike',
    '**': 'bold',
    '__': 'bold',
    '*': 'italic',
    '_': 'italic',
  };

  for (final entry in markers.entries) {
    final marker = entry.key;
    if (!text.startsWith(marker, index)) continue;

    // `**` must not be read as two `*`.
    if (marker.length == 1 && text.startsWith(marker * 2, index)) continue;

    if (marker == '_' || marker == '__') {
      final before = index == 0 ? '' : text[index - 1];
      final afterIndex = index + marker.length;
      final after = afterIndex < text.length ? text[afterIndex] : '';
      final wordChar = RegExp(r'[A-Za-z0-9]');
      if (wordChar.hasMatch(before) && wordChar.hasMatch(after)) continue;
    }

    // Closing an open run always works; opening one needs a closer ahead.
    if (active.containsKey(entry.value)) {
      return (attribute: entry.value, length: marker.length);
    }
    if (text.indexOf(marker, index + marker.length) > 0) {
      return (attribute: entry.value, length: marker.length);
    }
  }
  return null;
}

/// [text] with its inline markers removed — for titles and previews.
String stripInlineMarkdown(String text) =>
    parseInlineMarkdown(text).map((run) => run.text).join();

/// Words in a Delta's text, for the lore form's counter.
int deltaWordCount(List<DeltaOp> ops) => ops
    .map((op) => op['insert'])
    .whereType<String>()
    .join()
    .split(RegExp(r'\s+'))
    .where((word) => word.isNotEmpty)
    .length;
