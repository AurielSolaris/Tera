# Tera — World Hub & World Editor Specification

> **Tera** (Hindi: तेरा) — *"yours"*.  
> A world is not a setting. It is a gravity well that pulls your partners, your lore, and your self into orbit.

---

## Philosophy

In Tera, a **World** is the stage upon which your partners walk and your lore unfolds. It is not merely a backdrop — it is a living system with its own rules, its own creator, its own age. A world can be the Apocryphon universe you built across thousands of words, or a single coffee shop AU that exists only in one afternoon.

Worlds link to **partners** (who inhabit them), **entities** (who shape them), and **lore** (who records them). A world can be freestanding, or it can be the gravitational center that gives meaning to everything else.

---

## Color Adaptation (Both Palettes)

Worlds use the active palette with a slightly heavier, more grounded feel than the airy Partner Hub — worlds are *foundations*.

| Element | Rose Quartz | Sapphire Mist | Notes |
|---------|-------------|---------------|-------|
| World card background | `surface` `#FFF0F3` | `surface` `#E8F0F8` | Slightly more padding than lore cards |
| World card border | `border` `#E8D5E0` | `border` `#D0D8E8` | 1px |
| World card border (linked) | `secondary` `#C9B1FF` | `secondary` `#B4D4C8` | 1.5px — indicates active links to partners/lore |
| World type badge | `primary` `#E8A0B0` | `primary` `#A0B8D8` | Pill, white text |
| Creator badge | `secondary` `#C9B1FF` | `secondary` `#B4D4C8` | Pill, dark text |
| Age badge | `accent` `#FFD6A5` | `accent` `#F4E4BC` | Pill, dark text |
| Linked partner chip | `primaryContainer` `#F4C2D0` | `primaryContainer` `#C2D4E8` | Small avatar + name |
| Linked lore chip | `secondaryContainer` `#E0D4FF` | `secondaryContainer` `#D4E8E0` | Title truncated |
| Notes indicator | `textMuted` `#9A8B99` | `textMuted` `#8B95A8` | Notebook icon |
| Cover image placeholder | `primary` at 8% opacity | `primary` at 8% opacity | Gradient mesh |

---

## Data Model: World

```dart
@collection
class World {
  Id id = Isar.autoIncrement;

  /// Links to UserProfile.uuid
  late String userUuid;

  // ── Identity ──
  late String name;                    // "Apocryphon"
  String? subtitle;                    // "The universe before Creation"
  String? shorthand;                   // "APC" — for quick reference in tags/chips

  // ── Classification ──
  String? worldType;                   // "Original Universe", "Canon AU", "Crossover", "Coffee Shop AU"
  String? creator;                     // "You", "Chuck Shirley", "Original Author", "Collaborative"
  String? age;                         // "Timeless", "13.8 billion years", "3 days", "Eternal"

  // ── The Soul ──
  String description = '';            // Rich text, max 1000 words
  Uint8List? coverImage;               // WebP, 1024×512 (landscape), nullable

  // ── Notes ──
  String notes = '';                  // Free-form scratchpad, max 5000 words, plain text or rich
  // Notes are for raw brainstorming — not polished lore. Rules, mechanics, messy headcanons.

  // ── Linking ──
  List<String> linkedPartnerIds = [];  // FKs to Partners who inhabit this world
  List<String> linkedEntityIds = [];   // FKs to Entities native to this world
  List<String> linkedLoreIds = [];     // FKs to Lores set in this world

  // ── Organization ──
  List<String> tags = [];             // [#apocryphon, #original, #angels, #pre-creation]
  bool isPinned = false;              // Pinned worlds float to top

  // ── Meta ──
  DateTime createdAt = DateTime.now();
  DateTime updatedAt = DateTime.now();
}
```

### Linking Integrity

- **Deleting a World** does **not** cascade-delete linked partners, entities, or lore. Instead:
  - `partner.worldId` → set to `null` (partner becomes worldless, still exists)
  - `entity.worldId` → set to `null`
  - `lore.worldId` → set to `null` (lore becomes freestanding)
  - World record is removed
  - Show confirmation: `"Delete "{name}"? Partners, entities, and lore linked to this world will become freestanding."`

- **Deleting a Partner/Entity/Lore** that is linked to a world:
  - The world automatically removes the ID from its `linkedPartnerIds` / `linkedEntityIds` / `linkedLoreIds` via Isar backlink or manual cleanup.

- **Worldless Partners/Lores** are valid. They appear in the Partner Hub / Lore Hub with a `Freestanding` or `Worldless` badge.

---

## I. Add World Screen

**Route**: `/world/new` or `/world/edit/{id}`  
**Entry**: Full-screen page. Worlds are heavy. They deserve space.  
**Purpose**: Create or edit a world. The forge where gravity is shaped.

