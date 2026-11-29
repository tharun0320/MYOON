import 'notification_preferences.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../products/presentation/providers/product_providers.dart';
import '../orders/presentation/providers/orders_provider.dart';
import 'notification_provider.dart';
import 'notification_repository.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key, this.previewSamples = false});
  final bool previewSamples;
  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  bool _unread = false;
  NotificationCategory? _category;
  @override
  void initState() {
    super.initState();
    _unread = ref.read(inboxPreferencesProvider).startUnread;
  }

  bool get _sample => kDebugMode && widget.previewSamples;
  @override
  void didUpdateWidget(covariant NotificationsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.previewSamples != widget.previewSamples) {
      _unread = ref.read(inboxPreferencesProvider).startUnread;
      _category = null;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppBar(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      title: const Text(
        'Notifications',
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      ),
      actions: [
        IconButton(
          tooltip: 'Inbox preferences',
          onPressed: () => context.push('/notifications/preferences'),
          icon: const Icon(
            LucideIcons.slidersHorizontal,
            color: AppColors.secondary,
          ),
        ),
      ],
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () =>
            context.canPop() ? context.pop() : context.go('/account'),
        icon: const Icon(LucideIcons.chevronLeft),
      ),
    ),
    body: Column(
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .42,
          ),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _sample ? 'DEVELOPMENT PREVIEW · SAMPLE INBOX' : 'Inbox history · notification delivery is not connected',
                    style: TextStyle(
                      fontSize: 12,
                      color: _sample
                          ? AppColors.primaryDark
                          : AppColors.textBody,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('All'),
                        selected: !_unread,
                        onSelected: (_) => setState(() => _unread = false),
                      ),
                      ChoiceChip(
                        label: const Text('Unread'),
                        selected: _unread,
                        onSelected: (_) => setState(() => _unread = true),
                      ),
                    ],
                  ),
                  DropdownButton<String>(
                    isExpanded: true,
                    value: _category?.name ?? 'all',
                    hint: const Text('Notification category'),
                    items: [
                      const DropdownMenuItem(
                        value: 'all',
                        child: Text('All categories'),
                      ),
                      for (final category in NotificationCategory.values)
                        DropdownMenuItem(
                          value: category.name,
                          child: Text(
                            '${category.name[0].toUpperCase()}${category.name.substring(1)}',
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(
                      () => _category = value == null || value == 'all'
                          ? null
                          : NotificationCategory.values.byName(value),
                    ),
                  ),
                  Consumer(
                    builder: (context, ref, _) {
                      final unread = ref.watch(
                        notificationInboxProvider(_sample).select(
                          (state) => state.asData?.value.items.values
                              .where((entry) => !entry.read)
                              .length,
                        ),
                      );
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: unread == null || unread == 0
                              ? null
                              : () async {
                                  final ids = ref
                                      .read(notificationInboxProvider(_sample))
                                      .requireValue
                                      .ids
                                      .toSet();
                                  try {
                                    await ref
                                        .read(
                                          notificationInboxProvider(_sample)
                                              .notifier,
                                        )
                                        .markRead(ids);
                                  } catch (_) {
                                    if (context.mounted) {
                                      _notice(
                                        context,
                                        'Could not mark notifications read. Try again.',
                                      );
                                    }
                                  }
                                },
                          child: Text(
                            unread == null
                                ? 'Read actions unavailable'
                                : 'Mark all loaded as read ($unread unread)',
                          ),
                        ),
                      );
                    },
                  ),
                  const Text(
                    'Read changes are local to this session. Only loaded history is affected.',
                    style: TextStyle(fontSize: 12, color: AppColors.textBody),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: _NotificationList(
            sample: _sample,
            unreadOnly: _unread,
            category: _category,
          ),
        ),
      ],
    ),
  );
}

void _notice(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));

