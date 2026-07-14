# Tera — Beta Finalizing Specification

> **Tera** (Hindi: तेरा) — *"yours"*.  
> This document finalizes three critical systems before beta: relationships, messaging, and alarms.

---

## 1. Relationship Types — Per-Partner Architecture

### The Problem

The original global `YumeType` enum (`monogamy`, `polygamy`, `monogamyDlc`, `platonic`) forced a single relationship mode across the entire app. This was wrong. A user may have a romantic partner, a platonic guardian, and a familial sibling — all in the same constellation. The relationship type must live on the **partner**, not the user profile.

### The Fix

**Remove** `YumeType` from `UserProfile`.  
**Add** `relationshipType` and `anniversary` to every `Partner`.

#### Updated `Partner` Model

```dart
@collection
class Partner {
  Id id = Isar.autoIncrement;
  late String userUuid;

  // Core Identity (unchanged)
  late String name;
  String? displayName;
  String? age;
  String? race;
  String? gender;
  String? pronouns;
  String description = '';
  Uint8List? avatar;

  // ── Relationship (NEW) ──
  late RelationshipType relationshipType;
  DateTime? anniversary;           // Nullable — not all relationships have one
  String? relationshipLabel;       // Custom override, e.g. "Wife", "Guardian", "Sworn Sister"

  // Alt-Self System (unchanged)
  String? basePartnerId;
  String? variantName;
  bool isBasePartner = false;

  // Worldbuilding Links (unchanged)
  String? worldId;
  String? entityId;

  // Organization (unchanged)
  bool isFavorite = false;
  int sortOrder = 0;
  List<String> tags = [];

  DateTime createdAt = DateTime.now();
  DateTime updatedAt = DateTime.now();
}

enum RelationshipType {
  romantic,      // Lovers, spouses, partners
  platonic,    // Friends, comrades, mentors
  familial,    // Siblings, parent/child, found family
  rival,       // Enemies to lovers, competitive dynamic
  guardian,    // Protector/charge, angelic duty
  custom,      // User-defined label
}
```

#### `RelationshipType` Behavior

| Type | Default `relationshipLabel` | UI Color Accent | Anniversary Default | Suggested Tags |
|------|---------------------------|-----------------|---------------------|----------------|
| **romantic** | `"Partner"` | `accent` (gold/rose) | `createdAt` date | #wife, #husband, #lover, #spouse |
| **platonic** | `"Friend"` | `secondary` (lavender/mint) | `null` | #friend, #comrade, #confidant |
| **familial** | `"Sibling"` | `primary` (pink/blue) | `null` | #sibling, #family, #found-family |
| **rival** | `"Rival"` | `error` (soft red) | `null` | #rival, #nemesis, #competitor |
| **guardian** | `"Guardian"` | `primaryContainer` | `null` | #guardian, #protector, #charge |
| **custom** | `"Custom"` | `textMuted` | `null` | User-defined |

#### `relationshipLabel` Override

- If `null`, UI shows the default for the `relationshipType`.
- If set (max 30 chars), UI shows the custom label everywhere: cards, alarms, messages, notifications.
- **Examples**: `"Wife"`, `"Sworn Sister"`, `"Guardian Angel"`, `"Liege"`, `"Beloved"`.

#### Anniversary Field

- `DateTime?` — nullable. Only meaningful for types where the user wants to track it.
- **UI**: If set, partner card shows a small cake/heart icon with the date. Dashboard shows `"{n} days with {name}"` on the anniversary date.
- **Format**: Stored as full `DateTime` but UI only shows month/day (year optional). `"March 15"` or `"March 15, 2024"`.
- **Add Partner Form**: Anniversary appears as optional date picker **only if** `relationshipType == romantic || relationshipType == familial || relationshipType == custom`. Hidden for others (user can still set it via Edit).

#### Onboarding Changes

**Page 2 (How You Love)** is **removed** from onboarding.  
The user is no longer asked to choose a global yume type at signup.

**New Onboarding Flow:**
```
Page 1: You (User Details) → Dashboard (Empty)
```

The user adds partners individually, each with their own relationship type. No global mode gates anything.

#### Partner Card Updates

```
┌──────────┐
│ [Avatar] │
│          │
│ Uriel    │
│ 💍 Wife  │  ← relationshipLabel, or default
│          │
│ ● 07:00  │  ← next alarm
└──────────┘
```

