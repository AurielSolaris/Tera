import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tera/src/services/lore_import_service.dart';
import 'package:tera/src/services/pdf_text_extractor.dart';

/// Assembles a syntactically real PDF from [objects] (1-indexed in order),
/// with a header and a trailer pointing at object 1 as the catalog.
///
/// Deliberately written without an xref table: the extractor scans for
/// objects rather than trusting one, and these fixtures prove that holds.
Uint8List buildPdf(List<String> objects, {String trailer = '/Root 1 0 R'}) {
  final buffer = StringBuffer('%PDF-1.7\n');
  for (var i = 0; i < objects.length; i++) {
    buffer
      ..write('${i + 1} 0 obj\n')
      ..write(objects[i])
      ..write('\nendobj\n');
  }
  buffer.write('trailer\n<< $trailer >>\n%%EOF\n');
  return Uint8List.fromList(latin1.encode(buffer.toString()));
}

/// A one-page PDF whose content stream shows [lines], each on its own line.
Uint8List singlePagePdf(List<String> lines, {String? extraFontEntries}) {
  final content = StringBuffer('BT /F1 12 Tf 72 720 Td\n');
  for (var i = 0; i < lines.length; i++) {
    if (i > 0) content.write('0 -14 Td\n');
    content.write('(${lines[i]}) Tj\n');
  }
  content.write('ET');
  final stream = content.toString();

  return buildPdf([
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /Resources << /Font << /F1 5 0 R >> >> '
        '/Contents 4 0 R >>',
    '<< /Length ${stream.length} >>\nstream\n$stream\nendstream',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica '
        '${extraFontEntries ?? ''}>>',
  ]);
}

