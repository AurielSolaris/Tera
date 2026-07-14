import 'package:flutter/material.dart';

import '../theme/tera_theme.dart';

class LinkSheetItem {
  const LinkSheetItem({
    required this.id,
    required this.title,
    this.subtitle,
    this.leading,
    this.searchText,
  });

  final int id;
  final String title;
  final String? subtitle;
  final Widget? leading;

  /// Extra text the search matches besides title/subtitle.
  final String? searchText;
}

/// Multi-select bottom sheet used to link partners/lore to a world.
/// Returns the selected ids, or null if dismissed.
Future<Set<int>?> showLinkSheet({
  required BuildContext context,
  required String title,
  required List<LinkSheetItem> items,
  required Set<int> initiallySelected,
  required String searchHint,
}) {
  return showModalBottomSheet<Set<int>>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      final colors = Theme.of(sheetContext).extension<TeraColors>()!;
      final selected = {...initiallySelected};
      var query = '';
      return StatefulBuilder(
        builder: (context, setSheetState) {
          final visible = items.where((item) {
            final q = query.trim().toLowerCase();
            if (q.isEmpty) return true;
            final haystack = [
              item.title,
              item.subtitle,
              item.searchText,
            ].whereType<String>().join(' ').toLowerCase();
            return haystack.contains(q);
          }).toList();
          return Material(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: SafeArea(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.75,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 16, 8, 0),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: colors.text,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => Navigator.of(sheetContext).pop(),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
                        child: TextField(
                          decoration: InputDecoration(
                            labelText: searchHint,
                            prefixIcon: const Icon(Icons.search),
                          ),
                          onChanged: (value) =>
                              setSheetState(() => query = value),
                        ),
                      ),
                      Flexible(
                        child: visible.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  'Nothing to link yet.',
                                  style: TextStyle(color: colors.textMuted),
                                ),
                              )
                            : ListView.builder(
                                shrinkWrap: true,
                                itemCount: visible.length,
                                itemBuilder: (context, index) {
                                  final item = visible[index];
                                  return CheckboxListTile(
                                    value: selected.contains(item.id),
                                    onChanged: (checked) => setSheetState(() {
                                      if (checked == true) {
                                        selected.add(item.id);
                                      } else {
                                        selected.remove(item.id);
                                      }
                                    }),
                                    title: Text(
                                      item.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: item.subtitle == null
                                        ? null
                                        : Text(
                                            item.subtitle!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                    secondary: item.leading,
                                    activeColor: colors.primary,
                                  );
                                },
                              ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: () =>
                                Navigator.of(sheetContext).pop(selected),
                            child: Text('Link Selected (${selected.length})'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
