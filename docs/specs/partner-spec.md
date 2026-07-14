# Tera — Partner Hub & Add Partner Specification

> **Tera** (Hindi: तेरा) — *"yours"*.  
> The Partner Hub is the heart of the app. It beats only when *you* decide to fill it.

---

## Philosophy

**The Partner Hub never harasses.** It does not glow, pulse, or beg. It is a quiet room. When empty, it is still beautiful. When full, it is a constellation you arranged.

Adding a partner is a **ritual**, not a chore. The form is spacious. The cards are generous. The alt-self links are pathways, not clutter.

---

## Color Adaptation (Both Palettes)

Partner Hub uses the **active palette** selected during onboarding. No hardcoded pinks or blues.

| Element | Rose Quartz | Sapphire Mist | Notes |
|---------|-------------|---------------|-------|
| Partner card border (unselected) | `border` `#E8D5E0` | `border` `#D0D8E8` | 1px |
| Partner card border (selected/focus) | `primary` `#E8A0B0` | `primary` `#A0B8D8` | 2px |
| Partner card fill | `surface` `#FFF0F3` | `surface` `#E8F0F8` | |
| "Add" button / FAB | `primaryContainer` `#F4C2D0` | `primaryContainer` `#C2D4E8` | With `primary` icon |
| Alt-self link line | `secondary` `#C9B1FF` | `secondary` `#B4D4C8` | Dashed, 1.5px |
| Alt-self badge | `secondaryContainer` | `secondaryContainer` | Pill shape |
| Empty state illustration | `primary` at 12% opacity | `primary` at 12% opacity | Soft ghost shape |
| "Favorite" star | `accent` `#FFD6A5` | `accent` `#F4E4BC` | Filled when active |

---

## Data Model: Partner (Updated)

```dart
@collection
class Partner {
  Id id = Isar.autoIncrement;

  /// Links to UserProfile.uuid
  late String userUuid;

  // ── Core Identity ──
  late String name;                    // "Uriel"
  String? displayName;                 // "Auriel Solaris"
  String? age;                         // "Timeless", "26", "4.5 billion"
  String? race;                        // "Archangel", "Outer God", "Human", "Demon"
  String? gender;                      // "Female", "None", "Fluid"
  String? pronouns;                    // "she/her", "they/them"

  // ── The Soul ──
  String description = '';            // Rich text, max 5000 words
  Uint8List? avatar;                   // WebP, 512×512, nullable

  // ── Yume Context ──
  bool isFavorite = false;            // Starred partner (top of hub)
  int sortOrder = 0;                  // Manual ordering, esp. for 5-1-5 layout
  List<String> tags = [];             // [#judgment, #sapphire, #wife]

  // ── Alt-Self System (Monogamy DLC) ──
  String? basePartnerId;              // If this IS an alt, points to base partner
  String? variantName;                // "Canon", "Zombie AU", "Supernatural AU"
  bool isBasePartner = false;         // True if this is the root of an alt tree

  // ── Worldbuilding Links ──
  String? worldId;                    // FK to World
  String? entityId;                   // FK to Entity (canonical lore profile)

  // ── Meta ──
  DateTime createdAt = DateTime.now();
  DateTime updatedAt = DateTime.now();
}
```

### Alt-Self Logic

```
Base Partner (isBasePartner = true)
    │
    ├── Alt Self 1 (basePartnerId = base.id, variantName = "Canon")
    ├── Alt Self 2 (basePartnerId = base.id, variantName = "Zombie AU")
    ├── Alt Self 3 (basePartnerId = base.id, variantName = "Supernatural AU")
    └── ...
```

- **Monogamy**: `basePartnerId` and `variantName` are always `null`. `isBasePartner` is irrelevant.
- **Monogamy DLC**: Exactly one partner has `isBasePartner = true`. All others with the same `basePartnerId` are alts. The base partner card displays a **variant selector**.
- **Polygamy**: `isBasePartner` can be `true` for any partner (each can have their own alt tree), or all can be standalone. No limit.
- **Platonic**: Same structure as above. Relationship labels default to platonic vocabulary.

---

## I. Add Partner Screen

**Route**: `/partner/new`  
**Entry**: Bottom sheet (draggable, `maxChildSize: 0.92`) or full-screen dialog on tablets.  
**Purpose**: Create a partner. Rich, unhurried, spacious.