void main() {
  group('extractPdfText — the happy path', () {
    test('reads the lines of a simple one-page document', () {
      final pages = extractPdfText(
        singlePagePdf(['Hello from Tera', 'Second line']),
      );
      expect(pages, hasLength(1));
      expect(pages.single.pageNumber, 1);
      expect(pages.single.text, 'Hello from Tera\nSecond line');
    });

    test('numbers pages in reading order across a page tree', () {
      final content1 = 'BT /F1 12 Tf 72 720 Td (Page one text) Tj ET';
      final content2 = 'BT /F1 12 Tf 72 720 Td (Page two text) Tj ET';
      final bytes = buildPdf([
        '<< /Type /Catalog /Pages 2 0 R >>',
        '<< /Type /Pages /Kids [3 0 R 5 0 R] /Count 2 '
            '/Resources << /Font << /F1 7 0 R >> >> >>',
        '<< /Type /Page /Parent 2 0 R /Contents 4 0 R >>',
        '<< /Length ${content1.length} >>\nstream\n$content1\nendstream',
        '<< /Type /Page /Parent 2 0 R /Contents 6 0 R >>',
        '<< /Length ${content2.length} >>\nstream\n$content2\nendstream',
        '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
      ]);

      final pages = extractPdfText(bytes);
      expect(pages.map((p) => p.text), ['Page one text', 'Page two text']);
      expect(pages.map((p) => p.pageNumber), [1, 2]);
    });

    test('resources inherited from the page tree still resolve', () {
      // The font lives on the Pages node, not on the Page — legal, and a
      // reader that ignores inheritance loses the text.
      final content = 'BT /F1 12 Tf 72 720 Td (Inherited font) Tj ET';
      final bytes = buildPdf([
        '<< /Type /Catalog /Pages 2 0 R >>',
        '<< /Type /Pages /Kids [3 0 R] /Count 1 '
            '/Resources << /Font << /F1 5 0 R >> >> >>',
        '<< /Type /Page /Parent 2 0 R /Contents 4 0 R >>',
        '<< /Length ${content.length} >>\nstream\n$content\nendstream',
        '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
      ]);
      expect(extractPdfText(bytes).single.text, 'Inherited font');
    });

    test('a wrong /Length still finds the end of the stream', () {
      const content = 'BT /F1 12 Tf 72 720 Td (Length is a lie) Tj ET';
      final bytes = buildPdf([
        '<< /Type /Catalog /Pages 2 0 R >>',
        '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
        '<< /Type /Page /Parent 2 0 R /Contents 4 0 R >>',
        '<< /Length 3 >>\nstream\n$content\nendstream',
      ]);
      expect(extractPdfText(bytes).single.text, 'Length is a lie');
    });

    test('inflates a FlateDecode content stream', () {
      const content = 'BT /F1 12 Tf 72 720 Td (Compressed words) Tj ET';
      final deflated = ZLibEncoder().convert(latin1.encode(content));

      // The stream payload is binary, so the document is assembled as bytes.
      final head = StringBuffer('%PDF-1.7\n')
        ..write('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n')
        ..write('2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n')
        ..write(
          '3 0 obj\n<< /Type /Page /Parent 2 0 R /Contents 4 0 R >>\nendobj\n',
        )
        ..write(
          '4 0 obj\n<< /Length ${deflated.length} /Filter /FlateDecode >>\n'
          'stream\n',
        );
      final tail = '\nendstream\nendobj\ntrailer\n<< /Root 1 0 R >>\n%%EOF\n';

      final bytes = BytesBuilder()
        ..add(latin1.encode(head.toString()))
        ..add(deflated)
        ..add(latin1.encode(tail));

      expect(
        extractPdfText(bytes.toBytes()).single.text,
        'Compressed words',
      );
    });

    test('maps character codes through a ToUnicode CMap', () {
      // A subset font whose codes 1 and 2 mean 'H' and 'i'.
      const cmap = '''
/CIDInit /ProcSet findresource begin
begincmap
2 beginbfchar
<0001> <0048>
<0002> <0069>
endbfchar
endcmap
end''';
      const content = 'BT /F1 12 Tf 72 720 Td <00010002> Tj ET';
      final bytes = buildPdf([
        '<< /Type /Catalog /Pages 2 0 R >>',
        '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
        '<< /Type /Page /Parent 2 0 R '
            '/Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>',
        '<< /Length ${content.length} >>\nstream\n$content\nendstream',
        '<< /Type /Font /Subtype /Type0 /BaseFont /Sub+Font '
            '/ToUnicode 6 0 R >>',
        '<< /Length ${cmap.length} >>\nstream\n$cmap\nendstream',
      ]);
      expect(extractPdfText(bytes).single.text, 'Hi');
    });

    test('applies /Encoding /Differences glyph names', () {
      const content = 'BT /F1 12 Tf 72 720 Td (\\101\\102) Tj ET';
      final bytes = buildPdf([
        '<< /Type /Catalog /Pages 2 0 R >>',
        '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
        '<< /Type /Page /Parent 2 0 R '
            '/Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>',
        '<< /Length ${content.length} >>\nstream\n$content\nendstream',
        '<< /Type /Font /Subtype /Type1 /BaseFont /Custom /Encoding '
            '<< /Differences [65 /emdash 66 /bullet] >> >>',
      ]);
      expect(extractPdfText(bytes).single.text, '—•');
    });

    test('escapes and octal codes in literal strings decode', () {
      final pages = extractPdfText(
        singlePagePdf([r'a\(b\)c', r'caf\351']),
      );
      expect(pages.single.text, 'a(b)c\ncafé');
    });

    test('TJ arrays keep their words apart', () {
      const content =
          'BT /F1 12 Tf 72 720 Td [(One) -300 (Two) -300 (Three)] TJ ET';
      final bytes = buildPdf([
        '<< /Type /Catalog /Pages 2 0 R >>',
        '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
        '<< /Type /Page /Parent 2 0 R /Contents 4 0 R >>',
        '<< /Length ${content.length} >>\nstream\n$content\nendstream',
      ]);
      expect(extractPdfText(bytes).single.text, 'One Two Three');
    });

    test('a page with no text is skipped, not reported empty', () {
      const content = 'BT /F1 12 Tf 72 720 Td (Only page with words) Tj ET';
      final bytes = buildPdf([
        '<< /Type /Catalog /Pages 2 0 R >>',
        '<< /Type /Pages /Kids [3 0 R 5 0 R] /Count 2 >>',
        '<< /Type /Page /Parent 2 0 R /Contents 4 0 R >>',
        '<< /Length ${content.length} >>\nstream\n$content\nendstream',
        '<< /Type /Page /Parent 2 0 R >>',
      ]);
      final pages = extractPdfText(bytes);
      expect(pages, hasLength(1));
      expect(pages.single.text, 'Only page with words');
    });
  });

  group('extractPdfText — the refusals', () {
    test('rejects a file that is not a PDF', () {
      expect(
        () => extractPdfText(Uint8List.fromList(utf8.encode('just text'))),
        throwsA(
          isA<PdfExtractionException>().having(
            (e) => e.message,
            'message',
            contains('not a PDF'),
          ),
        ),
      );
    });

    test('rejects an encrypted document by name', () {
      final bytes = buildPdf([
        '<< /Type /Catalog /Pages 2 0 R >>',
        '<< /Type /Pages /Kids [] /Count 0 >>',
      ], trailer: '/Root 1 0 R /Encrypt 9 0 R');
      expect(
        () => extractPdfText(bytes),
        throwsA(
          isA<PdfExtractionException>().having(
            (e) => e.message,
            'message',
            contains('encrypted'),
          ),
        ),
      );
    });

    test('explains a scan-only PDF instead of returning nothing', () {
      // A page whose only content is an image XObject — the shape a scan has.
      final bytes = buildPdf([
        '<< /Type /Catalog /Pages 2 0 R >>',
        '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
        '<< /Type /Page /Parent 2 0 R /Contents 4 0 R >>',
        '<< /Length 20 /Filter /DCTDecode >>\nstream\n'
            'not really jpeg data\nendstream',
      ]);
      expect(
        () => extractPdfText(bytes),
        throwsA(
          isA<PdfExtractionException>().having(
            (e) => e.message,
            'message',
            contains('scans'),
          ),
        ),
      );
    });

    test('an empty PDF shell raises rather than crashing', () {
      expect(
        () => extractPdfText(Uint8List.fromList(latin1.encode('%PDF-1.7\n'))),
        throwsA(isA<PdfExtractionException>()),
      );
    });
  });

  group('glyphNameToUnicode', () {
    test('resolves named, uniXXXX, and single-letter glyphs', () {
      expect(glyphNameToUnicode('space'), ' ');
      expect(glyphNameToUnicode('eacute'), 'é');
      expect(glyphNameToUnicode('quotedblleft'), '\u{201C}');
      expect(glyphNameToUnicode('uni00E9'), 'é');
      expect(glyphNameToUnicode('u2014'), '—');
      expect(glyphNameToUnicode('A'), 'A');
      expect(glyphNameToUnicode('notaglyphname'), isNull);
    });
  });

  group('parseLoreSource with a PDF', () {
    test('reflows a PDF into drafts and offers a per-page split', () {
      final bytes = singlePagePdf(['The road ran long.', 'She went anyway.']);
      final source = parseLoreSource('the-road.pdf', bytes);

      expect(source.kind, LoreSourceKind.pdf);
      expect(source.pages, hasLength(1));
      expect(source.documentTitle, 'The Road');
      expect(source.availableModes, contains(LoreSplitMode.single));

      final draft = source.drafts(LoreSplitMode.single).single;
      expect(draft.title, 'The Road');
      expect(draft.preview, contains('The road ran long'));
      expect(draft.wordCount, greaterThan(0));
    });

    test('a multi-page PDF can split one entry per page', () {
      final content1 = 'BT /F1 12 Tf 72 720 Td (First page words here) Tj ET';
      final content2 = 'BT /F1 12 Tf 72 720 Td (Second page words here) Tj ET';
      final bytes = buildPdf([
        '<< /Type /Catalog /Pages 2 0 R >>',
        '<< /Type /Pages /Kids [3 0 R 5 0 R] /Count 2 >>',
        '<< /Type /Page /Parent 2 0 R /Contents 4 0 R >>',
        '<< /Length ${content1.length} >>\nstream\n$content1\nendstream',
        '<< /Type /Page /Parent 2 0 R /Contents 6 0 R >>',
        '<< /Length ${content2.length} >>\nstream\n$content2\nendstream',
      ]);

      final source = parseLoreSource('notes.pdf', bytes);
      expect(source.availableModes, contains(LoreSplitMode.byPage));

      final drafts = source.drafts(LoreSplitMode.byPage);
      expect(drafts, hasLength(2));
      expect(drafts[0].title, 'Notes — page 1');
      expect(drafts[1].title, 'Notes — page 2');
      expect(drafts[1].preview, contains('Second page'));
    });

    test('a PDF failure surfaces as an import error, not a crash', () {
      expect(
        () => parseLoreSource(
          'broken.pdf',
          Uint8List.fromList(utf8.encode('nope')),
        ),
        throwsA(isA<LoreImportException>()),
      );
    });

    test('refuses a file past the size cap', () {
      expect(
        () => parseLoreSource('huge.pdf', Uint8List(maxLoreImportBytes + 1)),
        throwsA(
          isA<LoreImportException>().having(
            (e) => e.message,
            'message',
            contains('MB'),
          ),
        ),
      );
    });
  });
}
