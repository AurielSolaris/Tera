import 'dart:io';
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../alarm_providers.dart';
import '../app_info.dart';
import '../backup_providers.dart';
import '../message_providers.dart';
import '../models/journey.dart';
import '../models/partner.dart';
import '../services/backup_service.dart';
import '../models/partner_alarm.dart';
import '../models/user_profile.dart';
import '../partner_providers.dart';
import '../providers.dart';
import '../proxy_providers.dart';
import '../services/incoming_file_service.dart';
import '../services/notification_service.dart';
import '../theme/tera_theme.dart';
import '../widgets/alarm_widgets.dart';
import '../widgets/partner_widgets.dart';

/// One-shot-per-session guard so the post-frame callback doesn't re-fire the
/// release-notes dialog on every rebuild before the profile flag is saved.
final _releaseNotesShownProvider =
    NotifierProvider<_ReleaseNotesShownNotifier, bool>(
      _ReleaseNotesShownNotifier.new,
    );

class _ReleaseNotesShownNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void markShown() => state = true;
}

/// Shell around the five bottom-nav branches. No popups, no guilt.
class DashboardShell extends ConsumerStatefulWidget {
  const DashboardShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  ConsumerState<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends ConsumerState<DashboardShell> {
  @override
  void initState() {
    super.initState();
    // A file tapped in the file manager is waiting by the time the first
    // frame runs; one tapped while Tera is already open arrives as a nudge.
    IncomingFileService.listen(_handleIncomingFile);
    WidgetsBinding.instance.addPostFrameCallback((_) => _handleIncomingFile());
  }

  @override
  void dispose() {
    IncomingFileService.stopListening();
    super.dispose();
  }

  /// Routes a file opened from outside to whichever door it belongs at.
  Future<void> _handleIncomingFile() async {
    final path = await IncomingFileService.take();
    if (path == null || !mounted) return;

    switch (IncomingFileService.kindOf(path)) {
      case IncomingFileKind.backup:
        await _restoreBackupFromPath(context, ref, path);
      case IncomingFileKind.characterPack:
        if (!mounted) return;
        // The transfer page owns the review step, so it reads the file and
        // shows what is in it rather than importing behind your back.
        GoRouter.of(context).push(
          '/settings/transfer?file=${Uri.encodeQueryComponent(path)}',
        );
    }
  }

  void _openSettings(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => const _SettingsSheet(),
    );
  }

  /// Shows the what's-new dialog once when the profile hasn't seen this
  /// version's notes. Dismissing (or tapping Got it) records it permanently.
  void _maybeShowReleaseNotes(BuildContext context, WidgetRef ref) {
    final profile = ref.read(profileProvider);
    if (profile == null ||
        profile.seenReleaseNotes == kReleaseNotesVersion ||
        ref.read(_releaseNotesShownProvider)) {
      return;
    }
    // Defer the provider write out of build() — Riverpod rejects modifying a
    // provider mid-build. The re-check guards against a rebuild racing us.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted || ref.read(_releaseNotesShownProvider)) return;
      ref.read(_releaseNotesShownProvider.notifier).markShown();
      showDialog<void>(
        context: context,
        builder: (dialogContext) {
          final colors = Theme.of(dialogContext).extension<TeraColors>()!;
          return AlertDialog(
            title: const Text(kReleaseNotesTitle),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final note in kReleaseNotes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '\u{2022} ',
                            style: TextStyle(
                              fontSize: 14,
                              color: colors.primary,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              note,
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.35,
                                color: colors.text,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Got it'),
              ),
            ],
          );
        },
      ).whenComplete(
        () => ref
            .read(profileProvider.notifier)
            .markReleaseNotesSeen(kReleaseNotesVersion),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final unread = ref.watch(totalUnreadProvider);
    _maybeShowReleaseNotes(context, ref);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tera'),
        actions: [
          IconButton(
            tooltip: 'Journey',
            icon: const Icon(Icons.emoji_events_outlined),
            onPressed: () => context.push('/journey'),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => _openSettings(context),
          ),
        ],
      ),
      body: widget.shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: widget.shell.currentIndex,
        onDestinationSelected: (index) =>
            widget.shell.goBranch(
              index,
              initialLocation: index == widget.shell.currentIndex,
            ),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.cottage_outlined),
            selectedIcon: Icon(Icons.cottage),
            label: 'Dashboard',
          ),
          const NavigationDestination(
            icon: Icon(Icons.favorite_outline),
            selectedIcon: Icon(Icons.favorite),
            label: 'Partners',
          ),
          const NavigationDestination(
            icon: Icon(Icons.public_outlined),
            selectedIcon: Icon(Icons.public),
            label: 'Worlds',
          ),
          const NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: 'Lore',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: const Icon(Icons.chat_bubble_outline),
            ),
            selectedIcon: Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: const Icon(Icons.chat_bubble),
            ),
            label: 'Messages',
          ),
        ],
      ),
    );
  }
}