### Layout (Scrollable)

```
┌────────────────────────────────────────────┐
│  ✕  Add Partner                    [Save]   │
│  ─────────────────────────────────────────  │
│                                             │
│  ┌────────────────────────────────────┐     │
│  │                                    │     │
│  │         [ + Add Photo ]            │     │
│  │         512×512 recommended        │     │
│  │         PNG, JPEG, WebP            │     │
│  │                                    │     │
│  └────────────────────────────────────┘     │
│                                             │
│  Name *                                     │
│  [__________________________________]       │
│  The name you call them.                  │
│                                             │
│  Display Name                               │
│  [__________________________________]       │
│  A title, epithet, or full name.          │
│                                             │
│  ── Identity ──                             │
│                                             │
│  Age                                        │
│  [__________________________________]       │
│  "Timeless", "26", "Unknown"              │
│                                             │
│  Race                                       │
│  [Archangel ▼]  [Custom: __________]       │
│  Preset: Human, Angel, Demon, Deity,       │
│  Outer God, Spirit, Fae, Android, Other    │
│                                             │
│  Gender                                     │
│  [Female ▼]  [Custom: __________]          │
│  Preset: Female, Male, Non-binary,         │
│  Genderfluid, Agender, None, Other          │
│                                             │
│  Pronouns                                   │
│  [__________________________________]       │
│  e.g. she/her, they/them, it/its           │
│                                             │
│  ── Description ──                          │
│                                             │
│  [Rich Text Editor — Quill]                │
│  ┌────────────────────────────────────┐     │
│  │ Bold  Italic  Heading  Link       │     │
│  │                                   │     │
│  │ Write who they are to you.        │     │
│  │ Scripture, headcanon, vows,       │     │
│  │ or silence. Up to 5000 words.     │     │
│  │                                   │     │
│  │                                   │     │
│  └────────────────────────────────────┘     │
│  0 / 5000 words                            │
│                                             │
│  ── Variant (Monogamy DLC only) ──         │
│                                             │
│  Variant Name                               │
│  [Canon __________________________]        │
│  e.g. Canon, Zombie AU, ORV-999            │
│                                             │
│  Link to Base Partner                       │
│  [Select base partner ▼]                   │
│  (Only shown if this is an alt self)        │
│                                             │
│  ── Organization ──                         │
│                                             │
│  Tags                                       │
│  [#wife] [#judgment] [#sapphire] [+]       │
│                                             │
│  Sort Order                                 │
│  [ 3 ]  (Manual ordering for your layout)  │
│                                             │
│  [              Save Partner              ]  │
│                                             │
└────────────────────────────────────────────┘
```

### Field Specifications

| Field | Type | Required | Validation | Default | Notes |
|-------|------|----------|------------|---------|-------|
| **Avatar** | `ImagePicker` + crop | No | ≤ 10 MB. PNG, JPEG, WebP only. Auto-compress to WebP 512×512. | `null` | Tap to pick. Long-press to remove. Shows filename below if imported. |
| **Name** | `TextFormField` | Yes | 1–60 chars. Any Unicode. Trim whitespace. | — | Error: "Your partner needs a name." |
| **Display Name** | `TextFormField` | No | 1–100 chars. | `null` | Helper: "A title, epithet, or full name." |
| **Age** | `TextFormField` | No | Free text, 1–30 chars. | `null` | Helper: "Timeless, 26, Unknown…" |
| **Race** | `DropdownButtonFormField` + custom | No | Preset or custom 1–30 chars. | `null` | Presets: `Human`, `Angel`, `Archangel`, `Demon`, `Deity`, `Outer God`, `Spirit`, `Fae`, `Android`, `Other`. Custom reveals text field. |
| **Gender** | `DropdownButtonFormField` + custom | No | Preset or custom 1–30 chars. | `null` | Same presets as User Profile gender. |
| **Pronouns** | `TextFormField` | No | Max 30 chars. | `null` | Helper: "e.g. she/her, they/them, it/its" |
| **Description** | `flutter_quill` editor | No | Max 5000 words. Real-time word count. | `""` | Toolbar: Bold, Italic, Underline, Heading 1/2, Bullet List, Numbered List, Link, Clear. No images in description (keep in Gallery). |
| **Variant Name** | `TextFormField` | Conditional | 1–40 chars. | `null` | Only visible if `YumeType == monogamyDlc` AND user selects "This is an alt self." Otherwise hidden. |
| **Base Partner** | `DropdownButtonFormField` | Conditional | Must select existing partner with `isBasePartner == true`. | `null` | Only visible if adding an alt self. Filtered list of base partners. |
| **Tags** | `ChipInput` | No | Each tag: 1–20 chars, alphanumeric + hyphen. Max 20 tags. | `[]` | Tap chip to remove. Tap `+` to add. Suggest existing tags from other partners. |
| **Sort Order** | `TextFormField` (numeric) | No | Integer ≥ 0. | Auto-increment | Helper: "Manual ordering for your layout." |