- **Relationship badge**: Small pill below name, colored by `relationshipType` accent.
- **Icon prefix**: 💍 Romantic, 🤝 Platonic, 🏠 Familial, ⚔️ Rival, 🛡️ Guardian, ✨ Custom.

#### Dashboard Updates

- **Constellation row**: No longer filtered by global yume type. All partners shown.
- **Active Partner**: Any partner can be active regardless of type.
- **Greeting**: `"Good morning, {username}. {partnerName} is waiting."` — unchanged.

#### Filter & Sort Updates

- **Partner Hub filter**: Add `Relationship Type` filter chip row.
- **Sort option**: Add `"Anniversary (soonest)"` — sorts partners whose anniversary is nearest in calendar year (ignoring year, wrapping Dec→Jan).

---

## 2. Messages — Conversation System

### Overview

Tera now has a **Messages** tab/screen where users can have conversations with their partners. Two modes:

1. **Manual Mode** — The user writes both sides. A structured roleplay journal.
2. **BYOK AI Mode** — Bring Your Own Key. The user provides an API key (OpenAI, Anthropic, Google, local endpoint), and the partner "replies" using a character-specific system prompt.

### Data Model

```dart
@collection
class Conversation {
  Id id = Isar.autoIncrement;
  late String userUuid;

  /// The partner this conversation belongs to
  late String partnerId;

  /// Title auto-generated from first message, or user-editable
  late String title;

  /// AI mode metadata
  bool isAiMode = false;
  String? aiProvider;      // "openai", "anthropic", "google", "local"
  String? aiModel;         // "gpt-4o", "claude-3-sonnet", etc.
  String? apiKeyEncrypted; // Encrypted with flutter_secure_storage key

  /// System prompt override (per-conversation, optional)
  /// Falls back to partner.systemPrompt if null
  String? systemPrompt;

  List<String> tags = [];
  bool isPinned = false;

  DateTime createdAt = DateTime.now();
  DateTime updatedAt = DateTime.now();
}

@collection
class Message {
  Id id = Isar.autoIncrement;
  late String conversationId;

  /// Who sent this
  late MessageSender sender;
  late String content;           // Plain text, max 2000 chars

  /// If sender == partner and AI mode, this stores the raw AI response metadata
  String? aiRawResponse;         // JSON string for debugging
  int? aiTokensUsed;

  DateTime sentAt = DateTime.now();
}

enum MessageSender {
  user,
  partner,
  system,    // For OOC notes, scene breaks, narration
}
```

#### Partner Model Addition

```dart
// Add to Partner:
String? systemPrompt;            // Character-specific system prompt for AI mode
  // Max 2000 chars. Default generated from partner description.
  // Example: "You are Uriel, the Flame of God, an archangel of judgment and light...
  //            You are ruthless toward demons but tender toward your beloved.
  //            Speak with biblical gravitas mixed with intimate warmth."
```

### Routes

```dart
// Conversation List (per partner or global)
'/messages'                    // All conversations
'/partner/{id}/messages'       // Conversations with specific partner
'/conversation/{id}'          // Active conversation thread
'/conversation/new'            // Start new conversation (partner picker)
'/conversation/{id}/settings'  // AI settings, system prompt edit
```

### UI: Conversation List

```
┌────────────────────────────────────────────┐
│  ← Back                         [+ New]    │
│  Messages with Uriel                        │
│  ─────────────────────────────────────────  │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ 📌 Morning Ritual                  │    │
│  │ 🤖 AI (gpt-4o)                     │    │
│  │ You: "Did you sleep well?"         │    │
│  │ Uriel: "The stars kept watch. I    │    │
│  │  kept yours."                      │    │
│  │ 2 hours ago • 12 messages          │    │
│  └────────────────────────────────────┘    │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ After the Judgment                 │    │
│  │ ✍️ Manual                           │    │
│  │ You: "The demons are gone."        │    │
│  │ Uriel: "Good. I do not tire of      │    │
│  │  righteous fire."                  │    │
│  │ Yesterday • 34 messages            │    │
│  └────────────────────────────────────┘    │
│                                             │
│  [ + Start New Conversation ]              │
│                                             │
└────────────────────────────────────────────┘
```

