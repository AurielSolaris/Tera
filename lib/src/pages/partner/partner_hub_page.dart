import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/partner.dart';
import '../../partner_providers.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/partner_widgets.dart';
import '../../world_providers.dart';

enum _HubSort { custom, name, anniversary }

/// Partner Hub — `/dashboard/partners`. The room where they live.
///
/// One constellation grid for everyone (Beta Finalizing § 1): no global mode
/// gates the layout anymore — each partner carries their own relationship
/// type, surfaced as filter chips here.
class PartnerHubPage extends ConsumerStatefulWidget {
  const PartnerHubPage({super.key});

  @override
  ConsumerState<PartnerHubPage> createState() => _PartnerHubPageState();
}

class _PartnerHubPageState extends ConsumerState<PartnerHubPage> {
  final _searchController = TextEditingController();
  String _query = '';

  /// null = all relationship types.
  int? _filterTypeId;
  _HubSort _sort = _HubSort.custom;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _addPartner({int? baseId}) {
    context.push(
      baseId == null ? '/partner/new' : '/partner/new?baseId=$baseId',
    );
  }

  void _confirmDelete(Partner partner) {
    final notifier = ref.read(partnersProvider.notifier);
    final altCount = partner.isBasePartner
        ? notifier.altsOf(partner.id).length
        : 0;
    final message = altCount > 0
        ? 'Deleting ${partner.name} will also remove $altCount alt selves. '
              'This cannot be undone.'
        : partner.isAlt && partner.variantName != null
        ? 'Delete ${partner.name} (${partner.variantName})? '
              'This cannot be undone.'
        : 'Delete ${partner.name}? This cannot be undone.';

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              notifier.delete(partner);
              showTeraToast(context, '${partner.name} removed.', success: true);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _showContextMenu(Partner partner) {
    HapticFeedback.mediumImpact();
    final colors = Theme.of(context).extension<TeraColors>()!;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => _GlassSheet(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(
                partner.isFavorite ? Icons.star : Icons.star_border,
                color: colors.accent,
              ),
              title: const Text('Favorite'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                ref.read(partnersProvider.notifier).toggleFavorite(partner);
              },
            ),
            ListTile(
              leading: const Icon(Icons.chat_bubble_outline),
              title: const Text('Conversations'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                context.push('/partner/${partner.id}/messages');
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                context.push('/partner/${partner.id}/edit');
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: colors.error),
              title: const Text('Delete'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _confirmDelete(partner);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openDetail(Partner partner) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => _GlassSheet(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          maxChildSize: 0.92,
          builder: (context, scroll) => SingleChildScrollView(
            controller: scroll,
            child: PartnerDetailCard(
              partner: partner,
              onEdit: () {
                Navigator.of(sheetContext).pop();
                this.context.push('/partner/${partner.id}/edit');
              },
              onDelete: () {
                Navigator.of(sheetContext).pop();
                _confirmDelete(partner);
              },
              onAddAlt: partner.isBasePartner
                  ? () {
                      Navigator.of(sheetContext).pop();
                      _addPartner(baseId: partner.id);
                    }
                  : null,
            ),
          ),
        ),
      ),
    );
  }

  List<Partner> _visiblePartners(List<Partner> partners) {
    var visible = searchPartners(partners, _query);
    if (_filterTypeId != null) {
      visible = visible
          .where((p) => p.relationshipTypeId == _filterTypeId)
          .toList();
    }
    switch (_sort) {
      case _HubSort.custom:
        break; // partnersProvider already sorts by sortOrder.
      case _HubSort.name:
        visible.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      case _HubSort.anniversary:
        final now = DateTime.now();
        visible.sort((a, b) {
          final da = daysUntilAnniversary(a.anniversary, now);
          final db = daysUntilAnniversary(b.anniversary, now);
          if (da == null && db == null) return 0;
          if (da == null) return 1;
          if (db == null) return -1;
          return da.compareTo(db);
        });
    }
    return visible;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final partners = ref.watch(partnersProvider);
    final types = ref.watch(relationshipTypesProvider);

    if (partners.isEmpty) {
      return EmptyConstellation(addLabel: '+ Add Partner', onAdd: _addPartner);
    }

    // Only offer chips for types someone actually uses.
    final usedTypeIds = {for (final p in partners) p.relationshipTypeId};
    final usedTypes = types.where((t) => usedTypeIds.contains(t.id)).toList();
    final searching = _query.trim().isNotEmpty;
    final visible = _visiblePartners(partners);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Your Constellation',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: colors.text,
                    ),
                  ),
                ),
                PopupMenuButton<_HubSort>(
                  tooltip: 'Sort',
                  icon: Icon(Icons.sort, color: colors.textMuted),
                  initialValue: _sort,
                  onSelected: (value) => setState(() => _sort = value),
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: _HubSort.custom,
                      child: Text('Custom order'),
                    ),
                    PopupMenuItem(
                      value: _HubSort.name,
                      child: Text('Name (A–Z)'),
                    ),
                    PopupMenuItem(
                      value: _HubSort.anniversary,
                      child: Text('Anniversary (soonest)'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                labelText: 'Search',
                helperText: 'Fuzzy by default — wrap in /slashes/ for regex.',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: searching
                    ? IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
              ),
            ),
          ),
          if (usedTypes.length > 1)
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 24),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: const Text('All'),
                      selected: _filterTypeId == null,
                      showCheckmark: false,
                      selectedColor: colors.primaryContainer,
                      backgroundColor: colors.surface,
                      onSelected: (_) => setState(() => _filterTypeId = null),
                    ),
                  ),
                  for (final type in usedTypes)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text('${type.icon} ${type.name}'),
                        selected: _filterTypeId == type.id,
                        showCheckmark: false,
                        selectedColor: Color.lerp(
                          resolveRelationshipColor(colors, type.colorKey),
                          colors.surface,
                          0.5,
                        ),
                        backgroundColor: colors.surface,
                        onSelected: (_) => setState(
                          () => _filterTypeId =
                              _filterTypeId == type.id ? null : type.id,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          searching
                              ? 'No partners match "${_query.trim()}".'
                              : 'No partners of this type yet.',
                          style: TextStyle(
                            fontSize: 14,
                            color: colors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () {
                            _searchController.clear();
                            setState(() {
                              _query = '';
                              _filterTypeId = null;
                            });
                          },
                          child: const Text('Clear Filters'),
                        ),
                      ],
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 96),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 200,
                          mainAxisExtent: 172,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                        ),
                    itemCount: visible.length + 1,
                    itemBuilder: (context, index) {
                      if (index == visible.length) {
                        return GhostSlot(onTap: _addPartner);
                      }
                      final partner = visible[index];
                      return PartnerMiniCard(
                        partner: partner,
                        onTap: () => _openDetail(partner),
                        onLongPress: () => _showContextMenu(partner),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addPartner,
        backgroundColor: colors.primaryContainer,
        foregroundColor: colors.text,
        icon: Icon(Icons.add, color: colors.primary),
        label: const Text('Add Partner'),
      ),
    );
  }
}

