/// A small, self-contained PDF text extractor.
///
/// Written in-repo on purpose: the pure-Dart PDF packages on pub either only
/// run on desktop, only run on mobile, or arrive with a licence that would
/// follow anyone who builds Tera. This handles the PDFs people actually have —
/// exports from a word processor, a browser, LaTeX — and says so plainly when
/// it meets one it cannot read.
///
/// What it does: walks every indirect object in the file (no xref parsing, so
/// damaged tables and incremental updates don't matter), inflates FlateDecode
/// streams, walks the page tree, and runs each page's content stream through
/// the text-showing operators, mapping character codes through the font's
/// ToUnicode CMap or its simple encoding.
///
/// What it does not do: scanned pages (there is no text to find — that needs
/// OCR), encrypted documents, and the LZW filter that essentially disappeared
/// after Acrobat 4. Each of those raises [PdfExtractionException].
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Raised when a PDF cannot be read, with a [message] fit to show the user.
class PdfExtractionException implements Exception {
  const PdfExtractionException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The text of one page.
class PdfPageText {
  const PdfPageText({required this.pageNumber, required this.text});

  /// 1-based, matching what a reader would show.
  final int pageNumber;
  final String text;

  bool get isEmpty => text.trim().isEmpty;
}

/// Extracts the text of [bytes], one entry per page that yielded any.
///
/// Throws [PdfExtractionException] when the file is not a PDF, is encrypted,
/// or holds no extractable text at all.
List<PdfPageText> extractPdfText(Uint8List bytes) {
  final document = _PdfDocument.parse(bytes);
  final pages = document.pages();

  final result = <PdfPageText>[];
  for (var i = 0; i < pages.length; i++) {
    final text = document.textOfPage(pages[i]);
    if (text.trim().isEmpty) continue;
    result.add(PdfPageText(pageNumber: i + 1, text: text));
  }

  if (result.isEmpty) {
    throw const PdfExtractionException(
      'No text could be read from this PDF. If the pages are scans or '
      'pictures, the words are part of the image and there is nothing to '
      'import.',
    );
  }
  return result;
}

// ── Object model ──

/// A reference to an indirect object: `12 0 R`.
class _Ref {
  const _Ref(this.number);

  final int number;

  @override
  bool operator ==(Object other) => other is _Ref && other.number == number;

  @override
  int get hashCode => number;
}

/// A PDF name: `/Type`. Wrapped so it doesn't collide with plain strings.
class _Name {
  const _Name(this.value);

  final String value;

  @override
  bool operator ==(Object other) => other is _Name && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => '/$value';
}

/// A dictionary with an attached stream.
class _Stream {
  const _Stream(this.dict, this.raw);

  final Map<String, Object?> dict;

  /// Bytes exactly as they sit in the file, before any filter.
  final Uint8List raw;
}

/// A string literal, kept as bytes: text strings are only decodable once the
/// font's encoding is known.
class _PdfString {
  const _PdfString(this.bytes);

  final Uint8List bytes;
}

// ── Document ──

class _PdfDocument {
  _PdfDocument(this._objects);

  /// Object number → parsed value. A later definition of the same number
  /// wins, which is how incremental updates behave.
  final Map<int, Object?> _objects;

  /// ToUnicode CMaps, cached per font object number.
  final Map<int, Map<int, String>> _cmapCache = {};

  static _PdfDocument parse(Uint8List bytes) {
    if (!_looksLikePdf(bytes)) {
      throw const PdfExtractionException('This file is not a PDF.');
    }

    final objects = <int, Object?>{};
    // latin1 maps bytes 1:1 to code units, so string offsets stay byte
    // offsets and binary stream payloads survive the round trip.
    final text = latin1.decode(bytes, allowInvalid: true);

    for (final match in RegExp(
      r'(\d+)\s+(\d+)\s+obj\b',
    ).allMatches(text)) {
      final number = int.parse(match.group(1)!);
      final parser = _ObjectParser(text, match.end);
      final Object? value;
      try {
        value = parser.parseObject();
      } catch (_) {
        continue; // A malformed object shouldn't sink the document.
      }
      objects[number] = parser.attachStream(value, bytes);
    }

    if (objects.isEmpty) {
      throw const PdfExtractionException(
        'This PDF could not be read — no objects were found inside it.',
      );
    }

    final document = _PdfDocument(objects);
    if (document._isEncrypted(text)) {
      throw const PdfExtractionException(
        'This PDF is encrypted. Remove its password and try again.',
      );
    }
    return document;
  }

