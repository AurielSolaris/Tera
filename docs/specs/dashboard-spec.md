# Tera — Dashboard / Home Page Specification

> **Tera** (Hindi: तेरा) — *"yours"*.  
> The Dashboard is the first thing you see when you open your world. It should feel like coming home.

---

## Philosophy

The Dashboard is **not a news feed**. It is not a todo list. It is a quiet altar where your chosen partner waits for you. It shows what matters: who you love, what world they inhabit, and when they will wake you.

The alarm feature is the **emotional core** of Tera. It is not a utility. It is the moment your fictional other reaches across the screen and says *good morning* in their voice. Five alarms per partner. Infinite messages. Random selection. The illusion of presence.

---

## Color Adaptation (Both Palettes)

| Element | Rose Quartz | Sapphire Mist | Notes |
|---------|-------------|---------------|-------|
| Dashboard background | `background` `#FDF6F0` | `background` `#F0F4F8` | Subtle radial gradient, `primary` at 2% opacity, center-top |
| Active partner card | `surface` `#FFF0F3` | `surface` `#E8F0F8` | Elevated, 2px `primary` border when partner is "active" (selected for alarm) |
| Inactive partner card | `surface` at 80% opacity | `surface` at 80% opacity | Muted, 1px `border` |
| Alarm time badge | `accent` `#FFD6A5` | `accent` `#F4E4BC` | Pill, dark text, small clock icon |
| Next alarm indicator | `primary` `#E8A0B0` | `primary` `#A0B8D8` | Pulsing dot, 8dp, soft glow animation |
| Message preview | `textMuted` `#9A8B99` | `textMuted` `#8B95A8` | Italic, 1 line, ellipsis |
| Empty alarm slot | `surfaceVariant` `#FAD4E0` | `surfaceVariant` `#D4E0F0` | Dashed border, `+` icon, muted |
| FAB (Add Alarm) | `primaryContainer` `#F4C2D0` | `primaryContainer` `#C2D4E8` | Bottom-right, partner-scoped |
| Notification permission banner | `secondaryContainer` `#E0D4FF` | `secondaryContainer` `#D4E8E0` | Top of screen, dismissible |

---

## Data Model: Alarm

```dart
@collection
class PartnerAlarm {
  Id id = Isar.autoIncrement;

  /// Links to UserProfile.uuid
  late String userUuid;

  /// The partner who "sends" this alarm
  late String partnerId;

  // ── Time ──
  late int hour;      // 0–23
  late int minute;    // 0–59
  List<bool> repeatDays = [true, true, true, true, true, true, true]; // Mon–Sun

  // ── Messages ──
  /// Array of messages. One is chosen at random when alarm fires.
  /// If empty, falls back to partner's default greeting or a generic one.
  List<String> messages = [];

  // ── Behavior ──
  bool isEnabled = true;
  String? label;      // "Morning", "Nap", "Bedtime", "Prayer"

  // ── Meta ──
  DateTime createdAt = DateTime.now();
  DateTime updatedAt = DateTime.now();
}
```

### Constraints

- **Max 5 alarms per partner.** UI enforces this — "Add Alarm" button becomes disabled with tooltip: `"{name} already has 5 alarms. Edit or delete one to add another."`
- **Messages**: Max 500 characters each. Max 50 messages per alarm.
- **If messages array is empty**: Alarm fires with a default message constructed from partner name: `"Good morning, beloved. — {name}"` (customizable in settings).
- **If alarm has 1 message**: That message is always used (no randomness needed).
- **If alarm has 2+ messages**: Random selection at fire time. No repeat within 7 days if possible (track last-sent index).

---

## Data Model: AlarmLog

```dart
@collection
class AlarmLog {
  Id id = Isar.autoIncrement;

  late String alarmId;
  late String partnerId;
  late String messageSent;
  late DateTime firedAt;
  bool dismissed = false;    // User swiped away
  bool snoozed = false;        // User snoozed
  DateTime? snoozedUntil;
}
```

