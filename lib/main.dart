import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'src/alarm_providers.dart';
import 'src/app_info.dart';
import 'src/backup_providers.dart';
import 'src/data/ai_credential_store.dart';
import 'src/data/alarm_store.dart';
import 'src/data/gallery_store.dart';
import 'src/data/lore_store.dart';
import 'src/data/message_store.dart';
import 'src/data/partner_store.dart';
import 'src/data/profile_store.dart';
import 'src/data/proxy_store.dart';
import 'src/data/relationship_type_store.dart';
import 'src/data/tera_database.dart';
import 'src/data/world_store.dart';
import 'src/lore_providers.dart';
import 'src/message_providers.dart';
import 'src/partner_providers.dart';
import 'src/providers.dart';
import 'src/proxy_providers.dart';
import 'src/router.dart';
import 'src/services/backup_service.dart';
import 'src/theme/tera_theme.dart';
import 'src/widgets/alarm_widgets.dart';
import 'src/world_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await getApplicationSupportDirectory();
  final db = TeraDatabase.open('${dir.path}${Platform.pathSeparator}tera.db');
  runApp(
    ProviderScope(
      overrides: [
        profileStoreProvider.overrideWithValue(SqliteProfileStore(db)),
        partnerStoreProvider.overrideWithValue(SqlitePartnerStore(db)),
        galleryStoreProvider.overrideWithValue(SqliteGalleryStore(db)),
        loreStoreProvider.overrideWithValue(SqliteLoreStore(db)),
        worldStoreProvider.overrideWithValue(SqliteWorldStore(db)),
        alarmStoreProvider.overrideWithValue(SqliteAlarmStore(db)),
        alarmLogStoreProvider.overrideWithValue(SqliteAlarmLogStore(db)),
        relationshipTypeStoreProvider.overrideWithValue(
          SqliteRelationshipTypeStore(db),
        ),
        conversationStoreProvider.overrideWithValue(
          SqliteConversationStore(db),
        ),
        messageStoreProvider.overrideWithValue(SqliteMessageStore(db)),
        autoReplyStoreProvider.overrideWithValue(SqliteAutoReplyStore(db)),
        aiCredentialStoreProvider.overrideWithValue(
          SqliteAiCredentialStore(db),
        ),
        proxyStoreProvider.overrideWithValue(SqliteProxyStore(db)),
        galleryFolderStoreProvider.overrideWithValue(
          SqliteGalleryFolderStore(db),
        ),
        backupServiceProvider.overrideWithValue(
          BackupService(db, appVersion: kAppVersion),
        ),
      ],
      child: const TeraApp(),
    ),
  );
}

class TeraApp extends ConsumerWidget {
  const TeraApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final theme = ref.watch(activeThemeProvider);
    return MaterialApp.router(
      title: 'Tera',
      debugShowCheckedModeBanner: false,
      theme: buildTeraTheme(theme),
      routerConfig: router,
      localizationsDelegates: FlutterQuillLocalizations.localizationsDelegates,
      builder: (context, child) => MediaQuery.withClampedTextScaling(
        // Never shrink below 1.0; cap so pastel layouts don't overflow.
        minScaleFactor: 1.0,
        maxScaleFactor: 1.3,
        // Keeps the in-app alarm clock alive and draws the ring overlay
        // above whatever screen is open.
        child: AlarmRingHost(child: child ?? const SizedBox.shrink()),
      ),
    );
  }
}