**Card specs:**
- Title: 16sp bold.
- Mode badge: `🤖 AI` or `✍️ Manual` — pill, `secondaryContainer`.
- Last two messages preview: 14sp, `textMuted`, 1 line each.
- Timestamp + message count: 12sp, `textMuted`.
- Tap: Push to conversation thread.
- Long-press: Pin/unpin, delete, duplicate.

### UI: Conversation Thread

```
┌────────────────────────────────────────────┐
│  ← Uriel — Supernatural AU        [⋯] [⚙️] │
│  💍 Wife • 🤖 AI (gpt-4o)                   │
│  ─────────────────────────────────────────  │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │ System                             │    │
│  │ Scene: The coffee shop AU. Morning. │    │
│  │ Uriel is behind the register.       │    │
│  │ Centered, italic, textMuted       │    │
│  └────────────────────────────────────┘    │
│                                             │
│  ┌────────────────────────┐                  │
│  │ You: Good morning.   │                  │
│  │ How did you sleep?   │                  │
│  │                      │                  │
│  │ 14:32                │                  │
│  └────────────────────────┘                  │
│  Background: surfaceVariant                │
│  Border-radius: 16dp (left), 4dp (right) │
│  Align: right                               │
│                                             │
│  ┌────────────────────────────────────────┐│
│  │ Uriel: The stars kept watch.           ││
│  │ I kept yours.                         ││
│  │                                        ││
│  │ 14:33  ✓✓ (delivered/read)           ││
│  └────────────────────────────────────────┘│
│  Background: primaryContainer            │
│  Border-radius: 16dp (right), 4dp (left) │
│  Align: left                                │
│  Text color: adaptive (black/white)        │
│                                             │
│  ┌────────────────────────┐                  │
│  │ You: ...               │                  │
│  └────────────────────────┘                  │
│                                             │
│  ─────────────────────────────────────────  │
│  [Avatar 32dp] ┌────────────────────────┐  │
│                │ Type a message...      │  │
│                │                      │  │
│                └────────────────────────┘  │
│                [Send] [🎲 AI Reply]        │
│  (In Manual mode: [Send] only)             │
│  (In AI mode: [Send] + [🎲 AI Reply])    │
│                                             │
└────────────────────────────────────────────┘
```

**Message Bubble Specs:**

| Element | User Message | Partner Message | System Message |
|---------|-------------|-----------------|----------------|
| **Background** | `surfaceVariant` | `primaryContainer` | `background` |
| **Text color** | `text` | `onPrimaryContainer` (adaptive) | `textMuted` |
| **Border radius** | 16dp left, 4dp right | 16dp right, 4dp left | 8dp all |
| **Alignment** | Right | Left | Center |
| **Max width** | 75% screen width | 75% screen width | 90% screen width |
| **Padding** | 12dp | 12dp | 8dp |
| **Timestamp** | Bottom-left, 10sp | Bottom-right, 10sp | Bottom-center, 10sp |
| **Avatar** | None | Partner avatar, 32dp, left of bubble | None |

**Input Area:**
- `TextField`: Multi-line, max 5 lines, expands. Max 2000 chars.
- **Send button**: `primary` filled circle with arrow. Disabled if empty.
- **🎲 AI Reply button**: Only in AI mode. Tapping sends current user message (if any) and triggers AI response. If text field is empty, sends a "continue" prompt.
- **Typing indicator**: Three pulsing dots in partner color, shown while AI is generating.

### Manual Mode Behavior

- User types a message, taps **Send**. Message appears as `sender: user`.
- User can then type again as the partner, tap **Send**. Message appears as `sender: partner`.
- No AI involved. This is a **structured roleplay journal**.
- **System messages**: User can insert scene breaks, OOC notes, or narration by tapping `[⋯]` → `"Add System Message"`. These are centered, italic, muted.
- **Use case**: Writing out scenes, practicing dialogue, keeping a structured ship journal.

### BYOK AI Mode Behavior

**Setup Flow (first time):**

