import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'pages/alarm/alarm_form_page.dart';
import 'pages/alarm/alarm_list_page.dart';
import 'pages/alarm/quick_message_page.dart';
import 'pages/dashboard_page.dart';
import 'pages/journey/journey_hub_page.dart';
import 'pages/journey/partner_journey_page.dart';
import 'pages/lore/lore_detail_page.dart';
import 'pages/lore/lore_form_page.dart';
import 'pages/lore/lore_hub_page.dart';
import 'pages/lore/lore_import_page.dart';
import 'pages/message/conversation_list_page.dart';
import 'pages/message/conversation_settings_page.dart';
import 'pages/message/conversation_thread_page.dart';
import 'pages/onboarding/you_page.dart';
import 'pages/partner/partner_form_page.dart';
import 'pages/partner/partner_gallery_page.dart';
import 'pages/partner/partner_hub_page.dart';
import 'pages/partner/partner_profile_page.dart';
import 'pages/settings/character_transfer_page.dart';
import 'pages/settings/proxy_page.dart';
import 'pages/world/world_detail_page.dart';
import 'pages/world/world_form_page.dart';
import 'pages/world/world_hub_page.dart';
import 'pages/world/world_links_page.dart';
import 'providers.dart';

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/dashboard',
    redirect: (context, state) {
      final profile = ref.read(profileProvider);
      final isOnboarding = state.matchedLocation.startsWith('/onboarding');

      if (profile == null || !profile.onboardingComplete) {
        return isOnboarding ? null : '/onboarding/you';
      }
      if (isOnboarding) return '/dashboard';
      return null;
    },
    routes: [
      GoRoute(
        path: '/onboarding/you',
        builder: (context, state) => const YouPage(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            DashboardShell(shell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dashboard',
                builder: (context, state) => const DashboardHomePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dashboard/partners',
                builder: (context, state) => const PartnerHubPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dashboard/worlds',
                builder: (context, state) => const WorldHubPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dashboard/lore',
                builder: (context, state) => const LoreHubPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dashboard/messages',
                builder: (context, state) => const ConversationListPage(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/partner/:id/messages',
        builder: (context, state) => ConversationListPage(
          partnerId: int.parse(state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/conversation/:id',
        builder: (context, state) => ConversationThreadPage(
          conversationId: int.parse(state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/conversation/:id/settings',
        builder: (context, state) => ConversationSettingsPage(
          conversationId: int.parse(state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/journey',
        builder: (context, state) => const JourneyHubPage(),
      ),
      GoRoute(
        path: '/settings/proxy',
        builder: (context, state) => const ProxyPage(),
      ),
      GoRoute(
        path: '/settings/transfer',
        // `file` is set when a document was opened from outside the app; the
        // page reads it and goes straight to the review step.
        builder: (context, state) => CharacterTransferPage(
          initialFilePath: state.uri.queryParameters['file'],
        ),
      ),
      GoRoute(
        path: '/partner/new',
        builder: (context, state) => PartnerFormPage(
          baseId: int.tryParse(state.uri.queryParameters['baseId'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/partner/:id',
        builder: (context, state) => PartnerProfilePage(
          partnerId: int.parse(state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/partner/:id/edit',
        builder: (context, state) =>
            PartnerFormPage(partnerId: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/partner/:id/alarms',
        builder: (context, state) =>
            AlarmListPage(partnerId: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/partner/:id/alarm/new',
        builder: (context, state) =>
            AlarmFormPage(partnerId: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/partner/:id/alarm/:alarmId/edit',
        builder: (context, state) => AlarmFormPage(
          partnerId: int.parse(state.pathParameters['id']!),
          alarmId: int.parse(state.pathParameters['alarmId']!),
        ),
      ),
      GoRoute(
        path: '/partner/:id/message',
        builder: (context, state) => QuickMessagePage(
          partnerId: int.parse(state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/partner/:id/gallery',
        builder: (context, state) => PartnerGalleryPage(
          partnerId: int.parse(state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/partner/:id/journey',
        builder: (context, state) => PartnerJourneyPage(
          partnerId: int.parse(state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/world/new',
        builder: (context, state) => const WorldFormPage(),
      ),
      GoRoute(
        path: '/world/:id',
        builder: (context, state) =>
            WorldDetailPage(worldId: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/world/:id/edit',
        builder: (context, state) =>
            WorldFormPage(worldId: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/world/:id/partners',
        builder: (context, state) => WorldLinksPage(
          worldId: int.parse(state.pathParameters['id']!),
          showPartners: true,
        ),
      ),
      GoRoute(
        path: '/world/:id/lore',
        builder: (context, state) => WorldLinksPage(
          worldId: int.parse(state.pathParameters['id']!),
          showPartners: false,
        ),
      ),
      GoRoute(
        path: '/lore/new',
        builder: (context, state) => LoreFormPage(
          partnerId: int.tryParse(state.uri.queryParameters['partnerId'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/lore/import',
        builder: (context, state) => const LoreImportPage(),
      ),
      GoRoute(
        path: '/lore/:id',
        builder: (context, state) =>
            LoreDetailPage(loreId: int.parse(state.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/lore/:id/edit',
        builder: (context, state) =>
            LoreFormPage(loreId: int.parse(state.pathParameters['id']!)),
      ),
    ],
  );
});
