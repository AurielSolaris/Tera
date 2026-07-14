# Tera — Lore Hub & Lore Editor Specification

> **Tera** (Hindi: तेरा) — *"yours"*.  
> Lore is the memory of your world. It belongs to no one else.

---

## Philosophy

Lore in Tera is **not a blog post**. It is scripture you write for a universe only you inhabit. It can be a single breath of a paragraph, or a bullet-pointed chronicle of a war across eleven heavens. It can be tied to a partner, an entity, a world, or nothing at all — floating freestanding like a dream you have not yet placed.

The editor does not hurry you. The scope selector remembers that your base partner and their alt selves may share a history, or may not. You decide where each story lives.

---

## Color Adaptation (Both Palettes)

Lore uses the active palette with subtle shifts to distinguish it from the Partner Hub.

| Element | Rose Quartz | Sapphire Mist | Notes |
|---------|-------------|---------------|-------|
| Lore card background | `surface` `#FFF0F3` | `surface` `#E8F0F8` | Slightly more padded than partner cards |
| Lore card border | `border` `#E8D5E0` | `border` `#D0D8E8` | 1px |
| Lore card border (world-linked) | `secondary` `#C9B1FF` | `secondary` `#B4D4C8` | 1.5px — indicates world attribution |
| Scope badge — Base | `primary` `#E8A0B0` | `primary` `#A0B8D8` | Pill, white text |
| Scope badge — Variant | `secondary` `#C9B1FF` | `secondary` `#B4D4C8` | Pill, dark text |
| Scope badge — All Variants | `accent` `#FFD6A5` | `accent` `#F4E4BC` | Pill, dark text — gold glow |
| Scope badge — Freestanding | `textMuted` `#9A8B99` | `textMuted` `#8B95A8` | Pill, subtle |
| Timeline chip | `primaryContainer` `#F4C2D0` | `primaryContainer` `#C2D4E8` | Small, left-aligned on card |
| World link chip | `secondaryContainer` `#E0D4FF` | `secondaryContainer` `#D4E8E0` | Right-aligned |
| Editor toolbar | `surfaceVariant` `#FAD4E0` | `surfaceVariant` `#D4E0F0` | Sticky top |
| Bullet point indicator | `primary` | `primary` | Small dot, 6dp |
| Content placeholder | `textMuted` at 60% | `textMuted` at 60% | Italic |

---

## Data Model: Lore

```dart
@collection
class Lore {
  Id id = Isar.autoIncrement;

  /// Links to UserProfile.uuid
  late String userUuid;

  // ── Identity ──
  late String title;              // "The Judgment of Solomon"
  String? subtitle;                // "Uriel brings God's judgment upon the kingdom"

  // ── Content ──
  String content = '';           // Quill Delta JSON (rich text)
  late LoreFormat format;         // paragraph | bulletPoints

  // ── Attribution ──
  /// Who is this lore about? Nullable for freestanding lore.
  String? entityId;              // FK to Entity (canonical worldbuilding entry)
  String? partnerId;             // FK to Partner (specific partner card)
  String? variantPartnerId;      // FK to Partner (specific alt self)

  /// Scope determines how the lore propagates across the alt-self tree
  late LoreScope scope;

  // ── World ──
  /// Nullable = freestanding lore (belongs to no world yet)
  String? worldId;               // FK to World

  // ── Timeline ──
  String? timelineDate;          // "745 AD", "Day 1", "Before Creation", "Year 1863"
  DateTime? chronologicalOrder;    // For sorting when timelineDate is ambiguous

  // ── Organization ──
  List<String> tags = [];        // [#judgment, #solomon, #scripture]
  bool isPinned = false;         // Pinned lores float to top

  // ── Meta ──
  DateTime createdAt = DateTime.now();
  DateTime updatedAt = DateTime.now();
}

enum LoreFormat {
  paragraph,      // Single flowing rich text (default)
  bulletPoints,   // Structured as bullet list — each bullet is a rich text block
}

enum LoreScope {
  baseOnly,       // Lore applies only to the base entity / base partner
  variantOnly,    // Lore applies only to a specific variant partner
  allVariants,    // Lore applies to base + all alt selves (universal canon)
  freestanding,   // No entity/partner link — pure worldbuilding text
}
```

### Scope Logic

