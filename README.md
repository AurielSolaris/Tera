# Tera

Tera is a private, offline-first space for keeping profiles of fictional partners, found family, idols, and alternate selves, and for writing the lore that connects them. Tera (तेरा) means “yours” in Hindi and is also the number 13.

Tera is built with Kotlin and Compose. Android is the primary target, and Compose Desktop runs the same core screens for development and desktop use. The Android build version is **0.5.1**. The original Flutter app is preserved on the [flutter-legacy branch](https://github.com/AurielSolaris/Tera/tree/flutter-legacy).

## Android screenshots

<p>
  <img src="screenshots/framed/01-home.webp" width="220" alt="Tera Home with Uriel starred">
  <img src="screenshots/framed/rose-quartz-light.webp" width="220" alt="Partners grid with Saber and Uriel">
  <img src="screenshots/framed/05-world.webp" width="220" alt="The Dawn Archive world profile">
</p>

See [Saber’s profile](screenshots/framed/03-character-profile.webp), the [Lore library](screenshots/framed/04-lore.webp), a [lore entry](screenshots/framed/06-lore-entry.webp), [Deb’s profile](screenshots/framed/07-profile.webp), and [Alarms](screenshots/framed/08-alarms.webp).

### Chat on Android

<p>
  <img src="screenshots/framed/chat-inbox.webp" width="220" alt="Chat inbox with two partner conversations">
  <img src="screenshots/framed/chat-conversation.webp" width="220" alt="Conversation with an AI reply rendered in Markdown">
  <img src="screenshots/framed/chat-conversation-settings.webp" width="220" alt="Conversation settings with title and provider controls">
</p>

See the [model and prompt template controls](screenshots/framed/chat-model-and-template.webp) and [partner personality and response limits](screenshots/framed/chat-personality-and-limits.webp). The [unframed chat captures](screenshots/chat/) are also available.

### Themes and appearance

<p>
  <img src="screenshots/framed/rose-quartz-dark.webp" width="220" alt="Rose Quartz in dark mode">
  <img src="screenshots/framed/sapphire-mist-light.webp" width="220" alt="Sapphire Mist in light mode">
  <img src="screenshots/framed/sapphire-mist-dark.webp" width="220" alt="Sapphire Mist in dark mode">
</p>

The Partners grid above shows Rose Quartz in light mode. [Appearance settings](screenshots/framed/09-appearance-settings.webp) let you change the palette, mode, and material. See [Sapphire Mist in dark mode with Glassmorphism](screenshots/framed/sapphire-mist-dark-glassmorphism.webp).

The [original Android captures](screenshots/) are available as PNGs. The previews use [Google’s Pixel 7 device artwork from Android Studio](https://android.googlesource.com/platform/tools/adt/idea/%2B/refs/heads/mirror-goog-studio-main/artwork/resources/device-art-resources/).

## What you can do today

- **Home.** See a greeting and the one partner you choose to star. Starring another partner moves the Home spot to them.
- **Alarms.** Open Manage alarms beneath the pinned character to set one-time or repeating alarms and optionally assign several characters. Home lists alarms due in less than 30 minutes. Android supports exact alarms with the required system permissions, three bundled tones, and adjustable MP3 clips up to 10 seconds. Desktop alarms ring while Tera is open.
- **Partners.** Browse a two-column card grid with full-width photos, relationship labels, and About previews of up to 50 words. Open a partner to view or edit their profile. Swipe left or right to browse partners in the current results, wrapping at either end. Open the trophy button to see time together, progress toward the next anniversary, and counts for linked chats, lore, worlds, and alarms. Choose from six built-in relationship types and add a custom display label, anniversary, and optional identity details. Deleting a partner requires confirmation. Search the grid with fuzzy matching or regular expressions. Link alternate selves from the Soul Sisters, Soul Brothers, or Soul Siblings panel and search your linked profiles there.
- **Chat.** Start a conversation with a partner, search and pin threads, write both speakers in Manual mode, or generate replies with a model and API key you supply. Manual mode includes scene notes and per-partner saved replies.
- **Lore and worlds.** Create and manage worlds from Lore, link characters, and write lore that belongs to a world or stands on its own. Entries support paragraphs, bullets, and Markdown. Import Markdown, plain text, text-based PDF, and DOCX files.
- **Profile.** View your personal details or edit them together. Add, replace, or remove your profile photo. Settings are available from the icon in the Profile header.
- **Appearance.** Choose Rose Quartz or Sapphire Mist, Light or Dark mode, and Solid or Glassmorphism. Profile photos supply accent colors for portrait headers, rings, and detail panels. Tera adjusts those colors against the rendered backgrounds for readable text and controls. Headings use EB Garamond, and body text and controls use Open Sans. Both fonts are bundled for offline use.
- **Import.** Bring over a profile and partner records from a Flutter Tera backup or standalone SQLite snapshot.

Legacy lore import from Flutter backups, the Journey tracker, gallery labels, legacy message import, and full backup export are planned parts of the port.

## Import from Flutter Tera

Export a **`.trbz`** backup from the Flutter app’s Backup & Restore screen. Use **Import Tera backup** during onboarding, or go to **Profile → Settings → Backup & restore** in the rewrite. Android can also open a supported file from a file manager. Tera validates the source and previews the profile name and partner count before confirmation.

A standalone SQLite snapshot also works. Use a self-contained snapshot so the file contains every committed change. If you have a live database with a write-ahead log, export a `.trbz` or create a consistent SQLite snapshot first.

- On a fresh install, the import creates the local profile and adds its partners.
- With an existing local profile, the import keeps it and adds the partners to that library.
- Partner photos, identity details, relationships, anniversaries, and readable descriptions are imported. Flutter rich-text descriptions become plain text.
- Repeating the same import skips partners already imported into that profile.
- The original file keeps its full contents. Worlds, lore, alarms, messages, gallery images, and variant links remain there for future import support.

During beta, the Android rewrite uses application ID `app.auriel.tera.compose` so it can be installed alongside the existing Flutter app. The two apps use separate local databases. The stable rewrite will use `app.auriel.tera`.

## Chat and AI providers

Open **Chat → New chat** or choose **Chats with** on a partner profile. Search, pin, and tag conversations from the chat inbox and conversation settings.

### Manual chat and streaming replies

Manual mode lets you write as yourself or your partner, add scene notes, and use per-partner saved replies. Saved replies can be sent on demand or triggered by a phrase. Messages render Markdown, including links, lists, quotes, and code blocks.

For AI replies, open **Chat → AI providers** to save and test a key. Tera has fixed routes for OpenAI, Claude, DeepSeek, Kimi, Qwen, Mistral, and SiliconFlow. Qwen uses US (Virginia) Model Studio credentials. Set a **Default model ID** on each provider by fetching its catalog or entering an exact model ID. Conversations use that provider default automatically. To use a different model for one conversation, enter a model override in its settings. AI replies stream as text arrives. Tap **Stop** to keep the text received so far.

### Prompt templates and titles

Choose **In-character conversation**, **Collaborative scene**, or **Everyday check-in** in conversation settings. Each template fills the editable system prompt. When Tera sends the prompt, it substitutes `{{user}}` or `{{username}}` with your profile name and `{{bot}}` or `{{partnername}}` with the partner’s display name.

Set a title manually or select **Suggest title**. Under **Chat → AI providers → Chat title model**, choose the provider and model used for suggestions. The initial selection is Qwen with `qwen-flash`. Tera sends up to the first six messages to the selected provider. Review or edit the suggestion before saving.

### Custom providers

A custom provider accepts a **Name**, **API mode**, **API key**, **API host**, and **API path**. Choose the OpenAI **Responses** or **Chat Completions** format. Enter an HTTPS origin such as `https://api.example.com` and a separate inference path such as `/v1/responses` or `/v1/chat/completions`. Model discovery uses the corresponding `/models` route. You can enter a model ID manually if the server offers no model catalog.

## Partner gallery

Open a partner profile and tap **Gallery** beside **See Soul Sisters** to add images or view that partner’s collection. Tera stores new imports as lossless PNGs and caches higher-resolution gallery previews from the stored originals. You can open, rename, or delete individual images.

New images use `{{partnername}}-{{int_index}}` by default, such as `Uriel-1`. **Naming** changes the gallery default for existing and future images that use it. Use **Rename** to enter a manual name, customize one image’s template, or return to the gallery default.

| Placeholder | Value |
| --- | --- |
| `{{partnername}}` | The partner’s display name |
| `{{int_index}}` | A stable, one-based import index |
| `{{alpha_index}}` | The same index as A–Z, then AA–ZZ, then AAA and onward |

Deleting an image leaves the other indices in place. This release supports image names. Gallery labels are planned for a future release.

## Worlds and document import

Open **Lore → Create world** to name a world and optionally add a description, notes, profile photo, and background. Open the world to link characters, write lore, import a document, or add existing lore without a world. The lore editor and document importer let you select a world, a character, both, or neither. Deleting a world releases its character and lore links while keeping the records themselves.

The **Import document** action accepts Markdown, text, PDF, and DOCX files up to 20 MB. Review the imported title and choose a world before saving. Markdown can split at headings, and text-based PDFs can split into individual pages. PDF and DOCX import extract text. Markdown keeps the source formatting for rendering and editing.

## Build and run

Use **JDK 21** and the included Gradle wrapper. On Windows, run `gradlew.bat` in place of `./gradlew`. The first build downloads dependencies from the repositories declared in [settings.gradle.kts](settings.gradle.kts).

### Android

Install Android SDK Platform 36, Build Tools, Platform Tools, NDK 28.2.13676358, and CMake 3.22.1 through the Android SDK Manager. Set `ANDROID_HOME` to your SDK directory or set `sdk.dir` in the repository’s untracked `local.properties`. Tera runs on Android 12 or newer (API 31).

```sh
./gradlew :androidApp:assembleDebug
```

The debug APK is written to `androidApp/build/outputs/apk/debug/androidApp-debug.apk`. To install it on a connected device or emulator with ADB enabled:

```sh
./gradlew :androidApp:installDebug
```

### Image imports

Android imports use the [NDK image decoder and PNG encoder](https://developer.android.com/ndk/guides/image-decoder) through `PngImages.convert`. The converter accepts Android-supported raster formats such as JPEG, PNG, WebP, GIF, BMP, ICO, and HEIF. It produces a static, 8-bit sRGB PNG with transparency and keeps source dimensions by default. Animated images contribute their first frame. Inputs are capped at 32 MiB and 120 megapixels, and PNG output is capped at 24 megapixels. Profile and world images keep their 384-pixel size limit. New partner portraits can store up to 960 pixels on the long edge for sharper previews on Home. Previously stored images remain readable.

### Android release signing

With an existing keystore, create a private Java properties file outside the repository. Use these keys and fill in your own values:

```properties
storeFile=tera-release.jks
storePassword=YOUR_STORE_PASSWORD
keyAlias=YOUR_KEY_ALIAS
keyPassword=YOUR_KEY_PASSWORD
```

A relative `storeFile` path is resolved from that properties file’s directory. Point Gradle to the file with the build argument below, or set `tera.signingProperties=/absolute/path/to/key.properties` in your untracked `local.properties`.

```sh
./gradlew :androidApp:assembleRelease \
  -PteraSigningProperties=/absolute/path/to/key.properties
```

Release builds use R8 and resource shrinking. The signed output is `androidApp/build/outputs/apk/release/androidApp-release.apk` when signing is configured. Keep the signing key and passwords private. To update an installed build, use the same application ID and signing key.

### Desktop

```sh
./gradlew :desktop:run
./gradlew :desktop:build
```

The root Gradle build includes both targets. Keep the Android SDK configured when working from the root, including desktop development.

## Project layout

| Path | What it contains |
| --- | --- |
| [androidApp](androidApp/) | The Android activity, SQLite integration, system photo and file pickers, file associations, and Android packaging |
| [Shared Kotlin and Compose](androidApp/src/main/kotlin/tera/shared/) | Onboarding, home, profile, partners, chat, lore, import logic, and appearance |
| [desktop](desktop/) | The desktop entry point, JDBC SQLite integration, and desktop file pickers |
| [assets/launcher](assets/launcher/) | The launcher SVG master and PNG exports from 32 to 1024 px |
| [ICONS.md](ICONS.md) | Navigation icon geometry and launcher artwork conventions |

To work against the original implementation, you can clone it into the ignored `.ref` directory:

```sh
gh repo clone AurielSolaris/Tera .ref -- --branch flutter-legacy
```

The [Flutter documentation index](https://github.com/AurielSolaris/Tera/blob/flutter-legacy/docs/README.md) links to the implemented feature guides, design system, and database notes. The legacy branch remains a reference for behavior and data compatibility.

## Local data and privacy

The Kotlin app stores profiles, photo copies, partners, and lore in SQLite. Android uses an app-private `tera.sqlite` database and stores appearance settings in app-private preferences. Desktop stores its SQLite database at `~/.tera-compose/tera.sqlite` and uses Java preferences for appearance. File selection and import are handled locally. Manual chat requires no network access. AI requests go directly to the selected provider. Model discovery sends the API key, and generating a reply also sends the conversation transcript and character prompt. Android stores keys separately using Android Keystore. Desktop stores keys in owner-restricted local files.

## License and attribution

Copyright © 2026 Auriel Solaris.

The Kotlin and Compose rewrite is licensed under **BSD-3-Clause**. You may use, modify, and redistribute it, including in commercial projects. Preserve the copyright notice, conditions, and disclaimer in source redistributions and reproduce them in the materials that accompany binary redistributions. Permission is required to use the copyright holder’s or contributors’ names to endorse derived products. See [LICENSE](LICENSE).

Previously published Flutter releases retain the license terms shipped with them. Third-party components retain their own licenses, including the SIL Open Font License notices for [EB Garamond](androidApp/src/main/resources/font-licenses/eb_garamond.txt) and [Open Sans](androidApp/src/main/resources/font-licenses/open_sans.txt).

Document readers are provided by [CommonMark Java](https://github.com/commonmark/commonmark-java), [Apache PDFBox](https://pdfbox.apache.org/), and [PdfBox-Android](https://github.com/TomRoush/PdfBox-Android).