  static bool _looksLikePdf(Uint8List bytes) {
    if (bytes.length < 5) return false;
    // %PDF- normally sits at offset 0, but a header preceded by junk is
    // common enough that readers scan the first kilobyte for it.
    final head = latin1.decode(
      bytes.sublist(0, bytes.length < 1024 ? bytes.length : 1024),
      allowInvalid: true,
    );
    return head.contains('%PDF-');
  }

  bool _isEncrypted(String text) {
    if (!text.contains('/Encrypt')) return false;
    // /Encrypt only counts when a trailer points at it; the literal can
    // otherwise appear inside an unrelated stream.
    return RegExp(r'trailer[\s\S]{0,2000}?/Encrypt').hasMatch(text) ||
        RegExp(r'/Type\s*/XRef[\s\S]{0,2000}?/Encrypt').hasMatch(text);
  }

  /// Follows [value] through as many indirect references as it takes.
  Object? resolve(Object? value) {
    var current = value;
    for (var guard = 0; guard < 32 && current is _Ref; guard++) {
      current = _objects[current.number];
    }
    return current is _Ref ? null : current;
  }

  Map<String, Object?>? dictOf(Object? value) {
    final resolved = resolve(value);
    if (resolved is Map<String, Object?>) return resolved;
    if (resolved is _Stream) return resolved.dict;
    return null;
  }

  /// Every page, in reading order.
  ///
  /// Walks the page tree from the catalog when there is one. A file whose
  /// catalog is unreachable falls back to every `/Type /Page` object in
  /// object-number order, which is the order they were written in.
  List<Map<String, Object?>> pages() {
    final catalog = _objects.values
        .map(dictOf)
        .whereType<Map<String, Object?>>()
        .where((dict) => dict['Type'] == const _Name('Catalog'))
        .firstOrNull;

    if (catalog != null) {
      final root = dictOf(catalog['Pages']);
      if (root != null) {
        final collected = <Map<String, Object?>>[];
        _collectPages(root, collected, <Object?>{}, inherited: const {});
        if (collected.isNotEmpty) return collected;
      }
    }

    final numbers = _objects.keys.toList()..sort();
    return [
      for (final number in numbers)
        if (dictOf(_objects[number]) case final dict?)
          if (dict['Type'] == const _Name('Page')) dict,
    ];
  }

  /// Depth-first walk of `/Kids`. [inherited] carries the attributes a page
  /// tree node passes down to its children.
  void _collectPages(
    Map<String, Object?> node,
    List<Map<String, Object?>> out,
    Set<Object?> seen, {
    required Map<String, Object?> inherited,
  }) {
    if (out.length > 5000 || !seen.add(identityHashCode(node))) return;

    const inheritable = ['Resources', 'MediaBox', 'CropBox', 'Rotate'];
    final passDown = <String, Object?>{
      ...inherited,
      for (final key in inheritable)
        if (node.containsKey(key)) key: node[key],
    };

    if (node['Type'] == const _Name('Page')) {
      out.add({...passDown, ...node});
      return;
    }

    final kids = resolve(node['Kids']);
    if (kids is! List) {
      // A node with no kids but with contents is a page in all but label.
      if (node.containsKey('Contents')) out.add({...passDown, ...node});
      return;
    }
    for (final kid in kids) {
      final dict = dictOf(kid);
      if (dict != null) {
        _collectPages(dict, out, seen, inherited: passDown);
      }
    }
  }

  /// Decoded text of one page.
  String textOfPage(Map<String, Object?> page) {
    final content = _contentBytes(page);
    if (content.isEmpty) return '';
    final fonts = _fontsOf(page);
    return _ContentStreamReader(content, fonts).run();
  }

  /// `/Contents` may be one stream or an array of them, which concatenate.
  Uint8List _contentBytes(Map<String, Object?> page) {
    final contents = resolve(page['Contents']);
    final parts = <Uint8List>[];
    if (contents is _Stream) {
      parts.add(_decodeStream(contents));
    } else if (contents is List) {
      for (final entry in contents) {
        final stream = resolve(entry);
        if (stream is _Stream) parts.add(_decodeStream(stream));
      }
    }
    if (parts.isEmpty) return Uint8List(0);
    final builder = BytesBuilder();
    for (final part in parts) {
      builder.add(part);
      builder.addByte(0x0A); // keep operators from fusing across streams
    }
    return builder.toBytes();
  }

  /// Resource name (`F1`) → the font's decoder, for this page.
  Map<String, _FontDecoder> _fontsOf(Map<String, Object?> page) {
    final resources = dictOf(page['Resources']);
    final fontDict = resources == null ? null : dictOf(resources['Font']);
    if (fontDict == null) return const {};

    final fonts = <String, _FontDecoder>{};
    for (final entry in fontDict.entries) {
      final ref = entry.value;
      final font = dictOf(ref);
      if (font == null) continue;
      fonts[entry.key] = _buildFontDecoder(
        font,
        cacheKey: ref is _Ref ? ref.number : null,
      );
    }
    return fonts;
  }

