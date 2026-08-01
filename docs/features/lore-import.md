# Lore Import

Lore Hub → **Import** (`/lore/import`) brings in writing that already exists:
a Markdown file, a plain-text file, a PDF, or text pasted straight into the
page.

Everything imported is converted to the **same Quill Delta** the rich-text
editor writes. That is the whole trick: an imported entry renders as real
headings, lists, quotes, and emphasis on the detail page, and opens in the
normal editor afterwards. There is no second content format and no read-only
import.

## Pipeline

```
file / paste
   └─ parseLoreSource()          lib/src/services/lore_import_service.dart
        ├─ .pdf  → extractPdfText()      → reflowExtractedText()
        └─ .md / .txt → parseMarkdownDocument()   (front matter split off)
             └─ splitMarkdownSections()  (optional)
                  └─ markdownToDelta()   → Lore.content
```

## Markdown → Delta

`lib/src/services/markdown_converter.dart` is a pragmatic CommonMark subset,
written in-repo so there is no dependency and no surprises:

| Markdown | Delta |
|---|---|
| `#`, `##`, `###` | `header: 1/2/3` |
| `####`–`######` | `header: 3` + bold (Quill has three levels) |
| `Title` / `=====` | setext H1, `-----` H2 |
| `-` `*` `+` | `list: bullet`, nesting → `indent` |
| `1.` `2.` | `list: ordered` |
| `>` | `blockquote` |
| ` ``` ` fence, 4-space indent | `code-block` |
| `**b**` `*i*` `~~s~~` `` `c` `` | `bold` `italic` `strike` `code` |
| `[text](url)`, `<url>` | `link` |
| `![alt](src)` | italic `[alt]` — there is nothing to embed |
| `---` | an em-dash rule |

Soft-wrapped lines join into a paragraph the way Markdown means them; two
trailing spaces force a break. Unclosed markers stay literal, so a lone
asterisk and `snake_case_name` survive untouched. Content inside a fence is
never interpreted.

The Delta always ends in a newline — `Document.fromJson` throws otherwise, and
that is asserted directly in the tests.

### Front matter

A leading `---` block is read and stripped:

| Key | Becomes |
|---|---|
| `title` | entry title (else the first `#` heading, else the file name) |
| `subtitle` / `description` | subtitle |
| `tags` | tags — `a, b`, `[a, b]`, or `#a #b` |
| `world` | pre-selects a world **only if one by that name already exists** |
| `date` / `timeline` / `when` | timeline date |

A named world that does not exist is ignored rather than created. Tera does
not invent records the user did not make.

## PDF → text

`lib/src/services/pdf_text_extractor.dart` is a small PDF reader written for
this app. The pure-Dart PDF packages on pub are either desktop-only,
mobile-only, or carry a licence that would follow anyone who builds Tera, so
none of them fit a cross-platform app meant to stay freely buildable.

What it does:

- scans every `N G obj` in the file, so a damaged xref table or an
  incrementally-updated document parses anyway;
- inflates `FlateDecode` (plus `ASCIIHexDecode` and `ASCII85Decode`);
- walks the page tree from the catalog, honouring inherited `/Resources`,
  and falls back to every `/Type /Page` object if the catalog is unreachable;
- runs the text operators (`Tj`, `TJ`, `'`, `"`) tracking `Td`/`TD`/`T*`/`Tm`
  to decide where lines break;
- maps codes through the font's `/ToUnicode` CMap, then `/Encoding
  /Differences` glyph names, then WinAnsi.

What it does not do, each with a plain message rather than silence:

| Case | Message |
|---|---|
| Not a PDF | "This file is not a PDF." |
| Encrypted | "Remove its password and try again." |
| Scans / images only | explains the words are part of the image |

`reflowExtractedText()` then rejoins the lines a PDF only broke because the
page ran out of width, and repairs words hyphenated across a break, so
paragraphs read as paragraphs.

## Splitting

| Mode | Offered when |
|---|---|
| One entry | always |
| Split at `#` | the document has more than one H1 section |
| Split at `#` and `##` | likewise for H2 |
| One per page | a PDF with more than one page |

A single heading at the top of a file is a title, not a split point. Content
before the first heading becomes an untitled leading entry rather than being
dropped. Each draft can be renamed before the import runs.

Attribution, world, tags, and pinning are chosen once and applied to every
entry in the batch.

## Provenance

Imported entries record `Lore.sourceFile`. It is null on everything written by
hand, before and after this release.

## Limits

- 20 MB per file.
- Extensions: `.md`, `.markdown`, `.mdown`, `.txt`, `.text`, `.pdf`.
- UTF-8, falling back to latin-1; a BOM is stripped.

## Tests

`test/markdown_test.dart` (41) and `test/pdf_test.dart` (19). The PDF tests
assemble real PDFs byte by byte — including a deflated content stream, a
`ToUnicode` CMap, `/Differences` glyph names, an inherited font resource, and
a deliberately wrong `/Length` — rather than checking in fixture files.
