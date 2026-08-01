import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;

import 'data/lore_store.dart';
import 'models/lore.dart';
import 'models/partner.dart';

final loreStoreProvider = Provider<LoreStore>(
  (ref) => throw UnimplementedError('loreStoreProvider must be overridden'),
);

final loresProvider = NotifierProvider<LoresNotifier, List<Lore>>(
  LoresNotifier.new,
);

class LoresNotifier extends Notifier<List<Lore>> {
  @override
  List<Lore> build() => _sorted(ref.read(loreStoreProvider).loadAll());

  @override
  bool updateShouldNotify(List<Lore> previous, List<Lore> next) => true;

  List<Lore> _sorted(List<Lore> lores) {
    lores.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return lores;
  }

  void _reload() => state = _sorted(ref.read(loreStoreProvider).loadAll());

  int save(Lore lore) {
    lore.updatedAt = DateTime.now();
    final id = ref.read(loreStoreProvider).save(lore);
    _reload();
    return id;
  }

  void delete(Lore lore) {
    ref.read(loreStoreProvider).delete(lore.id);
    _reload();
  }

  void togglePinned(Lore lore) {
    lore.isPinned = !lore.isPinned;
    save(lore);
  }

  Lore duplicate(Lore source) {
    final copy = Lore()
      ..userUuid = source.userUuid
      ..title = '${source.title} (Copy)'
      ..subtitle = source.subtitle
      ..content = source.content
      ..format = source.format
      ..entityId = source.entityId
      ..partnerId = source.partnerId
      ..variantPartnerId = source.variantPartnerId
      ..scope = source.scope
      ..worldId = source.worldId
      ..timelineDate = source.timelineDate
      ..chronologicalOrder = source.chronologicalOrder
      ..tags = List.of(source.tags)
      ..isPinned = false
      ..sourceFile = source.sourceFile
      ..createdAt = DateTime.now();
    save(copy);
    return copy;
  }
}

List<Lore> loresForPartner(List<Lore> lores, Partner partner) {
  final baseId = partner.isAlt ? partner.basePartnerId : partner.id.toString();
  return lores.where((lore) {
    if (lore.variantPartnerId == partner.id.toString()) return true;
    if (!partner.isAlt && lore.partnerId == partner.id.toString()) {
      return lore.scope == LoreScope.baseOnly ||
          lore.scope == LoreScope.allVariants;
    }
    return lore.partnerId == baseId && lore.scope == LoreScope.allVariants;
  }).toList()..sort((a, b) {
    if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
    return b.updatedAt.compareTo(a.updatedAt);
  });
}

List<Lore> searchLores(List<Lore> lores, String query) {
  final terms = query
      .trim()
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((term) => term.isNotEmpty)
      .toList();
  if (terms.isEmpty) return lores;
  return lores.where((lore) {
    final haystack = [
      lore.title,
      lore.subtitle,
      lorePlainText(lore),
      lore.timelineDate,
      lore.worldId,
      for (final tag in lore.tags) '#$tag',
    ].whereType<String>().join(' ').toLowerCase();
    return terms.every(haystack.contains);
  }).toList();
}

/// Each bullet in a bullet-points lore holds up to this many words.
const maxBulletWords = 100;

/// Bullet-points lores store their content as `{"bullets": [...]}` — a JSON
/// map, distinguishable from paragraph lores' Quill Delta (a JSON list).
String encodeBullets(List<String> bullets) => jsonEncode({'bullets': bullets});

/// The bullets of a lore, in the succession the user added them.
List<String> loreBullets(Lore lore) {
  if (lore.content.isEmpty) return const [];
  try {
    final decoded = jsonDecode(lore.content);
    if (decoded is Map && decoded['bullets'] is List) {
      return (decoded['bullets'] as List).cast<String>();
    }
  } catch (_) {}
  // Legacy bullet lores stored as rich text: one bullet per non-empty line.
  return lorePlainText(lore)
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();
}

String lorePlainText(Lore lore) {
  if (lore.content.isEmpty) return '';
  try {
    final decoded = jsonDecode(lore.content);
    if (decoded is Map && decoded['bullets'] is List) {
      return (decoded['bullets'] as List).cast<String>().join('\n');
    }
    if (decoded is List) {
      return quill.Document.fromJson(decoded).toPlainText().trim();
    }
  } catch (_) {}
  return lore.content;
}

int loreWordCount(Lore lore) {
  return lorePlainText(
    lore,
  ).split(RegExp(r'\s+')).where((word) => word.isNotEmpty).length;
}
