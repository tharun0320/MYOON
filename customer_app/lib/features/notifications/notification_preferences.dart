import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../account/presentation/widgets/account_components.dart';

class InboxPreferences {
  const InboxPreferences({
    this.startUnread = false,
    this.showTimestamps = true,
  });
  final bool startUnread, showTimestamps;
}

final inboxPreferencesProvider =
    NotifierProvider<InboxPreferencesController, InboxPreferences>(
      InboxPreferencesController.new,
    );

class InboxPreferencesController extends Notifier<InboxPreferences> {
  @override
  InboxPreferences build() => const InboxPreferences();
  void setStartUnread(bool value) => state = InboxPreferences(
    startUnread: value,
    showTimestamps: state.showTimestamps,
  );
  void setShowTimestamps(bool value) => state = InboxPreferences(
    startUnread: state.startUnread,
    showTimestamps: value,
  );
}

/// Local display behavior only; no permission, subscription or delivery control.
class NotificationPreferencesScreen extends ConsumerWidget {
  const NotificationPreferencesScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(inboxPreferencesProvider);
    final controller = ref.read(inboxPreferencesProvider.notifier);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Inbox preferences',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/notifications'),
          icon: const Icon(LucideIcons.chevronLeft),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Local display settings only',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Changes last for this app session and reset when the app restarts. They do not change device permissions, push or SMS delivery, subscriptions or account settings.',
            style: TextStyle(
              fontSize: 13,
              height: 1.5,
              color: AppColors.textBody,
            ),
          ),
          const SizedBox(height: 24),
          AccountGroupCard(
            title: 'Inbox display',
            children: [
              Material(
                color: AppColors.surface,
                child: SwitchListTile(
                  activeThumbColor: AppColors.primary,
                  title: const Text('Start with Unread'),
                  subtitle: const Text(
                    'Applies the next time you open the inbox.',
                  ),
                  value: prefs.startUnread,
                  onChanged: controller.setStartUnread,
                ),
              ),
              const Divider(height: 1, color: AccountStyle.divider),
              Material(
                color: AppColors.surface,
                child: SwitchListTile(
                  activeThumbColor: AppColors.primary,
                  title: const Text('Show supplied timestamps'),
                  subtitle: const Text(
                    'Only dates present in notification data are shown.',
                  ),
                  value: prefs.showTimestamps,
                  onChanged: controller.setShowTimestamps,
                ),
              ),
            ],
          ),
          const Text(
            'Notification delivery is not connected.',
            style: TextStyle(fontSize: 13, color: AppColors.textBody),
          ),
        ],
      ),
    );
  }
}
