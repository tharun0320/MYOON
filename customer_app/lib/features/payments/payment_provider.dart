import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../orders/presentation/providers/orders_access_provider.dart';
import '../checkout/data/supabase_checkout_quote_repository.dart';
import 'payment_repository.dart';

final paymentPreviewAllowedProvider = Provider<bool>(
  (ref) => kDebugMode && ref.watch(ordersPreviewAllowedProvider),
);
final paymentScenarioProvider =
    NotifierProvider<PaymentScenarioController, PaymentScenario>(
      PaymentScenarioController.new,
    );

// Notifier follows the project's Riverpod 3 pattern; no global gateway session.
class PaymentScenarioController extends Notifier<PaymentScenario> {
  @override
  PaymentScenario build() => PaymentScenario.success;
  void select(PaymentScenario value) => state = value;
}

final paymentRepositoryProvider = Provider.autoDispose<PaymentRepository?>((
  ref,
) {
  if (!ref.watch(paymentPreviewAllowedProvider)) return null;
  ref.watch(ordersAccountProvider);
  return OfflinePaymentRepository(scenario: ref.watch(paymentScenarioProvider));
});
final paymentPreviewProvider = AsyncNotifierProvider.autoDispose
    .family<PaymentPreviewController, PaymentSnapshot?, String>(
      PaymentPreviewController.new,
      retry: (count, error) => null,
    );

class PaymentPreviewController extends AsyncNotifier<PaymentSnapshot?> {
  PaymentPreviewController(this.storeId);
  final String storeId;
  int _generation = 0;
  bool _busy = false;
  String? _requestId;
  PaymentMethod? _method;
  @override
  PaymentSnapshot? build() {
    ref.watch(paymentRepositoryProvider);
    ref.watch(ordersAccountProvider);
    _generation++;
    _busy = false;
    _requestId = null;
    _method = null;
    ref.onDispose(() => _generation++);
    return null;
  }

  Future<void> start(PaymentMethod method) => _run((repo) {
    if (_method != method) {
      _requestId = null;
      _method = method;
    }
    _requestId ??= SupabaseCheckoutQuoteRepository.generateRequestId();
    return repo.initiate(
      quoteId: 'offline-quote-$storeId',
      requestId: _requestId!,
      method: method,
    );
  });
  Future<void> refresh() => _existing((r, id) => r.refresh(id));
  Future<void> retry() =>
      _method == null ? Future<void>.value() : start(_method!);
  Future<void> callback() => _existing((r, id) => r.clientCallback(id));
  Future<void> cancel() => _existing((r, id) => r.cancel(id));
  Future<void> _existing(
    Future<PaymentSnapshot> Function(PaymentRepository, String) f,
  ) async {
    final a = state.asData?.value;
    if (a == null) return;
    await _run((r) => f(r, a.id));
  }

  Future<void> _run(
    Future<PaymentSnapshot> Function(PaymentRepository) action,
  ) async {
    if (_busy) return;
    final repo = ref.read(paymentRepositoryProvider);
    if (repo == null || !ref.read(paymentPreviewAllowedProvider)) {
      throw const PaymentFailure();
    }
    _busy = true;
    final generation = _generation;
    state = const AsyncLoading();
    try {
      final a = await action(repo);
      if (ref.mounted &&
          generation == _generation &&
          ref.read(paymentPreviewAllowedProvider)) {
        state = AsyncData(a);
      }
    } catch (_) {
      if (ref.mounted && generation == _generation) {
        state = AsyncError(const PaymentFailure(), StackTrace.empty);
      }
    } finally {
      if (generation == _generation) _busy = false;
    }
  }
}