### Layout (Scrollable)

```
┌────────────────────────────────────────────┐
│  ← Back                        [Save] [⋯]  │
│  ─────────────────────────────────────────  │
│                                             │
│  Cover Image                                │
│  ┌────────────────────────────────────┐    │
│  │                                    │    │
│  │         [ + Add Cover ]            │    │
│  │         1024×512 recommended       │    │
│  │         Landscape, PNG/JPEG/WebP   │    │
│  │                                    │    │
│  └────────────────────────────────────┘    │
│                                             │
│  Name *                                     │
│  [________________________________________]│
│  The name of your universe.                │
│                                             │
│  Subtitle                                   │
│  [________________________________________]│
│  A one-line description.                   │
│                                             │
│  Shorthand                                  │
│  [________________________________________]│
│  For quick tags and chips. e.g. APC        │
│                                             │
│  ── Classification ──                       │
│                                             │
│  World Type                                 │
│  [Original Universe ▼]  [Custom: ________]│
│  Presets: Original Universe, Canon AU,      │
│  Coffee Shop AU, Modern AU, Fantasy AU,     │
│  Sci-Fi AU, Crossover, Historical AU,      │
│  Horror AU, Post-Apocalyptic, Other         │
│                                             │
│  Creator                                    │
│  [You ▼]  [Custom: ______________________] │
│  Presets: You, Original Author,             │
│  Chuck Shirley, God, The Fandom,            │
│  Collaborative, Unknown, Other              │
│                                             │
│  Age                                        │
│  [________________________________________]│
│  "Timeless", "13.8 billion years",          │
│  "3 days since the coffee shop opened"       │
│                                             │
│  ── Description ──                          │
│                                             │
│  [Rich Text Editor — Quill]                │
│  ┌────────────────────────────────────┐    │
│  │ Bold Italic Heading List Link     │    │
│  │ ─────────────────────────────────  │    │
│  │                                   │    │
│  │ What is this world? What are its  │    │
│  │ rules? What makes it breathe?     │    │
│  │                                   │    │
│  │ Up to 1000 words.                 │    │
│  │                                   │    │
│  └────────────────────────────────────┘    │
│  0 / 1000 words                            │
│                                             │
│  ── Notes ──                                │
│                                             │
│  [Rich Text Editor — Quill]                │
│  ┌────────────────────────────────────┐    │
│  │ Bold Italic List Link             │    │
│  │ ─────────────────────────────────  │    │
│  │                                   │    │
│  │ Raw ideas, rules, mechanics,      │    │
│  │ messy headcanons, things you      │    │
│  │ haven't polished into lore yet.   │    │
│  │                                   │    │
│  │ Up to 5000 words.                 │    │
│  │                                   │    │
│  └────────────────────────────────────┘    │
│  0 / 5000 words                            │
│                                             │
│  ── Links ──                                │
│                                             │
│  Linked Partners                            │
│  [ + Add Partners ]                        │
│  (Tap to link existing partners to this    │
│   world. They will appear in this world's  │
│   roster.)                                  │
│                                             │
│  ┌──────────┐ ┌──────────┐ ┌──────────┐   │
│  │ [Avatar] │ │ [Avatar] │ │ [Avatar] │   │
│  │ Uriel    │ │ Gabriel  │ │ Raphael  │   │
│  │ ✕        │ │ ✕        │ │ ✕        │   │
│  └──────────┘ └──────────┘ └──────────┘   │
│  (Tap ✕ to unlink. Partner is not deleted.)│
│                                             │
│  Linked Lore                                │
│  [ + Add Lore ]                            │
│  (Tap to link existing lore to this world.) │
│                                             │
│  ┌────────────────────┐ ┌────────────────┐  │
│  │ The Judgment of    │ │ The Fall of    │  │
│  │ Solomon            │ │ Lucifer        │  │
│  │ ✕                  │ │ ✕              │  │
│  └────────────────────┘ └────────────────┘  │
│                                             │
│  Linked Entities                            │
│  [ + Add Entities ]                        │
│  (Tap to link existing entities.)           │
│                                             │
│  ── Organization ──                         │
│                                             │
│  Tags                                       │
│  [#apocryphon] [#angels] [+]               │
│                                             │
│  [☐ Pin this world to top]                  │
│                                             │
│  [              Save World               ]   │
│                                             │
└────────────────────────────────────────────┘
```

### Field Specifications

