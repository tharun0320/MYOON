import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../addresses/presentation/address_provider.dart';
import '../../../addresses/domain/saved_address.dart';
import '../../../auth/domain/repositories/auth_repository.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../cart/presentation/providers/cart_controller.dart';
import '../../data/checkout_quote_config.dart';
import '../../data/checkout_quote_repository.dart';
import '../../data/supabase_checkout_quote_repository.dart';
import '../../domain/checkout_quote_models.dart';
import 'checkout_draft_provider.dart';

final checkoutQuoteBackendEnabledProvider = Provider<bool>(
  (ref) => CheckoutQuoteBackendConfig.enabled,
);

final checkoutQuoteRpcProvider = Provider<CheckoutQuoteRpc>(
  (ref) =>
      (function, params) =>
          Supabase.instance.client.rpc(function, params: params),
);

final checkoutQuoteRepositoryProvider = Provider<CheckoutQuoteRepository?>((
  ref,
) {
  final enabled = ref.watch(checkoutQuoteBackendEnabledProvider);
  final auth = ref.watch(authRepositoryProvider);
  final userId = ref.watch(addressIdentityProvider);

  if (!enabled || !auth.isConfigured || userId == null) {
    return null;
  }

  return SupabaseCheckoutQuoteRepository(
    rpc: ref.watch(checkoutQuoteRpcProvider),
    currentUserId: () => auth.currentUser?.id,
    userId: userId,
  );
});

final checkoutQuoteControllerProvider = AsyncNotifierProvider.autoDispose
    .family<CheckoutQuoteController, ServerCheckoutQuote?, String>(
      CheckoutQuoteController.new,
    );

class CheckoutQuoteController extends AsyncNotifier<ServerCheckoutQuote?> {
  CheckoutQuoteController(this.storeId);
  final String storeId;
  Timer? _expiry;
  int _generation = 0;
  bool _built = false;
  String? _binding;
  String? _requestId;
  ServerCheckoutQuote? _retained;
  bool _transportFailure = false;

  @override
  Future<ServerCheckoutQuote?> build() async {
    final generation = ++_generation;
    _expiry?.cancel();
    ref.onDispose(() {
      _expiry?.cancel();
      _generation++;
    });
    if (_built) {
      state = const AsyncData(null);
      state = const AsyncLoading();
    }
    _built = true;
    final enabled = ref.watch(checkoutQuoteBackendEnabledProvider);
    if (!enabled) return null;
    final repository = ref.watch(checkoutQuoteRepositoryProvider);
    final identity = ref.watch(addressIdentityProvider);
    if (repository == null) return null;
    final cartState = ref.watch(cartControllerProvider);
    final cart = cartState.activeStoreId == storeId
        ? cartState.stores
              .where((entry) => entry.storeId == storeId)
              .firstOrNull
        : null;
    final selection = ref.watch(
      checkoutDraftProvider(storeId).select(
        (draft) => (
          draft.savedAddressId,
          draft.address,
          draft.addressSelectionRevision,
        ),
      ),
    );
    final book = ref.watch(addressBookProvider);
    if (cartState.isLoading ||
        cartState.isInitializing ||
        cartState.loadError != null ||
        cart == null ||
        cart.summary.subtotal == null ||
        book.isLoading ||
        book.hasError) {
      return null;
    }
    final saved = book.value?.addresses
        .where((e) => e.id == selection.$1)
        .firstOrNull;
    // Snapshot equality detects edits to this UUID, including Line 2. It never
    // infers identity from text or falls back to the default saved address.
    if (saved == null ||
        !isCheckoutUuid(saved.id) ||
        selection.$2.errors.isNotEmpty ||
        !_sameAddress(saved.address, selection.$2)) {
      _forgetAttempt();
      return ServerCheckoutQuote(
        status: CheckoutQuoteStatus.addressRequired,
        storeId: storeId,
        reason: 'Please add or select a delivery address.',
      );
    }
    final binding = _inputBinding(identity, saved, selection.$3, cart);
    if (_binding != binding) {
      _forgetAttempt();
      _binding = binding;
    }
    _requestId ??= SupabaseCheckoutQuoteRepository.generateRequestId();
    return _fetch(
      repository,
      saved.id,
      identity,
      generation,
      revalidate: _retained?.isReady == true,
    );
  }

  String _inputBinding(
    String? identity,
    SavedAddress saved,
    int selectionRevision,
    StoreCart cart,
  ) {
    final address = saved.address;
    return jsonEncode([
      identity,
      storeId,
      saved.id,
      address.name,
      address.phone,
      address.line1,
      address.line2,
      address.city,
      address.region,
      address.postalCode,
      selectionRevision,
      for (final line in cart.lines)
        [
          line.selection.productId,
          line.selection.offerId,
          line.selection.variantId,
          line.quantity,
          line.unitPrice.currency,
          line.unitPrice.unitMinor,
        ],
    ]);
  }

  void _forgetAttempt() {
    _binding = null;
    _requestId = null;
    _retained = null;
    _transportFailure = false;
  }

