abstract interface class RecentSearchesRepository {
  Future<List<String>> getRecentSearches(String? userId);
  Future<List<String>> addSearch(String query, String? userId);
  Future<List<String>> removeSearch(String query, String? userId);
  Future<void> clearAll(String? userId);
}