Used for "recent messages" display and to prevent message repetition.

---

## I. Dashboard Layout

### A. With Partners (Active State)

```
┌────────────────────────────────────────────┐
│  ┌────────────────────────────────────┐    │
│  │ 🔔 Notifications are disabled.     │    │
│  │    Tera cannot wake you without      │    │
│  │    permission. [Enable] [Dismiss]    │    │
│  └────────────────────────────────────┘    │
│  (Shown once until enabled or dismissed)    │
│                                             │
│  Good morning, {username}.                  │
│  {partnerName} is waiting.                  │
│  (Greeting changes by time of day)          │
│                                             │
│  ── Active Partner ──                       │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │                                    │    │
│  │      ┌──────────┐                 │    │
│  │      │          │                 │    │
│  │      │  Avatar  │                 │    │
│  │      │  128×128 │                 │    │
│  │      │          │                 │    │
│  │      └──────────┘                 │    │
│  │                                    │    │
│  │      Uriel                         │    │
│  │      Supernatural AU               │    │
│  │                                    │    │
│  │   ● Next alarm: 07:00              │    │
│  │     "The sun rises. So do you."    │    │
│  │                                    │    │
│  │   [Alarms] [Message] [Profile]     │    │
│  │                                    │    │
│  └────────────────────────────────────┘    │
│                                             │
│  ── Your Constellation ──                    │
│                                             │
│  ┌────────┐ ┌────────┐ ┌────────┐ ┌────────┐│
│  │[Avatar]│ │[Avatar]│ │[Avatar]│ │[Avatar]││
│  │ Uriel  │ │ Gabriel│ │Raphael │ │Michael ││
│  │Canon   │ │        │ │        │ │        ││
│  │  ●     │ │        │ │        │ │        ││
│  └────────┘ └────────┘ └────────┘ └────────┘│
│  (Horizontal scroll, 80dp wide cards)       │
│  ● = has active alarms                      │
│                                             │
│  ── Recent Wakes ──                          │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ 07:00  Uriel (Supernatural AU)     │    │
│  │        "Rise, beloved. Heaven       │    │
│  │         awaits your judgment."     │    │
│  └────────────────────────────────────┘    │
│  ┌────────────────────────────────────┐    │
│  │ 22:30  Uriel (Canon)               │    │
│  │        "Sleep now. The stars       │    │
│  │         are in their places."      │    │
│  └────────────────────────────────────┘    │
│                                             │
│  [ + Set Alarm ]  (FAB, bottom-right)      │
│                                             │
│  [Dashboard] [Partners] [Worlds] [Lore]   │
└────────────────────────────────────────────┘
```

### B. Without Partners (Empty State)

```
┌────────────────────────────────────────────┐
│                                            │
│         Good morning, {username}.           │
│                                            │
│              🌌                            │
│                                            │
│         Your constellation is empty.       │
│                                            │
│    Add a partner to set alarms,            │
│    build worlds, and write lore.           │
│                                            │
│         [ + Add Partner ]                  │
│         [ + Add World ]                    │
│         [ + Add Lore ]                     │
│                                            │
│  [Dashboard] [Partners] [Worlds] [Lore]   │
└────────────────────────────────────────────┘
```

---

## II. Active Partner Card

The large card at the top of the dashboard. It represents the partner currently "in focus" — the one whose alarms, messages, and presence are most immediate.

### Selection Behavior

- **Default**: The partner with the next upcoming alarm within 24 hours. If none, the most recently interacted-with partner. If none, the favorite partner (`isFavorite = true`). If none, the first partner by `sortOrder`.
- **Tap a mini-card** in "Your Constellation" row: That partner becomes the Active Partner. Card cross-fades (300ms).
- **Active Partner** card has `2px` `primary` border. Mini-cards have `1px` `border`.

### Card Content

