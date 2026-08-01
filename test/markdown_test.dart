import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_test/flutter_test.dart';
import 'package:tera/src/services/lore_import_service.dart';
import 'package:tera/src/services/markdown_converter.dart';

/// The attributes Quill would apply to the line ending at [index].
Map<String, dynamic>? blockAttributesAt(List<DeltaOp> ops, int index) {
  var seen = 0;
  for (final op in ops) {
    if (op['insert'] != '\n') continue;
    if (seen == index) return op['attributes'] as Map<String, dynamic>?;
    seen++;
  }
  return null;
}

/// Every run in [ops] carrying [attribute].
List<String> runsWith(List<DeltaOp> ops, String attribute) => [
  for (final op in ops)
    if ((op['attributes'] as Map<String, dynamic>?)?.containsKey(attribute) ==
        true)
      op['insert'] as String,
];

String plainText(List<DeltaOp> ops) =>
    ops.map((op) => op['insert']).whereType<String>().join();

void main() {
  group('markdownToDelta — blocks', () {
    test('ATX headings become Quill header lines', () {
      final ops = markdownToDelta('# Title\n\n## Chapter\n\n### Scene');
      expect(plainText(ops), contains('Title'));
      expect(blockAttributesAt(ops, 0), {'header': 1});
      expect(blockAttributesAt(ops, 1), {'header': 2});
      expect(blockAttributesAt(ops, 2), {'header': 3});
    });

    test('headings below H3 collapse to H3 and keep their weight in bold', () {
      final ops = markdownToDelta('#### Deep');
      expect(blockAttributesAt(ops, 0), {'header': 3});
      expect(runsWith(ops, 'bold'), ['Deep']);
    });

    test('setext headings are recognised', () {
      final ops = markdownToDelta('Title\n=====\n\nSubtitle\n-----');
      expect(blockAttributesAt(ops, 0), {'header': 1});
      expect(blockAttributesAt(ops, 1), {'header': 2});
    });

    test('bullet and ordered lists carry the right list attribute', () {
      final ops = markdownToDelta('- one\n- two\n\n1. first\n2. second');
      expect(blockAttributesAt(ops, 0), {'list': 'bullet'});
      expect(blockAttributesAt(ops, 1), {'list': 'bullet'});
      expect(blockAttributesAt(ops, 2), {'list': 'ordered'});
      expect(blockAttributesAt(ops, 3), {'list': 'ordered'});
    });

    test('nested list items carry an indent', () {
      final ops = markdownToDelta('- top\n  - nested\n    - deeper');
      expect(blockAttributesAt(ops, 0), {'list': 'bullet'});
      expect(blockAttributesAt(ops, 1), {'list': 'bullet', 'indent': 1});
      expect(blockAttributesAt(ops, 2), {'list': 'bullet', 'indent': 2});
    });

    test('blockquotes and fenced code get their own blocks', () {
      final ops = markdownToDelta('> a quiet line\n\n```\ncode here\n```');
      expect(blockAttributesAt(ops, 0), {'blockquote': true});
      expect(blockAttributesAt(ops, 1), {'code-block': true});
      expect(plainText(ops), contains('code here'));
    });

    test('markers inside a fence are left alone', () {
      final ops = markdownToDelta('```\n# not a heading **not bold**\n```');
      expect(plainText(ops), contains('# not a heading **not bold**'));
      expect(runsWith(ops, 'bold'), isEmpty);
    });

    test('soft-wrapped paragraph lines join into one line', () {
      final ops = markdownToDelta('She waited\nby the door\n\nHe did not come.');
      expect(plainText(ops), 'She waited by the door\nHe did not come.\n');
    });

    test('a trailing double space forces a line break', () {
      final ops = markdownToDelta('first line  \nsecond line');
      expect(plainText(ops), 'first line\nsecond line\n');
    });
  });

  group('markdownToDelta — inline', () {
    test('bold, italic, strike and code become attributed runs', () {
      final ops = markdownToDelta(
        'A **bold** and *soft* and ~~gone~~ and `code`.',
      );
      expect(runsWith(ops, 'bold'), ['bold']);
      expect(runsWith(ops, 'italic'), ['soft']);
      expect(runsWith(ops, 'strike'), ['gone']);
      expect(runsWith(ops, 'code'), ['code']);
      expect(plainText(ops), 'A bold and soft and gone and code.\n');
    });

    test('links keep their text and carry the url', () {
      final ops = markdownToDelta('See [the atlas](https://example.com/a).');
      final link = ops.firstWhere(
        (op) =>
            (op['attributes'] as Map<String, dynamic>?)?['link'] != null,
      );
      expect(link['insert'], 'the atlas');
      expect(link['attributes']['link'], 'https://example.com/a');
      expect(plainText(ops), 'See the atlas.\n');
    });

    test('images degrade to italic alt text — nothing to embed', () {
      final ops = markdownToDelta('![her portrait](portrait.png)');
      expect(runsWith(ops, 'italic'), ['[her portrait]']);
    });

    test('an unmatched marker stays literal text', () {
      final ops = markdownToDelta('2 * 3 is six, and snake_case_name stays');
      expect(runsWith(ops, 'italic'), isEmpty);
      expect(plainText(ops), '2 * 3 is six, and snake_case_name stays\n');
    });

    test('escaped markers survive as characters', () {
      final ops = markdownToDelta(r'literal \*stars\* here');
      expect(runsWith(ops, 'italic'), isEmpty);
      expect(plainText(ops), 'literal *stars* here\n');
    });
  });

  group('the Delta flutter_quill will actually render', () {
    /// Everything imported is fed straight to `Document.fromJson`, which is
    /// strict: it throws on a document that doesn't end in a newline. If this
    /// passes, the lore detail page can render the import.
    void expectRenderable(String markdown) {
      final ops = markdownToDelta(markdown);
      final document = quill.Document.fromJson(jsonDecode(jsonEncode(ops)));
      expect(document.toPlainText(), isNotEmpty);
    }

    test('accepts headings, lists, quotes, code, and emphasis', () {
      expectRenderable('''
---
title: The Long Road
tags: [travel, memory]
---

# The Long Road

Some **weight** to it, and a [link](https://example.com).

## Waypoints

- one
- two
  - nested

> what she said

```dart
final x = 1;
```

Closing line.
''');
    });

    test('accepts an empty document', () {
      final document = quill.Document.fromJson(markdownToDelta(''));
      expect(document.toPlainText().trim(), isEmpty);
    });

    test('accepts a document that is only a heading', () {
      expectRenderable('# Alone');
    });

    test('round-trips back to readable plain text', () {
      final ops = markdownToDelta('# Title\n\nBody **here**.');
      final document = quill.Document.fromJson(ops);
      expect(document.toPlainText().trim(), 'Title\nBody here.');
    });
  });

  group('front matter', () {
    test('is read and stripped from the body', () {
      final document = parseMarkdownDocument('''
---
title: Sunfall
subtitle: the year it ended
tags: [war, grief]
world: Aeter
date: 745 AD
---

# Ignored As Title

Body text.
''');
      expect(document.title, 'Sunfall');
      expect(document.subtitle, 'the year it ended');
      expect(document.tags, ['war', 'grief']);
      expect(document.world, 'Aeter');
      expect(document.timeline, '745 AD');
      expect(document.body, isNot(contains('subtitle:')));
      expect(document.body, contains('Body text.'));
    });

    test('falls back to the first heading when there is no title key', () {
      final document = parseMarkdownDocument('# The **First** Heading\n\nHi.');
      expect(document.title, 'The First Heading');
    });

    test('a document without front matter is untouched', () {
      const source = 'Just prose.\n\nMore prose.';
      final document = parseMarkdownDocument(source);
      expect(document.body, source);
      expect(document.title, isNull);
      expect(document.tags, isEmpty);
    });

    test('tags accept comma, space, and hash forms', () {
      expect(parseMarkdownDocument('---\ntags: a, b\n---\n').tags, ['a', 'b']);
      expect(parseMarkdownDocument('---\ntags: #a #b\n---\n').tags, ['a', 'b']);
      expect(
        parseMarkdownDocument('---\ntags: ["a", "b"]\n---\n').tags,
        ['a', 'b'],
      );
    });

    test('CRLF files parse the same as LF ones', () {
      final document = parseMarkdownDocument(
        '---\r\ntitle: Windows\r\n---\r\n\r\n# Body\r\n',
      );
      expect(document.title, 'Windows');
      expect(document.body, isNot(contains('\r')));
    });
  });

  group('splitMarkdownSections', () {
    const source = '''
Opening words before any heading.

# One

First body.

## One A

Nested body.

# Two

Second body.
''';

    test('splits at H1 only', () {
      final sections = splitMarkdownSections(source, level: 1);
      expect(sections.map((s) => s.title), [null, 'One', 'Two']);
      expect(sections.first.body, contains('Opening words'));
      expect(sections[1].body, contains('One A'));
    });

    test('splits at H1 and H2', () {
      final sections = splitMarkdownSections(source, level: 2);
      expect(sections.map((s) => s.title), [null, 'One', 'One A', 'Two']);
    });

    test('a heading inside a fence does not split', () {
      final sections = splitMarkdownSections(
        '# Real\n\n```\n# Fake\n```\n',
        level: 1,
      );
      expect(sections, hasLength(1));
      expect(sections.single.title, 'Real');
    });

    test('a document with no headings stays whole', () {
      final sections = splitMarkdownSections('Just prose.', level: 1);
      expect(sections, hasLength(1));
      expect(sections.single.title, isNull);
    });
  });

  group('reflowExtractedText', () {
    test('rejoins lines a PDF broke only because the page ran out', () {
      const raw = '''
The road ran long between the two great cities of the old
empire, and nobody walked it after dark.
She went anyway.''';
      final reflowed = reflowExtractedText(raw);
      expect(reflowed, contains('old empire'));
      expect(reflowed.split('\n\n'), hasLength(2));
      expect(reflowed.split('\n\n').last, 'She went anyway.');
    });

    test('repairs a word hyphenated across the break', () {
      const raw = '''
It was an extraordinarily complicated and thoroughly documented arrange-
ment between them.''';
      expect(reflowExtractedText(raw), contains('arrangement'));
    });

    test('leaves an em-dash rule alone', () {
      final reflowed = reflowExtractedText('Short line.\n--\nNext.');
      expect(reflowed, contains('--'));
    });

    test('blank lines stay paragraph breaks', () {
      final reflowed = reflowExtractedText('One.\n\nTwo.\n\nThree.');
      expect(reflowed.split('\n\n'), hasLength(3));
    });
  });

  group('deltaWordCount', () {
    test('counts the words a reader would see', () {
      expect(deltaWordCount(markdownToDelta('one two three')), 3);
      expect(deltaWordCount(markdownToDelta('# Heading\n\nbody text')), 3);
      expect(deltaWordCount(markdownToDelta('')), 0);
    });
  });

  group('stripInlineMarkdown', () {
    test('removes markers from a title', () {
      expect(stripInlineMarkdown('The **Long** _Road_'), 'The Long Road');
      expect(stripInlineMarkdown('`code` title'), 'code title');
      expect(stripInlineMarkdown('[linked](url) title'), 'linked title');
    });
  });

  group('parseLoreSource', () {
    Uint8List bytesOf(String text) => utf8.encode(text);

    test('reads a Markdown file into drafts', () {
      final source = parseLoreSource(
        'the-atlas.md',
        bytesOf('# One\n\nBody one.\n\n# Two\n\nBody two.\n'),
      );
      expect(source.kind, LoreSourceKind.markdown);
      expect(source.availableModes, contains(LoreSplitMode.byHeading1));

      final single = source.drafts(LoreSplitMode.single);
      expect(single, hasLength(1));
      expect(single.single.title, 'One');

      final split = source.drafts(LoreSplitMode.byHeading1);
      expect(split.map((d) => d.title), ['One', 'Two']);
      expect(split.first.preview, contains('Body one'));
    });

    test('titles an untitled file from its name', () {
      final source = parseLoreSource(
        'her_quiet_years.txt',
        bytesOf('Just prose, no heading.'),
      );
      expect(source.kind, LoreSourceKind.plainText);
      expect(source.drafts(LoreSplitMode.single).single.title,
          'Her Quiet Years');
    });

    test('a single leading heading is a title, not a split point', () {
      final source = parseLoreSource(
        'one.md',
        bytesOf('# Only Heading\n\nBody.'),
      );
      expect(source.availableModes, [LoreSplitMode.single]);
    });

    test('drafts carry front-matter tags', () {
      final source = parseLoreSource(
        'tagged.md',
        bytesOf('---\ntags: [grief, war]\n---\n\n# T\n\nBody.'),
      );
      expect(source.tags, ['grief', 'war']);
      expect(source.drafts(LoreSplitMode.single).single.tags, ['grief', 'war']);
    });

    test('draft content is valid Quill Delta JSON', () {
      final draft = parseLoreSource(
        'x.md',
        bytesOf('# T\n\n- a\n- b'),
      ).drafts(LoreSplitMode.single).single;
      final document = quill.Document.fromJson(
        jsonDecode(draft.content) as List,
      );
      expect(document.toPlainText(), contains('a'));
      expect(draft.wordCount, greaterThan(0));
    });

    test('rejects an unsupported extension by name', () {
      expect(
        () => parseLoreSource('notes.docx', bytesOf('x')),
        throwsA(
          isA<LoreImportException>().having(
            (e) => e.message,
            'message',
            contains('.docx'),
          ),
        ),
      );
    });

    test('rejects an empty file', () {
      expect(
        () => parseLoreSource('empty.md', bytesOf('')),
        throwsA(isA<LoreImportException>()),
      );
      expect(
        () => parseLoreSource('blank.md', bytesOf('   \n\n  ')),
        throwsA(isA<LoreImportException>()),
      );
    });

    test('reads UTF-8 beyond ASCII', () {
      final source = parseLoreSource(
        'accents.md',
        bytesOf('# Café\n\nDéjà vu — “quoted”.'),
      );
      expect(source.documentTitle, 'Café');
      expect(source.body, contains('Déjà vu'));
    });
  });
}