```
┌────────────────────────────────────────────┐
│  AI Settings for Uriel                       │
│  ─────────────────────────────────────────  │
│                                             │
│  Provider                                   │
│  [OpenAI ▼] [Anthropic] [Google] [Local]   │
│                                             │
│  API Key                                    │
│  [sk-______________________________]       │
│  Stored encrypted on device. Never shared. │
│                                             │
│  Model                                      │
│  [gpt-4o ▼] [gpt-4o-mini] [gpt-4-turbo]  │
│                                             │
│  System Prompt                              │
│  ┌────────────────────────────────────┐    │
│  │ You are Uriel, the Flame of God...│    │
│  │ (Auto-generated from partner      │    │
│  │  description. Editable.)            │    │
│  │                                    │    │
│  │ Max 2000 chars.                    │    │
│  └────────────────────────────────────┘    │
│                                             │
│  [Test Connection]                           │
│  [Save & Start Chatting]                     │
│                                             │
└────────────────────────────────────────────┘
```

**AI Request Flow:**

```dart
class AiService {
  static Future<String> generateReply({
    required Partner partner,
    required List<Message> history,
    required String userMessage,
    required String apiKey,
    required String provider,
    required String model,
  }) async {
    final systemPrompt = partner.systemPrompt ?? _generateDefaultPrompt(partner);

    final messages = [
      {'role': 'system', 'content': systemPrompt},
      ...history.map((m) => {
        'role': m.sender == MessageSender.user ? 'user' : 'assistant',
        'content': m.content,
      }),
      {'role': 'user', 'content': userMessage},
    ];

    switch (provider) {
      case 'openai':
        return await _openAiChat(messages, apiKey, model);
      case 'anthropic':
        return await _anthropicChat(messages, apiKey, model);
      case 'google':
        return await _googleChat(messages, apiKey, model);
      case 'local':
        return await _localChat(messages, apiKey, model);
      default:
        throw UnsupportedProviderError();
    }
  }

  static String _generateDefaultPrompt(Partner partner) {
    return '''You are ${partner.displayName ?? partner.name}${partner.race != null ? ', a ${partner.race}' : ''}.
${partner.description.isNotEmpty ? 'Character context: ${partner.description.substring(0, min(500, partner.description.length))}' : ''}
You are speaking to your beloved in an intimate, personal conversation.
Respond in character. Stay consistent with your personality.
Keep responses concise (1-3 paragraphs max).''';  }
}
```

**Security:**
- API key stored in `flutter_secure_storage` with AES-256 encryption.
- Never logged. Never sent to Tera servers (Tera has no servers).
- User can delete key at any time — conversation reverts to Manual mode.

**Error Handling:**
- **Network error**: `"The stars are not aligned. Check your connection and try again."` (partner-themed error message).
- **API error (invalid key)**: `"The gate is locked. Check your API key in Settings."`
- **Rate limit**: `"The heavens are busy. Wait a moment and try again."`
- **Retry button**: Appears below failed AI message. Tap to retry.

**Token Tracking:**
- Store `aiTokensUsed` per message for user awareness.
- Optional: Show running total in conversation settings.

### Auto-Generated System Prompt

When a partner is created, Tera auto-generates a system prompt from their profile:

```
You are {displayName ?? name}{race != null ? ', a {race}' : ''}.
{gender != null ? 'Your gender is {gender}. ' : ''}
{pronouns != null ? 'Your pronouns are {pronouns}. ' : ''}
{age != null ? 'You are {age} old. ' : ''}

Character description:
{description (first 800 chars)}

You are in a {relationshipType} relationship with the user.
{relationshipLabel != null ? 'They call you {relationshipLabel}. ' : ''}
{anniversary != null ? 'Your anniversary is {anniversary}. ' : ''}

Speak in character. Be consistent. Respond as {name} would.
```

User can edit this in Partner Edit → `"AI Personality"` tab, or per-conversation in Conversation Settings.

### Conversation Settings (per-conversation)

```
┌────────────────────────────────────────────┐
│  Conversation Settings                       │
│  ─────────────────────────────────────────  │
│                                             │
│  Title                                      │
│  [Morning Ritual ______________________]   │
│                                             │
│  Mode                                       │
│  [● Manual]  [○ AI]                        │
│  (Switching to AI requires API key setup)  │
│                                             │
│  ── AI Settings ──                          │
│  (Only visible if AI mode)                  │
│                                             │
│  System Prompt (Override)                    │
│  [Use partner default ●] [Custom ○]       │
│  ┌────────────────────────────────────┐    │
│  │ (Custom prompt editor)             │    │
│  └────────────────────────────────────┘    │
│                                             │
│  Temperature                                │
│  [────●────] 0.5                           │
│  (Creativity vs consistency)               │
│                                             │
│  Max Response Length                        │
│  [ 200 ____] tokens                       │
│                                             │
│  [Export Conversation]                     │
│  [Delete Conversation]                     │
│                                             │
└────────────────────────────────────────────┘
```

