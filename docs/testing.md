# Testing

```
flutter test
```

**208 tests across 13 files**, all passing, with no analyzer issues. Pure Dart
throughout — no mocking framework, no golden files, no fixture binaries, and
nothing that touches the network.

## What is where

| File | Tests | Covers |
|---|---|---|
| `markdown_test.dart` | 41 | Markdown→Quill Delta: headings, nested lists, quotes, fences, inline emphasis, links, escapes; front matter; section splitting; PDF text reflow |
| `gallery_test.dart` | 30 | Image pipeline, folder-tree helpers, tag ranking, search, SQLite round-trips, gallery widget flow |
| `proxy_test.dart` | 24 | Proxy model and store, local-bypass ranges, routing per provider endpoint, socket probe, endpoint resolution |
| `alarm_test.dart` | 19 | Scheduling maths, repeat days, ring controller, wake history |
| `pdf_test.dart` | 19 | PDF parsing against documents assembled byte by byte |
| `journey_test.dart` | 15 | Days together, month and milestone badges |
| `message_test.dart` | 13 | Conversations, saved replies, history collapsing, AI error surfacing |
| `partner_test.dart` | 10 | Partner hub, alt selves, delete cascade, search |
| `lore_test.dart` | 9 | Lore scopes, bullet composer, format conversion |
| `onboarding_test.dart` | 8 | Profile creation, router guard, theming |
| `world_test.dart` | 8 | World hub, link integrity |
| `database_test.dart` | 7 | Schema creation, additive migrations, backup round-trip |
| `backup_test.dart` | 5 | `.trbz` pack/unpack, manifest validation, corrupt-file rejection |

## Things worth knowing about the approach

**Backwards compatibility is asserted, not assumed.** `database_test.dart`
constructs a 0.2.0-shaped database by hand — the old table definitions,
populated with rows — opens it through `TeraDatabase`, and checks that every
row survives *and* that the new columns arrive with defaults matching how
those rows already behaved. The same is done through a `.trbz` restore, which
is the path a real upgrade takes.

**The PDF tests build real PDFs.** Rather than checking in sample files,
`buildPdf()` assembles documents object by object: a deflated `FlateDecode`
content stream, a `ToUnicode` CMap for a subset font, `/Encoding
/Differences` glyph names, a font resource inherited from the page tree, a
deliberately wrong `/Length`, and a document with no xref table at all. Each
refusal path — not a PDF, encrypted, scan-only — is asserted on its message,
not just on throwing.

**The Markdown tests check what Quill will actually render**, feeding every
converted document to `Document.fromJson`. That constructor is strict about
trailing newlines, so a passing test means the lore detail page can render the
import — not merely that the converter produced plausible JSON.

**The proxy routing rule is a plain function** (`proxyRouteFor`) precisely so
the test exercises the real decision rather than re-implementing it. It is
asserted against every provider's default endpoint, including both regional
hosts for GLM and Kimi.

**Widget tests drive the real app.** `buildApp()` boots `TeraApp` with
in-memory stores injected through Riverpod overrides, and the tests navigate
by tapping — hub, sheet, gallery, folder, search field — rather than pumping
isolated widgets.

## House rules the suite enforces

- No seeded content beyond the six built-in relationship types.
- Deleting a gallery folder never deletes what is inside it.
- Every schema change is additive.
