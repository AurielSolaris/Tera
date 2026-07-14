# Tera — Signup & Onboarding Specification

> **Tera** (Hindi: तेरा) — *"yours"*. As in *main tera* (I am yours).  
> Also the number **13** — a quiet easter egg hidden in the app’s soul.

---

## Philosophy

**No harassment. No forced F/O creation. No paywalled hearts.**

Tera’s onboarding is two pages, two minutes, and then you are alone in your world until *you* decide to fill it. We do not ask "who is your waifu?" at the door. We ask who *you* are, how you love, and then we get out of your way.

---

## Color Palettes

Tera ships with **two complete pastel themes**. The user picks one during onboarding (Page 2) and can change it later in Settings. Pink is not the default. Blue is not the default. **The user is the default.**

### Palette A — Rose Quartz (Pink)

A warm, gentle pink for those who find comfort in softness. Not "girly." Just *soft.*

| Token | Hex | Flutter `Color` | Usage |
|-------|-----|-----------------|-------|
| `background` | `#FDF6F0` | `0xFFFDF6F0` | App scaffold, page backgrounds |
| `surface` | `#FFF0F3` | `0xFFFFF0F3` | Cards, dialogs, bottom sheets |
| `surfaceVariant` | `#FAD4E0` | `0xFFFAD4E0` | Elevated cards, partner hubs |
| `primary` | `#E8A0B0` | `0xFFE8A0B0` | Active buttons, selected chips, FABs |
| `primaryContainer` | `#F4C2D0` | `0xFFF4C2D0` | Filled buttons, toggles (on) |
| `secondary` | `#C9B1FF` | `0xFFC9B1FF` | Secondary actions, world cards, lore tags |
| `secondaryContainer` | `#E0D4FF` | `0xFFE0D4FF` | Secondary button fills |
| `accent` | `#FFD6A5` | `0xFFFFD6A5` | Highlights, supporter badge, toasts |
| `text` | `#4A3F4D` | `0xFF4A3F4D` | Body text — warm charcoal, not harsh black |
| `textMuted` | `#9A8B99` | `0xFF9A8B99` | Hints, placeholders, disabled states |
| `border` | `#E8D5E0` | `0xFFE8D5E0` | Dividers, card outlines |
| `shadow` | `#4A3F4D` | `0x1A4A3F4D` | Elevation shadow (10% opacity) |

### Palette B — Sapphire Mist (Blue)

A cool, airy blue inspired by Uriel’s dark sapphire — softened into pastel so it breathes instead of commanding.

| Token | Hex | Flutter `Color` | Usage |
|-------|-----|-----------------|-------|
| `background` | `#F0F4F8` | `0xFFF0F4F8` | App scaffold, page backgrounds |
| `surface` | `#E8F0F8` | `0xFFE8F0F8` | Cards, dialogs, bottom sheets |
| `surfaceVariant` | `#D4E0F0` | `0xFFD4E0F0` | Elevated cards, partner hubs |
| `primary` | `#A0B8D8` | `0xFFA0B8D8` | Active buttons, selected chips, FABs |
| `primaryContainer` | `#C2D4E8` | `0xFFC2D4E8` | Filled buttons, toggles (on) |
| `secondary` | `#B4D4C8` | `0xFFB4D4C8` | Secondary actions, world cards, lore tags |
| `secondaryContainer` | `#D4E8E0` | `0xFFD4E8E0` | Secondary button fills |
| `accent` | `#F4E4BC` | `0xFFF4E4BC` | Highlights, supporter badge, toasts |
| `text` | `#3A3F4D` | `0xFF3A3F4D` | Body text — cool charcoal |
| `textMuted` | `#8B95A8` | `0xFF8B95A8` | Hints, placeholders, disabled states |
| `border` | `#D0D8E8` | `0xFFD0D8E8` | Dividers, card outlines |
| `shadow` | `#3A3F4D` | `0x1A3A3F4D` | Elevation shadow (10% opacity) |