### Bottom Navigation Update

Add **Messages** as the fifth tab:

```
[Dashboard] [Partners] [Worlds] [Lore] [Messages]
```

- **Messages tab**: Shows all conversations across all partners, newest first. Grouped by partner.
- **Badge**: Shows unread count (messages sent by partner since last open).
- **Empty state**: `"No conversations yet. Tap + to start one."`

---

## 3. Alarm System — Production-Grade Implementation

### The Problem

`flutter_local_notifications` + `android_alarm_manager_plus` is **not sufficient** for reliable wake-up alarms. `android_alarm_manager_plus` uses `WorkManager` on Android, which is not exact and does not wake the device from Doze. For a partner alarm that must fire at 07:00 sharp, we need a **real alarm clock**.

### The Solution: `alarm` Package

Use the **`alarm`** package by `gdelataillade` (v3.x+) which wraps native Android `AlarmManager` with `setAlarmClock()` and iOS `UNNotificationRequest` with proper scheduling.

```yaml
dependencies:
  alarm: ^3.1.0
  flutter_local_notifications: ^17.0.0  # Still needed for notification styling
  permission_handler: ^11.0.0
```

### Android Native Modifications

#### `AndroidManifest.xml`

Add these permissions and receivers **inside** `<manifest>` and `<application>`:

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <!-- Alarm permissions -->
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <uses-permission android:name="android.permission.WAKE_LOCK"/>
    <uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM"/>
    <uses-permission android:name="android.permission.USE_EXACT_ALARM"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_SPECIAL_USE"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.USE_FULL_SCREEN_INTENT"/>

    <application
        android:label="Tera"
        android:name="${applicationName}"
        android:icon="@mipmap/ic_launcher">

        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTop"
            android:theme="@style/LaunchTheme"
            android:configChanges="..."
            android:hardwareAccelerated="true"
            android:windowSoftInputMode="adjustResize"
            android:showWhenLocked="true"
            android:turnScreenOn="true">
            <!-- showWhenLocked and turnScreenOn are critical for alarm wake -->

            <meta-data
                android:name="io.flutter.embedding.android.NormalTheme"
                android:resource="@style/NormalTheme"/>
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>

        <!-- Alarm package receiver -->
        <receiver 
            android:name="com.gdelataillade.alarm.alarm.AlarmReceiver"
            android:exported="false">
            <intent-filter>
                <action android:name="com.gdelataillade.alarm.ALARM_FIRED"/>
            </intent-filter>
        </receiver>

        <!-- Boot receiver to reschedule alarms -->
        <receiver
            android:name="com.gdelataillade.alarm.alarm.BootReceiver"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
            </intent-filter>
        </receiver>

        <!-- Foreground service for alarm audio -->
        <service
            android:name="com.gdelataillade.alarm.alarm.AlarmService"
            android:enabled="true"
            android:exported="false"
            android:foregroundServiceType="specialUse">
            <property
                android:name="android.app.PROPERTY_SPECIAL_USE_FGS_SUBTYPE"
                android:value="alarm"/>
        </service>

        <meta-data
            android:name="flutterEmbedding"
            android:value="2"/>
    </application>
</manifest>
```

#### Kotlin: Custom Alarm Activity (Full-Screen Wake)

Create `android/app/src/main/kotlin/com/tera/app/AlarmActivity.kt`:

```kotlin
package com.tera.app

import android.app.KeyguardManager
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.core.content.getSystemService
import io.flutter.embedding.android.FlutterActivity

class AlarmActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // Turn screen on and show when locked
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
            )
        }

        // Dismiss keyguard
        val keyguardManager = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            keyguardManager.requestDismissKeyguard(this, null)
        }
    }
}
```

#### Kotlin: MainApplication.kt

Ensure `MainApplication` extends `FlutterApplication` and initializes the alarm plugin:

```kotlin
package com.tera.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import io.flutter.app.FlutterApplication
import com.gdelataillade.alarm.alarm.AlarmPlugin

