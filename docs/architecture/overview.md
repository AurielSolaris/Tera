# Architecture Overview

Tera is a Flutter app built offline-first: everything lives in one local
SQLite database, and the only code that ever touches the network is the
optional BYOK AI layer in Messages.

## Layers

```
lib/
├── main.dart                  # opens the DB, wires stores into Riverpod
└── src/
    ├── models/                # plain Dart classes, no codegen
    ├── data/                  # store interfaces + SQLite / in-memory impls
    │   └── tera_database.dart # owns the handle, schema, migrations, seeds
    ├── services/              # ai_service, notification_service,
    │                          # alarm_ring_controller, backup_service,
    │                          # image pipelines
    ├── *_providers.dart       # Riverpod notifiers per domain
    ├── router.dart            # go_router: guard + routes + 5-tab shell
    ├── theme/tera_theme.dart  # TeraColors ThemeExtension + ThemeData
    ├── widgets/               # shared components (cards, badges, toasts)
    └── pages/                 # one folder per feature area
```

The dependency direction is strictly downward: pages → providers → stores →
database. Models know nothing about storage; stores know nothing about
widgets.

## The store pattern

Every domain (profile, partners, relationship types, gallery, lore, worlds,
alarms, conversations, messages, auto-replies, AI credentials) exposes an
abstract store:

```dart
abstract class PartnerStore {
  List<Partner> loadAll();
  int save(Partner partner);
  void deleteAll(List<int> ids);
}
```

`main()` overrides each provider with the SQLite implementation; widget
tests override with in-memory fakes. No test ever needs native SQLite
binaries.

Stores hold their `TeraDatabase` and read through its `db` getter rather than
a cached handle, so a backup import can swap the underlying connection out
from under every store at once. See
[../features/backup.md](../features/backup.md).

## Navigation

`go_router` with a redirect guard (no completed profile → onboarding) and a
`StatefulShellRoute` for the five tabs: **Dashboard, Partners, Worlds, Lore,
Messages**. Detail/edit/settings screens are pushed on top of the shell.

## Platform split

One codebase, three shipping targets (Android, Windows, Linux). The only
platform-aware subsystem is the alarm **trigger layer** — see
[features/alarms.md](../features/alarms.md). Everything else (selection,
scheduling math, logging, UI) is platform-neutral Dart.

## Network surface

Exactly one file performs network I/O: `src/services/ai_service.dart`, and
only when the user has configured a BYOK provider. Tera has no servers; API
keys go directly from the device to the provider the user chose.
