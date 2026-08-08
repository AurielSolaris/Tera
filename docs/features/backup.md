# Backup & Restore

Settings → **Backup & Restore** exports everything to a single `.trbz` file, or
restores from one. This is the whole-app door; to move individual characters to
or from another app, see [character-transfer.md](character-transfer.md). Because all of Tera lives in one SQLite database, a backup
is a snapshot of that database plus a small manifest — no per-table
serialization.

## The `.trbz` format

A `.trbz` ("Tera binary zip") is a plain zip (via the `archive` package)
containing:

- `manifest.json` — a magic marker (`tera-backup`), format version, app
  version, timestamp, and per-table row counts (partners, worlds, lore,
  alarms, conversations, messages, gallery images).
- `tera.db` — a consistent single-file snapshot made with SQLite
  `VACUUM INTO` (no WAL sidecars).

The archive pack/unpack helpers (`buildTrbz` / `readTrbzManifest` /
`readTrbzDatabase`) are pure functions in
`lib/src/services/backup_service.dart` and are unit-tested.

## Export

`BackupService.exportArchive()` snapshots the live database and zips it with a
manifest. The save dialog uses `file_picker`: on mobile it writes the bytes
itself; on desktop it returns a path Tera writes to.

## Import

Import reads the manifest, then shows a confirmation dialog listing what the
backup contains and warning that **restoring replaces everything currently in
the app**. Before anything is touched, the embedded database is validated
read-only (`integrity_check` + a `user_profiles` probe), so a corrupt or
non-Tera file is rejected rather than swapped in.

On confirm, `TeraDatabase.importReplace()` disposes the live handle, drops the
WAL/SHM sidecars, copies the file into place, reopens it, and re-runs schema
setup — so an older backup is migrated up to the current schema in place (see
[../architecture/database.md](../architecture/database.md)). Stores read
through a mutable `TeraDatabase.db` getter, so the swap is transparent; the UI
then invalidates every data provider (`reloadAfterImport`) to reload from the
restored database.