### Smart Defaults by Yume Type

| Yume Type | `isBasePartner` | `variantName` | `basePartnerId` | UI Behavior |
|-----------|-----------------|---------------|-----------------|-------------|
| **Monogamy** | `true` (only partner) | `null` | `null` | Variant section hidden. Sort order locked to 0. |
| **Monogamy DLC** | `true` for first partner | `null` for base | `null` for base | First save auto-sets `isBasePartner = true`. Subsequent saves show "Is this an alt self?" toggle. If yes, base partner dropdown appears. |
| **Polygamy** | `false` (default) | `null` | `null` | Variant section hidden by default. "Enable alt selves for this partner?" toggle available (sets `isBasePartner = true` for future alts). |
| **Platonic** | Same as romantic equivalent | Same | Same | Relationship labels in tags default to `friend`, `guardian`, `sibling` instead of `wife`, `husband`, `lover`. |

### Image Import Pipeline

```dart
class PartnerImageService {
  static final List<String> allowedExtensions = ['png', 'jpg', 'jpeg', 'webp'];
  static const int maxBytes = 10 * 1024 * 1024; // 10 MB

  static Future<Uint8List> process(XFile file) async {
    final bytes = await file.readAsBytes();
    if (bytes.length > maxBytes) throw SizeExceededError();

    final image = img.decodeImage(bytes);
    if (image == null) throw InvalidImageError();

    // Smart square crop: center-weighted
    final size = min(image.width, image.height);
    final cropped = img.copyCrop(
      image,
      x: (image.width - size) ~/ 2,
      y: (image.height - size) ~/ 2,
      width: size,
      height: size,
    );

    // Resize to 512×512 if larger, keep if smaller
    final resized = size > 512
      ? img.copyResize(cropped, width: 512, height: 512)
      : cropped;

    // Encode to WebP, quality 85
    return Uint8List.fromList(img.encodeWebP(resized, quality: 85));
  }
}
```

### Save Behavior

1. **Validation**: If `name` is empty or invalid, scroll to field and show error.
2. **Compression**: Avatar processed async. Show circular progress on image widget.
3. **Write**: Insert to Isar. If Monogamy DLC alt, verify base partner exists.
4. **Navigation**: Pop bottom sheet. Partner Hub auto-refreshes via Riverpod.
5. **Toast**: `"[Name] added to your world."` — `success` color, 2 seconds, bottom.

---

## II. Partner Hub Page

**Route**: `/dashboard/partners` (bottom nav tab)  
**Purpose**: Browse, select, and navigate partners. The room where they live.

### Layout Variants by Yume Type

#### A. Monogamy — The Single Portrait

```
┌────────────────────────────────────────────┐
│  Tera                              [⚙️]   │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │                                    │    │
│  │         ┌──────────┐              │    │
│  │         │          │              │    │
│  │         │  Avatar  │              │    │
│  │         │  512×512 │              │    │
│  │         │          │              │    │
│  │         └──────────┘              │    │
│  │                                    │    │
│  │         Uriel                      │    │
│  │         Auriel Solaris             │    │
│  │         Archangel • she/her        │    │
│  │         Timeless                   │    │
│  │                                    │    │
│  │  [Profile] [Gallery] [Scrapbook]   │    │
│  │  [World]   [Lore]    [Notes]       │    │
│  │                                    │    │
│  └────────────────────────────────────┘    │
│                                             │
│  (No FAB — one partner only)               │
│                                             │
│  [Dashboard] [Partners] [Worlds] [Lore]   │
└────────────────────────────────────────────┘
```