### Shared Tokens (Both Palettes)

| Token | Hex | Usage |
|-------|-----|-------|
| `error` | `#E8A0A0` | Validation errors, destructive actions |
| `success` | `#A8D8C0` | Confirmations, saved states |
| `glass` | `rgba(255,255,255,0.72)` | Glassmorphism overlays |

### Design Notes

- **Cards**: `16dp` radius, `1px` border (`border` token), shadow at `y: 2`, blur `8`, `shadow` token at 6% opacity.
- **Bottom Sheets**: Glassmorphism — `BackdropFilter` with `sigma: 12`, `glass` fill, `24dp` top radius.
- **Text Fields**: `12dp` radius, filled with `surface`, border `1px` `border`. Focused state uses `primary` border.
- **No pure white** (`#FFFFFF`) anywhere except avatar backgrounds. Everything lives in tinted off-whites so the pastels harmonize.

---

## Onboarding Flow

```
┌─────────────┐     ┌─────────────┐     ┌─────────────┐     ┌─────────────┐
│   Splash    │────►│  Page 1:    │────►│  Page 2:    │────►│  Dashboard  │
│   (Logo)    │     │  You        │     │  How You    │     │  (Empty)    │
│             │     │             │     │  Love       │     │             │
└─────────────┘     └─────────────┘     └─────────────┘     └─────────────┘
                                                                  │
                                                                  ▼
                                                        ┌─────────────────┐
                                                        │  + Add Partner   │
                                                        │  + Add World     │
                                                        │  + Add Lore      │
                                                        └─────────────────┘
```

- **Total steps**: 2 pages.
- **Mandatory F/O creation**: None.
- **Estimated time**: 60–90 seconds.
- **Back navigation**: Allowed from Page 2 → Page 1. Page 1 has no back (it’s the first screen).

---

## Page 1: You

**Route**: `/onboarding/you`  
**Purpose**: Collect identity. Not for algorithms. For *you* to see yourself in the app.

### Layout

```
┌────────────────────────────────────────────┐
│                                            │
│           ←  (hidden on first page)        │
│                                            │
│              🌸  or  💠                     │
│                                            │
│           Tell us about you                 │
│      (You can change this anytime)          │
│                                            │
│  ┌────────────────────────────────────┐    │
│  │ Username *                         │    │
│  │ [________________________________] │    │
│  │  This is how Tera addresses you.   │    │
│  └────────────────────────────────────┘    │
│                                            │
│  ┌────────────────────────────────────┐    │
│  │ Age (optional)                     │    │
│  │ [________________________________] │    │
│  │  Only used for age-appropriate     │    │
│  │  defaults. Never shared.           │    │
│  └────────────────────────────────────┘    │
│                                            │
│  ┌────────────────────────────────────┐    │
│  │ Gender ▼                           │    │
│  │ [Female ▼]                         │    │
│  │ [Custom: ________________________] │    │
│  │  (Reveals if "Custom" selected)    │    │
│  └────────────────────────────────────┘    │
│                                            │
│  ┌────────────────────────────────────┐    │
│  │ Pronouns (optional)                │    │
│  │ [________________________________] │    │
│  │  e.g. she/her, they/them, he/they  │    │
│  └────────────────────────────────────┘    │
│                                            │
│          [      Continue      → ]          │
│                                            │
│              * Required field               │
└────────────────────────────────────────────┘
```

### Fields

| Field | Type | Required | Validation | Storage |
|-------|------|----------|------------|---------|
| `username` | `TextFormField` | Yes | 2–30 chars. Alphanumeric, spaces, hyphens, underscores. No leading/trailing whitespace. | `String` |
| `age` | `TextFormField` (numeric) | No | If provided: integer, 13–120. Null otherwise. | `int?` |
| `gender` | `DropdownButtonFormField` + custom `TextFormField` | No | Presets: `Female`, `Male`, `Non-binary`, `Genderfluid`, `Agender`, `Prefer not to say`, `Custom`. If Custom, free text 1–30 chars. | `String?` |
| `pronouns` | `TextFormField` | No | Max 30 chars. Free text. | `String?` |

