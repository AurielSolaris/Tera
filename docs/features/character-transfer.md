# Character Transfer — `.dexpack`

Settings → **Characters → Transfer** (`/settings/transfer`) moves partners in
and out as `.dexpack` files, the neutral format other character apps read and
write.

## Why not `.trbz`

A `.trbz` is Tera talking to itself: a whole SQLite database, restored
wholesale. That is the right shape for a backup and the wrong shape for
handing three characters to a **different** app, which models a character
differently and disagrees about which fields exist at all.

So both formats stay, doing different jobs:

| Format | Carries | On import |
|---|---|---|
| `.trbz` | the entire database | replaces everything |
| `.dexpack` | characters and their avatars | only ever adds |

## The format

A plain zip:

```
manifest.json     format id, version, timestamp, counts
entries.json      the characters, as an array
images/…          at most one image per entry
```

Nothing in the manifest names the app that wrote it. Every app that reads this
format has its own name and its own audience, and a manifest announcing its
origin would put one app's name on another's screen the first time a file's
details were shown to somebody.

One entry:

```json
{
  "name": "Sol",
  "species": "Kitsune",
  "age": "24",
  "worldType": "Emberfall",
  "element": "fire",
  "tags": ["ember"],
  "loreMarkdown": "A **warm** soul.",
  "image": "images/001-sol.png",
  "extra": { "Pronouns": "she/her" }
}
```

`age` is text, not a number: Tera stores free text like "ageless" and the dex
apps store an integer, and text is the only shape that survives both.

## Additive, which is the interesting half

Tera is the **additive** end of the exchange. A pack routinely carries fields
Tera has no column for — an element type, most obviously. Rather than drop
them, `packEntryToPartner` appends them to the partner's description under a
rule:

```
- **Element:** fire
- **Pronouns:** she/her
```

Readable, searchable, editable, and yours.

This extends to fields a **future** version of the format might add. Any
top-level key the reader doesn't recognise is captured in `PackEntry.unmapped`
and lands in the description with everything else, rather than being quietly
skipped on the way past. Additive means additive.

The apps on the other end are **reductive** by design and drop what they
cannot hold, so a round trip out and back is not lossless. That is the
intended behaviour of the pair, not a bug waiting to be fixed —
`test/character_pack_test.dart` asserts it in both directions.

## Field mapping

| Pack | Tera |
|---|---|
| `name` | `name` |
| `species` | `race` |
| `age` | `age` |
| `worldType` | `worldName` |
| `tags` | `tags` |
| `loreMarkdown` | `description`, converted to a Quill Delta |
| `image` | `avatar`, through the usual 512×512 pipeline |
| `element` | **description**, as `Element: …` |
| `extra.*` | **description**, one labelled line each |

On the way out, Tera's own extras — display name, gender, pronouns, the
relationship, variant name, anniversary — travel in `extra`, so an app that
can hold them does and one that cannot drops them cleanly. Tera sends **no**
element rather than inventing one; the receiving app applies its own default
and says so.

## Delta ↔ Markdown

Everything Tera writes lives in a Quill Delta and every app on the other side
stores prose as Markdown, so a partner cannot leave without a converter.
`markdownToDelta` already existed for the lore importer; `deltaToMarkdown`
(same file) is the way back out. It covers the same subset: headings, both
list kinds with their nesting, quotes, fenced code, and the inline run of
bold / italic / strike / code / link.

Text is emitted **unescaped** on purpose. The parsers on the receiving side
treat an unmatched marker as a literal character — a lone `*` stays a lone
`*` — so escaping every asterisk in someone's prose would add noise to defend
against a problem that does not arise.

## The gallery stays

Only a partner's avatar travels. A gallery is a body of work in its own right
and belongs here; the apps on the other end hold one picture per character and
have nowhere to put the rest.

Conversations, alarms, and the relationship stay too. On an **Update**, only
what the pack describes is overwritten — name, race, age, world, tags,
description, avatar. A pack has no opinion about the rest, so it does not get
to clear them.

## Importing never overwrites by accident

Partners are matched **by name**, case-insensitively: a name is what a person
recognises, and an id is local to whichever app assigned it.

Anything unrecognised lands quietly. Anything that collides stops and asks —
Skip, Update, or Add new — per partner, and defaults to **Skip**, the only
choice that cannot lose something already here.

## Reading other apps' backups

`CharacterPack.readAny` accepts a `.dexpack` **or** a dex app's backup
archive. A dex backup is a zip with a `characters` table in it, whatever the
file is called, and that is enough to lift the characters out — which is what
makes the exchange work in every direction without Tera having to know any
other app by name. The database is opened read-only from a scratch copy and
never becomes Tera's own.

## Opening a file from outside

Tapping a `.trbz` or `.dexpack` in a file manager, or sharing one to Tera,
delivers an `ACTION_VIEW` or `ACTION_SEND` intent carrying a `content://` URI.
Dart cannot read one of those — it is a handle into another app's content
provider, not a path — so `MainActivity.kt` copies the bytes into cache and
hands only the resulting path across a `MethodChannel`.

Collection is a **pull**: a cold start has no engine to deliver to yet and a
warm one may be mid-frame, and pulling is the only ordering that works for
both. A file that arrives before onboarding is finished is still waiting when
the dashboard first mounts.

The manifest declares three `ACTION_VIEW` filters per extension, because file
managers disagree about what they put in an intent:

1. **No type** — a filter naming a `mimeType` only matches an intent that
   carries one, so without this a manager sending a bare URI resolves to
   nothing.
2. **A guessed type** — `application/octet-stream` and `*/*`, with the same
   path patterns. Four patterns per extension, because Android's glob has no
   way to say "one or more" of a group and file names contain dots.
3. **The type outright** — `application/vnd.auriel.dexpack`, with no path
   constraint. This is the one that works when the URI hides the file name; a
   `content://` document id has no `.dexpack` in it to match on.

A fourth filter handles `ACTION_SEND` for the vendor type only, which is what
puts Tera in another app's share sheet without making it a share target for
unrelated files.