| Field | Type | Required | Validation | Default | Notes |
|-------|------|----------|------------|---------|-------|
| **Cover Image** | `ImagePicker` + crop | No | ≤ 10 MB. PNG, JPEG, WebP. Landscape preferred. Auto-compress to WebP 1024×512. | `null` | Tap to pick. Long-press to remove. Shows filename below. If no cover, card uses gradient placeholder. |
| **Name** | `TextFormField` | Yes | 1–100 chars. Any Unicode. Trim whitespace. | — | Error: `"Your world needs a name."` |
| **Subtitle** | `TextFormField` | No | 1–200 chars. | `null` | Helper: `"A one-line description."` |
| **Shorthand** | `TextFormField` | No | 1–10 chars. Alphanumeric, no spaces. | `null` | Helper: `"For quick tags and chips. e.g. APC"` |
| **World Type** | `DropdownButtonFormField` + custom | No | Preset or custom 1–40 chars. | `null` | Presets: `Original Universe`, `Canon AU`, `Coffee Shop AU`, `Modern AU`, `Fantasy AU`, `Sci-Fi AU`, `Crossover`, `Historical AU`, `Horror AU`, `Post-Apocalyptic`, `Other`. Custom reveals text field. |
| **Creator** | `DropdownButtonFormField` + custom | No | Preset or custom 1–60 chars. | `"You"` | Presets: `You`, `Original Author`, `Chuck Shirley`, `God`, `The Fandom`, `Collaborative`, `Unknown`, `Other`. Custom reveals text field. |
| **Age** | `TextFormField` | No | Free text, 1–50 chars. | `null` | Helper: `"Timeless, 13.8 billion years, 3 days since the coffee shop opened…"` |
| **Description** | `flutter_quill` editor | No | Max 1000 words. Real-time count. | `""` | Toolbar: Bold, Italic, Underline, Heading 1/2, Bullet List, Numbered List, Link, Clear. This is the *polished* summary of the world. |
| **Notes** | `flutter_quill` editor | No | Max 5000 words. Real-time count. | `""` | Toolbar: Bold, Italic, Bullet List, Numbered List, Link, Clear. This is the *messy* scratchpad. Same editor, different mental contract. |
| **Linked Partners** | `MultiSelectBottomSheet` | No | Select from existing partners. Max 100. | `[]` | Shows partner avatar + name + variant badge. Already-linked partners pre-selected. |
| **Linked Lore** | `MultiSelectBottomSheet` | No | Select from existing lore. Max 200. | `[]` | Shows lore title + scope badge + first line. |
| **Linked Entities** | `MultiSelectBottomSheet` | No | Select from existing entities. Max 100. | `[]` | Shows entity name + type. |
| **Tags** | `ChipInput` | No | Each tag: 1–20 chars. Max 20 tags. | `[]` | Suggest existing world tags. |
| **Pin** | `Checkbox` | No | `bool` | `false` | Pinned worlds float to top of hub. |

### Cover Image Pipeline

```dart
class WorldCoverService {
  static final List<String> allowedExtensions = ['png', 'jpg', 'jpeg', 'webp'];
  static const int maxBytes = 10 * 1024 * 1024;
  static const int targetWidth = 1024;
  static const int targetHeight = 512;

  static Future<Uint8List> process(XFile file) async {
    final bytes = await file.readAsBytes();
    if (bytes.length > maxBytes) throw SizeExceededError();

    final image = img.decodeImage(bytes);
    if (image == null) throw InvalidImageError();

    // Resize to fit within 1024×512, preserving aspect ratio
    // If image is portrait, crop to landscape center-weighted
    img.Image processed;
    if (image.width < image.height) {
      // Portrait — crop to landscape from center
      final cropHeight = (image.width * targetHeight / targetWidth).round();
      final y = (image.height - cropHeight) ~/ 2;
      processed = img.copyCrop(image, x: 0, y: y, width: image.width, height: cropHeight);
      processed = img.copyResize(processed, width: targetWidth, height: targetHeight);
    } else {
      // Already landscape or square
      processed = img.copyResize(image, width: targetWidth, height: targetHeight);
    }

    return Uint8List.fromList(img.encodeWebP(processed, quality: 85));
  }
}
```

### Linking Flow

When user taps `+ Add Partners`:

```
┌────────────────────────────────────────────┐
│  Link Partners                         [✕]  │
│  ─────────────────────────────────────────  │
│                                             │
│  [Search partners...           ]          │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ ☑ [Avatar] Uriel (Canon)         │    │
│  │    Base Partner                    │    │
│  └────────────────────────────────────┘    │
│  ┌────────────────────────────────────┐    │
│  │ ☐ [Avatar] Uriel (Supernatural AU)│    │
│  │    Alt Self — Supernatural AU      │    │
│  └────────────────────────────────────┘    │
│  ┌────────────────────────────────────┐    │
│  │ ☑ [Avatar] Gabriel                │    │
│  │    Base Partner                    │    │
│  └────────────────────────────────────┘    │
│                                             │
│  [         Link Selected (2)       ]       │
│                                             │
└────────────────────────────────────────────┘
```

