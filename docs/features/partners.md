# Partners

The heart of the app. A partner is a fictional other — romantic, familial,
an idol, or anything the user defines.

## Relationship types — the hybrid registry

**The partner owns the relationship type.** Not the app, not the hub, not
the user profile. (The original global "yume type" is gone; see the
changelog for the funeral.)

Types live in a registry table: six seeded built-ins plus unlimited
user-created custom types.

| Built-in | Badge | Special behavior |
|---|---|---|
| Monogamy | ❤️ | Anniversary picker offered by default |
| Monogamy DLC | 💖 | Anniversary offered; the alt-self homeworld |
| Polygamy | 💞 | Anniversary offered |
| Platonic | 🤝 | — |
| Familial | 🏠 | Anniversary **off** by default (still settable via Edit) |
| Idol | ⭐ | Admiration stats — "Admiring for {n} days" on the detail card |

Custom types choose a name, an emoji icon, a palette color token, and a
description, and get default behavior. Built-ins can't be edited or deleted;
deleting a custom type reassigns its partners to Monogamy.

Per partner, on top of the type:

- **`relationshipLabel`** — a display override shown everywhere the badge
  appears ("Wife", "Sworn Sister", "Liege"). Max 30 chars.
- **`anniversary`** — optional date. Cards show a 🎂 marker, the detail card
  shows the full date, and the dashboard celebrates on the day.
- **`systemPrompt`** — the AI personality used by BYOK conversations
  (auto-generated from the profile when empty).

## Partner Hub

One unified constellation grid for everyone — no global mode rearranges it:

- Search: fuzzy by default (subsequence — "zbau" finds "Zombie AU"), wrap in
  `/slashes/` for regex. Searches names, variants, worlds, tags, everything.
- Filter chips per relationship type in use (hidden when only one type
  exists).
- Sort menu: custom order, name A–Z, **anniversary (soonest)** — wraps
  Dec → Jan, partners without one sort last.
- Cards: avatar, name (alts show "Name (Variant)"), subtitle, relationship
  badge, favorite star, alt-tree sparkle, anniversary cake.
- Tap a card for the detail sheet (profile actions, alt-self management);
  long-press for favorite / conversations / edit / delete.

## Alt selves

A base partner can have alt selves ("Canon", "Zombie AU") — first-class
cards in the grid, each with a variant name and world. The first partner
ever created automatically becomes a base so alts can link later; other
partners opt in with "Enable alt selves". Deleting a base cascades to its
alts (with exact-count confirmation); deleting an alt touches nothing else.

## Add / Edit form

Avatar pipeline (10 MB cap, smart square crop to 512×512 PNG), identity
presets with custom reveal, Quill description with live word counter
(5000-word cap), the Relationship section (type dropdown with inline
"+ New type…" dialog, label, anniversary picker), AI Personality prompt,
tags (≤ 20, suggested from existing), and manual sort order.