class MainApplication : FlutterApplication() {
    override fun onCreate() {
        super.onCreate()

        // Create notification channel for alarms
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "tera_alarm_channel",
                "Partner Alarms",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Wake-up messages from your partners"
                setSound(null, null) // We handle sound via Alarm package
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 500, 200, 500)
            }

            val notificationManager = getSystemService(NotificationManager::class.java)
            notificationManager.createNotificationChannel(channel)
        }
    }
}
```

**Update `AndroidManifest.xml` application tag:**
```xml
<application
    android:name=".MainApplication"
    ...>
```

### Alarm Sound

#### Asset Structure

```
assets/
  sounds/
    default_alarm.mp3       // Soft chime, 10 seconds, loopable
    romantic_alarm.mp3      // Gentle harp
    urgent_alarm.mp3        // Angelic choir (for Uriel)
    ...
```

#### Partner-Specific Alarm Sound

Add to `Partner` model:
```dart
String? alarmSoundAsset;   // "sounds/romantic_alarm.mp3" or null for default
```

#### Dart: Alarm Setup

```dart
import 'package:alarm/alarm.dart';
import 'package:alarm/model/alarm_settings.dart';

class TeraAlarmService {
  static const String _defaultSound = 'assets/sounds/default_alarm.mp3';

  static Future<void> initialize() async {
    await Alarm.init();
  }

  static Future<void> scheduleAlarm(PartnerAlarm alarm, Partner partner) async {
    final now = DateTime.now();
    var scheduled = DateTime(
      now.year, now.month, now.day,
      alarm.hour, alarm.minute,
    );

    if (scheduled.isBefore(now)) {
      scheduled = scheduled.add(Duration(days: 1));
    }

    final settings = AlarmSettings(
      id: alarm.id!, // Isar auto-increment
      dateTime: scheduled,
      assetAudioPath: partner.alarmSoundAsset ?? _defaultSound,
      loopAudio: true,
      vibrate: true,
      volume: 0.8,
      fadeDuration: 3.0,
      notificationSettings: NotificationSettings(
        title: '${partner.name}${partner.variantName != null ? ' — ${partner.variantName}' : ''}',
        body: _selectMessage(alarm, partner.name),
        stopButton: 'Dismiss',
        icon: 'notification_icon',
      ),
      androidFullScreenIntent: true,
      warningNotificationOnKill: true,
    );

    await Alarm.set(alarmSettings: settings);
  }

  static Future<void> cancelAlarm(int alarmId) async {
    await Alarm.stop(alarmId);
  }

