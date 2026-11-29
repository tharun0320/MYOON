import 'package:flutter/foundation.dart';

enum NotificationCategory { general, order, product, account }

enum NotificationTarget { product, order }

class InboxNotification {
  const InboxNotification({
    required this.id,
    required this.title,
    required this.description,
    this.category = NotificationCategory.general,
    this.timestamp,
    this.read = false,
    this.target,
    this.targetId,
  });
  final String id, title, description;
  final NotificationCategory category;
  final DateTime? timestamp;
  final bool read;
  final NotificationTarget? target;
  final String? targetId;
  InboxNotification markRead() => InboxNotification(
    id: id,
    title: title,
    description: description,
    category: category,
    timestamp: timestamp,
    read: true,
    target: target,
    targetId: targetId,
  );
}

class NotificationPage {
  NotificationPage(Iterable<InboxNotification> entries, {this.nextCursor})
    : entries = List.unmodifiable(entries);
  final List<InboxNotification> entries;
  final String? nextCursor;
}

abstract interface class NotificationRepository {
  Future<NotificationPage> fetchPage({String? cursor, int limit = 25});

  /// Marks only explicitly supplied known IDs; no claim about unseen pages.
  Future<void> markRead(Set<String> ids);
}

/// Local history adapter only. Default has no records or delivery mechanism.
class MemoryNotificationRepository implements NotificationRepository {
  MemoryNotificationRepository([
    Iterable<InboxNotification> entries = const [],
  ]) {
    for (final entry in entries) {
      if (entry.id.trim().isEmpty || _entries.containsKey(entry.id)) {
        throw ArgumentError('Invalid notification identity');
      }
      _entries[entry.id] = entry;
    }
  }
  final _entries = <String, InboxNotification>{};
  @override
  Future<NotificationPage> fetchPage({String? cursor, int limit = 25}) async {
    if (limit < 1 || limit > 100) throw ArgumentError('Invalid page size');
    final sorted = _entries.values.toList()
      ..sort((a, b) {
        final time = a.timestamp == null
            ? (b.timestamp == null ? 0 : 1)
            : b.timestamp == null
            ? -1
            : b.timestamp!.compareTo(a.timestamp!);
        return time == 0 ? a.id.compareTo(b.id) : time;
      });
    final start = cursor == null ? 0 : int.parse(cursor);
    if (start < 0 || start > sorted.length) {
      throw ArgumentError('Invalid cursor');
    }
    final end = (start + limit).clamp(0, sorted.length);
    return NotificationPage(
      sorted.sublist(start, end),
      nextCursor: end < sorted.length ? '$end' : null,
    );
  }

  @override
  Future<void> markRead(Set<String> ids) async {
    for (final id in ids) {
      final entry = _entries[id];
      if (entry != null) _entries[id] = entry.markRead();
    }
  }
}

/// Explicit debug-only layout fixtures, never purchase/delivery/account claims.
NotificationRepository notificationPreviewRepository() {
  if (!kDebugMode) throw UnsupportedError('Notification preview is debug-only');
  return MemoryNotificationRepository(
    List.generate(
      60,
      (index) => InboxNotification(
        id: 'layout-${index.toString().padLeft(3, '0')}',
        category: NotificationCategory
            .values[index % NotificationCategory.values.length],
        title: 'Sample layout item ${index + 1}',
        description: 'Development fixture for notification wrapping and scrolling. No event was delivered or account activity recorded.',
        read: index % 3 == 0,
      ),
    ),
  );
}