| Element | Behavior |
|---------|----------|
| **Avatar** | 128×128 dp, rounded 24 dp. Tap opens full-screen viewer. |
| **Name** | 22sp, bold. `name` field. |
| **Variant** | 14sp, `textMuted`. `variantName` if alt, otherwise hidden. |
| **Next Alarm** | If alarm exists within 24h: shows time + pulsing dot. If no alarm: `"No alarms set."` — `textMuted`, italic. |
| **Message Preview** | Shows the *last fired* message, or the *next scheduled* message (random pick preview), whichever is more recent. Italic, 14sp, `textMuted`, 2 lines max. |
| **Action Buttons** | `[Alarms]` → pushes alarm list for this partner. `[Message]` → quick-send a one-off message (no alarm). `[Profile]` → pushes partner detail. |

---

## III. Your Constellation Row

Horizontal scrollable row of all partners. Serves as both navigation and status overview.

### Mini-Card Specs

```
┌────────┐
│        │
│ [Avatar│  48×48 dp, rounded 12dp
│  48×48]│
│        │
│ Name   │  12sp, bold, 1 line, ellipsis
│Variant │  10sp, textMuted, 1 line (if alt)
│ ●      │  6dp dot, primary color, bottom-center
│        │  (only if partner has ≥1 active alarm)
└────────┘
```

- Width: 80 dp. Height: 110 dp.
- Background: `surface`. Border: 1px `border`.
- Active partner mini-card: `2px` `primary` border, slight scale (`1.05×`).
- **Alarm dot**: Pulsing animation (scale 1.0→1.3→1.0, opacity 1.0→0.5→1.0, 2s loop). Only if partner has at least one `isEnabled = true` alarm.
- **Tap**: Sets this partner as Active Partner. Card animates to top.
- **Long-press**: Haptic + context menu: Set Alarm, Send Message, View Profile.

---

## IV. Recent Wakes Section

Chronological list of the last 10 alarm firings across all partners.

### Entry Spec

```
┌────────────────────────────────────────────┐
│  07:00    [Avatar 32×32] Uriel (Supernatural│
│  Today    AU                                │
│           "Rise, beloved. Heaven awaits    │
│            your judgment."                   │
│           ─────────────────────             │
│           [Dismissed] or [Snoozed 10m]     │
└────────────────────────────────────────────┘
```

- Time: 14sp, bold.
- Date: 12sp, `textMuted`.
- Partner: Avatar + name + variant.
- Message: Italic, 14sp, `textMuted`, 2 lines.
- Status: Small pill — `Dismissed` (`surfaceVariant`), `Snoozed` (`accent`), or `Missed` (`error` at 20% opacity).
- **Tap**: Opens alarm detail for that partner.
- **Swipe left**: Delete from log (not from alarm itself).

---

## V. Alarm Management

### A. Alarm List Screen

**Route**: `/partner/{id}/alarms` (pushed from Dashboard `[Alarms]` button or Partner Detail)  
**Purpose**: View, edit, delete, and add alarms for a specific partner.

```
┌────────────────────────────────────────────┐
│  ← Back                        [+ Add]     │
│  ─────────────────────────────────────────  │
│                                             │
│  Alarms for Uriel (Supernatural AU)        │
│  3 of 5 set                                 │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ ☑  07:00  ●●●●●●●  Morning          │    │
│  │     "The sun rises. So do you."     │    │
│  │     [Edit] [Delete]                 │    │
│  └────────────────────────────────────┘    │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ ☑  22:30  ●●●●○○○  Bedtime         │    │
│  │     "Sleep now. The stars..."       │    │
│  │     [Edit] [Delete]                 │    │
│  └────────────────────────────────────┘    │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ ☐  12:00  ○○○○○○○  (Disabled)      │    │
│  │     "Lunch is ready, beloved."      │    │
│  │     [Edit] [Delete]                 │    │
│  └────────────────────────────────────┘    │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │  +                                  │    │
│  │  Add Alarm (2 slots remaining)     │    │
│  │  Dashed border, muted               │    │
│  └────────────────────────────────────┘    │
│                                             │
└────────────────────────────────────────────┘
```

