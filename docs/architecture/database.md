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
| `user_profiles` | The single local profile. No yume type anymore — relationship modes live on partners. |
| `relationship_types` | Hybrid registry: six built-ins seeded at fixed ids 1–6 (`is_builtin = 1`), plus user-created custom types (name, icon, color token, description, anniversary behavior). |
| `partners` | Identity, Quill description, avatar PNG blob, `relationship_type_id`, `anniversary`, `relationship_label`, `system_prompt`, alt-self links, tags, sort order. |
| `gallery_images` | Cascade-delete with their partner. |
| `lores` | Title, content (paragraph or bullets), scope, world link, tags. |
| `worlds` | Cover blob, description + notes, linked ids as JSON arrays. |
| `partner_alarms` | Time, Mon–Sun repeat days, message pool, enabled flag. Cascade with partner. |
| `alarm_logs` | Wake history. Deliberately **not** FK'd to alarms — deleting an alarm keeps its history; deleting a partner removes both. |
| `conversations` | Per-partner threads: title, mode (manual/AI), provider + model, per-conversation system-prompt override, temperature, max tokens, pinned, `last_read_at` (unread tracking). Cascade with partner. |
| `messages` | `sender` = user / partner / system, content (≤ 2000 chars), `ai_tokens_used`. Cascade with conversation. |
| `auto_replies` | Saved replies per partner: optional trigger substring, reply text, enabled flag. Cascade with partner. |
| `ai_credentials` | One row per BYOK provider: key + optional base URL (llama.cpp). Local-only — this DB never leaves the device. |

## Migration strategy

Additive and idempotent, in `TeraDatabase._migrate()`:

- New columns are added via `PRAGMA table_info` checks +
  `ALTER TABLE ... ADD COLUMN` with defaults.
- Removed columns are dropped the same way (`yume_type` is dropped from
  `user_profiles` because it was `NOT NULL` and would break inserts).
- New tables are plain `CREATE TABLE IF NOT EXISTS`.

There is no schema-version counter; every migration must stay safe to re-run.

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