```
Base Partner: Uriel
    ├── Alt: Canon Uriel
    ├── Alt: Zombie AU Uriel
    ├── Alt: Supernatural AU Uriel  ← Favorite
    └── Alt: ORV-999 Uriel

Lore A (scope: baseOnly, partnerId: Uriel-base)
    → Visible only on Base Uriel's profile

Lore B (scope: variantOnly, variantPartnerId: Supernatural-Uriel)
    → Visible only on Supernatural AU Uriel's profile

Lore C (scope: allVariants, partnerId: Uriel-base)
    → Visible on Base Uriel + ALL alt selves
    → Shown with gold "All Variants" badge

Lore D (scope: freestanding, worldId: null)
    → Lives in Lore Hub only
    → Not attached to any partner/entity card
    → Can be linked to a world later
```

### Linking Rules

| Scope | `entityId` | `partnerId` | `variantPartnerId` | `worldId` | Behavior |
|-------|-----------|-------------|-------------------|-----------|----------|
| **baseOnly** | Optional | Required | `null` | Optional | Lore appears on base partner card and base entity page. If `worldId` set, also appears in world timeline. |
| **variantOnly** | Optional | `null` | Required | Optional | Lore appears only on the specific variant partner card. If `entityId` set, links to variant entity. |
| **allVariants** | Optional | Required | `null` | Optional | Lore appears on base partner + ALL alt selves. Gold badge. If `worldId` set, appears in world timeline. |
| **freestanding** | Optional | `null` | `null` | Optional | No partner card link. Lives in Lore Hub. If `entityId` set, appears on entity page. If `worldId` set, appears in world timeline. |

