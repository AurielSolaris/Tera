# Dashboard

The emotional core: your partner reaches across the screen and says good
morning in their voice. A quiet altar, not a news feed.

## Layout (top to bottom)

- **Notification banner** — shown until wake-up permission is granted.
  "Maybe Later" hides it for the session; it returns next launch.
- **Greeting** — time-of-day ("Good morning, {you}." — boundaries at
  5/12/17/21) plus "{partner} is waiting."
- **Anniversary line** — on the day itself: "🎂 {n} days with {name}." One
  line per celebrating partner. Absent otherwise.
- **Active Partner Card** — 128dp avatar (tap for fullscreen), name +
  variant, relationship badge, next alarm with pulsing dot and accent time
  badge, a preview of the last thing they said (or might say), and
  Alarms / Message / Profile buttons.
- **Your Constellation** — horizontal row of mini-cards, one per partner.
  Pulsing dot = has enabled alarms. Tap to make active; long-press for
  Set Alarm / Send Message / View Profile.
- **Recent Wakes** — the last 10 alarm firings with status pills
  (Dismissed / Snoozed / Missed). Swipe to remove from history; the alarm
  itself is never touched.

## Active partner selection

Priority: manual tap → soonest alarm within 24 h → favorite → most recently
updated. The manual pick is session-only.

## Empty state

No partners yet → a single card with the greeting, "Your constellation is
empty.", and three equal buttons (+ Add Partner / + Add World / + Add Lore).
No popups, no guilt.