- **Multi-select** with checkboxes.
- **Search** filters by name, display name, variant name, tags.
- **Already-linked** partners are pre-checked. Unchecking removes the link on save.
- **Variant partners** shown with their `variantName` badge.
- **Linking** sets `partner.worldId` to this world's ID AND adds partner ID to `world.linkedPartnerIds`.
- **Unlinking** sets `partner.worldId` to `null` AND removes partner ID from `world.linkedPartnerIds`.

Same pattern for **Lore** and **Entities**.

### Description vs. Notes — Mental Contract

| | Description | Notes |
|--|-------------|-------|
| **Purpose** | Polished summary. The world as you would explain it to someone. | Raw scratchpad. Rules, mechanics, half-formed ideas. |
| **Tone** | Narrative, evocative, complete sentences. | Fragmented, bullet points, shorthand, questions to self. |
| **Length** | 1000 words max | 5000 words max |
| **Used in** | World cards, world detail header, exports | Internal reference only, not shown in cards |
| **Example** | *"Apocryphon is the universe before Creation, where YHWH exists as the Mother Goddess and Lucifer is the first sin of certainty."* | *"Need to figure out if angels have blood. Uriel's wings — feathers or light? Check Enoch text."* |

Both use the same Quill editor, but the UI labels and helper text make the distinction clear.

### Save Behavior