/// Session-only "Maybe Later" on the permission banner. Reappears on next
/// app launch if notifications are still disabled (spec § Permission
/// Handling).
final _notificationBannerDismissedProvider =
    NotifierProvider<_NotificationBannerDismissedNotifier, bool>(
      _NotificationBannerDismissedNotifier.new,
    );

class _NotificationBannerDismissedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void dismiss() => state = true;
}

/// Dashboard home tab — `/dashboard`. A quiet altar, not a news feed.
class DashboardHomePage extends ConsumerWidget {
  const DashboardHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final partners = ref.watch(partnersProvider);
    final username = ref.watch(profileProvider)?.username ?? '';

    if (partners.isEmpty) {
      return _EmptyDashboard(username: username);
    }

    final alarms = ref.watch(alarmsProvider);
    final active = ref.watch(activePartnerProvider)!;
    final activeAlarmCount = alarmsForPartner(alarms, active.id).length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        // Branch pages coexist in the shell's IndexedStack; the default
        // hero tag would clash with the hub FABs.
        heroTag: 'dashboard-set-alarm-fab',
        backgroundColor: colors.primaryContainer,
        foregroundColor: colors.text,
        icon: const Icon(Icons.alarm_add),
        label: const Text('Set Alarm'),
        onPressed: () {
          if (activeAlarmCount >= maxAlarmsPerPartner) {
            showTeraToast(
              context,
              '${active.name} already has $maxAlarmsPerPartner alarms. '
              'Edit or delete one to add another.',
            );
            return;
          }
          context.push('/partner/${active.id}/alarm/new');
        },
      ),
      body: SafeArea(
        child: Container(
          // Spec: subtle radial gradient, primary at 2% opacity, center-top.
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.topCenter,
              radius: 1.4,
              colors: [
                colors.primary.withValues(alpha: 0.02),
                colors.background.withValues(alpha: 0),
              ],
            ),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(alarmsProvider);
                  ref.invalidate(alarmLogsProvider);
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 96),
                  children: [
                    const _NotificationBanner(),
                    Text(
                      greetingFor(DateTime.now(), username),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: colors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${active.name} is waiting.',
                      style: TextStyle(fontSize: 14, color: colors.textMuted),
                    ),
                    const _AnniversaryLine(),
                    const SizedBox(height: 20),
                    _ActivePartnerCard(partner: active),
                    const SizedBox(height: 28),
                    const _SectionTitle('Your Constellation'),
                    const SizedBox(height: 12),
                    _ConstellationRow(partners: partners, activeId: active.id),
                    const SizedBox(height: 28),
                    const _SectionTitle('Recent Wakes'),
                    const SizedBox(height: 12),
                    const _RecentWakes(),
                  ],
                ).animate().fadeIn(duration: 350.ms, curve: Curves.easeOut),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Semantics(
      header: true,
      child: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
          color: colors.textMuted,
        ),
      ),
    );
  }
}

/// Spec § Permission Handling: shown until notifications are enabled;
/// "Maybe Later" hides it for this session and it returns next launch.
class _NotificationBanner extends ConsumerWidget {
  const _NotificationBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final enabled =
        ref.watch(profileProvider)?.notificationsEnabled ?? false;
    final dismissed = ref.watch(_notificationBannerDismissedProvider);
    if (enabled || dismissed) return const SizedBox.shrink();

