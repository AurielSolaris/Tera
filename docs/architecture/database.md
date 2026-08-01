# Database

`package:sqlite3` 2.x, synchronous, no codegen. One file
(`tera.db`, WAL mode) in the app-support directory. `TeraDatabase` owns the
handle, creates the schema, runs migrations, and seeds the built-in
relationship types. Foreign keys are ON.

For why SQLite and not the specced Isar, see
[decisions/why-sqlite.md](../decisions/why-sqlite.md).

## Tables

| Table | Notes |
|---|---|
| `user_profiles` | The single local profile. No yume type anymore — relationship modes live on partners. Also holds `notifications_enabled` and `seen_release_notes` (version key of the last what's-new popup shown). |
| `relationship_types` | Hybrid registry: six built-ins seeded at fixed ids 1–6 (`is_builtin = 1`), plus user-created custom types (name, icon, color token, description, anniversary behavior). |
| `partners` | Identity, Quill description, avatar PNG blob, `relationship_type_id`, `anniversary`, `relationship_label`, `system_prompt`, alt-self links, tags, sort order. |
| `gallery_folders` | Per-partner folder tree; `parent_id` null at the root, cascading with itself and with the partner. |
| `gallery_images` | Cascade-delete with their partner. `tags` (JSON array) and `folder_id` added in 0.3.0. |
| `lores` | Title, content (paragraph or bullets), scope, world link, tags, `source_file` (set only on imported entries). |
| `worlds` | Cover blob, description + notes, linked ids as JSON arrays. |
| `partner_alarms` | Time, Mon–Sun repeat days, message pool, enabled flag. Cascade with partner. |
| `alarm_logs` | Wake history. Deliberately **not** FK'd to alarms — deleting an alarm keeps its history; deleting a partner removes both. |
| `conversations` | Per-partner threads: title, mode (manual/AI), provider + model, per-conversation system-prompt override, temperature, max tokens, pinned, `last_read_at` (unread tracking). Cascade with partner. |
| `messages` | `sender` = user / partner / system, content (≤ 2000 chars), `ai_tokens_used`. Cascade with conversation. |
| `auto_replies` | Saved replies per partner: optional trigger substring, reply text, enabled flag. Cascade with partner. |
| `ai_credentials` | One row per BYOK provider: key + optional endpoint override (any provider, not just llama.cpp). Local-only — this DB never leaves the device. |
| `proxy_settings` | A single row (id 1) holding the outbound HTTP proxy. Absent on every database written before 0.3.0, which reads back as "no proxy". |

## Migration strategy

Additive and idempotent, in `TeraDatabase._migrate()`:

- New columns are added via `PRAGMA table_info` checks +
  `ALTER TABLE ... ADD COLUMN` with defaults.
- Removed columns are dropped the same way (`yume_type` is dropped from
  `user_profiles` because it was `NOT NULL` and would break inserts).
- New tables are plain `CREATE TABLE IF NOT EXISTS`.

There is no schema-version counter; every migration must stay safe to re-run.
Schema changes must always be additive so existing data survives an app
update untouched.

New columns must default to whatever the old rows already did. The 0.3.0 pass
is the pattern: `gallery_images.tags` defaults to `'[]'` and `folder_id` to
null, so pre-0.3.0 pictures read as untagged and at the gallery root — which
is how they behaved when there were no tags or folders; `lores.source_file`
defaults to null, marking every entry as hand-written, which every entry then
was.

`gallery_images.folder_id` is intentionally **not** a foreign key: a picture
must be able to outlive the folder it sat in, and a dangling id is read as the
root rather than cascading a delete into someone's gallery.

This is covered directly — `test/database_test.dart` builds a 0.2.0-shaped
database by hand, opens it through `TeraDatabase`, and asserts both that every
row survives and that the new columns arrive with the right defaults, both on
a plain open and through a `.trbz` restore.

## Backup, restore, and the swappable handle

`TeraDatabase` exposes its connection through a mutable `db` getter rather than
a final field, so the handle can be swapped at runtime without any store
knowing. `exportSnapshot()` writes a clean single-file copy with
`VACUUM INTO`; `importReplace()` disposes the current handle, drops the
WAL/SHM sidecars, copies an imported file into place, reopens it, and re-runs
the schema/migration/seed path — so an older backup is upgraded in place. See
[../features/backup.md](../features/backup.md).

## Derived, not stored

The Journey feature (days together, month/milestone badges) is computed
entirely from `partners.anniversary` at read time — it adds no table or
column. See [../features/journey.md](../features/journey.md).

## Seeding

The **only** seeded data in the entire app is the six built-in relationship
types (Monogamy, Monogamy DLC, Polygamy, Platonic, Familial, Idol),
re-inserted by fixed id with `INSERT OR IGNORE` on every open. This is
registry data, not sample content — the no-placeholder-data house rule
stands.

## Referential edges that are deliberately soft

- `partners.relationship_type_id` has **no** FK: deleting a custom type
  reassigns its partners to Monogamy (id 1) in the provider layer, and a
  dangling id degrades to Monogamy at read time.
- `alarm_logs.alarm_id` has no FK, as noted above.