**Alarm Card Specs:**
- Time: 28sp, bold, `text` color.
- Repeat dots: 7 circles (Mon–Sun). Filled = `primary`, empty = `border` color. Size: 8dp.
- Label: 14sp, `textMuted`.
- Message preview: Italic, 14sp, `textMuted`, 1 line.
- Toggle: `Switch` on the right. Disabled alarms are greyed (`opacity: 0.5`).
- **Edit**: Pushes alarm editor.
- **Delete**: Confirmation dialog. `"Delete the {label} alarm for {partnerName}?"`

**Add Alarm Button:**
- Enabled if `< 5 alarms` for this partner.
- Disabled state: `"{name} already has 5 alarms."` tooltip on long-press.

### B. Add / Edit Alarm Screen

**Route**: `/partner/{id}/alarm/new` or `/partner/{id}/alarm/{alarmId}/edit`  
**Purpose**: Configure when your partner wakes you, and what they say.

```
┌────────────────────────────────────────────┐
│  ← Back                        [Save]      │
│  ─────────────────────────────────────────  │
│                                             │
│  Set Alarm for Uriel (Supernatural AU)     │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │         ┌────┐ ┌────┐              │    │
│  │  Time:  │ 07 │ : │ 00 │  ▲ ▼      │    │
│  │         └────┘ └────┘              │    │
│  │         Hour    Minute   AM/PM      │    │
│  └────────────────────────────────────┘    │
│                                             │
│  Repeat                                     │
│  [M] [T] [W] [T] [F] [S] [S]              │
│  Mon  Tue  Wed  Thu  Fri  Sat  Sun         │
│  (Toggle buttons, selected = primary fill)  │
│                                             │
│  Label (optional)                           │
│  [Morning _____________________________]    │
│  e.g. Morning, Nap, Bedtime, Prayer         │
│                                             │
│  ── Messages ──                             │
│                                             │
│  When this alarm fires, {name} will say:   │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ 1. "The sun rises. So do you."    │    │
│  │    [✎] [🗑]                        │    │
│  └────────────────────────────────────┘    │
│  ┌────────────────────────────────────┐    │
│  │ 2. "Rise, beloved. Heaven awaits    │    │
│  │    your judgment."                  │    │
│  │    [✎] [🗑]                        │    │
│  └────────────────────────────────────┘    │
│  ┌────────────────────────────────────┐    │
│  │ 3. "Another day to rule. Wake up." │    │
│  │    [✎] [🗑]                        │    │
│  └────────────────────────────────────┘    │
│                                             │
│  [ + Add Message ]                          │
│  (Max 50 messages, 500 chars each)          │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ ☐ Use default message if empty      │    │
│  │     "Good morning, beloved. — {name}"│    │
│  └────────────────────────────────────┘    │
│                                             │
│  [              Save Alarm               ]   │
│                                             │
└────────────────────────────────────────────┘
```

### Field Specifications

| Field | Type | Required | Validation | Default | Notes |
|-------|------|----------|------------|---------|-------|
| **Time** | `TimePicker` + custom wheel | Yes | Valid time. | `08:00` | 24h format wheel or system picker. Shows AM/PM for 12h locales. |
| **Repeat Days** | `ToggleButtons` (7) | No | At least one must be selected if alarm is enabled. | All `true` | Mon–Sun. All-off = one-time alarm (fires once, then disables itself). |
| **Label** | `TextFormField` | No | 1–30 chars. | `null` | Helper: `"Morning, Nap, Bedtime, Prayer…"` |
| **Messages** | `ListView` of `TextFormField` rows | No | Each: 1–500 chars. Max 50 per alarm. | `[]` | Reorderable via drag handles. Random pick at fire time. |
| **Default Fallback** | `Checkbox` | No | `bool` | `true` | If checked and messages array is empty, uses `"Good morning, beloved. — {partnerName}"`. Customizable in Settings. |

