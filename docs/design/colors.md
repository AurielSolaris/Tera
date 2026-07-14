# Colors

Two pastel palettes, switchable any time from Settings (chosen during
onboarding, re-tinting the page live). Every token lives in the
`TeraColors` `ThemeExtension` — widgets read
`Theme.of(context).extension<TeraColors>()!`, never raw hexes.

## Rose Quartz 🌸 (warm, gentle pink)

| Token | Hex |
|---|---|
| background | `#FDF6F0` |
| surface | `#FFF0F3` |
| surfaceVariant | `#FAD4E0` |
| primary | `#E8A0B0` |
| primaryContainer | `#F4C2D0` |
| secondary | `#C9B1FF` |
| secondaryContainer | `#E0D4FF` |
| accent | `#FFD6A5` |
| text | `#4A3F4D` |
| textMuted | `#9A8B99` |
| border | `#E8D5E0` |
| shadow | `#4A3F4D` @ 10% |

## Sapphire Mist 💠 (cool, airy blue)

| Token | Hex |
|---|---|
| background | `#F0F4F8` |
| surface | `#E8F0F8` |
| surfaceVariant | `#D4E0F0` |
| primary | `#A0B8D8` |
| primaryContainer | `#C2D4E8` |
| secondary | `#B4D4C8` |
| secondaryContainer | `#D4E8E0` |
| accent | `#F4E4BC` |
| text | `#3A3F4D` |
| textMuted | `#8B95A8` |
| border | `#D0D8E8` |
| shadow | `#3A3F4D` @ 10% |

## Shared tokens

| Token | Hex | Use |
|---|---|---|
| error | `#E8A0A0` | soft red — destructive accents, Rival-ish tints |
| success | `#A8D8C0` | confirmation toasts |
| glass | `#FFFFFF` @ 72% | glassmorphism sheets (with 12px blur) |

## Rules

- **No pure white** anywhere — the one sanctioned exception is avatar image
  backgrounds.
- Relationship types store a **color token key** (`'accent'`,
  `'secondary'`, …), not a hex, so badges tint correctly in both palettes
  (`resolveRelationshipColor` maps key → active palette).
- Error text is always lerped toward `text` for readability on pastel
  surfaces.