### Validation Rules

- **Username**: `RegExp(r'^[a-zA-Z0-9_\- ]{2,30}$')`. Trim before save. Error: "Username must be 2–30 characters and can only contain letters, numbers, spaces, hyphens, and underscores."
- **Age**: `int.tryParse()`. If non-null and `< 13` or `> 120`, error: "Please enter a valid age between 13 and 120."
- **Gender Custom**: Only validated if dropdown is `Custom`. Error: "Please enter a custom gender (1–30 characters)."

### State Behavior

- Continue button is **disabled** until `username` passes validation.
- All other fields are optional — user can tap Continue with only a username.
- On Continue, state is persisted to a temporary Riverpod provider (not yet written to Isar).

---

## Page 2: How You Love

**Route**: `/onboarding/love`  
**Purpose**: Configure the shape of the user’s heart. This determines UI behavior, not feature access.

### Layout

```
┌────────────────────────────────────────────┐
│                                            │
│              ←  Back to You                │
│                                            │
│           How do you ship?                  │
│                                            │
│  ┌────────────┐    ┌────────────┐         │
│  │   💍       │    │   💍💍     │         │
│  │ Monogamy   │    │  Polygamy  │         │
│  │            │    │            │         │
│  │ One heart. │    │ A constel- │         │
│  │ One world. │    │ lation of  │         │
│  │            │    │ loves.     │         │
│  └────────────┘    └────────────┘         │
│                                            │
│  ┌────────────┐    ┌────────────┐         │
│  │   💍✨      │    │   🤝       │         │
│  │ Monogamy   │    │  Platonic  │         │
│  │    DLC     │    │            │         │
│  │            │    │ Found      │         │
│  │ One partner│    │ family.    │         │
│  │ Infinite   │    │ Best       │         │
│  │ selves.    │    │ friends.   │         │
│  └────────────┘    └────────────┘         │
│                                            │
│  Selected: Monogamy DLC                     │
│  "One partner, infinite versions."          │
│                                            │
│  ────────────────────────────────────────  │
│                                            │
│        Choose your palette                 │
│                                            │
│   [ 🌸 Rose Quartz ]  [ 💠 Sapphire Mist ] │
│                                            │
│  ────────────────────────────────────────  │
│                                            │
│     Do you share your ship?                 │
│                                            │
│   [  Yes  ]  [ Partial ]  [  No  ]        │
│                                            │
│  Partial: You decide per-item later.        │
│                                            │
│        [        Finish        → ]          │
│                                            │
│   No F/O required. No partner harassment.  │
│                                            │
└────────────────────────────────────────────┘
```

### Section 1: Yume Type (Card Selector)

Four cards in a `2×2` grid. Tapping a card selects it and reveals a one-line subtitle below the grid.

| Type | Icon | Subtitle | Post-Onboarding UI Effect |
|------|------|----------|---------------------------|
| **Monogamy** | `Icons.favorite` | *One heart. One world.* | Partner Hub shows 1 slot. "Add Alt" hidden. Relationship labels default to romantic. |
| **Polygamy** | `Icons.favorite_border` (stacked) | *A constellation of loves.* | Partner Hub is scrollable grid. "Add Partner" FAB always visible. Relationship labels default to romantic. |
| **Monogamy DLC** | `Icons.favorite` + `Icons.auto_awesome` | *One partner, infinite selves.* | Partner Hub shows 1 base card. "Add Alt Self" button visible. Variant selector appears on card. Sort order supports 5-1-5 symmetry. |
| **Platonic** | `Icons.handshake` | *Found family. Best friends.* | Same structure as selected type, but relationship labels default to `Friend`, `Guardian`, `Sibling`, `Comrade`. Romantic labels hidden from dropdowns. |