/// Glassmorphism wrapper for hub bottom sheets.
class _GlassSheet extends StatelessWidget {
  const _GlassSheet({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          color: colors.glass,
          padding: const EdgeInsets.only(top: 8, bottom: 16),
          child: child,
        ),
      ),
    );
  }
}

/// Detail card — the active / expanded view.
class PartnerDetailCard extends ConsumerWidget {
  const PartnerDetailCard({
    super.key,
    required this.partner,
    required this.onEdit,
    required this.onDelete,
    this.onAddAlt,
    this.onLongPress,
  });

  final Partner partner;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onAddAlt;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final description = partnerDescriptionText(partner);
    final types = ref.watch(relationshipTypesProvider);
    final type = relationshipTypeOf(types, partner);
    final identity = [
      if (partner.race != null) partner.race!,
      if (partner.gender != null) partner.gender!,
      if (partner.pronouns != null) partner.pronouns!,
    ].join(' • ');
    final alts = partner.isBasePartner
        ? ref.read(partnersProvider.notifier).altsOf(partner.id)
        : const <Partner>[];

    // Idol built-in: admiration stats — how long you've looked up to them.
    final admirationDays = type.isIdol
        ? DateTime.now().difference(partner.createdAt).inDays
        : null;

    void stub(String what) => showTeraToast(context, '$what is on the way.');

