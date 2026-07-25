import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../lore_providers.dart';
import '../../models/partner.dart';
import '../../partner_providers.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/partner_widgets.dart';
import '../lore/lore_hub_page.dart';

/// Full partner profile — `/partner/:id`. Read-only; the "Read more" target.
class PartnerProfilePage extends ConsumerStatefulWidget {
  const PartnerProfilePage({super.key, required this.partnerId});

  final int partnerId;

  @override
  ConsumerState<PartnerProfilePage> createState() => _PartnerProfilePageState();
}

class _PartnerProfilePageState extends ConsumerState<PartnerProfilePage> {
  quill.QuillController? _quill;

  Partner? get _partner {
    for (final p in ref.read(partnersProvider)) {
      if (p.id == widget.partnerId) return p;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final partner = _partner;
    if (partner != null && partner.description.isNotEmpty) {
      quill.Document doc;
      try {
        doc = quill.Document.fromJson(jsonDecode(partner.description) as List);
      } catch (_) {
        doc = quill.Document()..insert(0, partner.description);
      }
      _quill = quill.QuillController(
        document: doc,
        selection: const TextSelection.collapsed(offset: 0),
      )..readOnly = true;
    }
  }

  @override
  void dispose() {
    _quill?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final partner = _partner;
    if (partner == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Text(
            'This partner no longer exists.',
            style: TextStyle(color: colors.textMuted),
          ),
        ),
      );
    }

    final identity = [
      if (partner.race != null) partner.race!,
      if (partner.gender != null) partner.gender!,
      if (partner.pronouns != null) partner.pronouns!,
    ].join(' • ');

    return Scaffold(
      appBar: AppBar(
        title: Text(
          partner.variantName != null
              ? '${partner.name} (${partner.variantName})'
              : partner.name,
        ),
        actions: [
          IconButton(
            tooltip: 'Journey',
            icon: const Icon(Icons.emoji_events_outlined),
            onPressed: () => context.push('/partner/${partner.id}/journey'),
          ),
          IconButton(
            tooltip: 'Gallery',
            icon: const Icon(Icons.photo_library_outlined),
            onPressed: () => context.push('/partner/${partner.id}/gallery'),
          ),
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push('/partner/${partner.id}/edit'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Center(
                  child: PartnerAvatar(partner: partner, size: 200, radius: 20),
                ),
                const SizedBox(height: 16),
                Text(
                  partner.displayName == null
                      ? partner.name
                      : '${partner.name} — ${partner.displayName}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: colors.text,
                  ),
                ),
                if (identity.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      identity,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: colors.textMuted),
                    ),
                  ),
                if (partner.age != null)
                  Text(
                    'Age: ${partner.age}',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: colors.textMuted),
                  ),
                if (partner.worldName != null)
                  Text(
                    'World: ${partner.worldName}',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: colors.textMuted),
                  ),
                if (partner.tags.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final tag in partner.tags)
                        TagPill(tag, fontSize: 12),
                    ],
                  ),
                ],
                const SizedBox(height: 20),
                Divider(color: colors.border),
                const SizedBox(height: 12),
                if (_quill == null)
                  Text(
                    'No description yet. Tap Edit to write their story.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontStyle: FontStyle.italic,
                      color: colors.textMuted,
                    ),
                  )
                else
                  quill.QuillEditor.basic(
                    controller: _quill!,
                    config: const quill.QuillEditorConfig(
                      showCursor: false,
                      // Rendered inline; the page's ListView does the
                      // scrolling.
                      scrollable: false,
                    ),
                  ),
                const SizedBox(height: 24),
                Divider(color: colors.border),
                const SizedBox(height: 12),
                Text(
                  'Lore about ${partner.name}',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: colors.text,
                  ),
                ),
                const SizedBox(height: 10),
                _PartnerLoreList(partner: partner),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () =>
                      context.push('/lore/new?partnerId=${partner.id}'),
                  child: Text('+ Add Lore About ${partner.name}'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PartnerLoreList extends ConsumerWidget {
  const _PartnerLoreList({required this.partner});

  final Partner partner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final lores = loresForPartner(ref.watch(loresProvider), partner);
    if (lores.isEmpty) {
      return Text(
        'No lore written about ${partner.name} yet.',
        style: TextStyle(color: colors.textMuted),
      );
    }
    return Column(
      children: [
        for (final lore in lores.take(4))
          Card(
            child: ListTile(
              title: Text(lore.title),
              subtitle: Text(scopeLabel(lore.scope)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/lore/${lore.id}'),
            ),
          ),
      ],
    );
  }
}