1. **Validation**: Name required. If missing, scroll to field, shake animation, error text.
2. **Word count**: Description > 1000 words → warning: `"This description is {n} words. Consider trimming for readability."` Allow save anyway. Notes > 5000 → same warning.
3. **Shorthand validation**: If provided, must match `RegExp(r'^[a-zA-Z0-9]{1,10}$')`. Error: `"Shorthand must be 1–10 letters or numbers, no spaces."`
4. **Linking sync**: For each selected partner/lore/entity, update both sides of the relationship (world ID on partner/lore/entity, ID in world's linked lists).
5. **Write**: Insert/update Isar.
6. **Navigation**: Pop to previous route (World Hub or calling screen).
7. **Toast**: `"{name} saved."` — `success` color, 2 seconds.

---

## II. World Hub Page

**Route**: `/dashboard/worlds` (bottom nav tab)  
**Purpose**: The atlas. All your worlds, in one scrollable space.

### Layout

```
┌────────────────────────────────────────────┐
│  Tera                              [⚙️]   │
│                                             │
│  Your Worlds                       [Filter▼]│
│  [Search...                    ] [Sort▼]  │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ 📌                                  │    │
│  │ ┌────────────────────────────────┐│    │
│  │ │  [Cover Image or Gradient]     ││    │
│  │ │                                ││    │
│  │ └────────────────────────────────┘│    │
│  │                                    │    │
│  │ Apocryphon                         │    │
│  │ The universe before Creation      │    │
│  │                                    │    │
│  │ Original Universe • You            │    │
│  │ Age: Timeless                      │    │
│  │                                    │    │
│  │ 4 partners • 12 lores • 8 entities│    │
│  │                                    │    │
│  │ [#apocryphon] [#angels] [#pre-creation]│    │
│  └────────────────────────────────────┘    │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ ┌────────────────────────────────┐│    │
│  │ │  [Cover Image or Gradient]     ││    │
│  │ │                                ││    │
│  │ └────────────────────────────────┘│    │
│  │                                    │    │
│  │ Coffee Shop AU                     │    │
│  │ Uriel works at the register.       │    │
│  │                                    │    │
│  │ Canon AU • You                     │    │
│  │ Age: 3 days                        │    │
│  │                                    │    │
│  │ 1 partner • 0 lores • 0 entities  │    │
│  │                                    │    │
│  │ [#coffee-shop] [#modern] [#fluff]  │    │
│  └────────────────────────────────────┘    │
│                                             │
│  [ + Add World ]  (FAB, bottom-right)      │
│                                             │
│  [Dashboard] [Partners] [Worlds] [Lore]     │
└────────────────────────────────────────────┘
```

### World Card Component

```
┌────────────────────────────────────────────┐
│  ┌────────────────────────────────────┐    │
│  │ 📌 (if pinned)                     │    │
│  │                                    │    │
│  │ ┌────────────────────────────────┐│    │
│  │ │                                ││    │
│  │ │   [Cover Image or              ││    │
│  │ │    Gradient Placeholder]       ││    │
│  │ │                                ││    │
│  │ │   1024×512 aspect, 16dp radius ││    │
│  │ │   Gradient: primary 4% →       ││    │
│  │ │   background 0%                ││    │
│  │ │                                ││    │
│  │ └────────────────────────────────┘│    │
│  │                                    │    │
│  │   Name — Subtitle                  │    │
│  │   22sp, bold, text color           │    │
│  │   14sp, textMuted, 1 line          │    │
│  │                                    │    │
│  │   [World Type Badge] [Creator] [Age]│   │
│  │   10sp, pills, horizontal scroll   │    │
│  │                                    │    │
│  │   4 partners • 12 lores • 8 entities│   │
│  │   12sp, textMuted                  │    │
│  │                                    │    │
│  │   [Tag] [Tag] [Tag]                │    │
│  │   10sp, secondaryContainer pills   │    │
│  │                                    │    │
│  └────────────────────────────────────┘    │
└────────────────────────────────────────────┘
```

**Card specs:**
- Padding: 16 dp.
- Border radius: 16 dp.
- Border: 1px `border`. If `linkedPartnerIds.isNotEmpty || linkedLoreIds.isNotEmpty`, border is 1.5px `secondary` (subtle link indicator).
- Background: `surface`.
- Elevation: 0.
- Cover image area: Aspect ratio `2:1` (width = card width, height = width / 2). Border radius 12 dp, clipped.
- Tap: Push to World Detail.
- Long-press: Context menu — Edit, Duplicate, Pin/Unpin, Delete.

### Cover Placeholder

If no `coverImage`:

```
┌────────────────────────────────┐
│                                │
│     🌌                         │
│                                │
│   (Gradient mesh: primary 4%   │
│    → surface 0%, radial,        │
│    center-bottom)              │
│                                │
│   [World initial]              │
│   48sp, primary at 20% opacity │
│                                │
└────────────────────────────────┘
```

- CustomPainter draws a soft radial gradient.
- Centered large initial of the world's name (e.g., "A" for Apocryphon).
- No harsh shapes. The placeholder should feel like a *possibility*.

### Filters & Sort

**Filter bottom sheet:**

```
┌────────────────────────────────────────────┐
│  Filter Worlds                       [✕]    │
│  ─────────────────────────────────────────  │
│                                             │
│  World Type                                 │
│  [All] [Original Universe] [Canon AU]    │
│  [Coffee Shop AU] [Modern AU] [Fantasy AU] │
│  [Sci-Fi AU] [Crossover] [Other]           │
│                                             │
│  Creator                                    │
│  [All] [You] [Original Author] [Unknown]   │
│  [Custom...]                               │
│                                             │
│  Has Linked Partners                        │
│  [Any] [Yes] [No]                          │
│                                             │
│  Has Linked Lore                            │
│  [Any] [Yes] [No]                          │
│                                             │
│  Tags                                       │
│  [#apocryphon] [#angels] ...               │
│                                             │
│  [         Apply Filters          ]          │
│                                             │
└────────────────────────────────────────────┘
```

**Sort options:**
- `Pinned first, then newest` (default)
- `Newest first`
- `Oldest first`
- `Alphabetical (A–Z)`
- `Alphabetical (Z–A)`
- `Most linked partners` (descending)
- `Most linked lore` (descending)

### Search

- Full-text search across `name`, `subtitle`, `shorthand`, `description`, `notes`, and `tags`.
- Debounced 300ms.
- Highlights matching terms in results with `primary` background at 20% opacity.
- Search also matches `creator` and `worldType`.

---

## III. World Detail Page

**Route**: `/world/{id}`  
**Purpose**: The atlas opened to a specific page. Read, navigate, and explore the world.

### Layout

```
┌────────────────────────────────────────────┐
│  ← Back                        [Edit] [⋯]  │
│  ─────────────────────────────────────────  │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │  [Cover Image or Gradient]         │    │
│  │  1024×512, full width, 16dp       │    │
│  │  bottom radius, parallax scroll   │    │
│  └────────────────────────────────────┘    │
│                                             │
│  📌 Apocryphon                            │
│  The universe before Creation              │
│  APC                                       │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ Original Universe • You            │    │
│  │ Age: Timeless                      │    │
│  └────────────────────────────────────┐    │
│                                             │
│  ────────────────────────────────────────  │
│                                             │
│  [Description rendered in full]          │
│                                             │
│  "Apocryphon is the universe before       │
│   Creation, where YHWH exists as the     │
│   Mother Goddess and Lucifer is the first  │
│   sin of certainty..."                     │
│                                             │
│  ────────────────────────────────────────  │
│                                             │
│  Notes                                     │
│  [Tap to expand — 234 words]             │
│  (Collapsible, default collapsed)          │
│                                             │
│  ────────────────────────────────────────  │
│                                             │
│  Linked Partners              [See All →]  │
│  ┌──────────┐ ┌──────────┐ ┌──────────┐   │
│  │ [Avatar] │ │ [Avatar] │ │ [Avatar] │   │
│  │ Uriel    │ │ Gabriel  │ │ Raphael  │   │
│  │ Canon    │ │          │ │          │   │
│  └──────────┘ └──────────┘ └──────────┘   │
│                                             │
│  Linked Lore                  [See All →]  │
│  ┌────────────────────┐ ┌────────────────┐  │
│  │ The Judgment of    │ │ The Fall of    │  │
│  │ Solomon            │ │ Lucifer        │  │
│  │ All Variants ✨    │ │ Freestanding   │  │
│  └────────────────────┘ └────────────────┘  │
│                                             │
│  Linked Entities              [See All →]  │
│  ┌──────────┐ ┌──────────┐ ┌──────────┐   │
│  │ YHWH     │ │ Lucifer  │ │ Azazel   │   │
│  │ Deity    │ │ Demon    │ │ Demon    │   │
│  └──────────┘ └──────────┘ └──────────┘   │
│                                             │
│  ────────────────────────────────────────  │
│                                             │
│  Tags: #apocryphon #angels #pre-creation   │
│                                             │
│  Created: July 12, 2026                    │
│  Last edited: July 12, 2026                │
│                                             │
│  [      Edit World      ]                    │
│                                             │
└────────────────────────────────────────────┘
```

### Cover Image Behavior

- **Parallax scroll**: Cover image scrolls at 0.5× speed, creating depth.
- **If no cover**: Gradient placeholder fills the space, no parallax needed.
- **Tap cover**: Full-screen image viewer with pinch-to-zoom.

### Description Rendering

- Same Quill read-only rendering as Lore Detail.
- Headings: `H1` = 24sp bold, `H2` = 18sp bold.
- Body: 16sp regular, `text` color.
- Max 1000 words — no truncation needed, render in full.

### Notes Section

- **Collapsed by default** — shows `"Notes — {wordCount} words"` with a chevron.
- **Tap to expand** — reveals full Quill-rendered notes inline.
- **Purpose**: The user can reference their messy scratchpad without leaving the world detail.
- **Visual distinction**: Background `surfaceVariant`, left border 3px `textMuted` at 30% opacity, 12dp padding.

### Linked Sections

Each linked section (Partners, Lore, Entities) shows up to 3 items as mini-cards. If more exist, a `"See All →"` button pushes to a filtered list.

**Linked Partner Mini-Card:**
```
┌──────────┐
│ [Avatar] │  48×48 dp, rounded 8dp
│          │
│ Name     │  14sp, bold, 1 line
│ Variant  │  12sp, textMuted, 1 line (if alt)
└──────────┘
```

**Linked Lore Mini-Card:**
```
┌────────────────────┐
│ Title              │  14sp, bold, 1 line
│ Scope Badge        │  10sp pill
│ First line...      │  12sp, textMuted, 1 line
└────────────────────┘
```

**Linked Entity Mini-Card:**
```
┌──────────┐
│ Name     │  14sp, bold
│ Type     │  12sp, textMuted (e.g., "Deity", "Archangel")
└──────────┘
```

**Tap** any mini-card: Navigate to that partner/lore/entity detail.
**"See All →"**: Pushes to a list page filtered to this world's links.

---

## IV. World-Linked List Pages

When user taps `"See All →"` from World Detail:

### `/world/{id}/partners`

```
┌────────────────────────────────────────────┐
│  ← Apocryphon                              │
│  ─────────────────────────────────────────  │
│                                             │
│  Partners in Apocryphon                    │
│  4 entries                                  │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ [Avatar] Uriel — Canon             │    │
│  │    Archangel • she/her • Base       │    │
│  │    [Unlink]                         │    │
│  └────────────────────────────────────┘    │
│  ┌────────────────────────────────────┐    │
│  │ [Avatar] Uriel — Supernatural AU    │    │
│  │    Archangel • she/her • Alt        │    │
│  │    [Unlink]                         │    │
│  └────────────────────────────────────┘    │
│  ...                                        │
│                                             │
│  [ + Link More Partners ]                   │
│                                             │
└────────────────────────────────────────────┘
```

- **Unlink button**: Removes the world link from that partner (sets `partner.worldId = null`). Partner is **not** deleted. Confirmation: `"Unlink {name} from {worldName}? They will become worldless."`
- **"Link More"**: Opens the same multi-select bottom sheet as the editor.

Same pattern for `/world/{id}/lore` and `/world/{id}/entities`.

---

## V. Empty States

### No Worlds Yet

```
┌────────────────────────────────────────────┐
│                                            │
│              🌌                            │
│                                            │
│         Your atlas is blank.               │
│                                            │
│    The worlds are waiting for you to       │
│    name them.                              │
│                                            │
│         [ + Add World ]                    │
│                                            │
└────────────────────────────────────────────┘
```

- Background: `background` with radial gradient (`primary` at 3% opacity, center).
- Illustration: Stylized globe/orbit icon in `primary` at 10% opacity, CustomPainter.

### No Filtered Results

```
No worlds match your filters.
[Clear Filters]
```

### World Detail — No Linked Partners

```
No partners inhabit this world yet.
[ + Link Partners ]
```

### World Detail — No Linked Lore

```
No lore is set in this world yet.
[ + Link Lore ]
```

---

## VI. Interactions & Gestures

| Gesture | Target | Action |
|---------|--------|--------|
| **Tap** | World card | Push to World Detail. |
| **Long-press** | World card | Context menu: Edit, Duplicate, Pin/Unpin, Delete. Haptic feedback. |
| **Swipe left** | World card (list) | Reveal: Edit, Delete. |
| **Tap** | Cover image | Full-screen viewer with pinch-to-zoom. |
| **Tap** | Notes section | Expand/collapse. |
| **Tap** | Linked mini-card | Navigate to partner/lore/entity detail. |
| **Tap** | "See All →" | Push to filtered list. |
| **Tap** | Tag chip | Search hub filtered by that tag. |

---

## VII. Accessibility

- **Card semantics**: `"{name}. {subtitle if present}. {worldType}. {creator}. Age: {age}. {n} partners, {n} lore, {n} entities. Double-tap to open."`
- **Cover image**: `"Cover image for {name}."` or `"No cover image set."` if placeholder.
- **Notes section**: `"Notes, {wordCount} words, collapsed. Double-tap to expand."` / `"expanded."`
- **Linked sections**: `"Linked partners: {name}, {name}, and {n} more."`
- **Color contrast**: All text on card surfaces ≥ 4.5:1. `textMuted` on `surface` ≥ 3:1.
- **Focus mode**: Respect `prefersReducedMotion` — no parallax, static cover.

---

## VIII. Copy Text (Exact Strings)

| Location | String |
|----------|--------|
| Add World title | `Add World` |
| Edit World title | `Edit World` |
| Cover picker label | `+ Add Cover` |
| Cover picker sub | `1024×512 recommended\nLandscape, PNG/JPEG/WebP` |
| Name hint | `Name *` |
| Name helper | `The name of your universe.` |
| Subtitle hint | `Subtitle` |
| Subtitle helper | `A one-line description.` |
| Shorthand hint | `Shorthand` |
| Shorthand helper | `For quick tags and chips. e.g. APC` |
| Shorthand error | `Shorthand must be 1–10 letters or numbers, no spaces.` |
| World Type label | `World Type` |
| World Type presets | `Original Universe`, `Canon AU`, `Coffee Shop AU`, `Modern AU`, `Fantasy AU`, `Sci-Fi AU`, `Crossover`, `Historical AU`, `Horror AU`, `Post-Apocalyptic`, `Other` |
| Creator label | `Creator` |
| Creator presets | `You`, `Original Author`, `Chuck Shirley`, `God`, `The Fandom`, `Collaborative`, `Unknown`, `Other` |
| Age hint | `Age` |
| Age helper | `Timeless, 13.8 billion years, 3 days since the coffee shop opened…` |
| Description placeholder | `What is this world? What are its rules? What makes it breathe?\n\nUp to 1000 words.` |
| Description word count | `{n} / 1000 words` |
| Description warning | `This description is {n} words. Consider trimming for readability.` |
| Notes placeholder | `Raw ideas, rules, mechanics, messy headcanons, things you haven't polished into lore yet.\n\nUp to 5000 words.` |
| Notes word count | `{n} / 5000 words` |
| Notes warning | `This notes section is {n} words.` |
| Notes collapsed label | `Notes — {n} words` |
| Notes expanded label | `Notes` |
| Link Partners label | `Linked Partners` |
| Link Partners button | `+ Add Partners` |
| Link Partners helper | `Tap to link existing partners to this world. They will appear in this world's roster.` |
| Link Lore label | `Linked Lore` |
| Link Lore button | `+ Add Lore` |
| Link Lore helper | `Tap to link existing lore to this world.` |
| Link Entities label | `Linked Entities` |
| Link Entities button | `+ Add Entities` |
| Link Entities helper | `Tap to link existing entities.` |
| Unlink button | `Unlink` |
| Unlink partner confirmation | `Unlink {name} from {worldName}? They will become worldless.` |
| Tags hint | `Tags` |
| Pin checkbox | `Pin this world to top` |
| Save button | `Save World` |
| Hub title | `Your Worlds` |
| Search hint | `Search worlds...` |
| Filter button | `Filter` |
| Sort button | `Sort` |
| Empty state title | `Your atlas is blank.` |
| Empty state body | `The worlds are waiting for you to name them.` |
| Add FAB | `+ Add World` |
| Detail linked partners header | `Linked Partners` |
| Detail linked lore header | `Linked Lore` |
| Detail linked entities header | `Linked Entities` |
| See All button | `See All →` |
| Link More button | `+ Link More {type}` |
| No linked partners | `No partners inhabit this world yet.` |
| No linked lore | `No lore is set in this world yet.` |
| No linked entities | `No entities are native to this world yet.` |
| Delete confirmation | `Delete "{name}"? Partners, entities, and lore linked to this world will become freestanding.` |
| Duplicate toast | `"{name}" duplicated.` |
| Pin toast | `"{name}" pinned.` |
| Unpin toast | `"{name}" unpinned.` |
| Created meta | `Created: {date}` |
| Edited meta | `Last edited: {date}` |
| Partners count | `{n} partners` |
| Lore count | `{n} lore` |
| Entities count | `{n} entities` |

---

## IX. Flutter Implementation Notes

### Packages

```yaml
dependencies:
  flutter_quill: ^9.0.0
  flutter_quill_extensions: ^9.0.0
  isar: ^3.1.0
  isar_flutter_libs: ^3.1.0
  image_picker: ^1.1.0
  image_cropper: ^7.0.0
  flutter_image_compress: ^2.3.0
  image: ^4.2.0
```

### Cover Image Parallax

```dart
class ParallaxCover extends StatelessWidget {
  final Uint8List? coverImage;
  final String worldName;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      expandedHeight: 200, // 2:1 aspect for standard width
      pinned: true,
      flexibleSpace: FlexibleSpaceBar(
        background: coverImage != null
          ? Image.memory(coverImage, fit: BoxFit.cover)
          : WorldCoverPlaceholder(name: worldName),
      ),
    );
  }
}
```

For custom parallax (more control):

```dart
class ParallaxCoverCustom extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            // Calculate parallax offset based on scroll metrics
            return false;
          },
          child: Stack(
            children: [
              Positioned(
                top: scrollOffset * 0.5,
                child: Image.memory(coverImage, fit: BoxFit.cover),
              ),
            ],
          ),
        );
      },
    );
  }
}
```

### World Card Placeholder (CustomPainter)

```dart
class WorldCoverPlaceholder extends StatelessWidget {
  final String name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: RadialGradient(
          center: Alignment(0.3, 0.7),
          radius: 0.8,
          colors: [
            theme.colorScheme.primary.withOpacity(0.04),
            theme.colorScheme.surface.withOpacity(0.0),
          ],
        ),
      ),
      child: Center(
        child: Text(
          name.isNotEmpty ? name[0].toUpperCase() : '?',
          style: TextStyle(
            fontSize: 48,
            fontWeight: FontWeight.w200,
            color: theme.colorScheme.primary.withOpacity(0.2),
          ),
        ),
      ),
    );
  }
}
```

### Linking Bottom Sheet (Reusable)

```dart
class LinkBottomSheet<T> extends StatelessWidget {
  final String title;
  final List<T> allItems;
  final List<T> selectedItems;
  final String Function(T) itemTitle;
  final Widget Function(T) itemLeading;
  final String Function(T)? itemSubtitle;
  final ValueChanged<List<T>> onSelectionChanged;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (_, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: ListView.builder(
            controller: scrollController,
            itemCount: allItems.length,
            itemBuilder: (_, index) {
              final item = allItems[index];
              final isSelected = selectedItems.contains(item);
              return CheckboxListTile(
                value: isSelected,
                onChanged: (_) => toggleSelection(item),
                title: Text(itemTitle(item)),
                subtitle: itemSubtitle != null ? Text(itemSubtitle!(item)) : null,
                secondary: itemLeading(item),
                activeColor: Theme.of(context).colorScheme.primary,
              );
            },
          ),
        );
      },
    );
  }
}
```

### Notes Expand/Collapse

```dart
class ExpandableNotes extends StatefulWidget {
  final String notesDeltaJson;
  final int wordCount;

  @override
  State<ExpandableNotes> createState() => _ExpandableNotesState();
}

class _ExpandableNotesState extends State<ExpandableNotes> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border(
          left: BorderSide(
            color: theme.colorScheme.onSurfaceVariant.withOpacity(0.3),
            width: 3,
          ),
        ),
      ),
      child: ExpansionTile(
        title: Text(
          _expanded ? 'Notes' : 'Notes — ${widget.wordCount} words',
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        trailing: Icon(
          _expanded ? Icons.expand_less : Icons.expand_more,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        onExpansionChanged: (expanded) => setState(() => _expanded = expanded),
        children: [
          Padding(
            padding: EdgeInsets.all(16),
            child: QuillEditor.basic(
              controller: QuillController(
                document: Document.fromDelta(
                  Delta.fromJson(jsonDecode(widget.notesDeltaJson)),
                ),
                selection: TextSelection.collapsed(offset: 0),
              ),
              readOnly: true,
            ),
          ),
        ],
      ),
    );
  }
}
```

---

*Document version: 1.0*  
*For Tera Flutter App*  
*A world is not a setting. It is a gravity well that pulls your partners, your lore, and your self into orbit.*