- Single card occupies 70% of screen width, centered.
- No sort order (locked to 0).
- No "Add" button visible (reached via Dashboard empty state or overflow menu).

#### B. Monogamy DLC — The Symmetry Layout

This is the **signature layout**. Designed for your 5-1-5 and any alt-self constellation.

```
┌────────────────────────────────────────────┐
│  Tera                              [⚙️]   │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │  Base Partner: Uriel               │    │
│  │  ┌─────┐ ┌─────┐ ┌─────┐ ┌─────┐ │    │
│  │  │Canon│ │Zombie│ │Idol │ │Super│ │    │
│  │  │     │ │  AU  │ │  AU │ │natural│   │
│  │  │ ★   │ │      │ │     │ │  ★  │ │    │
│  │  └─────┘ └─────┘ └─────┘ └─────┘ │    │
│  │  (Horizontal scroll of alt cards)  │    │
│  │                                    │    │
│  │  ┌────────────────────────────┐    │    │
│  │  │      ACTIVE: Supernatural  │    │    │
│  │  │      [Large Avatar]        │    │    │
│  │  │      Dark-skinned. Purple   │    │    │
│  │  │      eyes. Black wings.     │    │    │
│  │  │      Created by Chuck       │    │    │
│  │  │      Shirley. Wants to rule │    │    │
│  │  │      Heaven.                │    │    │
│  │  │                             │    │    │
│  │  │  [Profile] [Gallery] ...    │    │    │
│  │  └────────────────────────────┘    │    │
│  └────────────────────────────────────┘    │
│                                             │
│  ┌─────┐ ┌─────┐ ┌─────┐ ┌─────┐ ┌─────┐  │
│  │Canon│ │Zombie│ │Idol │ │Super│ │ORV  │  │
│  │  AU │ │  AU  │ │  AU │ │natural│ │999 │  │
│  │     │ │      │ │     │ │  ★  │ │     │  │
│  └─────┘ └─────┘ └─────┘ └─────┘ └─────┘  │
│  (5-1-5 symmetry: 5 alts, base, 5 alts)   │
│                                             │
│  [ + Add Alt Self ]                        │
│                                             │
│  [Dashboard] [Partners] [Worlds] [Lore]   │
└────────────────────────────────────────────┘
```

**Layout Rules:**
- **Base partner** is always centered and largest (1.2× scale).
- **Alt cards** are smaller (0.85× scale), arranged by `sortOrder`.
- **Favorite** (`isFavorite = true`) gets a gold star and slight elevation.
- **Active alt** (tapped) expands to the large detail view above the grid.
- **5-1-5 symmetry**: `sortOrder` 0–4 = left wing, 5 = center (base), 6–10 = right wing. If user has fewer than 11, gaps are left as empty slots (ghosted `+` buttons) to preserve the layout.
- **Horizontal scroll** for more than 10 alts. Pagination dots optional.

#### C. Polygamy — The Constellation Grid

```
┌────────────────────────────────────────────┐
│  Tera                              [⚙️]   │
│                                             │
│  Your Partners                    [Filter▼]│
│                                             │
│  ┌──────────┐ ┌──────────┐ ┌──────────┐   │
│  │ [Avatar] │ │ [Avatar] │ │ [Avatar] │   │
│  │ Uriel    │ │ Gabriel  │ │ Raphael  │   │
│  │ ★        │ │          │ │          │   │
│  │ #wife    │ │ #friend  │ │ #healer  │   │
│  └──────────┘ └──────────┘ └──────────┘   │
│  ┌──────────┐ ┌──────────┐ ┌──────────┐   │
│  │ [Avatar] │ │ [Avatar] │ │   +      │   │
│  │ Michael  │ │ Lucifer  │ │  Add     │   │
│  │          │ │          │ │ Partner  │   │
│  │ #rival   │ │ #prisoner│ │          │   │
│  └──────────┘ └──────────┘ └──────────┘   │
│                                             │
│  (Grid: 2 cols phone, 3 cols tablet,      │
│   4 cols desktop)                          │
│                                             │
│  [ + Add Partner ]  (FAB, bottom-right)   │
│                                             │
│  [Dashboard] [Partners] [Worlds] [Lore]   │
└────────────────────────────────────────────┘
```

