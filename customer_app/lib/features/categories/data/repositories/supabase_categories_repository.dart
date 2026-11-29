import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/errors/app_error.dart';
import '../../../home/data/repositories/supabase_home_repository.dart';
import '../../domain/models/category_card_model.dart';
import '../../domain/repositories/categories_repository.dart';

/// Reads the published rows of `public.categories`, which Home's `get_home`
/// and Search's `search_catalog` already use. Row-level security exposes
/// active categories only; the "All Items" row (fashion group `all`) is not a
/// browsing card. No new RPC: a bounded, ordered select is sufficient.
typedef CategoriesQuery = Future<List<Map<String, dynamic>>> Function();

class SupabaseCategoriesRepository implements CategoriesRepository {
  SupabaseCategoriesRepository(
    this._query, {
    this.timeout = const Duration(seconds: 10),
  });

  SupabaseCategoriesRepository.client(
    SupabaseClient client, {
    Duration timeout = const Duration(seconds: 10),
  }) : this(
         () => client
             .from('categories')
             .select('id, name, slug, fashion_group, image_url, display_order')
             .neq('fashion_group', 'all')
             // postgrest-dart orders descending unless told otherwise.
             .order('display_order', ascending: true)
             .order('id', ascending: true)
             .limit(maxCategories),
         timeout: timeout,
       );

  static const maxCategories = 50;

  final CategoriesQuery _query;
  final Duration timeout;

  @override
  Future<List<CategoryCardModel>> getCategories() async {
    try {
      final rows = [...await _query().timeout(timeout)];
      // The catalog's display order decides the grid, ties by id.
      int order(Map<String, dynamic> row) =>
          (row['display_order'] as num?)?.toInt() ?? 0;
      rows.sort((a, b) {
        final byOrder = order(a).compareTo(order(b));
        return byOrder != 0 ? byOrder : '${a['id']}'.compareTo('${b['id']}');
      });
      return [
        for (final row in rows)
          if (row['fashion_group'] != 'all')
            ?CategoryCardModel.fromCatalogRow(row),
      ];
    } on PostgrestException catch (error) {
      throw SupabaseHomeRepository.mapPostgrestError(error);
    } on TimeoutException {
      throw const AppError(
        AppErrorKind.timeout,
        causeType: 'CategoriesTimeout',
      );
    } catch (error) {
      throw AppError.from(error);
    }
  }
}
