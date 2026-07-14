import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/partner.dart';
import '../models/relationship_type.dart';
import '../partner_providers.dart';
import '../theme/tera_theme.dart';

/// Plain text of a partner's Quill description ('' when empty).
String partnerDescriptionText(Partner partner) {
  if (partner.description.isEmpty) return '';
  try {
    final doc = quill.Document.fromJson(
      jsonDecode(partner.description) as List,
    );
    return doc.toPlainText().trim();
  } catch (_) {
    return partner.description;
  }
}

int wordCount(String text) =>
    text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

String truncateWords(String text, int maxWords) {
  final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.length <= maxWords) return text;
  return '${words.take(maxWords).join(' ')}…';
}

void showTeraToast(
  BuildContext context,
  String message, {
  bool success = false,
}) {
  final colors = Theme.of(context).extension<TeraColors>()!;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
        backgroundColor: success ? colors.success : null,
      ),
    );
}

class PartnerAvatar extends StatelessWidget {
  const PartnerAvatar({
    super.key,
    required this.partner,
    this.size = 64,
    this.radius = 12,
  });

  final Partner partner;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final hasImage = partner.avatar != null;
    return Semantics(
      image: true,
      label: hasImage ? '${partner.name} avatar' : 'No image set.',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          width: size,
          height: size,
          // Avatar backgrounds are the one sanctioned pure white.
          color: hasImage ? Colors.white : colors.surfaceVariant,
          child: hasImage
              ? Image.memory(
                  partner.avatar!,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                )
              : Icon(
                  Icons.person_outline,
                  size: size * 0.5,
                  color: colors.textMuted,
                ),
        ),
      ),
    );
  }
}

/// Resolves a relationship type's stored color token against the active
/// palette, so custom types tint correctly in both Rose Quartz and Sapphire
/// Mist.
Color resolveRelationshipColor(TeraColors colors, String key) =>
    switch (key) {
      'primary' => colors.primary,
      'primaryContainer' => colors.primaryContainer,
      'secondary' => colors.secondary,
      'secondaryContainer' => colors.secondaryContainer,
      'accent' => colors.accent,
      'success' => colors.success,
      'error' => colors.error,
      _ => colors.textMuted,
    };

/// Relationship badge pill: type icon + label (custom relationshipLabel
/// override wins), tinted by the type's color. Shown on cards, profiles,
/// and conversation headers.
class RelationshipBadge extends ConsumerWidget {
  const RelationshipBadge({super.key, required this.partner, this.fontSize = 11});

  final Partner partner;
  final double fontSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final types = ref.watch(relationshipTypesProvider);
    final type = relationshipTypeOf(types, partner);
    final tint = resolveRelationshipColor(colors, type.colorKey);
    return Semantics(
      label: 'Relationship: ${relationshipLabelOf(partner, type)}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: Color.lerp(tint, colors.surface, 0.55),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Color.lerp(tint, colors.border, 0.4)!),
        ),
        child: Text(
          '${type.icon} ${relationshipLabelOf(partner, type)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: fontSize, color: colors.text),
        ),
      ),
    );
  }
}

/// "March 15" or "March 15, 2024" (spec § Anniversary Field).
String formatAnniversary(DateTime date, {bool withYear = false}) {
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final base = '${months[date.month - 1]} ${date.day}';
  return withYear ? '$base, ${date.year}' : base;
}

class TagPill extends StatelessWidget {
  const TagPill(this.tag, {super.key, this.fontSize = 10});

  final String tag;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '#$tag',
        style: TextStyle(fontSize: fontSize, color: colors.text),
      ),
    );
  }
}

/// Mini card — the atomic unit (grid cells, horizontal scrolls, alt trees).
class PartnerMiniCard extends StatelessWidget {
  const PartnerMiniCard({
    super.key,
    required this.partner,
    this.isSelected = false,
    this.onTap,
    this.onLongPress,
  });

