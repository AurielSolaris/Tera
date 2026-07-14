import 'dart:convert';

import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/world_store.dart';
import 'lore_providers.dart';
import 'models/lore.dart';
import 'models/partner.dart';
import 'models/world.dart';
import 'partner_providers.dart';

/// Overridden in `main()` with a SQLite-backed store (in-memory in tests).
final worldStoreProvider = Provider<WorldStore>(
  (ref) => throw UnimplementedError('worldStoreProvider must be overridden'),
);

final worldsProvider = NotifierProvider<WorldsNotifier, List<World>>(
  WorldsNotifier.new,
);

class WorldsNotifier extends Notifier<List<World>> {
  @override
  List<World> build() => _sorted(ref.read(worldStoreProvider).loadAll());

  @override
  bool updateShouldNotify(List<World> previous, List<World> next) => true;

  List<World> _sorted(List<World> worlds) {
    worlds.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return worlds;
  }

  void _reload() => state = _sorted(ref.read(worldStoreProvider).loadAll());

  int save(World world) {
    world.updatedAt = DateTime.now();
    final id = ref.read(worldStoreProvider).save(world);
    _reload();
    return id;
  }

  /// Saves the world and syncs both sides of the partner/lore links:
  /// selected records get `worldId` set to this world; records that were
  /// linked but are no longer selected become worldless.
  int saveWithLinks(
    World world, {
    required Set<int> partnerIds,
    required Set<int> loreIds,
  }) {
    final id = save(world);
    final wid = id.toString();

    final partnersNotifier = ref.read(partnersProvider.notifier);
    for (final partner in ref.read(partnersProvider)) {
      final isLinked = partner.worldId == wid;
      if (partnerIds.contains(partner.id) && !isLinked) {
        partner.worldId = wid;
        partnersNotifier.save(partner);
      } else if (!partnerIds.contains(partner.id) && isLinked) {
        partner.worldId = null;
        partnersNotifier.save(partner);
      }
    }

    final loresNotifier = ref.read(loresProvider.notifier);
    for (final lore in ref.read(loresProvider)) {
      final isLinked = lore.worldId == wid;
      if (loreIds.contains(lore.id) && !isLinked) {
        lore.worldId = wid;
        loresNotifier.save(lore);
      } else if (!loreIds.contains(lore.id) && isLinked) {
        lore.worldId = null;
        loresNotifier.save(lore);
      }
    }

    world
      ..linkedPartnerIds = [for (final p in partnerIds) p.toString()]
      ..linkedLoreIds = [for (final l in loreIds) l.toString()];
    save(world);
    return id;
  }

  void unlinkPartner(World world, Partner partner) {
    partner.worldId = null;
    ref.read(partnersProvider.notifier).save(partner);
    world.linkedPartnerIds = [...world.linkedPartnerIds]
      ..remove(partner.id.toString());
    save(world);
  }

  void unlinkLore(World world, Lore lore) {
    lore.worldId = null;
    ref.read(loresProvider.notifier).save(lore);
    world.linkedLoreIds = [...world.linkedLoreIds]..remove(lore.id.toString());
    save(world);
  }

  /// Deleting a world never deletes what lives in it — linked partners and
  /// lore become freestanding.
  void delete(World world) {
    final wid = world.id.toString();
    final partnersNotifier = ref.read(partnersProvider.notifier);
    for (final partner in ref.read(partnersProvider)) {
      if (partner.worldId == wid) {
        partner.worldId = null;
        partnersNotifier.save(partner);
      }
    }
    final loresNotifier = ref.read(loresProvider.notifier);
    for (final lore in ref.read(loresProvider)) {
      if (lore.worldId == wid) {
        lore.worldId = null;
        loresNotifier.save(lore);
      }
    }
    ref.read(worldStoreProvider).delete(world.id);
    _reload();
  }

  void togglePinned(World world) {
    world.isPinned = !world.isPinned;
    save(world);
  }

  /// Duplicates identity/content but not links — a partner inhabits one
  /// world at a time.
  World duplicate(World source) {
    final copy = World()
      ..userUuid = source.userUuid
      ..name = '${source.name} (Copy)'
      ..subtitle = source.subtitle
      ..shorthand = source.shorthand
      ..worldType = source.worldType
      ..creator = source.creator
      ..age = source.age
      ..description = source.description
      ..coverImage = source.coverImage
      ..notes = source.notes
      ..tags = List.of(source.tags)
      ..isPinned = false
      ..createdAt = DateTime.now();
    save(copy);
    return copy;
  }
}

/// Membership is derived from the records themselves, not the snapshots.
List<Partner> partnersInWorld(List<Partner> partners, World world) =>
    partners.where((p) => p.worldId == world.id.toString()).toList();

List<Lore> loresInWorld(List<Lore> lores, World world) =>
    lores.where((l) => l.worldId == world.id.toString()).toList();

/// Resolves a stored world reference to a display name. Legacy lore rows
/// hold free-text world names; those are returned as-is.
String? worldLabelFor(String? worldId, List<World> worlds) {
  if (worldId == null) return null;
  final id = int.tryParse(worldId);
  if (id != null) {
    for (final world in worlds) {
      if (world.id == id) return world.name;
    }
  }
  return worldId;
}

String quillPlainText(String content) {
  if (content.isEmpty) return '';
  try {
    final decoded = jsonDecode(content);
    if (decoded is List) {
      return quill.Document.fromJson(decoded).toPlainText().trim();
    }
  } catch (_) {}
  return content;
}

List<World> searchWorlds(List<World> worlds, String query) {
  final terms = query
      .trim()
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((term) => term.isNotEmpty)
      .toList();
  if (terms.isEmpty) return worlds;
  return worlds.where((world) {
    final haystack = [
      world.name,
      world.subtitle,
      world.shorthand,
      world.worldType,
      world.creator,
      world.age,
      quillPlainText(world.description),
      quillPlainText(world.notes),
      for (final tag in world.tags) '#$tag',
    ].whereType<String>().join(' ').toLowerCase();
    return terms.every(haystack.contains);
  }).toList();
}