    return Semantics(
      label:
          'Notifications are disabled. Tera cannot wake you. '
          'Double-tap Enable to request permission.',
      container: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.secondaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('\u{1F514}', style: TextStyle(fontSize: 18)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Notifications are disabled.',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colors.text,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Tera cannot wake you without permission.',
              style: TextStyle(fontSize: 13, color: colors.text),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: () async {
                      // System dialog first (POST_NOTIFICATIONS on
                      // Android 13+); only persist the flag if granted.
                      final granted = await ref
                          .read(notificationServiceProvider)
                          .requestPermission();
                      if (!context.mounted) return;
                      if (!granted) {
                        showTeraToast(
                          context,
                          'Notifications are blocked in system settings.',
                        );
                        return;
                      }
                      ref
                          .read(profileProvider.notifier)
                          .setNotificationsEnabled(true);
                      showTeraToast(
                        context,
                        'Notifications enabled. Your partners can wake '
                        'you now.',
                        success: true,
                      );
                    },
                    child: const Text('Enable'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => ref
                        .read(_notificationBannerDismissedProvider.notifier)
                        .dismiss(),
                    child: const Text('Maybe Later'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Spec § Anniversary Field: on the day itself, the dashboard celebrates —
/// "{n} days with {name}".
class _AnniversaryLine extends ConsumerWidget {
  const _AnniversaryLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final now = DateTime.now();
    final celebrating = ref
        .watch(partnersProvider)
        .where(
          (p) =>
              p.anniversary != null &&
              p.anniversary!.month == now.month &&
              p.anniversary!.day == now.day,
        )
        .toList();
    if (celebrating.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final partner in celebrating)
            InkWell(
              onTap: () => context.push('/partner/${partner.id}/journey'),
              child: Text(
                '\u{1F382} '
                '${daysTogether(partner.anniversary, now)} days '
                'with ${partner.name}.',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colors.text,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ActivePartnerCard extends ConsumerWidget {
  const _ActivePartnerCard({required this.partner});

  final Partner partner;

  void _openAvatarViewer(BuildContext context) {
    if (partner.avatar == null) return;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog.fullscreen(
        backgroundColor: Colors.black87,
        child: GestureDetector(
          onTap: () => Navigator.of(dialogContext).pop(),
          child: InteractiveViewer(
            child: Center(child: Image.memory(partner.avatar!)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final alarms = ref.watch(alarmsProvider);
    final logs = ref.watch(alarmLogsProvider);
    final now = DateTime.now();

    final next = nextAlarmForPartner(alarms, partner.id, now);
    final nextWithin24h =
        next != null && !next.$2.isAfter(now.add(const Duration(hours: 24)));

    // Last fired message, or a preview of what the next alarm may say.
    final lastFired =
        (logs.where((l) => l.partnerId == partner.id).toList()
              ..sort((a, b) => b.firedAt.compareTo(a.firedAt)))
            .firstOrNull;
    final preview =
        lastFired?.messageSent ??
        (next == null
            ? null
            : next.$1.messages.isEmpty
            ? defaultAlarmMessage(partner.name)
            : next.$1.messages.first);

    final semanticsLabel = StringBuffer('Active partner: ${partner.name}')
      ..write(partner.variantName != null ? ', ${partner.variantName}' : '')
      ..write(
        next != null
            ? '. Next alarm at '
                  '${formatAlarmTime(context, next.$1.hour, next.$1.minute)}. '
                  '${repeatDaysLabel(next.$1.repeatDays)}'
            : '. No alarms set.',
      )
      ..write(preview != null ? ' Message preview: $preview' : '');

    return Semantics(
      label: semanticsLabel.toString(),
      container: true,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.primary, width: 2),
          boxShadow: [
            BoxShadow(
              color: colors.shadow,
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            GestureDetector(
              onTap: () => _openAvatarViewer(context),
              child: PartnerAvatar(partner: partner, size: 128, radius: 24),
            ),
            const SizedBox(height: 12),
            Text(
              partner.name,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: colors.text,
              ),
            ),
            if (partner.variantName != null)
              Text(
                partner.variantName!,
                style: TextStyle(fontSize: 14, color: colors.textMuted),
              ),
            const SizedBox(height: 6),
            RelationshipBadge(partner: partner),
            const SizedBox(height: 12),
            if (next != null)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (nextWithin24h) ...[
                    const PulsingDot(),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    'Next alarm:',
                    style: TextStyle(fontSize: 13, color: colors.textMuted),
                  ),
                  const SizedBox(width: 8),
                  AlarmTimeBadge(hour: next.$1.hour, minute: next.$1.minute),
                ],
              )
            else
              Text(
                'No alarms set.',
                style: TextStyle(
                  fontSize: 13,
                  fontStyle: FontStyle.italic,
                  color: colors.textMuted,
                ),
              ),
            if (preview != null) ...[
              const SizedBox(height: 8),
              Text(
                '"$preview"',
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontStyle: FontStyle.italic,
                  color: colors.textMuted,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () =>
                        context.push('/partner/${partner.id}/alarms'),
                    child: const Text('Alarms'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () =>
                        context.push('/partner/${partner.id}/message'),
                    child: const Text('Message'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => context.push('/partner/${partner.id}'),
                    child: const Text('Profile'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ConstellationRow extends ConsumerWidget {
  const _ConstellationRow({required this.partners, required this.activeId});

  final List<Partner> partners;
  final int activeId;

  void _showContextMenu(BuildContext context, Partner partner) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        final colors = Theme.of(sheetContext).extension<TeraColors>()!;
        return Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.alarm_add),
                title: const Text('Set Alarm'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  context.push('/partner/${partner.id}/alarms');
                },
              ),
              ListTile(
                leading: const Icon(Icons.send_outlined),
                title: const Text('Send Message'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  context.push('/partner/${partner.id}/message');
                },
              ),
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('View Profile'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  context.push('/partner/${partner.id}');
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alarms = ref.watch(alarmsProvider);
    return Semantics(
      label: 'Your constellation. ${partners.length} '
          'partner${partners.length == 1 ? '' : 's'}.',
      child: SizedBox(
        height: 118,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: partners.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            final partner = partners[index];
            return _ConstellationMiniCard(
              partner: partner,
              isActive: partner.id == activeId,
              hasAlarm: partnerHasActiveAlarm(alarms, partner.id),
              onTap: () => ref
                  .read(activePartnerOverrideProvider.notifier)
                  .select(partner.id),
              onLongPress: () => _showContextMenu(context, partner),
            );
          },
        ),
      ),
    );
  }
}

class _ConstellationMiniCard extends StatelessWidget {
  const _ConstellationMiniCard({
    required this.partner,
    required this.isActive,
    required this.hasAlarm,
    required this.onTap,
    required this.onLongPress,
  });

  final Partner partner;
  final bool isActive;
  final bool hasAlarm;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Semantics(
      button: true,
      selected: isActive,
      label:
          '${partner.name}'
          '${partner.variantName != null ? ', ${partner.variantName}' : ''}'
          '${hasAlarm ? '. ${partner.name} has active alarms.' : ''}'
          ' Double-tap to make active.',
      child: AnimatedScale(
        scale: isActive ? 1.05 : 1.0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        child: SizedBox(
          width: 80,
          height: 110,
          child: Material(
            color: isActive
                ? colors.surface
                : colors.surface.withValues(alpha: 0.8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: isActive ? colors.primary : colors.border,
                width: isActive ? 2 : 1,
              ),
            ),
            child: InkWell(
              onTap: onTap,
              onLongPress: onLongPress,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    PartnerAvatar(partner: partner, size: 48, radius: 12),
                    const SizedBox(height: 4),
                    Text(
                      partner.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: colors.text,
                      ),
                    ),
                    if (partner.variantName != null)
                      Text(
                        partner.variantName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          color: colors.textMuted,
                        ),
                      ),
                    if (hasAlarm) ...[
                      const SizedBox(height: 4),
                      const PulsingDot(size: 6),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentWakes extends ConsumerWidget {
  const _RecentWakes();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final wakes = ref.watch(recentWakesProvider);
    final partners = ref.watch(partnersProvider);

    if (wakes.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          'No wakes yet. When an alarm fires, it will appear here.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: colors.textMuted),
        ),
      );
    }

    return Column(
      children: [
        for (final log in wakes)
          if (partners.where((p) => p.id == log.partnerId).firstOrNull
              case final Partner partner)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _WakeEntry(log: log, partner: partner),
            ),
      ],
    );
  }
}

class _WakeEntry extends ConsumerWidget {
  const _WakeEntry({required this.log, required this.partner});

  final AlarmLog log;
  final Partner partner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Dismissible(
      key: ValueKey('wake-${log.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: colors.error.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(Icons.delete_outline, color: colors.text),
      ),
      confirmDismiss: (_) => showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          content: const Text(
            'Remove this wake from history? The alarm itself is not affected.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Remove'),
            ),
          ],
        ),
      ),
      onDismissed: (_) =>
          ref.read(alarmLogsProvider.notifier).delete(log.id),
      child: Card(
        child: InkWell(
          onTap: () => context.push('/partner/${partner.id}/alarms'),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatAlarmTime(
                        context,
                        log.firedAt.hour,
                        log.firedAt.minute,
                      ),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: colors.text,
                      ),
                    ),
                    Text(
                      formatWakeDate(log.firedAt, DateTime.now()),
                      style: TextStyle(fontSize: 12, color: colors.textMuted),
                    ),
                  ],
                ),
                const SizedBox(width: 12),
                PartnerAvatar(partner: partner, size: 32, radius: 8),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        partnerDisplayLabel(partner),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colors.text,
                        ),
                      ),
                      Text(
                        '"${log.messageSent}"',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontStyle: FontStyle.italic,
                          color: colors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      WakeStatusPill(log: log),
                    ],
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

/// Empty state — no partners yet (spec § I.B).
class _EmptyDashboard extends ConsumerWidget {
  const _EmptyDashboard({required this.username});

  final String username;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Expanded(
                  child: Card(
                    child: LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  greetingFor(DateTime.now(), username),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                    color: colors.text,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                const Text(
                                  '\u{1F30C}',
                                  style: TextStyle(fontSize: 44),
                                ),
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
                                  'Add a partner to set alarms, build '
                                  'worlds, and write lore.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: colors.textMuted,
                                  ),
                                ),
                                const SizedBox(height: 24),
                                // Equal visual weight — no emphasis on any one.
                                OutlinedButton(
                                  onPressed: () => context.push('/partner/new'),
                                  child: const Text('+ Add Partner'),
                                ),
                                const SizedBox(height: 10),
                                OutlinedButton(
                                  onPressed: () => context.push('/world/new'),
                                  child: const Text('+ Add World'),
                                ),
                                const SizedBox(height: 10),
                                OutlinedButton(
                                  onPressed: () => context.push('/lore/new'),
                                  child: const Text('+ Add Lore'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '\u{1F4A1} Tip: You can import a backup later.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
              ],
            ).animate().fadeIn(duration: 350.ms, curve: Curves.easeOut),
          ),
        ),
      ),
    );
  }
}

/// Placeholder empty state for hubs that don't exist yet (Worlds, Lore).
class GentleEmptyPage extends StatelessWidget {
  const GentleEmptyPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('\u{1F30C}', style: TextStyle(fontSize: 44)),
          const SizedBox(height: 16),
          Text(
            'Your world is empty.',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: colors.text,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Add a partner, a world, or a lore when you are ready.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: colors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// Glassmorphism settings sheet — palette can be changed after onboarding.
class _SettingsSheet extends ConsumerWidget {
  const _SettingsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final profile = ref.watch(profileProvider);
    final proxy = ref.watch(proxySettingsProvider);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          color: colors.glass,
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Notifications',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: colors.text,
                  ),
                ),
                const SizedBox(height: 4),
                Material(
                  // The glass sheet paints via a ColoredBox; ListTiles need
                  // a Material ancestor to draw their ink on.
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    value: profile?.notificationsEnabled ?? false,
                    onChanged: (enabled) async {
                      if (enabled) {
                        final granted = await ref
                            .read(notificationServiceProvider)
                            .requestPermission();
                        if (!granted) {
                          if (context.mounted) {
                            showTeraToast(
                              context,
                              'Notifications are blocked in system '
                              'settings.',
                            );
                          }
                          return;
                        }
                      }
                      ref
                          .read(profileProvider.notifier)
                          .setNotificationsEnabled(enabled);
                    },
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Wake-up messages',
                      style: TextStyle(fontSize: 14, color: colors.text),
                    ),
                    subtitle: Text(
                      'Allow your partners to wake you with alarms and '
                      'messages.',
                      style: TextStyle(fontSize: 12, color: colors.textMuted),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Divider(color: colors.border),
                const SizedBox(height: 20),
                Text(
                  'Choose your palette',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: colors.text,
                  ),
                ),
                const SizedBox(height: 16),
                SegmentedButton<AppTheme>(
                  segments: const [
                    ButtonSegment(
                      value: AppTheme.roseQuartz,
                      label: Text('\u{1F338} Rose Quartz'),
                    ),
                    ButtonSegment(
                      value: AppTheme.sapphireMist,
                      label: Text('\u{1F4A0} Sapphire Mist'),
                    ),
                  ],
                  selected: {profile?.appTheme ?? AppTheme.sapphireMist},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) => ref
                      .read(profileProvider.notifier)
                      .setTheme(selection.first),
                ),
                const SizedBox(height: 20),
                Divider(color: colors.border),
                const SizedBox(height: 20),
                Text(
                  'Network',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: colors.text,
                  ),
                ),
                const SizedBox(height: 4),
                Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.lan_outlined, color: colors.primary),
                    title: Text(
                      'Proxy',
                      style: TextStyle(fontSize: 14, color: colors.text),
                    ),
                    subtitle: Text(
                      proxy.isUsable
                          ? 'AI requests go through ${proxy.authority}.'
                          : 'AI requests connect directly.',
                      style: TextStyle(fontSize: 12, color: colors.textMuted),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      // Grab the router before the sheet's context is torn
                      // down by the pop.
                      final router = GoRouter.of(context);
                      Navigator.of(context).pop();
                      router.push('/settings/proxy');
                    },
                  ),
                ),
                const SizedBox(height: 12),
                Divider(color: colors.border),
                const SizedBox(height: 20),
                Text(
                  'Characters',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: colors.text,
                  ),
                ),
                const SizedBox(height: 4),
                Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.swap_horiz_outlined,
                      color: colors.primary,
                    ),
                    title: Text(
                      'Transfer',
                      style: TextStyle(fontSize: 14, color: colors.text),
                    ),
                    subtitle: Text(
                      'Send partners to another character app, or bring '
                      'some in.',
                      style: TextStyle(fontSize: 12, color: colors.textMuted),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      // Grab the router before the sheet's context is torn
                      // down by the pop.
                      final router = GoRouter.of(context);
                      Navigator.of(context).pop();
                      router.push('/settings/transfer');
                    },
                  ),
                ),
                const SizedBox(height: 12),
                Divider(color: colors.border),
                const SizedBox(height: 20),
                Text(
                  'Backup & Restore',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: colors.text,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Save everything — partners, worlds, lore, alarms, and '
                  'messages — to a .trbz file, or restore from one. Restoring '
                  'replaces all current data.',
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.upload_file_outlined, size: 18),
                        label: const Text('Export'),
                        onPressed: () => _exportBackup(context, ref),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.download_outlined, size: 18),
                        label: const Text('Import'),
                        onPressed: () => _importBackup(context, ref),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool get _isMobile => Platform.isAndroid || Platform.isIOS;

  Future<void> _exportBackup(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await ref.read(backupServiceProvider).exportArchive();
      final stamp = DateTime.now()
          .toIso8601String()
          .split('T')
          .first
          .replaceAll('-', '');
      final outPath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Tera backup',
        fileName: 'tera-backup-$stamp.$trbzExtension',
        type: FileType.custom,
        allowedExtensions: const [trbzExtension],
        // On mobile FilePicker writes the bytes itself; on desktop it returns
        // a path for us to write to.
        bytes: _isMobile ? bytes : null,
      );
      if (outPath == null) return; // user cancelled
      if (!_isMobile) {
        await File(outPath).writeAsBytes(bytes, flush: true);
      }
      if (!context.mounted) return;
      _teraToast(messenger, context, 'Backup saved.', success: true);
    } catch (e) {
      if (!context.mounted) return;
      _teraToast(messenger, context, 'Export failed: $e');
    }
  }

  Future<void> _importBackup(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picked = await FilePicker.platform.pickFiles(
        dialogTitle: 'Choose a Tera backup',
        type: FileType.custom,
        allowedExtensions: const [trbzExtension],
        withData: true,
      );
      if (picked == null) return; // user cancelled
      final file = picked.files.single;
      final bytes =
          file.bytes ??
          (file.path != null ? await File(file.path!).readAsBytes() : null);
      if (bytes == null) {
        if (!context.mounted) return;
        _teraToast(messenger, context, 'Could not read that file.');
        return;
      }

      final service = ref.read(backupServiceProvider);
      final manifest = service.inspect(bytes); // throws if not a Tera backup

      if (!context.mounted) return;
      final confirmed = await _confirmRestore(context, manifest);
      if (confirmed != true) return;

      await service.importArchive(bytes);
      reloadAfterImport(ref);
      if (!context.mounted) return;
      Navigator.of(context).pop(); // close the settings sheet
      _teraToast(messenger, context, 'Backup restored.', success: true);
    } on FormatException catch (e) {
      if (!context.mounted) return;
      _teraToast(messenger, context, e.message);
    } catch (e) {
      if (!context.mounted) return;
      _teraToast(messenger, context, 'Import failed: $e');
    }
  }

}

