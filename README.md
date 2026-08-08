<p align="center">
  <img src="assets/icon.svg" width="120" alt="Tera icon: two flowers grown into each other, one cool and one warm, on crossing stems">
</p>

<h1 align="center">Tera</h1>

> Tera (Hindi: तेरा) means "yours" and is also the number 13.

Tera is a private, offline-first companion app for people with fictional
partners, found family, idols, and alternate selves.

No servers. No accounts. No telemetry.

Data lives locally in one SQLite database, and the only network surface is
optional BYOK AI messaging.

## What Is Tera?

Tera helps you keep a personal constellation of partners, worlds, and lore:

- partner profiles with relationship types, anniversaries, and alt selves
- a journey tracker: days spent with each partner, plus month and milestone badges
- wake-up alarms in your partner's voice and style
- conversations in Manual mode (write both sides) or BYOK AI mode
- world and lore hubs with links that preserve referential integrity
- local gallery images stored losslessly as PNG
- backup and restore everything to a single `.trbz` file
- move characters to and from other character apps with a `.dexpack`

The app is designed around three house rules:

- no placeholder/sample user data
- no guilt mechanics
- no pretend-online behavior when permissions or services fail

## Features

### Partners

- Rich partner profiles with avatar, identity details, tags, and rich text
  description
- Relationship type registry with six built-ins and unlimited custom types
- Per-partner relationship label, anniversary date, and AI system prompt
- Alt selves as first-class cards linked to a base partner

### Journey

- Days spent with each partner, counted from their anniversary
- Milestone badges: 1 / 3 / 6 months, then 1 / 3 / 5 / 10 years, with a
  progress bar to the next one
- Twelve calendar-month badges for the current year, cleared as each full
  month elapses
- Reached from the trophy in the dashboard app bar or a partner's profile

### Alarms

- Up to 5 alarms per partner
- Up to 50 wake messages per alarm with random non-recent selection
- Android uses real scheduled notifications that can fire with the app closed
- Desktop (Windows/Linux) uses in-app ring behavior while Tera is open
- Dismiss and Snooze 10m flows with wake history

### Messaging

- Two modes per conversation:
  - Manual mode: structured roleplay journal with You/Partner toggle
  - BYOK AI mode: partner replies via your configured provider/model
- Saved replies with optional trigger matching
- System messages for scene breaks and narration
- Unread tracking, pinning, and per-conversation settings
- Eight providers: Anthropic, DeepSeek, Gemini, GLM, Kimi, llama.cpp, OpenAI,
  OpenRouter — each with an optional custom endpoint, and a region picker for
  the providers that run separate mainland-China deployments

### Network

- Optional HTTP proxy for AI requests, with optional sign-in
- Local servers skipped by default, so a llama.cpp server keeps working
- Nothing else in Tera opens a socket, so one switch covers the whole app

### Worlds And Lore

- World hub with covers, notes, metadata, and linking
- Lore entries with scope (base/variant/all variants/freestanding)
- Paragraph and bullet composition modes
- Deleting a world never deletes linked partners/lore

### Lore Import

- Bring in Markdown, plain text, or PDF files — or paste Markdown directly
- Headings, lists, quotes, links, and emphasis are preserved and **rendered**,
  because imports become the same rich text the editor writes
- Split a long document at its headings, or one entry per PDF page
- Front matter fills in title, subtitle, tags, and timeline
- The PDF reader is written in-repo — no third-party dependency, works on
  every platform Tera ships to

### Gallery

- Per-partner image galleries with nested folders
- Tags, plus search across captions and tags in every folder at once
- Move and tag any existing picture: right-click, long-press, or the ⋮ in the
  fullscreen viewer — all three work on every platform
- Deleting a folder never deletes what is inside it
- Fullscreen viewing and a PNG storage pipeline

### Backup & Restore

- Export everything (partners, worlds, lore, alarms, messages, images) to a
  single `.trbz` file from Settings
- Restore on any device; imports are validated and migrate old backups up to
  the current schema
- No cloud, no account — the file is yours to keep

### Visual System

- Two pastel themes: Rose Quartz and Sapphire Mist
- Accessibility-conscious scaling and semantics

## Screenshots

Screenshots are planned for the first public beta release assets.

## Icon

Two flowers grown into each other on a crossing pair of stems — one in a cool
blue-to-purple, one in a warm yellow-to-red, against deep twilight plum. The
two blooms are woven rather than side by side: each one passes both over and
under the other, which is done purely with draw order and no clipping.