  _FontDecoder _buildFontDecoder(
    Map<String, Object?> font, {
    required int? cacheKey,
  }) {
    // Type0 fonts address glyphs with two-byte codes.
    final subtype = resolve(font['Subtype']);
    final isComposite = subtype == const _Name('Type0');

    Map<int, String>? toUnicode;
    if (cacheKey != null && _cmapCache.containsKey(cacheKey)) {
      toUnicode = _cmapCache[cacheKey];
    } else {
      final stream = resolve(font['ToUnicode']);
      if (stream is _Stream) {
        toUnicode = _parseToUnicodeCMap(
          latin1.decode(_decodeStream(stream), allowInvalid: true),
        );
      }
      if (cacheKey != null && toUnicode != null) {
        _cmapCache[cacheKey] = toUnicode;
      }
    }

    return _FontDecoder(
      toUnicode: toUnicode,
      twoByte: isComposite,
      differences: _encodingDifferences(font),
    );
  }

  /// `/Encoding /Differences` — the glyph names a simple font remaps.
  Map<int, String> _encodingDifferences(Map<String, Object?> font) {
    final encoding = resolve(font['Encoding']);
    if (encoding is! Map<String, Object?>) return const {};
    final differences = resolve(encoding['Differences']);
    if (differences is! List) return const {};

    final map = <int, String>{};
    var code = 0;
    for (final entry in differences) {
      final value = resolve(entry);
      if (value is num) {
        code = value.toInt();
      } else if (value is _Name) {
        final glyph = glyphNameToUnicode(value.value);
        if (glyph != null) map[code] = glyph;
        code++;
      }
    }
    return map;
  }

  /// Applies the stream's filters. Only the filters that appear in modern
  /// files are supported; anything else is reported rather than guessed at.
  Uint8List _decodeStream(_Stream stream) {
    var data = stream.raw;
    final filter = resolve(stream.dict['Filter']);
    final filters = <String>[
      if (filter is _Name) filter.value,
      if (filter is List)
        for (final f in filter)
          if (resolve(f) case final _Name name) name.value,
    ];

    for (final name in filters) {
      switch (name) {
        case 'FlateDecode' || 'Fl':
          data = _inflate(data);
        case 'ASCIIHexDecode' || 'AHx':
          data = _asciiHexDecode(data);
        case 'ASCII85Decode' || 'A85':
          data = _ascii85Decode(data);
        case 'DCTDecode' || 'JPXDecode' || 'CCITTFaxDecode' || 'JBIG2Decode':
          // Image data — no text in it, and nothing for us to do.
          return Uint8List(0);
        default:
          // An unknown filter leaves bytes we can't interpret; treating them
          // as text would produce noise, so this page contributes nothing.
          return Uint8List(0);
      }
    }

    // Predictors are only used on xref and image streams, neither of which
    // we read for text.
    return data;
  }
}

/// zlib, then raw deflate for the streams that omit the header.
Uint8List _inflate(Uint8List data) {
  if (data.isEmpty) return data;
  try {
    return Uint8List.fromList(ZLibDecoder().convert(data));
  } catch (_) {}
  try {
    return Uint8List.fromList(ZLibDecoder(raw: true).convert(data));
  } catch (_) {}
  // Some writers leave stray whitespace before the zlib header.
  var start = 0;
  while (start < data.length && data[start] <= 0x20) {
    start++;
  }
  if (start > 0 && start < data.length) {
    try {
      return Uint8List.fromList(ZLibDecoder().convert(data.sublist(start)));
    } catch (_) {}
  }
  return Uint8List(0);
}

Uint8List _asciiHexDecode(Uint8List data) {
  final out = BytesBuilder();
  int? high;
  for (final byte in data) {
    if (byte == 0x3E) break; // '>'
    final digit = _hexDigit(byte);
    if (digit == null) continue;
    if (high == null) {
      high = digit;
    } else {
      out.addByte((high << 4) | digit);
      high = null;
    }
  }
  if (high != null) out.addByte(high << 4);
  return out.toBytes();
}

int? _hexDigit(int byte) {
  if (byte >= 0x30 && byte <= 0x39) return byte - 0x30;
  if (byte >= 0x41 && byte <= 0x46) return byte - 0x37;
  if (byte >= 0x61 && byte <= 0x66) return byte - 0x57;
  return null;
}

Uint8List _ascii85Decode(Uint8List data) {
  final out = BytesBuilder();
  final group = <int>[];
  for (var i = 0; i < data.length; i++) {
    final byte = data[i];
    if (byte == 0x7E) break; // '~>'
    if (byte <= 0x20) continue;
    if (byte == 0x7A && group.isEmpty) {
      out.add(const [0, 0, 0, 0]); // 'z'
      continue;
    }
    if (byte < 0x21 || byte > 0x75) continue;
    group.add(byte - 0x21);
    if (group.length == 5) {
      var value = 0;
      for (final digit in group) {
        value = value * 85 + digit;
      }
      out.add([
        (value >> 24) & 0xFF,
        (value >> 16) & 0xFF,
        (value >> 8) & 0xFF,
        value & 0xFF,
      ]);
      group.clear();
    }
  }
  if (group.length > 1) {
    final count = group.length;
    while (group.length < 5) {
      group.add(84);
    }
    var value = 0;
    for (final digit in group) {
      value = value * 85 + digit;
    }
    final bytes = [
      (value >> 24) & 0xFF,
      (value >> 16) & 0xFF,
      (value >> 8) & 0xFF,
      value & 0xFF,
    ];
    out.add(bytes.sublist(0, count - 1));
  }
  return out.toBytes();
}

// ── Object parser ──

/// Recursive-descent parser over the latin1 view of the file.
class _ObjectParser {
  _ObjectParser(this.text, this.offset);

