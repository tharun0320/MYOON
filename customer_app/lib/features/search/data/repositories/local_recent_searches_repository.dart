import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/repositories/recent_searches_repository.dart';

/// Recent searches kept on this device only (newest first, max ten, per
/// signed-in user or guest). Never sent to the backend or written to logs.
///
/// Changes apply to the in-session list immediately and are saved in the
/// background, so searching never waits on device storage; when storage is
/// unavailable the list simply lasts for this app session.
class LocalRecentSearchesRepository implements RecentSearchesRepository {
  LocalRecentSearchesRepository({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  static const maxRecentSearches = 10;

  final Future<SharedPreferences> Function() _prefs;
  final Map<String, List<String>> _items = {};
  final Map<String, Future<void>> _restoring = {};
  final Map<String, Set<String>> _removedBeforeRestore = {};
  final Set<String> _clearedBeforeRestore = {};
  final Set<String> _restored = {};

  static String storageKey(String? userId) =>
      'myoon.recent_searches.${_owner(userId)}';
  static String _owner(String? userId) =>
      userId?.trim().isNotEmpty == true ? userId!.trim() : 'guest';

  static List<String> _merge(Iterable<String> newer, Iterable<String> older) {
    final seen = <String>{};
    return [
      for (final term in [...newer, ...older])
        if (term.trim().isNotEmpty && seen.add(term.trim().toLowerCase()))
          term.trim(),
    ].take(maxRecentSearches).toList();
  }

  Future<SharedPreferences?> _storage() async {
    try {
      return await _prefs();
    } catch (_) {
      return null;
    }
  }

  /// Loads the saved list once, behind anything added this session.
  Future<void> _restore(String? userId) {
    final key = _owner(userId);
    return _restoring.putIfAbsent(key, () async {
      final saved =
          (await _storage())?.getStringList(storageKey(userId)) ??
          const <String>[];
      final removed = _removedBeforeRestore.remove(key) ?? const <String>{};
      _items[key] = _merge(
        _items[key] ?? const <String>[],
        _clearedBeforeRestore.remove(key)
            ? const <String>[]
            : saved.where((s) => !removed.contains(s.trim().toLowerCase())),
      );
      _restored.add(key);
    });
  }

  void _persist(String? userId) {
    unawaited(() async {
      try {
        await _restore(userId);
        final items = _items[_owner(userId)] ?? const <String>[];
        final storage = await _storage();
        if (items.isEmpty) {
          await storage?.remove(storageKey(userId));
        } else {
          await storage?.setStringList(storageKey(userId), items);
        }
      } catch (_) {
        // The in-session list stays correct; storage errors are not shown.
      }
    }());
  }

  List<String> _current(String? userId) =>
      List.unmodifiable(_items[_owner(userId)] ?? const <String>[]);

  @override
  Future<List<String>> getRecentSearches(String? userId) async {
    await _restore(userId);
    return _current(userId);
  }

  @override
  Future<List<String>> addSearch(String query, String? userId) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return _current(userId);
    final key = _owner(userId);
    _removedBeforeRestore[key]?.remove(trimmed.toLowerCase());
    _items[key] = _merge([trimmed], _items[key] ?? const <String>[]);
    _persist(userId);
    return _current(userId);
  }

  @override
  Future<List<String>> removeSearch(String query, String? userId) async {
    final key = _owner(userId);
    final term = query.trim().toLowerCase();
    if (!_restored.contains(key)) {
      (_removedBeforeRestore[key] ??= {}).add(term);
    }
    _items[key] = [
      for (final s in _items[key] ?? const <String>[])
        if (s.toLowerCase() != term) s,
    ];
    _persist(userId);
    return _current(userId);
  }

  @override
  Future<void> clearAll(String? userId) async {
    final key = _owner(userId);
    if (!_restored.contains(key)) _clearedBeforeRestore.add(key);
    _items.remove(key);
    _persist(userId);
  }
}