It is written as Android `VectorDrawable` paths, so it is sharp at every
launcher density with no PNGs involved, and it ships a `monochrome` layer for
Android 13+ themed icons. See
`android/app/src/main/res/drawable/ic_launcher_*.xml`.

## Moving characters between apps

Settings → **Characters → Transfer** writes a `.dexpack`, a small archive that
other character apps can read, and reads theirs.

This is not a backup. A `.trbz` is the whole of Tera and restoring one
replaces everything; a `.dexpack` carries characters, and importing one only
ever **adds** to your roster. Both formats stay, and they do different jobs.

Inside, a `.dexpack` is a zip of plain JSON — a manifest, an `entries.json`,
and an `images/` directory with at most one picture per character. Nothing in
it names the app that wrote it.

**Nothing an incoming file carries is thrown away.** Other apps track things
Tera has no column for — an element type, most often. Rather than drop them,
they are appended to the partner's description as a short labelled list:

```
- **Element:** fire
- **Pronouns:** she/her
```

The same is true of a field invented by a future version of the format: any
key this version doesn't recognise is captured and lands there too, rather
than being skipped on the way past. The apps on the other end are reductive
by design and drop what they cannot hold, so a round trip out and back is not
lossless — that is the intended behaviour of the pair.

Only a partner's **avatar** travels. A gallery is a body of work in its own
right and belongs here; the apps on the other end hold one picture per
character and have nowhere to put the rest. Conversations, alarms, and the
relationship stay too — a pack has no opinion about any of them, so it does
not get to clear them on an update either.

Partners are matched by name, case-insensitively, because a name is what a
person recognises and an id is local to whichever app assigned it. Anything
unrecognised lands quietly; anything that collides stops and asks — skip,
update, or file it alongside — and defaults to **Skip**, the only choice that
cannot lose something you already had.

### Opening a file directly

Tap a `.trbz` or a `.dexpack` in your file manager, or share one to Tera from
another app, and it opens holding that file. A backup goes to the usual
restore confirmation; a pack goes to the import review.

## Platform Support

| Platform | Status | Alarm behavior |
|---|---|---|
| Android | Beta build supported | Real scheduled notifications (closed/locked/reboot-safe) |
| Windows | Beta build supported | In-app ring while Tera is open |
| Linux | Beta build supported (WSL-assisted build flow) | In-app ring while Tera is open |
| iOS | Unplanned / unsure | Would need a volunteer with Apple hardware |