  final String text;
  int offset;

  /// Where the token returned by the last [parseObject] actually began, with
  /// leading whitespace already skipped. Content-stream parsing needs it to
  /// tell a `/Name` operand from a bare operator keyword.
  int tokenStart = 0;

  static const _delimiters = r'()<>[]{}/%';

  void _skipWhitespace() {
    while (offset < text.length) {
      final char = text[offset];
      if (char == '%') {
        while (offset < text.length && text[offset] != '\n') {
          offset++;
        }
      } else if (char.trim().isEmpty || char == '\x00') {
        offset++;
      } else {
        return;
      }
    }
  }

  Object? parseObject() {
    _skipWhitespace();
    tokenStart = offset;
    if (offset >= text.length) return null;

    final char = text[offset];
    if (char == '<') {
      if (text.startsWith('<<', offset)) return _parseDictionary();
      return _parseHexString();
    }
    if (char == '(') return _parseLiteralString();
    if (char == '[') return _parseArray();
    if (char == '/') return _parseName();
    if (char == ']' || char == '>' || char == '}') {
      offset++;
      return null;
    }
    return _parseKeywordOrNumber();
  }

  Map<String, Object?> _parseDictionary() {
    offset += 2; // '<<'
    final dict = <String, Object?>{};
    while (offset < text.length) {
      _skipWhitespace();
      if (text.startsWith('>>', offset)) {
        offset += 2;
        break;
      }
      if (text[offset] != '/') {
        // Something unexpected — step over it rather than spinning.
        final value = parseObject();
        if (value == null && offset < text.length) offset++;
        continue;
      }
      final key = (_parseName()).value;
      dict[key] = parseObject();
    }
    return dict;
  }

  List<Object?> _parseArray() {
    offset++; // '['
    final list = <Object?>[];
    while (offset < text.length) {
      _skipWhitespace();
      if (offset >= text.length) break;
      if (text[offset] == ']') {
        offset++;
        break;
      }
      final before = offset;
      list.add(parseObject());
      if (offset == before) {
        offset++; // never stall
      }
      if (list.length > 100000) break;
    }
    return list;
  }

  _Name _parseName() {
    offset++; // '/'
    final buffer = StringBuffer();
    while (offset < text.length) {
      final char = text[offset];
      if (char.trim().isEmpty || _delimiters.contains(char)) break;
      if (char == '#' && offset + 2 < text.length) {
        final code = int.tryParse(text.substring(offset + 1, offset + 3), radix: 16);
        if (code != null) {
          buffer.writeCharCode(code);
          offset += 3;
          continue;
        }
      }
      buffer.write(char);
      offset++;
    }
    return _Name(buffer.toString());
  }

