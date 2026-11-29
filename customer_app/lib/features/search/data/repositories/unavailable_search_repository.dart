import '../../../../core/errors/app_error.dart';
import '../../domain/models/search_cancellation.dart';
import '../../domain/models/search_page_model.dart';
import '../../domain/models/search_suggestion_model.dart';
import '../../domain/models/store_filters.dart';
import '../../domain/repositories/search_repository.dart';

/// Release-safe stand-in used when no live catalog is configured. It never
/// returns synthetic data: every call fails with a controlled
/// [AppErrorKind.serviceUnavailable] that screens render as an error state.
class UnavailableSearchRepository implements SearchRepository {
  const UnavailableSearchRepository();

  static const _error = AppError(
    AppErrorKind.serviceUnavailable,
    causeType: 'CatalogNotConfigured',
  );

  @override
  Future<List<SearchSuggestionItem>> getSuggestions({
    required String query,
    SearchCancellation? cancelToken,
    double? lat,
    double? lng,
    double? radiusKm,
    String? storeId,
    String? categoryId,
    String? fashionGroup,
    int limit = 8,
  }) => Future.error(_error);

  @override
  Future<SearchPageModel> searchProducts({
    String? search,
    String? cursor,
    int limit = 20,
    String sort = 'recommended',
    double? lat,
    double? lng,
    double? radiusKm,
    String? storeId,
    String? categoryId,
    String? fashionGroup,
    List<String>? categoryIds,
    List<String>? fashionGroups,
    double? minRating,
    bool? openStoresOnly,
    List<String>? brands,
    String? minPrice,
    String? maxPrice,
    List<String>? sizes,
    List<String>? colors,
    bool? inStockOnly,
    bool includeFacets = false,
    SearchCancellation? cancelToken,
  }) => Future.error(_error);

  @override
  Future<StoreSearchPage> searchStores({
    String? search,
    double? lat,
    double? lng,
    StoreFilters filters = const StoreFilters(),
    int offset = 0,
    int limit = 20,
    bool includeFacets = false,
    SearchCancellation? cancelToken,
  }) => Future.error(_error);
}