**Selection Behavior:**
- Default selection: **Monogamy DLC** (most flexible for yumeshippers who have AUs).
- Selected card gets `2px` border in `primary`, `surfaceVariant` fill, and a subtle scale animation (`1.02×`).
- Unselected cards: `1px` `border`, `background` fill, `0.85` opacity.

### Section 2: Theme Selector (Segmented Button)

Two options: `Rose Quartz` and `Sapphire Mist`.
- Default: **Sapphire Mist** (blue is the neutral default — pink is an equally valid choice, not a fallback).
- Preview: The entire page background subtly tints toward the selected palette in real-time.
- Stored as `AppTheme` enum.

### Section 3: Sharing Mode (Segmented Button)

Three options:

| Mode | Behavior |
|------|----------|
| **Yes** | User is comfortable sharing screenshots/exports publicly. Future share features default to "public." |
| **Partial** *(default)* | User decides per-item later. All content defaults to private until explicitly shared. |
| **No** | All content is device-local. Export features still work (local file save), but no cloud/share integration. |

### State Behavior

- Finish button is **always enabled** (all fields have defaults).
- Tapping Finish writes `UserProfile` to Isar and routes to `/dashboard`.
- **No redirect to "Add your first F/O."** The dashboard renders in empty state.

---

## Data Model: `UserProfile`

```dart
@collection
class UserProfile {
  Id id = Isar.autoIncrement;

  /// Device-generated UUID. Not a login credential.
  @Index(unique: true)
  late String uuid;

  // ── Page 1: You ──
  late String username;
  int? age;
  String? gender;
  String? pronouns;

  // ── Page 2: How You Love ──
  late YumeType yumeType;
  late AppTheme appTheme;
  late SharingMode sharingMode;

  // ── Meta ──
  bool onboardingComplete = false;
  DateTime createdAt = DateTime.now();
  DateTime updatedAt = DateTime.now();
}

enum YumeType {
  monogamy,
  polygamy,
  monogamyDlc,
  platonic,
}

enum AppTheme {
  roseQuartz,   // Pink
  sapphireMist, // Blue
}

enum SharingMode {
  yes,
  partial,
  no,
}
```

### Migration Notes
- `uuid` is generated via `Uuid.v4()` on first app launch if no profile exists.
- If user reinstalls, they get a new `uuid` and re-onboard. No cloud account = no data recovery. This is by design (privacy-first).
- `onboardingComplete` gates the router: if `false`, redirect to `/onboarding/you`.

---

## Post-Onboarding: The Empty Dashboard

After Finish, the user sees:

```
┌────────────────────────────────────────────┐
│                                            │
│  Tera                              [⚙️]   │
│                                            │
│  ┌────────────────────────────────────┐    │
│  │                                    │    │
│  │         🌌                         │    │
│  │                                    │    │
│  │      Your world is empty.          │    │
│  │                                    │    │
│  │   Add a partner, a world, or a     │    │
│  │   lore when you are ready.         │    │
│  │                                    │    │
│  │   [ + Add Partner ]                │    │
│  │   [ + Add World  ]                │    │
│  │   [ + Add Lore   ]                │    │
│  │                                    │    │
│  └────────────────────────────────────┘    │
│                                            │
│  [Partner Hub]  [World Hub]  [Lore]        │
│                                            │
│  💡 Tip: You can import a backup later.    │
│                                            │
└────────────────────────────────────────────┘
```

### Rules
- **No popups.** No tooltips. No "You haven’t added a partner yet!" guilt.
- The three buttons are equal visual weight. No emphasis on "Add Partner."
- The FAB (if any) is hidden until the user has at least one partner.
- The bottom nav is visible but all tabs except Dashboard are empty states with the same gentle message.

---

## Flutter Implementation Notes

### Packages Required

