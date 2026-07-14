# Alarms

"The alarm is not a notification. It is your partner reaching through the
screen."

## Model

Up to **5 alarms per partner** (hard limit, exact spec wording on the
disabled button). Each: time, Mon–Sun repeat dots, optional label, up to
50 messages of 500 chars. All repeat days off = a one-time alarm that fires
once and politely disables itself.

When an alarm fires, ONE message is chosen at random — and it won't repeat a
recently-sent one unless it has no choice. Empty pool falls back to
"Good morning, beloved. — {name}".

## Trigger layer — the platform split

The scheduling/selection/logging logic is platform-neutral; only the thing
that actually *rings* differs:

- **Android / iOS** — `flutter_local_notifications` v18 (pinned: v19's
  Windows sub-package has an xml pin that conflicts with `image`).
  AlarmManager-backed notifications that fire with the app closed, locked,
  or rebooted: one scheduled notification per repeat day, stable ID scheme
  so re-saving replaces instead of stacking, full-screen intent over the
  lockscreen, Dismiss / Snooze 10m actions (snooze works with the app fully
  dead via a background isolate). Because the app may be dead at fire time,
  the message is chosen at **schedule** time and the whole schedule re-rolls
  on launch and whenever alarms/partners/history/permission change.
- **Windows / Linux desktop** — an in-app clock (15-second tick) rings a
  full-screen overlay while Tera is open; the tick loop stands down on
  mobile so nothing rings twice.

## Permission

Off until the user says yes. The dashboard banner and the Settings switch
request the real system grants (POST_NOTIFICATIONS on 13+, exact-alarm on
12+). While off: alarms don't fire, don't ring, don't log — and re-enabling
never retro-fires missed alarms.

## The ring

Full-screen: avatar, name + variant, the message in quotes, Dismiss or
Snooze 10m. Snooze really does come back in ten minutes.

## Wake history

`alarm_logs` powers Recent Wakes and the no-repeat guarantee. Logs outlive
their alarm on purpose. Honest mobile tradeoff: wake logs are written when
the notification is *touched*, not when it fires — a dead app can't write
SQLite.

## Quick Message

"I want to hear from them NOW, not at 7 AM." Pick Random rolls from every
message their alarms know, or write a fresh one; Send Now rings immediately
and skips the log.

## Why not the `alarm` package?

The beta spec proposed `gdelataillade/alarm` + native Kotlin activities.
Tera stayed on the platform-split above: it already covers dead-app firing
on Android via AlarmManager-backed notifications, keeps desktop working with
zero native code, and avoids a foreground audio service the app doesn't
need. Recorded so future-me doesn't "upgrade" into it casually.
