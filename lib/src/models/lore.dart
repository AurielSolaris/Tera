class Lore {
  /// SQLite rowid. 0 means not yet persisted.
  int id = 0;

  late String userUuid;

  late String title;
  String? subtitle;
  String content = '';
  LoreFormat format = LoreFormat.paragraph;

  String? entityId;
  String? partnerId;
  String? variantPartnerId;
  LoreScope scope = LoreScope.freestanding;

  /// A user-supplied world reference until the World Hub has persistent worlds.
  String? worldId;
  String? timelineDate;
  DateTime? chronologicalOrder;

  List<String> tags = [];
  bool isPinned = false;

  /// Name of the PDF or Markdown file this entry was imported from. Null on
  /// everything written by hand.
  String? sourceFile;

  DateTime createdAt = DateTime.now();
  DateTime updatedAt = DateTime.now();
}

enum LoreFormat { paragraph, bulletPoints }

enum LoreScope { baseOnly, variantOnly, allVariants, freestanding }
