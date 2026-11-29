import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/errors/app_error.dart';
import '../models/home_data.dart';
import 'home_repository.dart';

/// Signature of the one read-only call Home needs; production passes
/// `SupabaseClient.rpc`, tests pass a fake.
typedef HomeRpc = Future<Object?> Function(
  String function,
  Map<String, Object?> params,
);

/// Home from the development backend's `public.get_home` function
/// (supabase/proposals/002_home_catalog.sql). Public catalog data only, read
/// under row-level security with the publishable key; no secrets in the app.
class SupabaseHomeRepository implements HomeRepository {
  SupabaseHomeRepository(
    this._rpc, {
    this.timeout = const Duration(seconds: 10),
  });

  SupabaseHomeRepository.client(
    SupabaseClient client, {
    Duration timeout = const Duration(seconds: 10),
  }) : this(
         (function, params) => client.rpc(function, params: params),
         timeout: timeout,
       );

  final HomeRpc _rpc;
  final Duration timeout;

  @override
  Future<HomeData> getHomeData({
    double? lat,
    double? lng,
    String? fashionGroup,
  }) async {
    // Only send a complete, finite coordinate pair; otherwise no distance.
    final hasPoint = lat != null && lng != null && lat.isFinite && lng.isFinite;
    try {
      final payload = await _rpc('get_home', {
        'p_lat': hasPoint ? lat : null,
        'p_lng': hasPoint ? lng : null,
        'p_fashion_group': fashionGroup == null || fashionGroup == 'all'
            ? null
            : fashionGroup,
      }).timeout(timeout);
      if (payload is! Map ||
          ![
            'banners',
            'categories',
            'nearbyStores',
            'featuredProducts',
          ].every((key) => payload[key] is List)) {
        throw const AppError(
          AppErrorKind.malformedResponse,
          causeType: 'HomePayload',
        );
      }
      return HomeData.fromJson(Map<String, dynamic>.from(payload));
    } on PostgrestException catch (error) {
      throw mapPostgrestError(error);
    } on TimeoutException {
      throw const AppError(AppErrorKind.timeout, causeType: 'HomeTimeout');
    } catch (error) {
      throw AppError.from(error);
    }
  }

  /// HTTP statuses map as usual; PostgREST's own codes (missing function,
  /// schema cache) mean the backend is not ready, not a customer problem.
  static AppError mapPostgrestError(PostgrestException error) {
    final code = error.code ?? '';
    final status = int.tryParse(code);
    if (status != null && status >= 100 && status < 600) {
      return AppError.fromStatus(status);
    }
    if (code.startsWith('PGRST')) {
      return const AppError(
        AppErrorKind.serviceUnavailable,
        causeType: 'PostgrestException',
      );
    }
    return const AppError(
      AppErrorKind.serverFailure,
      causeType: 'PostgrestException',
    );
  }
}
