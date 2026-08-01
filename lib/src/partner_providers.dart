import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/gallery_store.dart';
import 'data/partner_store.dart';
import 'data/relationship_type_store.dart';
import 'models/partner.dart';
import 'models/relationship_type.dart';

/// Overridden in `main()` with a SQLite-backed store (in-memory in tests).
final partnerStoreProvider = Provider<PartnerStore>(
  (ref) => throw UnimplementedError('partnerStoreProvider must be overridden'),
);

/// Overridden in `main()` with a SQLite-backed store (in-memory in tests).
final galleryStoreProvider = Provider<GalleryStore>(
  (ref) => throw UnimplementedError('galleryStoreProvider must be overridden'),
);

final galleryFolderStoreProvider = Provider<GalleryFolderStore>(
  (ref) =>
      throw UnimplementedError('galleryFolderStoreProvider must be overridden'),
);

final partnersProvider = NotifierProvider<PartnersNotifier, List<Partner>>(
  PartnersNotifier.new,
);

class PartnersNotifier extends Notifier<List<Partner>> {
  @override
  List<Partner> build() => _sorted(ref.read(partnerStoreProvider).loadAll());

  // Isar objects are mutated in place; identity checks would swallow updates.
  @override
  bool updateShouldNotify(List<Partner> previous, List<Partner> next) => true;

  /// Spec sort: sortOrder, then isFavorite desc, then name asc.
  List<Partner> _sorted(List<Partner> partners) {
    partners.sort((a, b) {
      final bySort = a.sortOrder.compareTo(b.sortOrder);
      if (bySort != 0) return bySort;
      if (a.isFavorite != b.isFavorite) return a.isFavorite ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return partners;
  }

  void _reload() => state = _sorted(ref.read(partnerStoreProvider).loadAll());

  int save(Partner partner) {
    partner.updatedAt = DateTime.now();
    final id = ref.read(partnerStoreProvider).save(partner);
    _reload();
    return id;
  }

  void toggleFavorite(Partner partner) {
    partner.isFavorite = !partner.isFavorite;
    save(partner);
  }

  List<Partner> altsOf(int baseId) =>
      state.where((p) => p.basePartnerId == baseId.toString()).toList();

  /// Deletes [partner]. Deleting a base partner cascades to all of its alts;
  /// deleting an alt touches nothing else. Returns the removed record count.
  int delete(Partner partner) {
    final ids = [
      partner.id,
      if (partner.isBasePartner) ...altsOf(partner.id).map((a) => a.id),
    ];
    ref.read(partnerStoreProvider).deleteAll(ids);
    _reload();
    return ids.length;
  }
}

/// Base partners only (roots of alt trees, or standalone partners).
final basePartnersProvider = Provider<List<Partner>>((ref) {
  return ref.watch(partnersProvider).where((p) => !p.isAlt).toList();
});

// ── Relationship-type registry ──

/// Overridden in `main()` with a SQLite-backed store (in-memory in tests).
final relationshipTypeStoreProvider = Provider<RelationshipTypeStore>(
  (ref) => throw UnimplementedError(
    'relationshipTypeStoreProvider must be overridden',
  ),
);

final relationshipTypesProvider =
    NotifierProvider<RelationshipTypesNotifier, List<RelationshipType>>(
      RelationshipTypesNotifier.new,
    );

class RelationshipTypesNotifier extends Notifier<List<RelationshipType>> {
  @override
  List<RelationshipType> build() =>
      ref.read(relationshipTypeStoreProvider).loadAll();

  @override
  bool updateShouldNotify(
    List<RelationshipType> previous,
    List<RelationshipType> next,
  ) => true;

  void _reload() =>
      state = ref.read(relationshipTypeStoreProvider).loadAll();

  int save(RelationshipType type) {
    final id = ref.read(relationshipTypeStoreProvider).save(type);
    _reload();
    return id;
  }

  /// Custom types only. Partners still pointing at the deleted type are
  /// reassigned to the Monogamy built-in so nothing dangles.
  void delete(RelationshipType type) {
    if (type.isBuiltin) return;
    final partners = ref.read(partnersProvider);
    for (final p in partners.where(
      (p) => p.relationshipTypeId == type.id,
    )) {
      p.relationshipTypeId = RelationshipType.monogamyId;
      ref.read(partnersProvider.notifier).save(p);
    }
    ref.read(relationshipTypeStoreProvider).delete(type.id);
    _reload();
  }
}

/// The partner's type, falling back to the Monogamy built-in when a custom
/// type was deleted out from under it.
RelationshipType relationshipTypeOf(
  List<RelationshipType> types,
  Partner partner,
) {
  return types.where((t) => t.id == partner.relationshipTypeId).firstOrNull ??
      types.firstWhere((t) => t.id == RelationshipType.monogamyId);
}

String _searchable(Partner p) => [
  p.name,
  p.displayName,
  p.variantName,
  p.worldName,
  p.race,
  p.gender,
  p.pronouns,
  p.age,
  for (final t in p.tags) '#$t',
].whereType<String>().join(' ').toLowerCase();

/// Search partners: fuzzy by default; wrap the query in slashes
/// (`/judg.*ment/`) for case-insensitive regex.
List<Partner> searchPartners(List<Partner> partners, String query) {
  final q = query.trim();
  if (q.isEmpty) return partners;

  if (q.length > 2 && q.startsWith('/') && q.endsWith('/')) {
    try {
      final re = RegExp(q.substring(1, q.length - 1), caseSensitive: false);
      return partners.where((p) => re.hasMatch(_searchable(p))).toList();
    } on FormatException {
      return const [];
    }
  }

  final tokens = q
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty);
  final scored = <(Partner, int)>[];
  for (final p in partners) {
    final text = _searchable(p);
    var total = 0;
    var allMatch = true;
    for (final token in tokens) {
      final s = _fuzzyScore(text, token);
      if (s == 0) {
        allMatch = false;
        break;
      }
      total += s;
    }
    if (allMatch) scored.add((p, total));
  }
  scored.sort((a, b) => b.$2.compareTo(a.$2));
  return [for (final entry in scored) entry.$1];
}

/// 0 = no match. Exact substring scores highest, then in-order subsequence
/// ("zbau" finds "Zombie AU") with a penalty per gap.
int _fuzzyScore(String text, String token) {
  if (text.contains(token)) return 100 + token.length;
  var ti = 0;
  var gaps = 0;
  var last = -2;
  for (var i = 0; i < text.length && ti < token.length; i++) {
    if (text[i] == token[ti]) {
      if (last >= 0 && i != last + 1) gaps++;
      last = i;
      ti++;
    }
  }
  if (ti < token.length) return 0;
  return max(50 - gaps * 5, 1);
}

/// All distinct tags across partners, for tag suggestions. The partner form
/// merges these with the selected [RelationshipType.suggestedTags].
final tagSuggestionsProvider = Provider<List<String>>((ref) {
  final partners = ref.watch(partnersProvider);
  final tags = <String>{for (final p in partners) ...p.tags};
  return tags.toList();
});