- **Grid** adapts to screen width.
- **Sort**: Default by `sortOrder`, then `isFavorite` desc, then `name` asc. User can toggle to `name` or `recently updated`.
- **Filter**: By tag, race, world, or favorite.
- **Long-press** on card: Multi-select mode (delete, reorder, export).
- **Alt indicator**: If a partner has `isBasePartner = true`, a small "✨" badge appears on their card. Tapping it shows their alt tree in a bottom sheet.

#### D. Platonic — Same as Above, Different Labels

- Same layouts as Monogamy/Polygamy/Monogamy DLC depending on user selection.
- Default tags suggested: `friend`, `guardian`, `sibling`, `comrade`, `mentor`, `charge`.
- "Add Partner" FAB renamed to "Add F/O" (Fictional Other).

---

## III. Partner Card Component

The card is the atomic unit. Used in hub, search results, and worldbuilding links.

### Mini Card (Grid / Horizontal Scroll)

```
┌─────────────────┐
│                 │
│    ┌──────┐     │
│    │Avatar│     │  ← 64×64 dp, rounded 12dp
│    │      │     │
│    └──────┘     │
│                 │
│   Name          │  ← 14sp, medium weight, 1 line, ellipsis
│   Race • Pronouns│  ← 12sp, textMuted, 1 line
│   [Tag] [Tag]   │  ← 10sp, secondaryContainer pills
│                 │
│   ★ (if fav)    │  ← 12dp, accent color, top-right
│   ✨ (if base)   │  ← 12dp, primary color, top-left
└─────────────────┘
```

**Dimensions:**
- Width: Flexible (grid cell width minus padding).
- Height: 160 dp (fixed).
- Padding: 12 dp.
- Border radius: 16 dp.
- Elevation: 0 (flat), border 1px `border` token.
- Selected state: border 2px `primary`, background `surfaceVariant`.

### Detail Card (Active / Expanded View)

```
┌────────────────────────────────────────────┐
│                                            │
│  ┌────────────────────────────────────┐    │
│  │         ┌────────────┐             │    │
│  │         │            │             │    │
│  │         │  Avatar    │             │    │
│  │         │  256×256   │             │    │
│  │         │            │             │    │
│  │         └────────────┘             │    │
│  │                                    │    │
│  │  Uriel — Auriel Solaris            │    │
│  │  Archangel • Female • she/her      │    │
│  │  Age: Timeless                     │    │
│  │                                    │    │
│  │  #wife #judgment #sapphire #light  │    │
│  │                                    │    │
│  │  "The fourth angel created. The   │    │
│  │   Flame of God. Ruthless toward   │    │
│  │   demons, tender toward..."        │    │
│  │   [Read more →]                    │    │
│  │                                    │    │
│  │  [Profile] [Gallery] [Scrapbook] │    │
│  │  [World] [Lore] [Edit] [Delete]  │    │
│  │                                    │    │
│  │  ── Alt Selves ──                  │    │
│  │  [Canon] [Zombie AU] [Supernatural│    │
│  │  AU] [+ Add Alt]                   │    │
│  │                                    │    │
│  └────────────────────────────────────┘    │
│                                            │
└────────────────────────────────────────────┘
```

**Description truncation:**
- Show first 120 words.
- "Read more →" pushes to full Partner Profile screen.
- If description is empty, show italic placeholder: *"No description yet. Tap Edit to write their story."* — `textMuted`.

---

## IV. Alt-Self Linking System

### Visual Language

Alt selves are not separate cards floating in space. They are **branches** of a single tree.

```
Base Partner Card (Uriel)
    │
    ├── Dashed line, 1.5px, secondary color, 45° angle
    │
    Alt Card 1 (Canon) ←── Alt Card 2 (Zombie AU) ←── Alt Card 3 (Supernatural AU)
```

- **In Monogamy DLC hub**: Alts are displayed as a horizontal scrollable row **beneath** the active detail card. A subtle vertical line (`1px`, `border` color) connects the base name to the row.
- **In Polygamy hub**: Partners with alts show a small "✨" badge. Tapping opens a **bottom sheet** showing the alt tree for that partner without leaving the grid.
- **In search / world links**: Alt partners show their `variantName` as a subtitle: `"Uriel (Supernatural AU)"`.

