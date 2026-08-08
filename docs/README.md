# Tera Documentation

> **Tera** (Hindi: तेरा) — *"yours"*. Also the number 13.
> A private, offline-first world for partners, lore, and the selves between.

These docs describe the app **as implemented**, not as originally specced.
Legacy planning/spec files were moved from the repository root into
`docs/specs/` so the root stays clean and all documentation lives under
`docs/`.

## Map

| Section | Contents |
|---|---|
| [architecture/overview.md](architecture/overview.md) | Layers, directory layout, platform split |
| [architecture/database.md](architecture/database.md) | SQLite schema, migrations, seeding |
| [architecture/state-management.md](architecture/state-management.md) | Riverpod patterns and store interfaces |
| [features/dashboard.md](features/dashboard.md) | Home, active partner, constellation, recent wakes |
| [features/partners.md](features/partners.md) | Partner Hub, relationship types, alt selves |
| [features/journey.md](features/journey.md) | Days together, month and milestone badges |
| [features/worlds.md](features/worlds.md) | World Hub, linking integrity |
| [features/lore.md](features/lore.md) | Lore entries, scopes, bullet composer |
| [features/lore-import.md](features/lore-import.md) | Markdown/PDF ingestion, Markdown→Delta rendering, splitting |
| [features/gallery.md](features/gallery.md) | Per-partner gallery: folders, tags, search |
| [features/messaging.md](features/messaging.md) | Conversations: Manual mode, saved replies, BYOK AI |
| [features/proxy.md](features/proxy.md) | Outbound HTTP proxy for AI requests |
| [features/alarms.md](features/alarms.md) | Partner alarms, ring screen, platform trigger layers |
| [features/backup.md](features/backup.md) | `.trbz` export/import and the database swap |
| [features/character-transfer.md](features/character-transfer.md) | `.dexpack` interchange, additive import, file associations |
| [testing.md](testing.md) | What the test suite covers |
| [design/design-system.md](design/design-system.md) | Tokens, components, motion |
| [design/colors.md](design/colors.md) | Rose Quartz & Sapphire Mist palettes |
| [design/ui-guidelines.md](design/ui-guidelines.md) | House rules: no placeholders, no guilt, empty states |

## Legacy Specs (Archived)

These are original planning/specification docs preserved for reference.

| Spec | Contents |
|---|---|
| [specs/signup-onboarding-spec.md](specs/signup-onboarding-spec.md) | Original onboarding and profile spec |
| [specs/partner-spec.md](specs/partner-spec.md) | Original partner hub and add-partner spec |
| [specs/world-spec.md](specs/world-spec.md) | Original world hub/editor spec |
| [specs/lore-spec.md](specs/lore-spec.md) | Original lore hub/editor spec |
| [specs/dashboard-spec.md](specs/dashboard-spec.md) | Original dashboard/alarm UX spec |
| [specs/beta-finalizing.md](specs/beta-finalizing.md) | Beta finalization spec (relationships/messages/alarms) |
