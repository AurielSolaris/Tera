# State Management

Riverpod (`flutter_riverpod` 3.x), no codegen, no `StateNotifier` legacy —
plain `Notifier` classes.

## The three-piece pattern

Each domain repeats the same shape:

1. **Store provider** — throws unless overridden:

   ```dart
   final partnerStoreProvider = Provider<PartnerStore>(
     (ref) => throw UnimplementedError('must be overridden'),
   );
   ```

   `main()` overrides it with the SQLite store; tests with the in-memory one.

2. **Domain notifier** — loads in `build()`, mutates through the store, then
   reloads:

   ```dart
   class PartnersNotifier extends Notifier<List<Partner>> {
     @override
     List<Partner> build() => _sorted(ref.read(partnerStoreProvider).loadAll());
     int save(Partner p) { ... store.save(p); _reload(); }
   }
   ```

   Because model objects are mutated in place, notifiers override
   `updateShouldNotify` to always return `true` — identity checks would
   swallow updates.

3. **Derived providers** — pure computations over watched state
   (`activePartnerProvider`, `totalUnreadProvider`, `basePartnersProvider`,
   sort/filter helpers as top-level pure functions so they're unit-testable).

## Session-only state

Ephemeral UI state (the manually tapped active partner, the dismissed
notification banner) lives in tiny notifiers that reset on restart — never
in the database.

## Rules of thumb

- Pages `watch`; callbacks `read`.
- Business logic that can be a pure function *is* a pure function
  (`searchPartners`, `nextOccurrence`, `matchAutoReply`,
  `daysUntilAnniversary`) — tested without widgets.
- Cross-domain writes go notifier → notifier (e.g. deleting a custom
  relationship type reassigns partners through `PartnersNotifier`), never
  store → store.
- Word counters and other per-keystroke UI use `ValueNotifier` locally so
  typing never rebuilds a whole form.