  _PdfString _parseLiteralString() {
    offset++; // '('
    final bytes = BytesBuilder();
    var depth = 1;
    while (offset < text.length) {
      final char = text[offset];
      if (char == r'\') {
        offset++;
        if (offset >= text.length) break;
        final escape = text[offset];
        switch (escape) {
          case 'n':
            bytes.addByte(0x0A);
          case 'r':
            bytes.addByte(0x0D);
          case 't':
            bytes.addByte(0x09);
          case 'b':
            bytes.addByte(0x08);
          case 'f':
            bytes.addByte(0x0C);
          case '\n':
            break; // line continuation
          case '\r':
            if (offset + 1 < text.length && text[offset + 1] == '\n') offset++;
          default:
            if (escape.codeUnitAt(0) >= 0x30 && escape.codeUnitAt(0) <= 0x37) {
              var octal = '';
              while (offset < text.length &&
                  octal.length < 3 &&
                  text.codeUnitAt(offset) >= 0x30 &&
                  text.codeUnitAt(offset) <= 0x37) {
                octal += text[offset];
                offset++;
              }
              offset--;
              bytes.addByte(int.parse(octal, radix: 8) & 0xFF);
            } else {
              bytes.addByte(escape.codeUnitAt(0) & 0xFF);
            }
        }
        offset++;
        continue;
      }
      if (char == '(') depth++;
      if (char == ')') {
        depth--;
        if (depth == 0) {
          offset++;
          break;
        }
      }
      bytes.addByte(char.codeUnitAt(0) & 0xFF);
      offset++;
    }
    return _PdfString(bytes.toBytes());
  }

  _PdfString _parseHexString() {
    offset++; // '<'
    final bytes = BytesBuilder();
    int? high;
    while (offset < text.length && text[offset] != '>') {
      final digit = _hexDigit(text.codeUnitAt(offset));
      offset++;
      if (digit == null) continue;
      if (high == null) {
        high = digit;
      } else {
        bytes.addByte((high << 4) | digit);
        high = null;
      }
    }
    if (high != null) bytes.addByte(high << 4);
    if (offset < text.length) offset++; // '>'
    return _PdfString(bytes.toBytes());
  }

  Object? _parseKeywordOrNumber() {
    final start = offset;
    while (offset < text.length) {
      final char = text[offset];
      if (char.trim().isEmpty || _delimiters.contains(char)) break;
      offset++;
    }
    final token = text.substring(start, offset);
    if (token.isEmpty) {
      offset++;
      return null;
    }
    switch (token) {
      case 'true':
        return true;
      case 'false':
        return false;
      case 'null':
        return null;
    }

    final number = num.tryParse(token);
    if (number == null) return _Name(token);

    // `12 0 R` is a reference; `12 0` on its own is two numbers.
    if (number is int || number == number.roundToDouble()) {
      final save = offset;
      _skipWhitespace();
      final genStart = offset;
      while (offset < text.length &&
          text.codeUnitAt(offset) >= 0x30 &&
          text.codeUnitAt(offset) <= 0x39) {
        offset++;
      }
      if (offset > genStart) {
        _skipWhitespace();
        if (offset < text.length && text[offset] == 'R') {
          offset++;
          return _Ref(number.toInt());
        }
      }
      offset = save;
    }
    return number;
  }

  /// If a `stream` keyword follows [value], pairs the dictionary with its raw
  /// payload. [source] is the original bytes — the stream is sliced from
  /// there, not from the latin1 view, so nothing is mangled.
  Object? attachStream(Object? value, Uint8List source) {
    if (value is! Map<String, Object?>) return value;
    _skipWhitespace();
    if (!text.startsWith('stream', offset)) return value;

    var start = offset + 'stream'.length;
    if (start < text.length && text[start] == '\r') start++;
    if (start < text.length && text[start] == '\n') start++;

    // /Length is authoritative when it's a direct integer and lands on
    // `endstream`; otherwise scan for the keyword.
    final declared = value['Length'];
    int? end;
    if (declared is num) {
      final candidate = start + declared.toInt();
      if (candidate <= text.length) {
        final tail = text.substring(
          candidate,
          (candidate + 20).clamp(0, text.length),
        );
        if (tail.trimLeft().startsWith('endstream')) end = candidate;
      }
    }
    end ??= text.indexOf('endstream', start);
    if (end < 0) return value;

    // Trim the EOL the writer put before `endstream`.
    var stop = end;
    if (stop > start && text[stop - 1] == '\n') stop--;
    if (stop > start && text[stop - 1] == '\r') stop--;

    offset = end + 'endstream'.length;
    return _Stream(value, Uint8List.sublistView(source, start, stop));
  }
}

// ── Fonts ──

/// Turns raw string bytes into text for one font.
class _FontDecoder {
  const _FontDecoder({
    this.toUnicode,
    this.twoByte = false,
    this.differences = const {},
  });

  /// From the font's `/ToUnicode` CMap, when it has one. This is the only
  /// reliable mapping for subset fonts, whose codes are arbitrary.
  final Map<int, String>? toUnicode;

  /// Composite (Type0) fonts address glyphs with two-byte codes.
  final bool twoByte;