  final Partner partner;
  final bool isSelected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final subtitle = [
      // Alts lead with the world they belong to.
      if (partner.isAlt && partner.worldName != null) partner.worldName!,
      if (partner.race != null) partner.race!,
      if (partner.pronouns != null) partner.pronouns!,
    ].join(' • ');

    return Semantics(
      button: true,
      label:
          '${partner.name}'
          '${partner.race != null ? ', ${partner.race}' : ''}'
          '${partner.variantName != null ? ', ${partner.variantName}' : ''}'
          '. Double-tap to open profile.',
      child: SizedBox(
        height: 172,
        child: Material(
          color: isSelected ? colors.surfaceVariant : colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isSelected ? colors.primary : colors.border,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      PartnerAvatar(partner: partner),
                      const SizedBox(height: 8),
                      Text(
                        // Alts are first-class cards: show base name + variant.
                        partner.isAlt && partner.variantName != null
                            ? '${partner.name} (${partner.variantName})'
                            : partner.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: colors.text,
                        ),
                      ),
                      if (subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.textMuted,
                          ),
                        ),
                      const SizedBox(height: 6),
                      // Spec § Partner Card Updates: relationship badge pill.
                      RelationshipBadge(partner: partner, fontSize: 10),
                    ],
                  ),
                ),
                if (partner.isFavorite)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Semantics(
                      label: 'Favorite',
                      child: Icon(Icons.star, size: 14, color: colors.accent),
                    ),
                  ),
                if (partner.isBasePartner)
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Semantics(
                      label: 'Has alt selves',
                      child: Icon(
                        Icons.auto_awesome,
                        size: 14,
                        color: colors.primary,
                      ),
                    ),
                  ),
                if (partner.anniversary != null)
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: Semantics(
                      label:
                          'Anniversary: '
                          '${formatAnniversary(partner.anniversary!)}',
                      child: const Text(
                        '\u{1F382}',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ghost slot used to preserve the 5-1-5 symmetry layout.
class GhostSlot extends StatelessWidget {
  const GhostSlot({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return SizedBox(
      height: 160,
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.border.withValues(alpha: 0.6)),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Center(
            child: Icon(
              Icons.add,
              color: colors.textMuted.withValues(alpha: 0.5),
            ),
          ),
        ),
      ),
    );
  }
}

/// Empty state: abstract constellation, no guilt language.
class EmptyConstellation extends StatelessWidget {
  const EmptyConstellation({super.key, this.addLabel, this.onAdd});

  /// Null hides the add button (e.g. Monogamy with a partner already).
  final String? addLabel;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Container(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, 0.9),
          radius: 1.2,
          colors: [
            colors.primary.withValues(alpha: 0.04),
            colors.background.withValues(alpha: 0),
          ],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _ConstellationPainter(
                colors.primary.withValues(alpha: 0.12),
              ),
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('\u{1F30C}', style: TextStyle(fontSize: 40)),
                const SizedBox(height: 16),
                Text(
                  'Your constellation is empty.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: colors.text,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'The stars are waiting for you to name them.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: colors.textMuted),
                ),
                if (addLabel != null) ...[
                  const SizedBox(height: 24),
                  FilledButton(onPressed: onAdd, child: Text(addLabel!)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConstellationPainter extends CustomPainter {
  _ConstellationPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rng = Random(13); // Tera.
    final starPaint = Paint()..color = color;
    final linePaint = Paint()
      ..color = color.withValues(alpha: color.a * 0.5)
      ..strokeWidth = 1;

    final points = <Offset>[];
    for (var i = 0; i < 14; i++) {
      final p = Offset(
        rng.nextDouble() * size.width,
        rng.nextDouble() * size.height,
      );
      points.add(p);
      canvas.drawCircle(p, 1.5 + rng.nextDouble() * 2, starPaint);
    }
    for (var i = 0; i + 1 < 8; i += 2) {
      canvas.drawLine(points[i], points[i + 1], linePaint);
    }
  }

  @override
  bool shouldRepaint(_ConstellationPainter oldDelegate) =>
      oldDelegate.color != color;
}
