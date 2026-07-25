import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'alarm_providers.dart';
import 'lore_providers.dart';
import 'message_providers.dart';
import 'partner_providers.dart';
import 'providers.dart';
import 'services/backup_service.dart';
import 'world_providers.dart';

/// Overridden in `main()` with the live [TeraDatabase]-backed service.
final backupServiceProvider = Provider<BackupService>(
  (ref) =>
      throw UnimplementedError('backupServiceProvider must be overridden'),
);

/// After an import swaps the underlying database file, every notifier still
/// holds data loaded from the old handle. Invalidating them all forces a
/// fresh read from the newly imported database.
void reloadAfterImport(WidgetRef ref) {
  ref.invalidate(profileProvider);
  ref.invalidate(partnersProvider);
  ref.invalidate(relationshipTypesProvider);
  ref.invalidate(worldsProvider);
  ref.invalidate(loresProvider);
  ref.invalidate(alarmsProvider);
  ref.invalidate(alarmLogsProvider);
  ref.invalidate(conversationsProvider);
  ref.invalidate(messagesProvider);
  ref.invalidate(autoRepliesProvider);
  ref.invalidate(aiCredentialsProvider);
}