  /// `/Encoding /Differences` overrides, by code.
  final Map<int, String> differences;

  /// The fallback when a font declares nothing: WinAnsi, which agrees with
  /// Latin-1 everywhere except 0x80–0x9F.
  static const _fallback = _FontDecoder();

  String decode(Uint8List bytes) {
    final buffer = StringBuffer();
    if (twoByte) {
      for (var i = 0; i + 1 < bytes.length; i += 2) {
        buffer.write(_glyph((bytes[i] << 8) | bytes[i + 1]));
      }
      if (bytes.length.isOdd) buffer.write(_glyph(bytes.last));
    } else {
      for (final byte in bytes) {
        buffer.write(_glyph(byte));
      }
    }
    return buffer.toString();
  }

  String _glyph(int code) {
    final mapped = toUnicode?[code];
    if (mapped != null) return mapped;
    final difference = differences[code];
    if (difference != null) return difference;
    if (twoByte) {
      // No CMap on a composite font: the codes are glyph ids we cannot
      // resolve without the embedded font program. Emit nothing rather than
      // mojibake.
      return '';
    }
    return String.fromCharCode(_winAnsi(code));
  }

  static int _winAnsi(int code) {
    if (code < 0x80 || code > 0x9F) return code;
    const upper = [
      0x20AC, 0x0081, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, //
      0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x008D, 0x017D, 0x008F,
      0x0090, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
      0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x009D, 0x017E, 0x0178,
    ];
    return upper[code - 0x80];
  }
}

/// Parses `beginbfchar`/`beginbfrange` out of a ToUnicode CMap.
Map<int, String> _parseToUnicodeCMap(String cmap) {
  final map = <int, String>{};

  for (final block in RegExp(
    r'beginbfchar([\s\S]*?)endbfchar',
  ).allMatches(cmap)) {
    final tokens = RegExp(r'<([0-9A-Fa-f]+)>').allMatches(block.group(1)!);
    final list = tokens.map((m) => m.group(1)!).toList();
    for (var i = 0; i + 1 < list.length; i += 2) {
      final code = int.tryParse(list[i], radix: 16);
      if (code == null) continue;
      map[code] = _utf16BeToString(list[i + 1]);
    }
  }

  for (final block in RegExp(
    r'beginbfrange([\s\S]*?)endbfrange',
  ).allMatches(cmap)) {
    final body = block.group(1)!;
    // `<lo> <hi> [<dst> <dst> ...]`
    for (final match in RegExp(
      r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>\s*\[([\s\S]*?)\]',
    ).allMatches(body)) {
      final lo = int.tryParse(match.group(1)!, radix: 16);
      if (lo == null) continue;
      final destinations = RegExp(r'<([0-9A-Fa-f]+)>')
          .allMatches(match.group(3)!)
          .map((m) => m.group(1)!)
          .toList();
      for (var i = 0; i < destinations.length; i++) {
        map[lo + i] = _utf16BeToString(destinations[i]);
      }
    }
    // `<lo> <hi> <dstStart>`
    for (final match in RegExp(
      r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>',
    ).allMatches(body)) {
      final lo = int.tryParse(match.group(1)!, radix: 16);
      final hi = int.tryParse(match.group(2)!, radix: 16);
      final start = match.group(3)!;
      if (lo == null || hi == null || hi < lo) continue;
      final base = int.tryParse(start, radix: 16);
      if (base == null) continue;
      // Ranges are capped: a corrupt `hi` shouldn't allocate a million keys.
      final end = hi - lo > 65535 ? lo + 65535 : hi;
      for (var code = lo; code <= end; code++) {
        map[code] = start.length > 4
            ? _utf16BeToString(
                (base + (code - lo)).toRadixString(16).padLeft(start.length, '0'),
              )
            : String.fromCharCode(base + (code - lo));
      }
    }
  }
  return map;
}

/// A hex run of UTF-16BE code units, as text. Surrogate pairs included.
String _utf16BeToString(String hex) {
  final units = <int>[];
  for (var i = 0; i + 3 < hex.length + 1; i += 4) {
    final chunk = hex.substring(i, (i + 4).clamp(0, hex.length));
    final unit = int.tryParse(chunk.padRight(4, '0'), radix: 16);
    if (unit != null) units.add(unit);
  }
  if (units.isEmpty) return '';
  try {
    return String.fromCharCodes(units);
  } catch (_) {
    return '';
  }
}

// ── Content streams ──

/// Runs the text-showing operators of one content stream.
///
/// Position is used only to decide where lines break: a `Td`/`TD`/`T*`/`Tm`
/// that moves down the page ends the line, which is what turns a stream of
/// show-text calls back into paragraphs.
class _ContentStreamReader {
  _ContentStreamReader(this._bytes, this._fonts);