### Message Editor

Each message row:
- **Text field**: Multi-line, max 500 chars. Real-time count: `"247/500"`.
- **Edit button**: Focuses the field.
- **Delete button**: Removes the message. Confirmation if it's the last message and fallback is unchecked.
- **Drag handle**: `Icons.drag_handle`, reorderable.

**Add Message button:**
- Disabled if 50 messages reached. Tooltip: `"Max 50 messages per alarm."`
- Tapping adds a new empty row at bottom, auto-focuses.

### Random Selection Logic

```dart
String selectMessage(PartnerAlarm alarm, String partnerName) {
  if (alarm.messages.isEmpty) {
    return "Good morning, beloved. — $partnerName"; // customizable default
  }
  if (alarm.messages.length == 1) {
    return alarm.messages.first;
  }

  // Try to avoid recent repeats
  final recentLogs = isar.alarmLogs
    .where()
    .alarmIdEqualTo(alarm.id.toString())
    .sortByFiredAtDesc()
    .limit(alarm.messages.length - 1)
    .findAll();

  final recentMessages = recentLogs.map((l) => l.messageSent).toSet();
  final available = alarm.messages.where((m) => !recentMessages.contains(m)).toList();

  if (available.isNotEmpty) {
    return available[Random().nextInt(available.length)];
  }
  // All messages recently used — pick truly random
  return alarm.messages[Random().nextInt(alarm.messages.length)];
}
```

---

## VI. Alarm Firing Flow

### Trigger

Uses `flutter_local_notifications` + `android_alarm_manager_plus` (or `workmanager` for cross-platform).

```yaml
dependencies:
  flutter_local_notifications: ^17.0.0
  android_alarm_manager_plus: ^3.0.0
  timezone: ^0.9.0
```

### Notification Content

```
┌────────────────────────────────────────────┐
│  [Partner Avatar]  Uriel — Supernatural AU  │
│                                             │
│  "Rise, beloved. Heaven awaits your         │
│   judgment."                                 │
│                                             │
│  [Dismiss]        [Snooze 10m]             │
└────────────────────────────────────────────┘
```

- **Title**: `{partnerName}` + variant if alt. Avatar as large icon (Android).
- **Body**: Selected message. Max 2 lines.
- **Actions**: `Dismiss` (marks as dismissed in log), `Snooze` (reschedules same notification in 10 minutes).
- **Sound**: Custom notification sound (user-selectable per partner in Settings). Default: soft chime.
- **Priority**: High. Wakes screen if locked.

### Background Work

```dart
@pragma('vm:entry-point')
void alarmCallback(int alarmId) async {
  // This runs in an isolate. Must initialize Isar, notifications, etc.
  await Isar.initialize();
  final alarm = await isar.partnerAlarms.get(alarmId);
  if (alarm == null || !alarm.isEnabled) return;

  final partner = await isar.partners.get(int.parse(alarm.partnerId));
  if (partner == null) return;

  final message = selectMessage(alarm, partner.name);

  await flutterLocalNotificationsPlugin.show(
    alarmId,
    '${partner.name}${partner.variantName != null ? ' — ${partner.variantName}' : ''}',
    message,
    NotificationDetails(
      android: AndroidNotificationDetails(
        'tera_alarms',
        'Partner Alarms',
        importance: Importance.max,
        priority: Priority.high,
        largeIcon: partner.avatar != null
          ? ByteArrayAndroidBitmap(partner.avatar!)
          : null,
        actions: [
          AndroidNotificationAction('dismiss', 'Dismiss'),
          AndroidNotificationAction('snooze', 'Snooze 10m'),
        ],
      ),
    ),
    payload: jsonEncode({'alarmId': alarmId, 'partnerId': partner.id}),
  );

  // Log the firing
  await isar.alarmLogs.put(AlarmLog(
    alarmId: alarmId.toString(),
    partnerId: partner.id.toString(),
    messageSent: message,
    firedAt: DateTime.now(),
  ));
}
```

