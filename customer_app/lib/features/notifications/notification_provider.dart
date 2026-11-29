import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'notification_repository.dart';

final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => MemoryNotificationRepository(),
);
final notificationSampleRepositoryProvider = Provider<NotificationRepository>(
  (ref) => notificationPreviewRepository(),
);

class InboxState {
  InboxState({
    required this.ids,
    required this.items,
    this.cursor,
    this.loadingMore = false,
    this.pageError = false,
  });
  final List<String> ids;
  final Map<String, InboxNotification> items;
  final String? cursor;
  final bool loadingMore, pageError;
}

final notificationInboxProvider =
    AsyncNotifierProvider.family<NotificationInboxController, InboxState, bool>(
      NotificationInboxController.new,
    );

class NotificationInboxController extends AsyncNotifier<InboxState> {
  NotificationInboxController(this.preview);
  final bool preview;
  Future<void> _tail = Future.value();
  NotificationRepository get _repository => ref.read(
    preview
        ? notificationSampleRepositoryProvider
        : notificationRepositoryProvider,
  );
  @override
  Future<InboxState> build() async {
    if (preview && !kDebugMode) throw UnsupportedError('Preview unavailable');
    final page = await ref
        .watch(
          preview
              ? notificationSampleRepositoryProvider
              : notificationRepositoryProvider,
        )
        .fetchPage();
    return _merge(null, page);
  }

  InboxState _merge(InboxState? old, NotificationPage page) {
    final items = {...?old?.items};
    for (final entry in page.entries) {
      items.putIfAbsent(entry.id, () => entry);
    }
    return InboxState(
      ids: List.unmodifiable(items.keys),
      items: Map.unmodifiable(items),
      cursor: page.nextCursor,
    );
  }

  Future<void> loadMore() async {
    final old = state.asData?.value;
    if (old == null || old.cursor == null || old.loadingMore) return;
    state = AsyncData(
      InboxState(
        ids: old.ids,
        items: old.items,
        cursor: old.cursor,
        loadingMore: true,
      ),
    );
    try {
      final page = await _repository.fetchPage(cursor: old.cursor);
      if (ref.mounted) state = AsyncData(_merge(state.requireValue, page));
    } catch (_) {
      if (ref.mounted) {
        final current = state.requireValue;
        state = AsyncData(
          InboxState(
            ids: current.ids,
            items: current.items,
            cursor: old.cursor,
            pageError: true,
          ),
        );
      }
    }
  }

  Future<void> markRead(Set<String> ids) {
    final result = _tail.then((_) async {
      await future;
      final current = state.requireValue;
      final known = ids.where((id) => current.items[id]?.read == false).toSet();
      if (known.isEmpty) return;
      await _repository.markRead(known);
      if (!ref.mounted) return;
      final latest = state.requireValue;
      final items = {...latest.items};
      for (final id in known) {
        items[id] = items[id]!.markRead();
      }
      state = AsyncData(
        InboxState(
          ids: latest.ids,
          items: Map.unmodifiable(items),
          cursor: latest.cursor,
          loadingMore: latest.loadingMore,
          pageError: latest.pageError,
        ),
      );
    });
    _tail = result.then((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }
}