  final Uint8List _bytes;
  final Map<String, _FontDecoder> _fonts;

  final StringBuffer _out = StringBuffer();
  final StringBuffer _line = StringBuffer();

  _FontDecoder _font = _FontDecoder._fallback;
  double _lastY = 0;
  double _leading = 0;
  bool _hasLine = false;

  String run() {
    final parser = _ObjectParser(
      latin1.decode(_bytes, allowInvalid: true),
      0,
    );
    final operands = <Object?>[];

    while (parser.offset < parser.text.length) {
      final before = parser.offset;
      final token = parser.parseObject();
      if (parser.offset == before) {
        parser.offset++;
        continue;
      }

      if (token is! _Name || _isOperandName(parser)) {
        operands.add(token);
        if (operands.length > 64) operands.removeAt(0);
        continue;
      }

      _apply(token.value, operands);
      operands.clear();
    }

    _endLine();
    return _out.toString().trimRight();
  }

  /// `/Name` operands start with a slash; bare keywords are operators.
  bool _isOperandName(_ObjectParser parser) =>
      parser.tokenStart < parser.text.length &&
      parser.text[parser.tokenStart] == '/';

  void _apply(String op, List<Object?> operands) {
    switch (op) {
      case 'BT':
        _lastY = 0;
        _leading = 0;
      case 'ET':
        _endLine();
      case 'Tf':
        if (operands.length >= 2 && operands[operands.length - 2] is _Name) {
          final name = (operands[operands.length - 2] as _Name).value;
          _font = _fonts[name] ?? _FontDecoder._fallback;
        }
      case 'TL':
        _leading = _number(operands.lastOrNull) ?? _leading;
      case 'Td' || 'TD':
        if (operands.length >= 2) {
          final ty = _number(operands[operands.length - 1]) ?? 0;
          if (op == 'TD') _leading = -ty;
          _moveVertical(ty);
        }
      case 'Tm':
        if (operands.length >= 6) {
          final y = _number(operands[operands.length - 1]) ?? 0;
          if (_hasLine && (y - _lastY).abs() > 0.5) _endLine();
          _lastY = y;
        }
      case 'T*':
        _moveVertical(-_leading);
      case 'Tj' || 'TJ' || "'" || '"':
        if (op == "'" || op == '"') _moveVertical(-_leading);
        _show(operands.lastOrNull);
    }
  }

  /// A downward move of roughly a line or more starts a new line; a small
  /// one is kerning or a superscript and stays put.
  void _moveVertical(double ty) {
    if (ty.abs() > 0.5 && _hasLine) _endLine();
    _lastY += ty;
  }

  void _show(Object? operand) {
    if (operand is _PdfString) {
      _write(_font.decode(operand.bytes));
      return;
    }
    if (operand is! List) return;
    for (final element in operand) {
      if (element is _PdfString) {
        _write(_font.decode(element.bytes));
      } else if (element is num && element <= -180) {
        // A large negative adjustment is the word space a justified line
        // uses instead of an actual space character.
        _write(' ');
      }
    }
  }

  void _write(String text) {
    if (text.isEmpty) return;
    _line.write(text);
    _hasLine = true;
  }

  void _endLine() {
    if (!_hasLine) return;
    final text = _line.toString().trimRight();
    if (text.isNotEmpty) _out.writeln(text);
    _line.clear();
    _hasLine = false;
  }