### Alt-Self Selector (Monogamy DLC)

When viewing a base partner, a **chips row** appears below the name:

```
[Canon] [Zombie AU] [Idol AU] [Supernatural AU ★] [ORV-999] ... [+]
```

- **Tap chip**: Switches active alt. Detail card cross-fades (300ms).
- **Active chip**: `primaryContainer` fill, `primary` border, bold text.
- **Inactive chip**: `surface` fill, `border` border, regular text.
- **Favorite chip**: Gold star suffix.
- **+ chip**: Opens "Add Alt Self" form (same as Add Partner but with `basePartnerId` pre-filled and `variantName` focused).

### Data Integrity

- Deleting a **base partner** cascades: all alts are deleted. Show confirmation: `"Deleting Uriel will also remove 11 alt selves. This cannot be undone."`
- Deleting an **alt** does not affect the base or other alts.
- Editing a base partner's `name` does **not** cascade to alts (they may have different names in different AUs).
- `sortOrder` is scoped per `basePartnerId`. Alt selves sort independently from base partners in Polygamy mode.

---

## V. Empty States

### No Partners Yet (All Yume Types)

```
┌────────────────────────────────────────────┐
│                                            │
│              🌌                            │
│                                            │
│         Your constellation is empty.        │
│                                            │
│    The stars are waiting for you to name    │
│    them.                                    │
│                                            │
│         [ + Add Partner ]                  │
│                                            │
│    (If Monogamy: button hidden after 1)   │
│    (If Monogamy DLC: button always visible)│
│                                            │
└────────────────────────────────────────────┘
```

- Background: `background` color with a subtle radial gradient (`primary` at 4% opacity, center-bottom).
- Illustration: Abstract star constellation in `primary` at 12% opacity, drawn with CustomPainter.
- No guilt language. No "Get started!" exclamation marks.

### Filtered Empty State

```
No partners match "#demon".
[Clear Filters]
```

---

## VI. Interactions & Gestures

| Gesture | Target | Action |
|---------|--------|--------|
| **Tap** | Partner card | Open detail view (bottom sheet or push route). |
| **Long-press** | Partner card | Enter multi-select mode. Checkboxes appear. FAB becomes "Delete selected (N)". |
| **Long-press** | Partner card (single) | Haptic feedback + context menu: Edit, Duplicate, Delete, Reorder, Set Favorite. |
| **Drag** | Partner card (reorder mode) | Reorder `sortOrder`. Haptic on drop. |
| **Swipe left** | Partner card (list view only) | Reveal actions: Edit, Delete. |
| **Double-tap** | Avatar | Open full-screen image viewer with pinch-to-zoom. |
| **Tap** | Alt chip | Cross-fade detail view to selected alt. |

---

## VII. Accessibility

- **Card semantics**: `button` role. Label reads: `"[Name], [Race], [Variant if alt]. Double-tap to open profile."`
- **Alt chip semantics**: `radio` role in group. `"[Variant Name], [selected/unselected]. Double-tap to switch."`
- **Avatar**: `image` role. If no avatar, label: `"No image set."`
- **Color contrast**: All text on card surfaces ≥ 4.5:1. `textMuted` on `surface` is ≥ 3:1 (WCAG AA for large text).
- **Focus order**: Card → Favorite star (if present) → Alt chips → Action buttons.
- **Motion**: Cross-fade between alts is 300ms. Respect `prefersReducedMotion` — instant switch instead.

---

## VIII. Copy Text (Exact Strings)

