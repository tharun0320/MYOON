import '../../domain/repositories/recent_searches_repository.dart';

/// Preserves original trim/deduplicate/newest-first/max-ten history behavior.
/// Preview history lasts only for this application process, without a plugin.
class MemoryRecentSearchesRepository implements RecentSearchesRepository {
  static const maxRecentSearches = 10;
  final Map<String, List<String>> _items = {};
  String _key(String? userId) =>
      userId?.trim().isNotEmpty == true ? userId!.trim() : 'guest';
  @override
  Future<List<String>> getRecentSearches(String? userId) async =>
      List.unmodifiable(_items[_key(userId)] ?? const <String>[]);
  @override
  Future<List<String>> addSearch(String query, String? userId) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return getRecentSearches(userId);
    final current = await getRecentSearches(userId);
    _items[_key(userId)] = [
      trimmed,
      ...current.where((s) => s.toLowerCase() != trimmed.toLowerCase()),
    ].take(maxRecentSearches).toList();
    return getRecentSearches(userId);
  }

  @override
  Future<List<String>> removeSearch(String query, String? userId) async {
    final current = await getRecentSearches(userId);
    _items[_key(userId)] = current
        .where((s) => s.toLowerCase() != query.trim().toLowerCase())
        .toList();
    return getRecentSearches(userId);
  }

  @override
  Future<void> clearAll(String? userId) async => _items.remove(_key(userId));
}