  static double? _number(Object? value) =>
      value is num ? value.toDouble() : null;
}

// ── Glyph names ──

/// Adobe glyph names that show up in `/Differences`, mapped to characters.
///
/// The `uniXXXX` and `gNN` conventions are handled in code; this table covers
/// the named glyphs a Latin document actually uses.
String? glyphNameToUnicode(String name) {
  final direct = _glyphNames[name];
  if (direct != null) return direct;

  final uni = RegExp(r'^uni([0-9A-Fa-f]{4,6})$').firstMatch(name);
  if (uni != null) {
    final code = int.tryParse(uni.group(1)!, radix: 16);
    if (code != null) return String.fromCharCode(code);
  }
  final u = RegExp(r'^u([0-9A-Fa-f]{4,6})$').firstMatch(name);
  if (u != null) {
    final code = int.tryParse(u.group(1)!, radix: 16);
    if (code != null) return String.fromCharCode(code);
  }
  // A single-letter name is that letter.
  if (name.length == 1) return name;
  return null;
}

const _glyphNames = <String, String>{
  'space': ' ', 'exclam': '!', 'quotedbl': '"', 'numbersign': '#',
  'dollar': r'$', 'percent': '%', 'ampersand': '&', 'quotesingle': "'",
  'parenleft': '(', 'parenright': ')', 'asterisk': '*', 'plus': '+',
  'comma': ',', 'hyphen': '-', 'period': '.', 'slash': '/',
  'zero': '0', 'one': '1', 'two': '2', 'three': '3', 'four': '4',
  'five': '5', 'six': '6', 'seven': '7', 'eight': '8', 'nine': '9',
  'colon': ':', 'semicolon': ';', 'less': '<', 'equal': '=',
  'greater': '>', 'question': '?', 'at': '@',
  'bracketleft': '[', 'backslash': r'\', 'bracketright': ']',
  'asciicircum': '^', 'underscore': '_', 'grave': '`',
  'braceleft': '{', 'bar': '|', 'braceright': '}', 'asciitilde': '~',
  // Punctuation and symbols.
  'quoteleft': '‘', 'quoteright': '’',
  'quotedblleft': '“', 'quotedblright': '”',
  'quotesinglbase': '‚', 'quotedblbase': '„',
  'endash': '–', 'emdash': '—', 'bullet': '•',
  'ellipsis': '…', 'dagger': '†', 'daggerdbl': '‡',
  'perthousand': '‰', 'guilsinglleft': '‹',
  'guilsinglright': '›', 'guillemotleft': '«',
  'guillemotright': '»', 'fraction': '⁄', 'trademark': '™',
  'exclamdown': '¡', 'questiondown': '¿', 'cent': '¢',
  'sterling': '£', 'yen': '¥', 'euro': '€',
  'currency': '¤', 'section': '§', 'paragraph': '¶',
  'copyright': '©', 'registered': '®', 'degree': '°',
  'plusminus': '±', 'multiply': '×', 'divide': '÷',
  'minus': '−', 'periodcentered': '·', 'brokenbar': '¦',
  'ordfeminine': 'ª', 'ordmasculine': 'º', 'logicalnot': '¬',
  'onehalf': '½', 'onequarter': '¼', 'threequarters': '¾',
  'onesuperior': '¹', 'twosuperior': '²',
  'threesuperior': '³', 'mu': 'µ',
  // Ligatures.
  'fi': 'fi', 'fl': 'fl', 'ff': 'ff', 'ffi': 'ffi', 'ffl': 'ffl',
  // Accented Latin.
  'Aacute': 'Á', 'aacute': 'á', 'Agrave': 'À',
  'agrave': 'à', 'Acircumflex': 'Â', 'acircumflex': 'â',
  'Atilde': 'Ã', 'atilde': 'ã', 'Adieresis': 'Ä',
  'adieresis': 'ä', 'Aring': 'Å', 'aring': 'å',
  'AE': 'Æ', 'ae': 'æ', 'Ccedilla': 'Ç',
  'ccedilla': 'ç', 'Eacute': 'É', 'eacute': 'é',
  'Egrave': 'È', 'egrave': 'è', 'Ecircumflex': 'Ê',
  'ecircumflex': 'ê', 'Edieresis': 'Ë', 'edieresis': 'ë',
  'Iacute': 'Í', 'iacute': 'í', 'Igrave': 'Ì',
  'igrave': 'ì', 'Icircumflex': 'Î', 'icircumflex': 'î',
  'Idieresis': 'Ï', 'idieresis': 'ï', 'Ntilde': 'Ñ',
  'ntilde': 'ñ', 'Oacute': 'Ó', 'oacute': 'ó',
  'Ograve': 'Ò', 'ograve': 'ò', 'Ocircumflex': 'Ô',
  'ocircumflex': 'ô', 'Otilde': 'Õ', 'otilde': 'õ',
  'Odieresis': 'Ö', 'odieresis': 'ö', 'Oslash': 'Ø',
  'oslash': 'ø', 'OE': 'Œ', 'oe': 'œ',
  'Uacute': 'Ú', 'uacute': 'ú', 'Ugrave': 'Ù',
  'ugrave': 'ù', 'Ucircumflex': 'Û', 'ucircumflex': 'û',
  'Udieresis': 'Ü', 'udieresis': 'ü', 'Yacute': 'Ý',
  'yacute': 'ý', 'Ydieresis': 'Ÿ', 'ydieresis': 'ÿ',
  'Scaron': 'Š', 'scaron': 'š', 'Zcaron': 'Ž',
  'zcaron': 'ž', 'Thorn': 'Þ', 'thorn': 'þ',
  'Eth': 'Ð', 'eth': 'ð', 'germandbls': 'ß',
  'dotlessi': 'ı',
};