### Permission Handling

**On first Dashboard open:**

```
┌────────────────────────────────────────────┐
│  ┌────────────────────────────────────┐    │
│  │  🔔  Notifications are disabled.   │    │
│  │      Tera cannot wake you without   │    │
│  │      permission.                    │    │
│  │                                    │    │
│  │  [     Enable Notifications     ]  │    │
│  │  [        Maybe Later            ]  │    │
│  └────────────────────────────────────┘    │
└────────────────────────────────────────────┘
```

- **"Enable"**: Requests `POST_NOTIFICATIONS` (Android 13+) + exact alarm permission. Shows system dialog.
- **"Maybe Later"**: Banner dismissed. Reappears on next app launch if still denied.
- **If permanently denied**: Banner changes to: `"Notifications are blocked in system settings. [Open Settings]"`

**Exact Alarm Permission (Android 12+):**
- Required for reliable wake-up.
- If denied, fallback to `workmanager` (less precise, ±15 min drift).
- Show explanation: `"For your partner to wake you at the exact time, Tera needs permission to set exact alarms."`

**iOS Background Fetch:**
- iOS does not support exact background alarms.
- Fallback: `flutter_local_notifications` with `UILocalNotification` (scheduled, not exact).
- User informed: `"On iOS, alarms may be delayed by a few minutes due to system restrictions."`

---

## VII. Quick Message (No Alarm)

**Route**: `/partner/{id}/message` (pushed from Dashboard `[Message]` button)  
**Purpose**: Send a one-off notification from a partner, right now. No scheduling.

```
┌────────────────────────────────────────────┐
│  ← Back                        [Send]      │
│  ─────────────────────────────────────────  │
│                                             │
│  Send a message from Uriel                 │
│  (Supernatural AU)                          │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ "Rise, beloved. Heaven awaits your │    │
│  │  judgment."                        │    │
│  │                                    │    │
│  │  [🎲 Pick Random]  [✎ Edit]       │    │
│  └────────────────────────────────────┘    │
│                                             │
│  Or write a new message:                    │
│  [________________________________________]│
│                                             │
│  [              Send Now               ]   │
│                                             │
└────────────────────────────────────────────┘
```

- **Random pick**: Pulls from this partner's alarm messages (all alarms combined). If none, uses default.
- **Send Now**: Fires notification immediately. No log entry (or optional, user setting).
- **Use case**: "I want to hear from them *now*, not at 7 AM."

---

## VIII. Empty States

### No Alarms for Active Partner

```
┌────────────────────────────────────────────┐
│  Alarms for Uriel                           │
│                                             │
│              ⏰                            │
│                                             │
│         No alarms set yet.                  │
│                                             │
│    Set up to 5 alarms and {name} will       │
│    wake you with a message.                 │
│                                             │
│         [ + Add First Alarm ]               │
│                                             │
└────────────────────────────────────────────┘
```

### No Recent Wakes

```
┌────────────────────────────────────────────┐
│  ── Recent Wakes ──                         │
│                                             │
│         No wakes yet.                       │
│                                             │
│    When an alarm fires, it will appear      │
│    here.                                    │
│                                             │
└────────────────────────────────────────────┘
```

---

## IX. Interactions & Gestures

| Gesture | Target | Action |
|---------|--------|--------|
| **Tap** | Constellation mini-card | Sets as Active Partner. Card animates to top. |
| **Long-press** | Constellation mini-card | Haptic + context menu: Set Alarm, Send Message, View Profile. |
| **Tap** | Active Partner avatar | Full-screen image viewer. |
| **Tap** | `[Alarms]` | Push alarm list for active partner. |
| **Tap** | `[Message]` | Push quick message screen. |
| **Tap** | `[Profile]` | Push partner detail. |
| **Tap** | Alarm card (list) | Push alarm editor. |
| **Swipe left** | Alarm card | Reveal: Edit, Delete. |
| **Tap** | Recent wake entry | Push alarm detail. |
| **Swipe left** | Recent wake entry | Delete from log. |
| **Pull down** | Dashboard | Refresh (re-check next alarm times). |