**Important:** `partnerId` and `variantPartnerId` are mutually exclusive. If `variantPartnerId` is set, `partnerId` must be `null` (the variant's `basePartnerId` is derived from the Partner record itself).

---

## I. Add Lore Screen

**Route**: `/lore/new` or `/lore/edit/{id}`  
**Entry**: Full-screen page. Lore deserves space.  
**Purpose**: Write, attribute, and place a piece of lore in your world.

### Layout (Scrollable)

```
┌────────────────────────────────────────────┐
│  ← Back                        [Save] [⋯]  │
│  ─────────────────────────────────────────  │
│                                             │
│  Title *                                    │
│  [________________________________________]│
│  The name of this story.                   │
│                                             │
│  Subtitle                                   │
│  [________________________________________]│
│  A line of context.                        │
│                                             │
│  ── Format ──                               │
│                                             │
│  [Paragraph ●]  [Bullet Points ○]         │
│                                             │
│  ── Content ──                              │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ Bold Italic Heading List Link     │    │
│  │ ─────────────────────────────────  │    │
│  │                                    │    │
│  │ Write what happened.               │    │
│  │                                    │    │
│  │ Or list the truths:                │    │
│  │ • Uriel taught Noah to build.      │    │
│  │ • She showed Enoch the stars.      │    │
│  │ • She does not forgive demons.     │    │
│  │                                    │    │
│  │ Up to 10,000 words.               │    │
│  │                                    │    │
│  └────────────────────────────────────┘    │
│  0 / 10,000 words                          │
│                                             │
│  ── Attribution ──                          │
│                                             │
│  Who is this lore about?                    │
│                                             │
│  [No one / Freestanding ▼]                 │
│                                             │
│  (If partner selected:)                     │
│  Scope:                                     │
│  [● Base Only] [○ Variant Only]            │
│   [○ All Variants]                          │
│                                             │
│  (If Variant Only selected:)                │
│  Variant:                                   │
│  [Supernatural AU Uriel ▼]                 │
│                                             │
│  ── World ──                                │
│                                             │
│  Belongs to a world?                        │
│  [Freestanding ○]  [Apocryphon ●]          │
│  [+ Create New World]                     │
│                                             │
│  ── Timeline ──                             │
│                                             │
│  When does this take place?                 │
│  [Before Creation          ]               │
│  Free text. "745 AD", "Day 1", "Year 1863"  │
│                                             │
│  Sort Order (optional)                      │
│  [________________________]                 │
│  For chronological sorting.                 │
│                                             │
│  ── Organization ──                         │
│                                             │
│  Tags                                       │
│  [#judgment] [#solomon] [+]                │
│                                             │
│  [☐ Pin this lore to top]                  │
│                                             │
│  [              Save Lore                ]   │
│                                             │
└────────────────────────────────────────────┘
```

### Field Specifications

| Field | Type | Required | Validation | Default | Notes |
|-------|------|----------|------------|---------|-------|
| **Title** | `TextFormField` | Yes | 1–120 chars. Any Unicode. Trim. | — | Error: "Every story needs a name." |
| **Subtitle** | `TextFormField` | No | 1–200 chars. | `null` | Helper: "A line of context." |
| **Format** | `SegmentedButton` (2 options) | Yes | `paragraph` or `bulletPoints` | `paragraph` | Toggles editor default state. Does not destroy content on switch — bullets convert to paragraphs with line breaks, paragraphs convert to single bullet. |
| **Content** | `flutter_quill` editor | No | Max 10,000 words. Real-time count. | `""` | Toolbar: Bold, Italic, Underline, Strikethrough, Heading 1/2, Bullet List, Numbered List, Checkbox List, Quote, Link, Clear. If `format == bulletPoints`, Bullet List button is pre-toggled and highlighted. |
| **Attribution** | `DropdownButtonFormField` | No | Select from Partners (base + variants), Entities, or `Freestanding`. | `null` | Filtered by user partners/entities. Searchable. Shows avatar + name. |
| **Scope** | `SegmentedButton` (3 options) | Conditional | `baseOnly`, `variantOnly`, `allVariants` | `baseOnly` | Only visible if attribution is a **base partner** (not freestanding, not entity-only). Hidden if attribution is a variant partner (auto-sets `variantOnly`). |
| **Variant Selector** | `DropdownButtonFormField` | Conditional | Must be an alt of selected base partner. | `null` | Only visible if Scope = `variantOnly`. Shows variant name + avatar. |
| **World** | `DropdownButtonFormField` + `TextButton` | No | Select existing world, `Freestanding`, or create new. | `Freestanding` | If user has no worlds, shows "Freestanding" only + "+ Create New World" button. |
| **Timeline Date** | `TextFormField` | No | Free text, 1–50 chars. | `null` | Helper: "745 AD, Day 1, Before Creation, Year 1863…" No forced date parsing — keep it fiction-flexible. |
| **Chronological Order** | `TextFormField` (numeric) | No | Integer ≥ 0. | `null` | Helper: "For sorting when dates are ambiguous." |
| **Tags** | `ChipInput` | No | Each tag: 1–20 chars. Max 20 tags. | `[]` | Suggest existing lore tags. |
| **Pin** | `Checkbox` | No | `bool` | `false` | Pinned lores appear at top of hub and partner lore lists. |

### Format Toggle Behavior

When user switches `paragraph` ↔ `bulletPoints`:

1. **Paragraph → BulletPoints**: Each paragraph break becomes a bullet point. Single paragraph = single bullet.
2. **BulletPoints → Paragraph**: Each bullet becomes a paragraph separated by a blank line. Nested bullets become indented paragraphs with an em-dash prefix.
3. **Content is preserved.** The toggle only changes the *visual default* and *word count calculation* (bullets count words individually).

### Attribution Flow

```
User taps "Who is this lore about?"
    │
    ├── Option 1: "Freestanding" 
    │   → Scope hidden. World optional. Lore lives only in hub.
    │
    ├── Option 2: "Entity: Uriel (Archangel)" 
    │   → Scope hidden (entities have no variants). World optional.
    │   → entityId set.
    │
    ├── Option 3: "Partner: Uriel (Base)" 
    │   → Scope selector appears: [Base Only] [Variant Only] [All Variants]
    │   → partnerId set.
    │
    └── Option 4: "Partner: Uriel (Supernatural AU)" 
        → Scope auto-sets to Variant Only (hidden/locked).
        → variantPartnerId set.
        → partnerId = null.
```

### World Creation Shortcut

If user taps "+ Create New World" mid-form:
1. Save current form state to temporary Riverpod provider.
2. Push `/world/new?returnTo=/lore/new`.
3. After world creation, pop back with `worldId` pre-selected.
4. Restore form state.

### Save Behavior

1. **Validation**: Title required. If missing, scroll to field, shake animation, error text.
2. **Word count**: If > 10,000 words, show warning: `"This lore is {n} words. Longer lores may load slowly."` Allow save anyway.
3. **Scope validation**: If `scope == variantOnly` and no `variantPartnerId`, error: "Select a variant."
4. **Write**: Insert/update Isar. If `scope == allVariants`, write once — the query logic handles propagation.
5. **Navigation**: Pop to previous route (Lore Hub or Partner Detail).
6. **Toast**: `"[Title] saved."` — `success` color, 2 seconds.

---

## II. Lore Hub Page

**Route**: `/dashboard/lore` (bottom nav tab)  
**Purpose**: The library. All lores, regardless of attachment, in one scrollable space.

### Layout

```
┌────────────────────────────────────────────┐
│  Tera                              [⚙️]   │
│                                             │
│  Your Lore                         [Filter▼]│
│  [Search...                    ] [Sort▼]  │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ 📌 The Judgment of Solomon         │    │
│  │    Base Only • Apocryphon          │    │
│  │    "Uriel descended upon the..."   │    │
│  │    #judgment #solomon              │    │
│  └────────────────────────────────────┘    │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ The Ark — Instructions to Noah     │    │
│  │    All Variants ✨ • Apocryphon    │    │
│  │    • Uriel taught Noah the measure │    │
│  │    • She gave him the blueprint    │    │
│  │    • She did not smile             │    │
│  │    #noah #ark #instruction         │    │
│  └────────────────────────────────────┘    │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ A Note on Sapphire Stones          │    │
│  │    Freestanding                    │    │
│  │    "In Solomonic texts, Uriel is..."│    │
│  │    #research #sapphire #solomon    │    │
│  └────────────────────────────────────┘    │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ The Fall of Lucifer                │    │
│  │    Freestanding • Apocryphon        │    │
│  │    "The first sin was certainty..." │    │
│  │    #lucifer #fall #beginnings      │    │
│  └────────────────────────────────────┘    │
│                                             │
│  [ + Add Lore ]  (FAB, bottom-right)       │
│                                             │
│  [Dashboard] [Partners] [Worlds] [Lore]     │
└────────────────────────────────────────────┘
```

### Lore Card Component

```
┌────────────────────────────────────────────┐
│  ┌────────────────────────────────────┐    │
│  │ 📌 (if pinned)                     │    │
│  │ Title — Subtitle                   │    │
│  │                                    │    │
│  │ [Scope Badge] [World Chip]         │    │
│  │                                    │    │
│  │ Content preview (first 3 lines)    │    │
│  │ • If bullet format: first 2 bullets│    │
│  │ • If paragraph: first 120 chars    │    │
│  │                                    │    │
│  │ [Tag] [Tag]          Timeline Date │    │
│  └────────────────────────────────────┘    │
└────────────────────────────────────────────┘
```

**Card specs:**
- Padding: 16 dp.
- Border radius: 16 dp.
- Border: 1px `border`. If `worldId != null`, border is 1.5px `secondary` (subtle world-link indicator).
- Background: `surface`.
- Elevation: 0.
- Tap: Push to Lore Detail.
- Long-press: Context menu — Edit, Duplicate, Pin/Unpin, Delete.

### Scope Badge Visuals

| Scope | Badge Text | Background | Text Color | Icon |
|-------|-----------|------------|------------|------|
| **baseOnly** | `Base` | `primary` | White | None |
| **variantOnly** | `Variant` | `secondary` | `text` | Small branch icon |
| **allVariants** | `All Variants` | `accent` | `text` | ✨ Sparkle icon |
| **freestanding** | `Freestanding` | `surfaceVariant` | `textMuted` | Floating cloud icon |

### Filters & Sort

**Filter bottom sheet:**

```
┌────────────────────────────────────────────┐
│  Filter Lore                       [✕]    │
│  ─────────────────────────────────────────  │
│                                             │
│  Scope                                      │
│  [All] [Base] [Variant] [All Variants]     │
│  [Freestanding]                             │
│                                             │
│  Attribution                                │
│  [All Partners] [Uriel] [Gabriel] ...      │
│  [All Entities] [Uriel (Entity)] ...       │
│                                             │
│  World                                      │
│  [All] [Freestanding] [Apocryphon] ...     │
│                                             │
│  Format                                     │
│  [All] [Paragraph] [Bullet Points]         │
│                                             │
│  Tags                                       │
│  [#judgment] [#sapphire] ...               │
│                                             │
│  [         Apply Filters          ]        │
│                                             │
└────────────────────────────────────────────┘
```

**Sort options:**
- `Newest first` (default)
- `Oldest first`
- `Alphabetical (A–Z)`
- `Alphabetical (Z–A)`
- `Chronological` (by `timelineDate` + `chronologicalOrder`)
- `Pinned first, then newest`

### Search

- Full-text search across `title`, `subtitle`, `content`, and `tags`.
- Debounced 300ms.
- Highlights matching terms in results with `primary` background at 20% opacity.

---

## III. Lore Detail Page

**Route**: `/lore/{id}`  
**Purpose**: Read a lore in full. The quiet room.

### Layout

```
┌────────────────────────────────────────────┐
│  ← Back                        [Edit] [⋯]  │
│  ─────────────────────────────────────────  │
│                                             │
│  📌 The Judgment of Solomon                 │
│  Uriel brings God's judgment upon the       │
│  kingdom of Solomon.                        │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ Base Only    •    Apocryphon      │    │
│  │ About: Uriel (Base)               │    │
│  │ Timeline: 745 AD                  │    │
│  └────────────────────────────────────┘    │
│                                             │
│  ────────────────────────────────────────  │
│                                             │
│  [Full rich text content rendered here]    │
│                                             │
│  If bullet format:                         │
│  • Each bullet is a rich text block        │
│  • Indented with 24dp left padding         │
│  • Bullet dot: 6dp circle, primary color   │
│  • Spacing between bullets: 12dp           │
│                                             │
│  If paragraph format:                      │
│  • Standard rich text flow                 │
│  • Heading 1/2 have 24dp top padding       │
│  • Paragraphs have 16dp bottom padding     │
│                                             │
│  ────────────────────────────────────────  │
│                                             │
│  Tags: #judgment #solomon #scripture       │
│                                             │
│  Created: July 12, 2026                    │
│  Last edited: July 12, 2026                │
│                                             │
│  [Related Lores]                            │
│  ┌──────────┐ ┌──────────┐ ┌──────────┐   │
│  │ The Ark  │ │ Sodom    │ │ Enoch's  │   │
│  │          │ │          │ │ Vision   │   │
│  └──────────┘ └──────────┘ └──────────┘   │
│  (Same partner, same world, or shared tags)│
│                                             │
│  [      Edit Lore      ]                   │
│                                             │
└────────────────────────────────────────────┘
```

### Content Rendering

**Paragraph mode:**
- Render Quill Delta via `flutter_quill` read-only controller.
- Headings: `H1` = 28sp bold, `H2` = 22sp bold.
- Body: 16sp regular, `text` color.
- Links: `primary` color, underlined. Tap opens confirmation dialog (external link warning).
- Quotes: Left border 4px `secondary`, background `surfaceVariant`, 16dp padding.

**Bullet Points mode:**
- Each bullet is a rich text block (may contain bold, italic, links).
- Bullet indicator: 6dp circle, `primary` color, vertically centered with first line.
- Left padding: 24dp (bullet) + 12dp (gap to text) = 36dp total indent.
- Spacing between bullets: 12dp.
- Nested bullets: Additional 24dp indent, bullet becomes 4dp dash.

### Related Lores

Query logic:
```dart
Future<List<Lore>> getRelatedLores(String loreId) async {
  final lore = await isar.lores.getById(loreId);
  return isar.lores
    .where()
    .partnerIdEqualTo(lore.partnerId)
    .or().worldIdEqualTo(lore.worldId)
    .or().tagsElementAnyEqualTo(lore.tags)
    .and().not().idEqualTo(loreId)
    .limit(6)
    .findAll();
}
```

Shown as horizontal scroll of mini cards.

---

## IV. Partner Lore Tab (Contextual View)

When viewing a partner card (from Partner Hub), a **Lore** tab shows only lores attributed to this partner, filtered by scope logic.

### Scope Propagation Query

```dart
Future<List<Lore>> getLoresForPartner(Partner partner) async {
  final isBase = partner.isBasePartner;
  final baseId = isBase ? partner.id : partner.basePartnerId;

  return isar.lores
    .where()
    .group((q) => q
      // Directly attributed to this specific partner/variant
      .partnerIdEqualTo(partner.id)
      .or().variantPartnerIdEqualTo(partner.id)
      // OR: base-only lore on the base partner (only show if this IS the base)
      .or().partnerIdEqualTo(baseId).and().scopeEqualTo(LoreScope.baseOnly).and().isBasePartnerEqualTo(isBase)
      // OR: all-variants lore on the base partner (show on base + all alts)
      .or().partnerIdEqualTo(baseId).and().scopeEqualTo(LoreScope.allVariants)
    )
    .sortByIsPinnedDesc()
    .thenByCreatedAtDesc()
    .findAll();
}
```

### Layout (Partner Detail → Lore Tab)

```
┌────────────────────────────────────────────┐
│  [Profile] [Gallery] [Scrapbook] [Lore]   │
│  ────────────────────────────────────────  │
│                                             │
│  Lore about Uriel (Supernatural AU)       │
│  12 entries                                 │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ 📌 The Judgment of Solomon       │    │
│  │    All Variants ✨                │    │
│  │    "Uriel descended..."          │    │
│  └────────────────────────────────────┘    │
│  ┌────────────────────────────────────┐    │
│  │ Her Wings in This World          │    │
│  │    Variant Only                   │    │
│  │    • Black wings, not gold        │    │
│  │    • Purple eyes, not blue        │    │
│  └────────────────────────────────────┘    │
│  ┌────────────────────────────────────┐    │
│  │ Why She Wants Heaven              │    │
│  │    Variant Only                   │    │
│  │    "Chuck Shirley made her..."    │    │
│  └────────────────────────────────────┘    │
│                                             │
│  [ + Add Lore About Uriel ]                │
│  (Pre-fills attribution to this partner) │
│                                             │
└────────────────────────────────────────────┘
```

- **Scope badges** are shown on each card so user knows which lores are universal vs variant-specific.
- **"Add Lore About [Name]"** button pre-fills the attribution field and sets appropriate scope defaults.

---

## V. Empty States

### No Lore Yet

```
┌────────────────────────────────────────────┐
│                                            │
│              📜                            │
│                                            │
│         Your library is silent.            │
│                                            │
│    The stories are waiting for you to      │
│    write them.                             │
│                                            │
│         [ + Add Lore ]                     │
│                                            │
└────────────────────────────────────────────┘
```

- Background: `background` with radial gradient (`primary` at 3% opacity, center).
- Illustration: Stylized scroll/book icon in `primary` at 10% opacity, CustomPainter.

### No Filtered Results

```
No lore matches your filters.
[Clear Filters]
```

### Partner Lore Tab — No Lore

```
No lore written about [Name] yet.
[ + Add Lore About [Name] ]
```

---

## VI. Interactions & Gestures

| Gesture | Target | Action |
|---------|--------|--------|
| **Tap** | Lore card | Push to Lore Detail. |
| **Long-press** | Lore card | Context menu: Edit, Duplicate, Pin/Unpin, Delete. Haptic feedback. |
| **Swipe left** | Lore card (list) | Reveal: Edit, Delete. |
| **Tap** | Scope badge | Tooltip: `"This lore applies to: [Base Only / Variant: Name / All Variants / Freestanding]"` |
| **Tap** | World chip | Navigate to World Detail (if world page exists). |
| **Tap** | Attribution link in detail | Navigate to Partner Detail or Entity page. |
| **Double-tap** | Content area (detail) | Toggle "Focus Mode" — hides chrome, full-bleed text, `background` color, no borders. |

---

## VII. Accessibility

- **Card semantics**: `"[Title]. [Scope]. [World if set]. [Timeline if set]. Double-tap to read."`
- **Bullet points**: Each bullet announced as `"Bullet: [text content]"`.
- **Focus mode**: Respects `prefersReducedMotion` — no fade animation.
- **Word count**: Announced via `LiveRegion` when crossing 1000-word thresholds.
- **Color**: Scope badges use both color AND icon/text. "All Variants" has sparkle icon. "Freestanding" has cloud icon.

---

## VIII. Copy Text (Exact Strings)

| Location | String |
|----------|--------|
| Add Lore title | `Add Lore` |
| Edit Lore title | `Edit Lore` |
| Title hint | `Title *` |
| Title helper | `The name of this story.` |
| Subtitle hint | `Subtitle` |
| Subtitle helper | `A line of context.` |
| Format label | `Format` |
| Format paragraph | `Paragraph` |
| Format bullets | `Bullet Points` |
| Content placeholder | `Write what happened.\n\nOr list the truths.\n\nUp to 10,000 words.` |
| Word count | `{n} / 10,000 words` |
| Word count warning | `This lore is {n} words. Longer lores may load slowly.` |
| Attribution label | `Who is this lore about?` |
| Attribution freestanding | `No one / Freestanding` |
| Scope label | `Scope` |
| Scope baseOnly | `Base Only` |
| Scope variantOnly | `Variant Only` |
| Scope allVariants | `All Variants` |
| Variant selector label | `Variant` |
| World label | `Belongs to a world?` |
| World freestanding | `Freestanding` |
| World create new | `+ Create New World` |
| Timeline label | `When does this take place?` |
| Timeline helper | `745 AD, Day 1, Before Creation, Year 1863…` |
| Chronological order label | `Sort Order (optional)` |
| Chronological order helper | `For sorting when dates are ambiguous.` |
| Tags hint | `Tags` |
| Pin checkbox | `Pin this lore to top` |
| Save button | `Save Lore` |
| Hub title | `Your Lore` |
| Search hint | `Search lore...` |
| Filter button | `Filter` |
| Sort button | `Sort` |
| Empty state title | `Your library is silent.` |
| Empty state body | `The stories are waiting for you to write them.` |
| Add FAB | `+ Add Lore` |
| Add contextual | `+ Add Lore About {name}` |
| Scope tooltip base | `This lore applies only to the base partner.` |
| Scope tooltip variant | `This lore applies only to {variantName}.` |
| Scope tooltip all | `This lore applies to the base partner and all alt selves.` |
| Scope tooltip free | `This lore is freestanding — not attached to any partner.` |
| Related lores label | `Related Lores` |
| Created meta | `Created: {date}` |
| Edited meta | `Last edited: {date}` |
| Delete confirmation | `Delete "{title}"? This cannot be undone.` |
| Duplicate toast | `"{title}" duplicated.` |
| Pin toast | `"{title}" pinned.` |
| Unpin toast | `"{title}" unpinned.` |

---

## IX. Flutter Implementation Notes

### Packages

```yaml
dependencies:
  flutter_quill: ^9.0.0              # Rich text editor
  flutter_quill_extensions: ^9.0.0   # Quill toolbar extensions
  isar: ^3.1.0
  isar_flutter_libs: ^3.1.0
```

### Quill Delta Storage

Store content as Quill Delta JSON string in Isar:

```dart
// Saving
final delta = quillController.document.toDelta();
lore.content = jsonEncode(delta.toJson());

// Loading
final delta = Delta.fromJson(jsonDecode(lore.content));
final doc = Document.fromDelta(delta);
readOnlyController = QuillController(document: doc, selection: TextSelection.collapsed(offset: 0));
```

### Word Count

```dart
int countWords(String quillDeltaJson) {
  final delta = Delta.fromJson(jsonDecode(quillDeltaJson));
  final plainText = delta.toPlainText();
  // Split by whitespace, filter empty
  return plainText.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).length;
}
```

### Bullet Points Rendering

Use `flutter_quill`'s built-in bullet list support. In read-only mode, Quill natively renders bullets with proper indentation. Style the bullet indicator via custom `QuillStyles`:

```dart
DefaultStyles(
  lists: DefaultListBlockStyle(
    Tuple2(null, null), // base style
    baseSpacing,
    QuillNumberPoint(),
    QuillBulletPoint(bulletColor: theme.colorScheme.primary), // custom
  ),
)
```

### Scope Badge Widget

```dart
class ScopeBadge extends StatelessWidget {
  final LoreScope scope;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (label, color, icon) = switch (scope) {
      LoreScope.baseOnly => ('Base', theme.colorScheme.primary, null),
      LoreScope.variantOnly => ('Variant', theme.colorScheme.secondary, Icons.account_tree),
      LoreScope.allVariants => ('All Variants', theme.colorScheme.tertiary, Icons.auto_awesome),
      LoreScope.freestanding => ('Freestanding', theme.colorScheme.surfaceContainerHighest, Icons.cloud_outlined),
    };

    return Chip(
      avatar: icon != null ? Icon(icon, size: 14, color: color.computeLuminance() > 0.5 ? Colors.black : Colors.white) : null,
      label: Text(label, style: TextStyle(color: color.computeLuminance() > 0.5 ? Colors.black : Colors.white)),
      backgroundColor: color,
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    );
  }
}
```

---

*Document version: 1.0*  
*For Tera Flutter App*  
*Lore is not a blog post. It is scripture you write for a universe only you inhabit.*