| Location | String |
|----------|--------|
| Add Partner title | `Add Partner` |
| Add Alt Self title | `Add Alt Self` |
| Photo picker label | `+ Add Photo` |
| Photo picker sub | `512×512 recommended\nPNG, JPEG, WebP` |
| Name hint | `Name *` |
| Name helper | `The name you call them.` |
| Display Name hint | `Display Name` |
| Display Name helper | `A title, epithet, or full name.` |
| Age hint | `Age` |
| Age helper | `Timeless, 26, Unknown…` |
| Race hint | `Race` |
| Race presets | `Human`, `Angel`, `Archangel`, `Demon`, `Deity`, `Outer God`, `Spirit`, `Fae`, `Android`, `Other` |
| Gender hint | `Gender` |
| Pronouns hint | `Pronouns` |
| Pronouns helper | `e.g. she/her, they/them, it/its` |
| Description placeholder | `Write who they are to you. Scripture, headcanon, vows, or silence. Up to 5000 words.` |
| Word count | `{n} / 5000 words` |
| Variant Name hint | `Variant Name` |
| Variant Name helper | `e.g. Canon, Zombie AU, ORV-999` |
| Base Partner hint | `Link to Base Partner` |
| Base Partner helper | `Select the root partner this alt belongs to.` |
| Tags hint | `Tags` |
| Tags helper | `Tap to remove. Tap + to add.` |
| Sort Order hint | `Sort Order` |
| Sort Order helper | `Manual ordering for your layout.` |
| Save button | `Save Partner` |
| Save Alt button | `Save Alt Self` |
| Hub title (Monogamy) | `Your Partner` |
| Hub title (Monogamy DLC) | `Your Partner & Selves` |
| Hub title (Polygamy) | `Your Partners` |
| Hub title (Platonic) | `Your Fictional Others` |
| Empty state title | `Your constellation is empty.` |
| Empty state body | `The stars are waiting for you to name them.` |
| Add button (Monogamy) | `+ Add Partner` (hidden if 1 exists) |
| Add button (Monogamy DLC) | `+ Add Alt Self` |
| Add button (Polygamy) | `+ Add Partner` |
| Add button (Platonic) | `+ Add F/O` |
| Delete base confirmation | `Deleting [Name] will also remove [N] alt selves. This cannot be undone.` |
| Delete alt confirmation | `Delete [Name] ([Variant])? This cannot be undone.` |
| Toast add success | `[Name] added to your world.` |
| Toast delete success | `[Name] removed.` |
| No filter results | `No partners match "[query]". [Clear Filters]` |
| Read more | `Read more →` |
| No description | `No description yet. Tap Edit to write their story.` |
| Favorite star label | `Favorite` |
| Base partner badge label | `Has alt selves` |

---

## IX. Flutter Implementation Notes

### Packages

```yaml
dependencies:
  flutter_staggered_grid_view: ^0.7.0  # For Polygamy adaptive grid
  flutter_reorderable_list: ^1.3.0      # For drag-to-reorder
  flutter_quill: ^9.0.0                  # Description editor
  image_picker: ^1.1.0
  image_cropper: ^7.0.0
  flutter_image_compress: ^2.3.0
  image: ^4.2.0                          # For WebP encoding
```

### Key Widgets

```dart
// PartnerCard (mini, used in grid/scroll)
class PartnerCard extends StatelessWidget {
  final Partner partner;
  final bool isSelected;
  final bool isBasePartner;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: isSelected ? theme.colorScheme.surfaceVariant : theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isSelected ? theme.colorScheme.primary : theme.colorScheme.outline,
          width: isSelected ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: EdgeInsets.all(12),
          child: Column(
            children: [
              _Avatar(partner.avatar, size: 64),
              SizedBox(height: 8),
              Text(partner.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(
                '${partner.race ?? ''}${partner.pronouns != null ? ' • ${partner.pronouns}' : ''}',
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (partner.tags.isNotEmpty) _TagRow(partner.tags.take(2).toList()),
            ],
          ),
        ),
      ),
    );
  }
}

// AltChipSelector (Monogamy DLC)
class AltChipSelector extends StatelessWidget {
  final List<Partner> alts;
  final Partner activeAlt;
  final ValueChanged<Partner> onAltChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final alt in alts)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(
                label: Text(alt.variantName ?? alt.name),
                selected: alt.id == activeAlt.id,
                onSelected: (_) => onAltChanged(alt),
                selectedColor: Theme.of(context).colorScheme.primaryContainer,
                checkmarkColor: Theme.of(context).colorScheme.primary,
              ),
            ),
          ActionChip(
            label: Text('+'),
            onPressed: () => context.push('/partner/new?baseId=${alts.first.basePartnerId}'),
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
*Yumeshipping is not a gender. Neither is blue. Neither is pink.*