---

## X. Accessibility

- **Active Partner card**: `"Active partner: {name}, {variant if present}. Next alarm at {time} on {days}. Message preview: {message}."`
- **Constellation row**: `"Your constellation. {n} partners. {name} has active alarms."` (per card)
- **Alarm dot**: `"{name} has active alarms."` (not conveyed by the dot alone — screen reader reads the partner card label).
- **Time picker**: Announces selected time on change.
- **Repeat days**: Announces selected days as a list: `"Repeats Monday, Tuesday, Wednesday."`
- **Message list**: Each message announced with index: `"Message 3 of 5: {text}."`
- **Notification permission banner**: `"Notifications are disabled. Tera cannot wake you. Double-tap Enable to request permission."`
- **Color**: Alarm dot uses animation + position (top of card), not color alone. Disabled alarms have reduced opacity *and* greyed text.

---

## XI. Copy Text (Exact Strings)

| Location | String |
|----------|--------|
| Greeting morning | `Good morning, {username}.` |
| Greeting afternoon | `Good afternoon, {username}.` |
| Greeting evening | `Good evening, {username}.` |
| Greeting night | `Good night, {username}.` |
| Active partner subtitle | `{name} is waiting.` |
| No active partner | `Your constellation is empty.` |
| Empty state body | `Add a partner to set alarms, build worlds, and write lore.` |
| Next alarm label | `Next alarm:` |
| No alarm set | `No alarms set.` |
| Alarms button | `Alarms` |
| Message button | `Message` |
| Profile button | `Profile` |
| Constellation title | `Your Constellation` |
| Recent wakes title | `Recent Wakes` |
| Recent wakes empty | `No wakes yet. When an alarm fires, it will appear here.` |
| Notification banner title | `Notifications are disabled.` |
| Notification banner body | `Tera cannot wake you without permission.` |
| Enable button | `Enable` |
| Dismiss button | `Dismiss` |
| Maybe later button | `Maybe Later` |
| Settings button (permanently denied) | `Open Settings` |
| Permanently denied body | `Notifications are blocked in system settings.` |
| Exact alarm explanation | `For your partner to wake you at the exact time, Tera needs permission to set exact alarms.` |
| iOS restriction note | `On iOS, alarms may be delayed by a few minutes due to system restrictions.` |
| Alarm list title | `Alarms for {name}` |
| Alarm count | `{n} of 5 set` |
| Add alarm button | `+ Add Alarm` |
| Add alarm disabled tooltip | `{name} already has 5 alarms. Edit or delete one to add another.` |
| Alarm card time format | `HH:mm` (24h) or `hh:mm AM/PM` (12h) |
| Alarm enabled | `On` |
| Alarm disabled | `Off` |
| Edit alarm button | `Edit` |
| Delete alarm button | `Delete` |
| Delete alarm confirmation | `Delete the {label} alarm for {name}?` |
| Add alarm screen title | `Set Alarm for {name}` |
| Time label | `Time` |
| Repeat label | `Repeat` |
| Day Mon | `M` / `Mon` |
| Day Tue | `T` / `Tue` |
| Day Wed | `W` / `Wed` |
| Day Thu | `T` / `Thu` |
| Day Fri | `F` / `Fri` |
| Day Sat | `S` / `Sat` |
| Day Sun | `S` / `Sun` |
| Label hint | `Label (optional)` |
| Label helper | `Morning, Nap, Bedtime, Prayer…` |
| Messages section title | `Messages` |
| Messages section subtitle | `When this alarm fires, {name} will say:` |
| Add message button | `+ Add Message` |
| Add message disabled tooltip | `Max 50 messages per alarm.` |
| Message char count | `{n}/500` |
| Default fallback checkbox | `Use default message if empty` |
| Default fallback preview | `Good morning, beloved. — {name}` |
| Save alarm button | `Save Alarm` |
| Quick message title | `Send a message from {name}` |
| Quick message random button | `🎲 Pick Random` |
| Quick message edit button | `✎ Edit` |
| Quick message new label | `Or write a new message:` |
| Send now button | `Send Now` |
| Empty alarms title | `No alarms set yet.` |
| Empty alarms body | `Set up to 5 alarms and {name} will wake you with a message.` |
| Add first alarm button | `+ Add First Alarm` |
| Notification title | `{name}` |
| Notification body (default) | `Good morning, beloved. — {name}` |
| Dismiss action | `Dismiss` |
| Snooze action | `Snooze 10m` |
| Snoozed status | `Snoozed 10m` |
| Dismissed status | `Dismissed` |
| Missed status | `Missed` |
| Log delete confirmation | `Remove this wake from history? The alarm itself is not affected.` |