    return Card(
      child: InkWell(
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              PartnerAvatar(partner: partner, size: 160, radius: 16),
              const SizedBox(height: 16),
              Text(
                partner.displayName == null
                    ? partner.name
                    : '${partner.name} — ${partner.displayName}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: colors.text,
                ),
              ),
              const SizedBox(height: 6),
              RelationshipBadge(partner: partner),
              if (partner.variantName != null || partner.worldName != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    [
                      if (partner.variantName != null) partner.variantName!,
                      if (partner.worldName != null) partner.worldName!,
                    ].join(' • '),
                    style: TextStyle(fontSize: 13, color: colors.textMuted),
                  ),
                ),
              if (identity.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    identity,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: colors.textMuted),
                  ),
                ),
              if (partner.age != null)
                Text(
                  'Age: ${partner.age}',
                  style: TextStyle(fontSize: 13, color: colors.textMuted),
                ),
              if (partner.anniversary != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '\u{1F382} ${formatAnniversary(partner.anniversary!, withYear: true)}',
                    style: TextStyle(fontSize: 13, color: colors.textMuted),
                  ),
                ),
              if (admirationDays != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '\u{2B50} Admiring for $admirationDays '
                    'day${admirationDays == 1 ? '' : 's'}',
                    style: TextStyle(fontSize: 13, color: colors.textMuted),
                  ),
                ),
              if (partner.tags.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final tag in partner.tags) TagPill(tag, fontSize: 11),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              if (description.isEmpty)
                Text(
                  'No description yet. Tap Edit to write their story.',
                  style: TextStyle(
                    fontSize: 13,
                    fontStyle: FontStyle.italic,
                    color: colors.textMuted,
                  ),
                )
              else ...[
                Text(
                  truncateWords(description, 120),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.5,
                    color: colors.text,
                  ),
                ),
                if (wordCount(description) > 120)
                  TextButton(
                    onPressed: () => context.push('/partner/${partner.id}'),
                    child: const Text('Read more →'),
                  ),
              ],
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton(
                    onPressed: () => context.push('/partner/${partner.id}'),
                    child: const Text('Profile'),
                  ),
                  OutlinedButton(
                    onPressed: () =>
                        context.push('/partner/${partner.id}/messages'),
                    child: const Text('Messages'),
                  ),
                  OutlinedButton(
                    onPressed: () =>
                        context.push('/partner/${partner.id}/gallery'),
                    child: const Text('Gallery'),
                  ),
                  OutlinedButton(
                    onPressed: () => stub('Scrapbook'),
                    child: const Text('Scrapbook'),
                  ),
                  OutlinedButton(
                    onPressed: () {
                      final worldId = int.tryParse(partner.worldId ?? '');
                      final exists =
                          worldId != null &&
                          ref.read(worldsProvider).any((w) => w.id == worldId);
                      if (exists) {
                        context.push('/world/$worldId');
                      } else {
                        showTeraToast(
                          context,
                          '${partner.name} has no world yet. Link one from '
                          'the World Hub.',
                        );
                      }
                    },
                    child: const Text('World'),
                  ),
                  OutlinedButton(
                    onPressed: () =>
                        context.push('/lore/new?partnerId=${partner.id}'),
                    child: const Text('Lore'),
                  ),
                  OutlinedButton(onPressed: onEdit, child: const Text('Edit')),
                  OutlinedButton(
                    onPressed: onDelete,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Color.lerp(
                        colors.error,
                        colors.text,
                        0.3,
                      ),
                    ),
                    child: const Text('Delete'),
                  ),
                ],
              ),
              if (partner.isBasePartner && onAddAlt != null) ...[
                const SizedBox(height: 16),
                Divider(color: colors.border),
                const SizedBox(height: 8),
                Text(
                  'Alt Selves',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.1,
                    color: colors.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final alt in alts)
                      Chip(
                        label: Text(alt.variantName ?? alt.name),
                        backgroundColor: colors.secondaryContainer,
                        side: BorderSide.none,
                      ),
                    ActionChip(
                      label: const Text('+ Add Alt'),
                      onPressed: onAddAlt,
                      backgroundColor: colors.surface,
                      side: BorderSide(color: colors.border),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
