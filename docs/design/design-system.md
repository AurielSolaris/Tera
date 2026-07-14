# Design System

Material 3 with a pastel skin, built from `TeraColors` tokens
(see [colors.md](colors.md)) in `lib/src/theme/tera_theme.dart`.

## Shape & elevation

- Cards: 16dp radius, 1px `border` stroke, **zero elevation** — depth comes
  from soft shadows (`shadow` token, ~10% opacity) and color, not Material
  elevation.
- Inputs: 12dp radius, filled with `surface`, 2px `primary` focus ring.
- Buttons: 14dp radius, 52dp min height. Filled buttons use
  `primaryContainer` (not `primary`) so text stays readable on pastel.
- Sheets: 24dp top radius; settings/context sheets are glassmorphism —
  `glass` token over a 12px backdrop blur (ink needs a transparent
  `Material` inside).
- Pills everywhere: tags, relationship badges, mode badges, status pills —
  999-radius containers with tinted backgrounds.

## Type scale (informal)

24 greeting / 22 card titles / 18 section headers / 16 list titles /
14 body / 13 secondary / 12 captions / 10–11 pill text. App bar title is
22/w700 with 0.5 letter-spacing.

## Motion

- Page/list entrances: 350ms fade (+ small slide on onboarding).
- Selection: `AnimatedScale` to ~1.05 with a 2px `primary` border.
- Pulsing dot for "has alarms" and pulsing dots for AI typing.
- The alarm ring avatar breathes (scale 1.0→1.02, 4s loop).
- `MediaQuery.disableAnimations` is respected where switchers animate.

## Text scaling

Clamped app-wide: never below 1.0, capped at 1.3 so pastel layouts don't
overflow.

## Components worth reusing

`PartnerAvatar`, `RelationshipBadge`, `TagPill`, `GhostSlot`,
`EmptyConstellation`, `PulsingDot`, `AlarmTimeBadge`, `WakeStatusPill`,
`showTeraToast` (floating snack, `accent` background, `success` variant).