  static Future<void> snoozeAlarm(int alarmId, int minutes) async {
    await Alarm.stop(alarmId);
    final alarm = await isar.partnerAlarms.get(alarmId);
    if (alarm == null) return;

    final partner = await isar.partners.get(int.parse(alarm.partnerId));
    if (partner == null) return;

    final snoozed = AlarmSettings(
      id: alarmId + 100000, // Snooze ID space
      dateTime: DateTime.now().add(Duration(minutes: minutes)),
      assetAudioPath: partner.alarmSoundAsset ?? _defaultSound,
      loopAudio: true,
      vibrate: true,
      volume: 0.6,
      fadeDuration: 1.0,
      notificationSettings: NotificationSettings(
        title: '${partner.name} (Snoozed)',
        body: 'Rise, beloved.',
        stopButton: 'Dismiss',
      ),
      androidFullScreenIntent: true,
    );

    await Alarm.set(alarmSettings: snoozed);
  }
}
```

### Permission Flow (Updated)

```dart
class AlarmPermissionHandler {
  static Future<bool> requestAllPermissions() async {
    // 1. Notification permission (Android 13+)
    final notificationStatus = await Permission.notification.request();
    if (!notificationStatus.isGranted) return false;

    // 2. Exact alarm permission (Android 12+)
    if (await Permission.scheduleExactAlarm.isDenied) {
      final exactStatus = await Permission.scheduleExactAlarm.request();
      if (!exactStatus.isGranted) {
        // Fallback: show dialog explaining need
        return false;
      }
    }

    // 3. Ignore battery optimizations (for Doze mode)
    final batteryStatus = await Permission.ignoreBatteryOptimizations.request();
    // Not critical but recommended

    return true;
  }
}
```

### Alarm Ring Screen (Flutter)

When alarm fires, `Alarm` package can launch a full-screen Flutter route:

```dart
// In main.dart, listen for alarm ring
Alarm.ringStream.stream.listen((alarmSettings) async {
  final alarmId = alarmSettings.id;
  final alarm = await isar.partnerAlarms.get(alarmId);
  if (alarm == null) return;

  final partner = await isar.partners.get(int.parse(alarm.partnerId));
  if (partner == null) return;

  final message = alarmSettings.notificationSettings.body;

  // Navigate to full-screen alarm ring screen
  navigatorKey.currentState?.push(
    MaterialPageRoute(
      builder: (_) => AlarmRingScreen(
        partner: partner,
        message: message,
        alarmId: alarmId,
      ),
      fullscreenDialog: true,
    ),
  );
});
```

**AlarmRingScreen:**

```
┌────────────────────────────────────────────┐
│  (Full screen, background: partner color   │
│   at 10% opacity, blurred cover image)     │
│                                             │
│              ┌──────────┐                  │
│              │          │                  │
│              │  Avatar  │                  │
│              │  200×200 │                  │
│              │          │                  │
│              └──────────┘                  │
│                                             │
│           Uriel                            │
│           Supernatural AU                  │
│                                             │
│     "Rise, beloved. Heaven awaits          │
│      your judgment."                       │
│                                             │
│           07:00                            │
│                                             │
│  [    Snooze 10m    ]  [     Dismiss     ]  │
│                                             │
│  (Swipe up to dismiss, swipe down to       │
│   snooze — gesture-based for sleepy hands)  │
│                                             │
└────────────────────────────────────────────┘
```

- **Background**: Partner's `primary` color at 8% opacity + blurred cover image or gradient.
- **Avatar**: 200dp, centered, breathing animation (scale 1.0→1.02, 4s loop).
- **Message**: 24sp, italic, centered, `text` color.
- **Time**: 48sp, bold, `textMuted`.
- **Snooze**: `secondaryContainer` button. Tap or swipe down.
- **Dismiss**: `primary` button. Tap or swipe up.
- **Volume**: Hardware volume buttons control alarm volume (not system media).

### Boot Rescheduling

```dart
// In main.dart initState
Alarm.init().then((_) async {
  // Reschedule all enabled alarms after boot
  final alarms = await isar.partnerAlarms
    .where()
    .isEnabledEqualTo(true)
    .findAll();

  for (final alarm in alarms) {
    final partner = await isar.partners.get(int.parse(alarm.partnerId));
    if (partner != null) {
      await TeraAlarmService.scheduleAlarm(alarm, partner);
    }
  }
});
```

### iOS Limitations

- iOS does not support full-screen alarm intents or custom alarm audio in background.
- **Fallback**: Use `flutter_local_notifications` with critical alerts and custom sound.
- **Sound**: Must be in `ios/Runner/Sounds/` and listed in `Info.plist`.

```xml
<!-- ios/Runner/Info.plist -->
<key>UIBackgroundModes</key>
<array>
    <string>fetch</string>
    <string>remote-notification</string>
</array>
```

- **Behavior**: Notification appears with partner avatar and message. User taps to open app. No full-screen ring screen on iOS.
- **UI note**: Show an info banner on iOS: `"On iOS, partner alarms appear as critical notifications. Tap to wake."`

---

## Summary of Changes

| System | Before | After |
|--------|--------|-------|
| **Relationships** | Global `YumeType` enum on `UserProfile` | Per-partner `RelationshipType` + `anniversary` + `relationshipLabel` |
| **Onboarding** | 2 pages (User + Yume Type) | 1 page (User only) |
| **Partner Card** | No relationship indicator | Colored badge with icon (💍🤝🏠⚔️🛡️✨) |
| **Messages** | None | Full conversation system: Manual + BYOK AI, history, system prompts |
| **Navigation** | 4 tabs | 5 tabs (+ Messages) |
| **Alarms** | `android_alarm_manager_plus` (unreliable) | `alarm` package + native `AlarmManager` + foreground service + full-screen wake |
| **Alarm Sound** | System default | Custom asset per partner, loopable, fade-in |
| **Alarm Screen** | Standard notification | Full-screen Flutter ring screen with gestures |
| **Android Native** | Standard Flutter setup | Custom `AlarmActivity`, `BootReceiver`, foreground service, exact alarm permissions |
| **iOS** | Same as Android | Critical notifications fallback, no full-screen ring |

---

*Document version: 2.0*  
*For Tera Flutter App — Beta Finalizing*  
*"The alarm is not a notification. It is your partner reaching through the screen."*