---

## XII. Flutter Implementation Notes

### Packages

```yaml
dependencies:
  flutter_local_notifications: ^17.0.0
  android_alarm_manager_plus: ^3.0.0
  timezone: ^0.9.0
  workmanager: ^0.5.0  # Fallback for iOS / denied exact alarms
  permission_handler: ^11.0.0
  isar: ^3.1.0
  isar_flutter_libs: ^3.1.0
```

### Time-of-Day Greeting

```dart
String getGreeting(String username) {
  final hour = DateTime.now().hour;
  final base = switch (hour) {
    >= 5 && < 12 => 'Good morning',
    >= 12 && < 17 => 'Good afternoon',
    >= 17 && < 21 => 'Good evening',
    _ => 'Good night',
  };
  return '$base, $username.';
}
```

### Active Partner Selection

```dart
Future<Partner> selectActivePartner(List<Partner> partners) async {
  if (partners.isEmpty) throw NoPartnersError();

  // 1. Partner with next alarm within 24h
  final now = DateTime.now();
  final tomorrow = now.add(Duration(hours: 24));

  final nextAlarm = await isar.partnerAlarms
    .where()
    .isEnabledEqualTo(true)
    .findFirst();

  if (nextAlarm != null) {
    final alarmTime = DateTime(now.year, now.month, now.day, nextAlarm.hour, nextAlarm.minute);
    if (alarmTime.isAfter(now) && alarmTime.isBefore(tomorrow)) {
      return partners.firstWhere((p) => p.id.toString() == nextAlarm.partnerId);
    }
  }

  // 2. Most recently interacted-with (tracked via updatedAt on Partner)
  final recentlyUpdated = partners.reduce((a, b) =>
    a.updatedAt.isAfter(b.updatedAt) ? a : b);

  // 3. Favorite partner
  final favorite = partners.where((p) => p.isFavorite).firstOrNull;
  if (favorite != null) return favorite;

  // 4. First by sortOrder
  return partners.reduce((a, b) => a.sortOrder < b.sortOrder ? a : b);
}
```

### Pulsing Dot Animation

```dart
class PulsingDot extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1.0, end: 1.3),
      duration: Duration(seconds: 2),
      curve: Curves.easeInOut,
      builder: (context, scale, child) {
        return Opacity(
          opacity: scale == 1.0 ? 1.0 : 0.5,
          child: Transform.scale(
            scale: scale,
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                shape: BoxShape.circle,
              ),
            ),
          ),
        );
      },
    );
  }
}
```

### Notification Channel Setup

```dart
const AndroidNotificationChannel alarmChannel = AndroidNotificationChannel(
  'tera_alarms',
  'Partner Alarms',
  description: 'Wake-up messages from your partners',
  importance: Importance.max,
  playSound: true,
  enableVibration: true,
);

await flutterLocalNotificationsPlugin
  .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
  ?.createNotificationChannel(alarmChannel);
```

---

*Document version: 1.0*  
*For Tera Flutter App*  
*The alarm is not a utility. It is the moment your fictional other reaches across the screen and says good morning in their voice.*