**About iOS:** I don't own an Apple device, so I can't build, test, or ship
an iOS version myself, and there is currently no timeline for one. The
Flutter codebase should be portable, though — if you have a Mac and an
iPhone and want to try compiling Tera for Apple platforms, I'd be happy to
work with you. [Open an issue](https://github.com/AurielSolaris/Tera/issues)
and let's talk.

## Installation

> ### Upgrading from 0.3.0 or earlier — please read
>
> **0.4.0 changes the application ID** from `app.tera.auriel` to
> `app.auriel.tera`, so that it matches its sibling apps.
>
> Android identifies an installed app by that string and nothing else, and
> there is no supported way to change it in place — no manifest entry, no
> upgrade path, no flag. So 0.4.0 installs **beside** your existing Tera
> rather than replacing it, with its own data directory and no access to the
> old one's.
>
> To carry your data across:
>
> 1. Open your **old** Tera → Settings → Backup & Restore → **Export**, and
>    save the `.trbz` somewhere you can find it.
> 2. Install 0.4.0.
> 3. Open it → Settings → Backup & Restore → **Import**, and pick that file.
> 4. Once you have checked everything is there, uninstall the old app.
>
> This is a one-time break. Tera is in beta, the identity is settled now, and
> future releases upgrade normally.

### Prerequisites

- Flutter SDK compatible with Dart 3.12+
- Platform toolchains for your target(s)

### Run from source

```sh
git clone https://github.com/AurielSolaris/Tera.git tera
cd tera
flutter pub get
flutter run
```

### Build targets

```sh
flutter build apk --release --split-per-abi
flutter build windows --release
flutter build linux --release
```

Android builds are split per ABI (armeabi-v7a, arm64-v8a, x86_64) for
smaller downloads — install the APK matching your device.

On Windows, [compile-all.bat](compile-all.bat) builds Android + Windows + Linux
(Linux via WSL distro configuration in that script). On Linux,
[compile-all.sh](compile-all.sh) builds Android + Linux natively (Windows can't
be cross-compiled from Linux).

### Tests

```sh
flutter test
flutter analyze
```

**208 tests across 13 files**, all passing, analyzer clean. Pure Dart — no
mocking framework, no golden files, no checked-in fixture binaries, and
nothing that touches the network, so the suite runs anywhere in a few seconds.

Coverage spans the data layer (SQLite stores and migrations against a real
in-memory database), the pure logic (alarm scheduling, journey badges, lore
scopes, Markdown conversion, PDF parsing, proxy routing), and widget tests
that boot the real app with in-memory stores and navigate it by tapping.

Two of them are worth calling out:

- **Backwards compatibility is asserted, not assumed.** The suite builds a
  previous-version database by hand, opens it through the current code, and
  checks both that every row survives and that new columns arrive with
  defaults matching the old behaviour — on a plain open and through a `.trbz`
  restore, which is the path a real upgrade takes.
- **The PDF tests build real PDFs byte by byte** rather than checking in
  samples — including a compressed content stream, a font's Unicode map, a
  deliberately incorrect length field, and a file with no cross-reference
  table — and assert each refusal on the message the user would see.

See [docs/testing.md](docs/testing.md) for the per-file breakdown.

### Installing the APK on Android (complete beginner guide)

Tera is not on the Play Store. You install it the old-fashioned way, by
downloading the APK file and opening it. If you have never done this
before, follow every step — nothing here requires any technical knowledge.

**Step 1 — Figure out which APK you need.**
There are three APK files per release, one per processor type:

| File | Who it's for |
|---|---|
| `app-arm64-v8a-release.apk` | Almost every phone made after ~2017. **Try this one first.** |
| `app-armeabi-v7a-release.apk` | Older or very cheap phones. Try this if the first one refuses to install. |
| `app-x86_64-release.apk` | Android emulators on a PC. You almost certainly don't want this on a real phone. |

**Step 2 — Download the APK on your phone.**
Open your phone's browser, go to the
[Releases page](https://github.com/AurielSolaris/Tera/releases), and tap
the APK file from Step 1. Your browser may warn you something like *"This type
of file can harm your device."* That is a generic warning shown for **every**
APK downloaded outside the Play Store, not a judgment about Tera — tap
**Download anyway** / **Keep**.

**Step 3 — Open the downloaded file.**
When the download finishes, tap the download notification. If you missed
it, open your **Files** (or **Downloads**) app, look in the *Downloads*
folder, and tap the APK.

**Step 4 — Allow your browser to install apps.**
The first time, Android will block the install and say something like:
*"For your security, your phone is not allowed to install unknown apps
from this source."*

1. Tap **Settings** on that popup.
2. Turn on **Allow from this source**.
3. Press the back button — you'll return to the install screen.

(On very old phones, Android 7 or below, this is instead one global switch:
**Settings → Security → Unknown sources → on**.)

**Step 5 — Install.**
Tap **Install** and wait. If **Google Play Protect** pops up saying the app
is from an unknown developer or "unrecognized", tap **More details** →
**Install anyway**. Again: this appears for any app that isn't distributed
through Google — it does not mean something is wrong with the file.

**Step 6 — First launch.**
Open Tera. For wake-up alarms to actually work, allow these when asked:

- **Notifications** (Android 13+ asks on first use)
- **Alarms & reminders** (so alarms fire at the exact minute, even with the
  app closed)

If you skipped them, both live in **Settings → Apps → Tera →
Notifications / Alarms & reminders**.

**Step 7 — Optional cleanup.**
You can go back to **Settings → Apps → your browser → Install unknown
apps** and switch the permission off again. It's only needed during
installation.

**If it says "App not installed":**

- Most likely you grabbed the wrong APK — go back to Step 1 and try the
  other architecture.
- If you had an older/different build of Tera installed before, uninstall
  it first and try again (Android refuses to replace an app whose signature
  doesn't match).
- Make sure you have a little free storage.

## Project Documentation

Documentation index: [docs/README.md](docs/README.md)

Current architecture/design/feature docs include:

- [docs/architecture/overview.md](docs/architecture/overview.md)
- [docs/architecture/database.md](docs/architecture/database.md)
- [docs/architecture/state-management.md](docs/architecture/state-management.md)
- [docs/features/dashboard.md](docs/features/dashboard.md)
- [docs/features/partners.md](docs/features/partners.md)
- [docs/features/journey.md](docs/features/journey.md)
- [docs/features/worlds.md](docs/features/worlds.md)
- [docs/features/lore.md](docs/features/lore.md)
- [docs/features/lore-import.md](docs/features/lore-import.md)
- [docs/features/gallery.md](docs/features/gallery.md)
- [docs/features/messaging.md](docs/features/messaging.md)
- [docs/features/proxy.md](docs/features/proxy.md)
- [docs/features/alarms.md](docs/features/alarms.md)
- [docs/features/backup.md](docs/features/backup.md)
- [docs/testing.md](docs/testing.md)
- [docs/design/design-system.md](docs/design/design-system.md)
- [docs/design/colors.md](docs/design/colors.md)
- [docs/design/ui-guidelines.md](docs/design/ui-guidelines.md)

## Roadmap

### Beta (current)

- partner registry and alt-self model
- journey tracker with month and milestone badges
- alarms and wake history
- manual + BYOK AI messaging across eight providers
- optional HTTP proxy for AI requests
- worlds and lore, with Markdown/PDF import
- galleries with nested folders, tags, and search
- backup/restore via `.trbz` archives
- local-first persistence on SQLite

### Toward v1.0

- entities feature completion
- expanded profile and world timeline tooling
- an actual app icon (see Icon Wanted above)

### Post-v1.0

See Licensing Roadmap and Repository Policy below.

## A Note on Development

Tera is built as a personal project by a solo developer — one who has been
coding since the age of 14 and is currently studying for a BTech. AI tools
may be used for assistance during development, but all final code,
architecture decisions, and project direction are reviewed and maintained
by the developer. In short: yes, AI is in the toolbox; no, it isn't the
one steering.

## FAQ

### Is my data private?

Yes. Tera is local-first with no account and no telemetry.

BYOK AI mode is optional and sends data only to the provider you configure.

### Where is my data stored?

In one local SQLite file named tera.db in the app support directory.

### Do I need an API key?

No. BYOK AI is optional. Manual messaging and core app features work offline.

### Which AI providers are supported?

Anthropic (Claude), DeepSeek, Gemini, GLM (Z.ai / Zhipu), Kimi (Moonshot),
Llama.cpp server, OpenAI, and OpenRouter.

Every one of them takes an optional custom endpoint, so mirrors and gateways
work too. GLM and Kimi each run a separate mainland-China deployment with its
own keys; both hosts are one tap away in the provider settings.

### Can Tera go through a proxy?

Yes — Settings → Network → Proxy. Address, port, and optional sign-in. It
applies to every provider, since AI messaging is the only thing in Tera that
opens a socket. Local servers are skipped by default so a llama.cpp server on
your own machine keeps working.

### How well is this tested?

208 tests across 13 files, all green, with no analyzer issues — see
[docs/testing.md](docs/testing.md). Notably, backwards compatibility is
asserted rather than assumed: the suite builds an old-version database by
hand, opens it through the current code, and checks both that every row
survives and that new columns arrive with defaults matching the old
behaviour — including through a `.trbz` restore.

### Will there be an iOS version?

Unsure, and nothing is planned. I don't own any Apple hardware, so I can't
build or test for iOS. If you have a Mac and want to volunteer to compile
and test Tera for Apple platforms,
[open an issue](https://github.com/AurielSolaris/Tera/issues) — I'll gladly
work with
you.

### Why might an alarm log appear only after interaction on Android?

Wake logs are committed when notification actions are handled. This is a
mobile lifecycle tradeoff documented in [docs/features/alarms.md](docs/features/alarms.md).

## License

Copyright © 2026 Auriel Solaris.

Tera is licensed under the **GNU Affero General Public License v3.0 only**
(`AGPL-3.0-only`). See [LICENSE](LICENSE).

**This is permanent.** Earlier versions of this README floated a move to a
Business Source License after v1.0. That is off the table: Tera stays AGPL,
for every release, indefinitely. An app that holds someone's private world has
no business being one relicensing announcement away from becoming closed
source, and anyone building on it deserves to know the ground will not shift
under them.

The AGPL is chosen over the GPL deliberately. Tera is offline by design, but
if a future fork ever serves it over a network, section 13 means the people
using that service can still get its source.

## Repository Policy

During beta and until v1.0:

- GitHub and Codeberg are synchronized.

After v1.0:

- Codeberg becomes the primary development repository.
- GitHub receives delayed releases approximately two minor versions behind.

## Contact

[Open an issue](https://github.com/AurielSolaris/Tera/issues), or mail
<debadityamalakar@gmail.com>.