Future<bool?> _confirmRestore(BuildContext context, BackupManifest manifest) {
  final colors = Theme.of(context).extension<TeraColors>()!;
  final summary = manifest.counts.entries
      .where((e) => e.value > 0)
      .map((e) => '${e.value} ${e.key}')
      .join(', ');
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Restore this backup?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            summary.isEmpty ? 'An empty backup.' : 'Contains: $summary.',
            style: TextStyle(color: colors.text),
          ),
          const SizedBox(height: 8),
          Text(
            'Saved ${formatAnniversary(manifest.createdAt, withYear: true)} '
            'by Tera ${manifest.appVersion}.',
            style: TextStyle(fontSize: 12, color: colors.textMuted),
          ),
          const SizedBox(height: 12),
          Text(
            'This replaces everything currently in the app. This cannot be '
            'undone.',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: colors.text,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Restore'),
        ),
      ],
    ),
  );
}

void _teraToast(
  ScaffoldMessengerState messenger,
  BuildContext context,
  String message, {
  bool success = false,
}) {
  final colors = Theme.of(context).extension<TeraColors>()!;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 3),
        backgroundColor: success ? colors.success : null,
      ),
    );
}

/// Restores a `.trbz` that arrived from outside the app — tapped in a file
/// manager rather than chosen through the picker.
///
/// Same confirmation as the settings sheet's own import: a backup replaces
/// everything, so it never happens because of a single tap somewhere else.
Future<void> _restoreBackupFromPath(
  BuildContext context,
  WidgetRef ref,
  String path,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final bytes = await File(path).readAsBytes();
    final service = ref.read(backupServiceProvider);
    final manifest = service.inspect(bytes); // throws if this isn't ours

    if (!context.mounted) return;
    final confirmed = await _confirmRestore(context, manifest);
    if (confirmed != true) return;

    await service.importArchive(bytes);
    reloadAfterImport(ref);
    if (!context.mounted) return;
    _teraToast(messenger, context, 'Backup restored.', success: true);
  } on FormatException catch (e) {
    if (!context.mounted) return;
    _teraToast(messenger, context, e.message);
  } catch (e) {
    if (!context.mounted) return;
    _teraToast(messenger, context, 'Restore failed: $e');
  }
}