class _NotificationList extends ConsumerWidget {
  const _NotificationList({
    required this.sample,
    required this.unreadOnly,
    this.category,
  });
  final bool sample, unreadOnly;
  final NotificationCategory? category;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(
      notificationInboxProvider(sample)
          .select((value) => (loading: value.isLoading, error: value.hasError)),
    );
    if (status.loading) return const Center(child: CircularProgressIndicator());
    if (status.error) {
      return Center(
        child: TextButton(
          onPressed: () => ref.invalidate(notificationInboxProvider(sample)),
          child: const Text('Notifications unavailable · Retry'),
        ),
      );
    }
    final ids = ref.watch(
      notificationInboxProvider(sample).select((state) {
        final book = state.asData?.value;
        if (book == null) return const <String>[];
        return unreadOnly || category != null
            ? book.ids
                  .where(
                    (id) =>
                        (!unreadOnly || !book.items[id]!.read) &&
                        (category == null ||
                            book.items[id]!.category == category),
                  )
                  .toList()
            : book.ids;
      }),
    );
    return ListView.builder(
      key: PageStorageKey('notification-list-$sample-$unreadOnly-$category'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      itemCount: ids.length + 1,
      itemBuilder: (context, index) => index == ids.length
          ? Column(
              children: [
                if (ids.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Column(
                      children: [
                        const Icon(
                          LucideIcons.bell,
                          color: AppColors.secondary,
                          size: 36,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          unreadOnly
                              ? 'No unread notifications'
                              : category != null
                              ? 'No matching notifications'
                              : 'No notifications yet',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          unreadOnly
                              ? 'No unread items in loaded history.'
                              : category != null
                              ? 'No items in this category in loaded history.'
                              : 'There is no supplied history to show.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.textBody),
                        ),
                      ],
                    ),
                  ),
                Consumer(
                  builder: (context, ref, _) {
                    final footer = ref.watch(
                      notificationInboxProvider(sample).select(
                        (value) => (
                          cursor: value.asData?.value.cursor,
                          busy: value.asData?.value.loadingMore ?? false,
                          error: value.asData?.value.pageError ?? false,
                        ),
                      ),
                    );
                    if (footer.cursor == null) return const SizedBox.shrink();
                    return TextButton(
                      onPressed: footer.busy
                          ? null
                          : () => ref
                                .read(
                                  notificationInboxProvider(sample).notifier,
                                )
                                .loadMore(),
                      child: Text(
                        footer.busy
                            ? 'Loading…'
                            : footer.error
                            ? 'Could not load more · Retry'
                            : 'Load more history',
                      ),
                    );
                  },
                ),
              ],
            )
          : _NotificationRow(
              key: ValueKey(ids[index]),
              id: ids[index],
              navigationContext: context,
              sample: sample,
            ),
    );
  }
}

class _NotificationRow extends ConsumerWidget {
  const _NotificationRow({
    super.key,
    required this.id,
    required this.sample,
    required this.navigationContext,
  });
  final String id;
  final BuildContext navigationContext;
  final bool sample;
  Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    InboxNotification entry,
  ) async {
    try {
      final products = ref.read(productRepositoryProvider);
      final ordersRepository = ref.read(ordersRepositoryProvider);
      await ref.read(notificationInboxProvider(sample).notifier).markRead({id});
      final targetId = entry.targetId;
      String? path;
      if (targetId != null && targetId.trim().isNotEmpty) {
        switch (entry.target) {
          case NotificationTarget.product:
            if (await products.getById(targetId) != null) {
              path = '/product/${Uri.encodeComponent(targetId)}';
            }
          case NotificationTarget.order:
            final orders = await ordersRepository.getOrders();
            if (orders.any((order) => order.id == targetId)) {
              path = '/orders/${Uri.encodeComponent(targetId)}';
            }
          case null:
            break;
        }
      }
      if (!context.mounted) return;
      if (path == null) {
        _notice(
          context,
          'No available destination was supplied for this notification.',
        );
      } else {
        context.push(path);
      }
    } catch (_) {
      if (context.mounted) {
        _notice(context, 'Notification could not be opened. Please try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = ref.watch(
      notificationInboxProvider(sample)
          .select((value) => value.asData?.value.items[id]),
    );
    if (entry == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: entry.read ? AppColors.surface : AppColors.lavenderTint,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => _open(navigationContext, ref, entry),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      LucideIcons.bell,
                      color: AppColors.secondary,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        entry.title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (!entry.read)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Semantics(
                          label: 'Unread',
                          child: Icon(
                            Icons.circle,
                            size: 8,
                            color: AppColors.secondary,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  entry.description,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: AppColors.textBody,
                  ),
                ),
                if (entry.timestamp != null &&
                    ref.watch(
                      inboxPreferencesProvider.select(
                        (value) => value.showTimestamps,
                      ),
                    )) ...[
                  const SizedBox(height: 8),
                  Text(
                    DateFormat('d MMM y, HH:mm')
                        .format(entry.timestamp!.toLocal()),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textBody,
                    ),
                  ),
                ],
                if (!entry.read)
                  TextButton(
                    onPressed: () async {
                      try {
                        await ref
                            .read(notificationInboxProvider(sample).notifier)
                            .markRead({id});
                      } catch (_) {
                        if (context.mounted) {
                          _notice(context, 'Could not mark read. Try again.');
                        }
                      }
                    },
                    child: const Text('Mark as read'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