```yaml
dependencies:
  flutter:
    sdk: flutter
  flutter_riverpod: ^2.5.0
  go_router: ^14.0.0
  isar: ^3.1.0
  isar_flutter_libs: ^3.1.0
  uuid: ^4.4.0
  flutter_animate: ^4.5.0  # For card selection animations
```

### ThemeData Skeleton

```dart
ThemeData _buildTheme(AppTheme theme) {
  final colors = theme == AppTheme.roseQuartz ? _roseQuartz : _sapphireMist;
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: ColorScheme.light(
      background: colors.background,
      surface: colors.surface,
      surfaceVariant: colors.surfaceVariant,
      primary: colors.primary,
      primaryContainer: colors.primaryContainer,
      secondary: colors.secondary,
      secondaryContainer: colors.secondaryContainer,
      error: colors.error,
      onBackground: colors.text,
      onSurface: colors.text,
      onPrimary: colors.text,
      onSecondary: colors.text,
    ),
    cardTheme: CardTheme(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.border, width: 1),
      ),
      color: colors.surface,
      shadowColor: colors.shadow,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.primary, width: 2),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
  );
}
```

### Router Guard

```dart
redirect: (context, state) {
  final profile = ref.read(userProfileProvider);
  final isOnboarding = state.matchedLocation.startsWith('/onboarding');

  if (profile == null || !profile.onboardingComplete) {
    return isOnboarding ? null : '/onboarding/you';
  }
  if (isOnboarding) return '/dashboard';
  return null;
},
```

---

## Accessibility

- **Color contrast**: All text-on-surface pairs maintain ≥ 4.5:1 ratio (tested against WCAG AA).
- **Touch targets**: All cards and buttons are ≥ 48×48 dp.
- **Screen readers**: Cards announce their type and selection state (e.g., "Monogamy DLC, selected, one partner infinite selves").
- **Motion**: Card selection uses `scale` + `border` animation, not color-only, for colorblind users.
- **Font scaling**: Layouts use `MediaQuery.textScaleFactor` with `max(1.0, factor)` caps to prevent overflow.

---

## Copy Text (Exact Strings)

| Location | String |
|----------|--------|
| Page 1 title | `Tell us about you` |
| Page 1 subtitle | `(You can change this anytime)` |
| Username hint | `Username *` |
| Username helper | `This is how Tera addresses you.` |
| Age hint | `Age (optional)` |
| Age helper | `Only used for age-appropriate defaults. Never shared.` |
| Gender hint | `Gender` |
| Gender custom | `Custom` |
| Pronouns hint | `Pronouns (optional)` |
| Pronouns helper | `e.g. she/her, they/them, he/they` |
| Continue button | `Continue` |
| Page 2 title | `How do you ship?` |
| Monogamy label | `Monogamy` |
| Monogamy subtitle | `One heart. One world.` |
| Polygamy label | `Polygamy` |
| Polygamy subtitle | `A constellation of loves.` |
| Monogamy DLC label | `Monogamy DLC` |
| Monogamy DLC subtitle | `One partner, infinite selves.` |
| Platonic label | `Platonic` |
| Platonic subtitle | `Found family. Best friends.` |
| Theme label | `Choose your palette` |
| Rose Quartz label | `Rose Quartz` |
| Sapphire Mist label | `Sapphire Mist` |
| Sharing label | `Do you share your ship?` |
| Sharing Yes | `Yes` |
| Sharing Partial | `Partial` |
| Sharing No | `No` |
| Sharing Partial helper | `Partial: You decide per-item later.` |
| Finish button | `Finish` |
| Footer disclaimer | `No F/O required. No partner harassment.` |
| Empty state title | `Your world is empty.` |
| Empty state body | `Add a partner, a world, or a lore when you are ready.` |
| Empty state tip | `Tip: You can import a backup later.` |

---

*Document version: 1.0*  
*For Tera Flutter App*  
*Palette philosophy: Yumeshipping is not a gender. Neither is color.*