  bool _current(
    CheckoutQuoteRepository repository,
    String? identity,
    int generation,
  ) =>
      ref.mounted &&
      generation == _generation &&
      identical(repository, ref.read(checkoutQuoteRepositoryProvider)) &&
      identity == ref.read(addressIdentityProvider);

  Future<ServerCheckoutQuote?> _fetch(
    CheckoutQuoteRepository repository,
    String addressId,
    String? identity,
    int generation, {
    required bool revalidate,
  }) async {
    final request = _requestId!;
    final previous = _retained;
    try {
      var quote = revalidate && previous != null
          ? await repository.revalidateQuote(
              quoteId: previous.quoteId!,
              storeId: storeId,
            )
          : await repository.getQuote(
              storeId: storeId,
              addressId: addressId,
              requestId: request,
            );
      // build() also owns a Riverpod Future. A late initial build must return
      // the already published current result, rather than publish null over a
      // newer manual refresh. Never return retained data during loading.
      if (!_current(repository, identity, generation)) {
        return ref.mounted && !state.isLoading ? state.value : null;
      }
      _transportFailure = false;
      if (quote.status == CheckoutQuoteStatus.ready &&
          (!quote.isReady ||
              !quote.matches(
                expectedStoreId: storeId,
                expectedAddressId: addressId,
                expectedRequestId: request,
                expectedQuoteId: revalidate ? previous?.quoteId : null,
              ))) {
        quote = ServerCheckoutQuote(
          status: CheckoutQuoteStatus.quoteInvalidated,
          storeId: storeId,
        );
      }
      _retained = quote.isReady ? quote : null;
      _expiry?.cancel();
      if (quote.isReady) {
        final remaining = (quote.usableUntil ?? quote.expiresAt!).difference(
          DateTime.now().toUtc(),
        );
        _expiry = Timer(remaining, () {
          if (!_current(repository, identity, generation)) return;
          _retained = null;
          state = AsyncData(
            ServerCheckoutQuote(
              status: CheckoutQuoteStatus.quoteExpired,
              storeId: storeId,
            ),
          );
        });
      }
      return quote;
    } catch (_) {
      if (!_current(repository, identity, generation)) {
        return ref.mounted && !state.isLoading ? state.value : null;
      }
      _transportFailure = true;
      _retained = null;
      return ServerCheckoutQuote(
        status: CheckoutQuoteStatus.unknown,
        storeId: storeId,
        reason: 'Unable to confirm delivery quote. Please retry.',
      );
    }
  }

  /// Refresh is a new checkout attempt, except after an uncertain transport
  /// failure where the server may already have persisted this request UUID.
  Future<void> refreshQuote() async {
    await _run(revalidate: false, newAttempt: !_transportFailure);
  }

  /// Called on return/resume; no background/idle network polling.
  Future<void> revalidateQuote() async {
    await _run(revalidate: true, newAttempt: false);
  }

  Future<void> _run({
    required bool revalidate,
    required bool newAttempt,
  }) async {
    final repository = ref.read(checkoutQuoteRepositoryProvider);
    final identity = ref.read(addressIdentityProvider);
    final draft = ref.read(checkoutDraftProvider(storeId));
    final book = ref.read(addressBookProvider);
    final saved = book.isLoading || book.hasError
        ? null
        : book.value?.addresses
              .where((e) => e.id == draft.savedAddressId)
              .firstOrNull;
    final cartState = ref.read(cartControllerProvider);
    final cart = cartState.activeStoreId == storeId
        ? cartState.stores.where((e) => e.storeId == storeId).firstOrNull
        : null;
    final generation = ++_generation;
    _expiry?.cancel();
    state = const AsyncData(null);
    state = const AsyncLoading();
    if (repository == null ||
        saved == null ||
        !isCheckoutUuid(saved.id) ||
        _binding == null ||
        cartState.isLoading ||
        cartState.isInitializing ||
        cartState.loadError != null ||
        cart == null ||
        cart.summary.subtotal == null ||
        !_sameAddress(saved.address, draft.address) ||
        _binding !=
            _inputBinding(
              identity,
              saved,
              draft.addressSelectionRevision,
              cart,
            )) {
      _forgetAttempt();
      state = const AsyncData(null);
      return;
    }
    if (newAttempt) {
      _requestId = SupabaseCheckoutQuoteRepository.generateRequestId();
      _retained = null;
    }
    final result = await _fetch(
      repository,
      saved.id,
      identity,
      generation,
      revalidate: revalidate && _retained?.isReady == true,
    );
    if (_current(repository, identity, generation)) state = AsyncData(result);
  }

  static bool _sameAddress(DeliveryAddress a, DeliveryAddress b) =>
      a.name.trim() == b.name.trim() &&
      a.phone.trim() == b.phone.trim() &&
      a.line1.trim() == b.line1.trim() &&
      a.line2.trim() == b.line2.trim() &&
      a.city.trim() == b.city.trim() &&
      a.region.trim() == b.region.trim() &&
      a.postalCode.trim() == b.postalCode.trim();
}
