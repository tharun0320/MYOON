import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthException, PostgrestException;
import 'package:wearnow_customer/core/theme/app_theme.dart';
import 'package:wearnow_customer/features/auth/data/repositories/preview_auth_repository.dart';
import 'package:wearnow_customer/features/auth/domain/models/auth_user.dart';
import 'package:wearnow_customer/features/auth/domain/repositories/auth_repository.dart';
import 'package:wearnow_customer/features/auth/presentation/providers/auth_provider.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_models.dart'
    show CheckoutPaymentMethod;
import 'package:wearnow_customer/features/orders/data/supabase_orders_repository.dart';
import 'package:wearnow_customer/features/orders/domain/models/orders_api_contract.dart';
import 'package:wearnow_customer/features/orders/domain/models/order_list_entry.dart';
import 'package:wearnow_customer/features/orders/domain/orders_failure.dart';
import 'package:wearnow_customer/features/orders/domain/repositories/orders_repository.dart';
import 'package:wearnow_customer/features/orders/presentation/providers/orders_provider.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/order_details_screen.dart';
import 'package:wearnow_customer/features/orders/presentation/screens/orders_screen.dart';

// Synthetic, clearly labelled RPC payloads shaped like Proposal 012/016
// `format_order`. They are test data only, never production orders.
const _orderA = '0a0a0a0a-0000-4000-8000-00000000000a';
const _orderB = '0b0b0b0b-0000-4000-8000-00000000000b';
const _orderC = '0c0c0c0c-0000-4000-8000-00000000000c';

Map<String, dynamic> _order(
  String id, {
  String status = 'placed',
  String paymentStatus = 'pending_collection',
  String paymentMethod = 'cash_on_delivery',
  String store = 'TEST ONLY Boutique',
}) => {
  'id': id,
  'order_reference': 'MY-TEST-${id.substring(0, 4)}',
  'store_id': 'synthetic-store',
  'store_name': store,
  'store_address': null,
  'status': status,
  'status_label': 'Synthetic $status',
  'fulfillment': 'home_delivery',
  'placed_at': '2026-11-09T10:00:00Z',
  'created_at': '2026-11-09T10:00:00Z',
  'currency': 'INR',
  'subtotal_paise': 150000,
  'delivery_fee_paise': 10000,
  'tax_paise': 8668,
  'total_payable_paise': 160000,
  'payment_method': paymentMethod,
  'payment_status': paymentStatus,
  'cancellation': {
    'reason': null,
    'actor': null,
    'cancelled_at': null,
    'requested': false,
    'request_status': null,
  },
  'delivery_partner': null,
  'delivery_address': {
    'recipient_name': 'TEST ONLY Recipient',
    'contact_mobile': '9000000000',
    'line1': 'TEST ONLY street',
    'line2': null,
    'city': 'Chennai',
    'state': 'Tamil Nadu',
    'postal_code': '600001',
  },
  'charges': {
    'fulfillment_fee_paise': 10000,
    'tax_paise': 8668,
    'cgst_paise': 4335,
    'sgst_paise': 4333,
    'igst_paise': 0,
    'is_interstate': false,
    'tax_included': true,
  },
  'items': [
    {
      'id': 'synthetic-item',
      'product_id': 'p',
      'variant_id': null,
      'offer_id': 'o',
      'name': 'TEST ONLY dress',
      'size': 'M',
      'color': 'Blue',
      'image': null,
      'hsn_code': null,
      'quantity': 1,
      'unit_price_paise': 150000,
      'line_total_paise': 150000,
      'tax_paise': 7143,
      'cgst_paise': 3572,
      'sgst_paise': 3571,
      'igst_paise': 0,
    },
  ],
  'events': [
    {
      'id': 'synthetic-event',
      'from_status': null,
      'to_status': 'placed',
      'label': 'Placed',
      'actor_type': 'customer',
      'notes': null,
      'created_at': '2026-11-09T10:00:00Z',
    },
  ],
};

Map<String, dynamic> _list(
  List<Map<String, dynamic>> orders, {
  int limit = 20,
  int offset = 0,
  int? total,
}) => {
  'orders': orders,
  'pagination': {
    'limit': limit,
    'offset': offset,
    'total_count': total ?? offset + orders.length,
  },
};

class _Call {
  _Call(this.function, this.params);
  final String function;
  final Map<String, dynamic> params;
}

class _FakeRpc {
  _FakeRpc(this.handler);
  Future<dynamic> Function(_Call call) handler;
  final calls = <_Call>[];
  Future<dynamic> call(String function, Map<String, dynamic> params) {
    final c = _Call(function, params);
    calls.add(c);
    return handler(c);
  }
}

SupabaseOrdersRepository _repo(
  _FakeRpc rpc, {
  String user = 'user-a',
  String? Function()? current,
  Duration timeout = const Duration(seconds: 5),
}) => SupabaseOrdersRepository(
  rpc: rpc.call,
  currentUserId: current ?? () => user,
  userId: user,
  timeout: timeout,
  retryWait: (_) async {},
);

Matcher _fails(OrdersFailureKind kind) =>
    throwsA(isA<OrdersFailure>().having((e) => e.kind, 'kind', kind));

class _Auth extends PreviewAuthRepository {
  final changes = StreamController<AuthUser?>.broadcast(sync: true);
  AuthUser? user;
  @override
  AuthUser? get currentUser => user;
  @override
  Stream<AuthUser?> get authStateChanges => changes.stream;
  void change(String? id) {
    user = id == null ? null : AuthUser(id: id);
    changes.add(user);
  }
}

class _ConnectedAuth extends _Auth implements ConnectedAuthRepository {
  @override
  bool get isRecoverySession => false;
}

void main() {
  group('SupabaseOrdersRepository reads', () {
    test(
      'orders_list is called with pagination only, never a user id',
      () async {
        final rpc = _FakeRpc((_) async => _list([_order(_orderA)], total: 3));
        final page = await _repo(rpc).getPage(limit: 20, offset: 0);
        expect(rpc.calls.single.function, 'orders_list');
        expect(rpc.calls.single.params, {'p_limit': 20, 'p_offset': 0});
        expect(page.orders.single.id, _orderA);
        expect(page.orders.single.isSample, isFalse);
        expect(page.hasMore, isTrue);
        expect(page.orders.single.total!.unitMinor, 160000);
      },
    );

    test('empty history stays empty; nothing is fabricated', () async {
      final rpc = _FakeRpc((_) async => _list(const []));
      expect(await _repo(rpc).getOrders(), isEmpty);
    });

    test('invalid paging input is refused without a request', () async {
      final rpc = _FakeRpc((_) async => _list(const []));
      await expectLater(
        _repo(rpc).getPage(limit: 0),
        _fails(OrdersFailureKind.invalidInput),
      );
      await expectLater(
        _repo(rpc).getPage(offset: -1),
        _fails(OrdersFailureKind.invalidInput),
      );
      expect(rpc.calls, isEmpty);
    });

    test('pagination echo mismatch and malformed bodies fail closed', () async {
      for (final body in <Object?>[
        _list(const [], limit: 50),
        _list(const [], offset: 20),
        <String, dynamic>{'orders': 'x'},
        [1, 2],
        null,
        _list([
          {..._order(_orderA), 'total_payable_paise': 1.5},
        ]),
        _list([_order(_orderA), _order(_orderA)]),
      ]) {
        final rpc = _FakeRpc((_) async => body);
        await expectLater(
          _repo(rpc).getPage(),
          _fails(OrdersFailureKind.invalidResponse),
          reason: '$body',
        );
      }
    });

    test('details use order_details with a normalized UUID', () async {
      final rpc = _FakeRpc((_) async => {'order': _order(_orderA)});
      final order = await _repo(rpc).getOrder(_orderA.toUpperCase());
      expect(rpc.calls.single.function, 'order_details');
      expect(rpc.calls.single.params, {'p_order_id': _orderA});
      expect(order!.id, _orderA);
    });

    test('non-UUID ids and null envelopes are not-found', () async {
      final rpc = _FakeRpc((_) async => {'order': null});
      expect(await _repo(rpc).getOrder('MY-PREVIEW-001'), isNull);
      expect(rpc.calls, isEmpty);
      expect(await _repo(rpc).getOrder(_orderA), isNull);
      expect(rpc.calls, hasLength(1));
    });

    test('a details response for another order is rejected', () async {
      final rpc = _FakeRpc((_) async => {'order': _order(_orderB)});
      await expectLater(
        _repo(rpc).getOrder(_orderA),
        _fails(OrdersFailureKind.invalidResponse),
      );
    });

    test(
      'cancellation is not activated and never reaches the backend',
      () async {
        final rpc = _FakeRpc((_) async => {'order': _order(_orderA)});
        await expectLater(
          _repo(rpc).cancelOrder(_orderA, 'Changed my mind'),
          _fails(OrdersFailureKind.authorization),
        );
        expect(rpc.calls, isEmpty);
      },
    );
  });

  group('status mapping', () {
    test(
      'payment labels are separate from fulfilment and never inferred',
      () async {
        Future<OrderListEntry> read(String status, String payment) async =>
            (await _repo(
              _FakeRpc(
                (_) async => {
                  'order': _order(
                    _orderA,
                    status: status,
                    paymentStatus: payment,
                  ),
                },
              ),
            ).getOrder(_orderA))!;
        final delivered = await read('delivered', 'pending_collection');
        expect(delivered.status, OrderListStatus.delivered);
        expect(delivered.paymentStatus, 'Pending collection');
        expect(
          (await read('delivered', 'collected')).paymentStatus,
          'Collected',
        );
        expect(
          (await read('delivered', 'reconciled')).paymentStatus,
          'Collected',
        );
        expect((await read('cancelled', 'voided')).paymentStatus, 'Voided');
        expect(
          (await read('placed', 'refund_pending')).paymentStatus,
          'Refund pending',
        );
        final unknown = await read('FUTURE_STATUS', 'FUTURE');
        expect(unknown.status, OrderListStatus.unknown);
        expect(unknown.statusLabel, 'Status unavailable');
        expect(unknown.paymentStatus, 'Status unavailable');
      },
    );

    // Proposal 021 documented values: every method x every status.
    const methods = {
      'cash_on_delivery': (
        OrderPaymentMethodCode.cashOnDelivery,
        CheckoutPaymentMethod.cashOnDelivery,
      ),
      'online_upi': (
        OrderPaymentMethodCode.onlineUpi,
        CheckoutPaymentMethod.online,
      ),
      'online_card': (
        OrderPaymentMethodCode.onlineCard,
        CheckoutPaymentMethod.online,
      ),
      'online_netbanking': (
        OrderPaymentMethodCode.onlineNetbanking,
        CheckoutPaymentMethod.online,
      ),
      'online_wallet': (
        OrderPaymentMethodCode.onlineWallet,
        CheckoutPaymentMethod.online,
      ),
      'online_generic': (
        OrderPaymentMethodCode.onlineGeneric,
        CheckoutPaymentMethod.online,
      ),
    };
    const codLabels = {
      'pending_collection': 'Pending collection',
      'collected': 'Collected',
      'reconciled': 'Collected',
      'voided': 'Voided',
      'refund_pending': 'Refund pending',
      'refunded': 'Refunded',
      'FUTURE_STATE': 'Status unavailable',
    };
    const onlineLabels = {
      'pending_collection': 'Payment pending',
      'collected': 'Paid',
      'reconciled': 'Paid',
      'voided': 'Voided',
      'refund_pending': 'Refund pending',
      'refunded': 'Refunded',
      'FUTURE_STATE': 'Status unavailable',
    };
    for (final MapEntry(key: raw, value: (code, checkout)) in methods.entries) {
      test('payment matrix for $raw', () {
        final labels = code == OrderPaymentMethodCode.cashOnDelivery
            ? codLabels
            : onlineLabels;
        for (final MapEntry(key: state, value: label) in labels.entries) {
          final snapshot = OrdersDetails.fromJson({
            'order': _order(
              _orderA,
              status: 'delivered',
              paymentMethod: raw,
              paymentStatus: state,
            ),
          }).snapshot!;
          expect(snapshot.paymentMethodCode, code, reason: raw);
          expect(snapshot.entry.paymentMethod, checkout, reason: raw);
          expect(snapshot.entry.paymentStatus, label, reason: '$raw/$state');
          // Fulfilment is never altered by payment, and vice versa.
          expect(snapshot.entry.status, OrderListStatus.delivered);
        }
      });
    }

    test('an undocumented payment method is never labelled successful', () {
      for (final state in ['collected', 'reconciled', 'pending_collection']) {
        final entry = OrdersDetails.fromJson({
          'order': _order(
            _orderA,
            paymentMethod: 'online_bnpl',
            paymentStatus: state,
          ),
        }).order!;
        expect(entry.paymentMethod, isNull);
        expect(entry.paymentStatus, 'Status unavailable');
      }
    });

    test('malformed payment fields still fail closed', () {
      for (final bad in <Object?>[null, 1, '', '   ', true, <String>[]]) {
        expect(
          () => OrdersDetails.fromJson({
            'order': {..._order(_orderA), 'payment_method': bad},
          }),
          throwsFormatException,
          reason: 'payment_method=$bad',
        );
        expect(
          () => OrdersDetails.fromJson({
            'order': {..._order(_orderA), 'payment_status': bad},
          }),
          throwsFormatException,
          reason: 'payment_status=$bad',
        );
      }
      // Other strict checks are unchanged by the payment relaxation.
      expect(
        () => OrdersDetails.fromJson({
          'order': {..._order(_orderA), 'currency': 'USD'},
        }),
        throwsFormatException,
      );
      expect(
        () => OrdersDetails.fromJson({
          'order': {..._order(_orderA), 'fulfillment': 'pickup'},
        }),
        throwsFormatException,
      );
    });

    test('mixed COD and online history parses as one page', () async {
      final rpc = _FakeRpc(
        (_) async => _list([
          _order(_orderA),
          _order(
            _orderB,
            status: 'cancelled',
            paymentMethod: 'online_card',
            paymentStatus: 'refund_pending',
          ),
          _order(
            _orderC,
            status: 'delivered',
            paymentMethod: 'online_future',
            paymentStatus: 'collected',
          ),
        ]),
      );
      final orders = (await _repo(rpc).getPage()).orders;
      expect(orders.map((o) => o.id), [_orderA, _orderB, _orderC]);
      expect(orders.map((o) => o.paymentMethod), [
        CheckoutPaymentMethod.cashOnDelivery,
        CheckoutPaymentMethod.online,
        null,
      ]);
      expect(orders.map((o) => o.paymentStatus), [
        'Pending collection',
        'Refund pending',
        'Status unavailable',
      ]);
      expect(orders[1].status, OrderListStatus.cancelled);
    });

    test('online order details render through the same parser', () async {
      final rpc = _FakeRpc(
        (_) async => {
          'order': _order(
            _orderB,
            paymentMethod: 'online_upi',
            paymentStatus: 'refunded',
          ),
        },
      );
      final order = (await _repo(rpc).getOrder(_orderB))!;
      expect(order.paymentMethod, CheckoutPaymentMethod.online);
      expect(order.paymentStatus, 'Refunded');
    });

    test(
      'one malformed order still fails the page (no partial history)',
      () async {
        final rpc = _FakeRpc(
          (_) async => _list([
            _order(_orderA, paymentMethod: 'online_upi'),
            {..._order(_orderB), 'payment_method': null},
          ]),
        );
        await expectLater(
          _repo(rpc).getPage(),
          _fails(OrdersFailureKind.invalidResponse),
        );
      },
    );
  });

  group('error mapping and bounded retry', () {
    final cases = <String, (OrdersFailureKind, int)>{
      'PGRST202': (OrdersFailureKind.unavailable, 1),
      'PGRST106': (OrdersFailureKind.unavailable, 1),
      '42883': (OrdersFailureKind.unavailable, 1),
      '404': (OrdersFailureKind.unavailable, 1),
      '42501': (OrdersFailureKind.authentication, 1),
      'PGRST301': (OrdersFailureKind.authentication, 1),
      'PGRST303': (OrdersFailureKind.authentication, 1),
      '403': (OrdersFailureKind.authorization, 1),
      '22023': (OrdersFailureKind.invalidInput, 1),
      '22P02': (OrdersFailureKind.invalidInput, 1),
      '40001': (OrdersFailureKind.serialization, 3),
      '40P01': (OrdersFailureKind.deadlock, 3),
      '57014': (OrdersFailureKind.timeout, 3),
      'PGRST003': (OrdersFailureKind.timeout, 3),
      '503': (OrdersFailureKind.connection, 3),
      'XX000': (OrdersFailureKind.unknown, 1),
    };
    for (final MapEntry(key: code, value: (kind, attempts)) in cases.entries) {
      test(
        'PostgREST $code -> ${kind.name} after $attempts attempt(s)',
        () async {
          final rpc = _FakeRpc(
            (_) async => throw PostgrestException(
              message: 'server detail that must not leak',
              code: code,
            ),
          );
          final failure = await _repo(rpc).getPage().then<OrdersFailure?>(
            (_) => null,
            onError: (Object e) => e as OrdersFailure,
          );
          expect(failure!.kind, kind);
          expect(failure.message, isNot(contains('server detail')));
          expect(rpc.calls, hasLength(attempts));
        },
      );
    }

    test('offline socket errors map to connection and are retried', () async {
      final rpc = _FakeRpc(
        (_) async => throw const SocketException('synthetic offline'),
      );
      await expectLater(
        _repo(rpc).getPage(),
        _fails(OrdersFailureKind.connection),
      );
      expect(rpc.calls, hasLength(3));
    });

    test('a hung request times out and is bounded', () async {
      final rpc = _FakeRpc((_) => Completer<dynamic>().future);
      await expectLater(
        _repo(rpc, timeout: const Duration(milliseconds: 5)).getPage(),
        _fails(OrdersFailureKind.timeout),
      );
      expect(rpc.calls, hasLength(3));
    });

    test('a transient conflict then success returns the server page', () async {
      var n = 0;
      final rpc = _FakeRpc((_) async {
        if (n++ == 0) {
          throw const PostgrestException(message: 'x', code: '40001');
        }
        return _list([_order(_orderA)]);
      });
      expect((await _repo(rpc).getPage()).orders.single.id, _orderA);
      expect(rpc.calls, hasLength(2));
    });

    test('expired session maps to authentication', () async {
      final rpc = _FakeRpc((_) async => throw AuthException('expired'));
      await expectLater(
        _repo(rpc).getPage(),
        _fails(OrdersFailureKind.authentication),
      );
    });
  });

  group('account isolation', () {
    test('a mismatched session is refused before any request', () async {
      final rpc = _FakeRpc((_) async => _list([_order(_orderA)]));
      await expectLater(
        _repo(rpc, current: () => 'user-b').getPage(),
        _fails(OrdersFailureKind.accountChanged),
      );
      await expectLater(
        _repo(rpc, current: () => null).getOrder(_orderA),
        _fails(OrdersFailureKind.accountChanged),
      );
      expect(rpc.calls, isEmpty);
    });

    test('a response arriving after an account switch is dropped', () async {
      String? session = 'user-a';
      final rpc = _FakeRpc((_) async {
        session = 'user-b';
        return _list([_order(_orderA)]);
      });
      await expectLater(
        _repo(rpc, current: () => session).getPage(),
        _fails(OrdersFailureKind.accountChanged),
      );
      expect(rpc.calls, hasLength(1));
    });
  });

  group('provider wiring', () {
    ProviderContainer container(
      _Auth auth,
      _FakeRpc rpc, {
      bool enabled = true,
    }) {
      final c = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          ordersBackendEnabledProvider.overrideWithValue(enabled),
          ordersRpcProvider.overrideWithValue(rpc.call),
        ],
      );
      addTearDown(c.dispose);
      addTearDown(auth.changes.close);
      return c;
    }

    test('flag off, preview auth or signed out keep the empty repository', () {
      final rpc = _FakeRpc((_) async => _list(const []));
      expect(
        container(
          _ConnectedAuth()..change('a'),
          rpc,
          enabled: false,
        ).read(ordersRepositoryProvider),
        isA<EmptyOrdersRepository>(),
      );
      expect(
        container(_Auth()..change('a'), rpc).read(ordersRepositoryProvider),
        isA<EmptyOrdersRepository>(),
      );
      expect(
        container(_ConnectedAuth(), rpc).read(ordersRepositoryProvider),
        isA<EmptyOrdersRepository>(),
      );
    });

    test('the Orders backend flag is off by default', () {
      expect(OrdersBackendConfig.enabled, isFalse);
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(ordersBackendEnabledProvider), isFalse);
      expect(c.read(ordersRepositoryProvider), isA<EmptyOrdersRepository>());
    });

    test(
      'flag off: signed-in history and details never call an Orders RPC',
      () async {
        final rpc = _FakeRpc((_) async => fail('no Orders RPC expected'));
        final auth = _ConnectedAuth()..change('user-a');
        final c = ProviderContainer(
          overrides: [
            authRepositoryProvider.overrideWithValue(auth),
            ordersRpcProvider.overrideWithValue(rpc.call),
          ],
        );
        addTearDown(c.dispose);
        addTearDown(auth.changes.close);
        final sub = c.listen(ordersEntriesProvider(false), (_, _) {});
        addTearDown(sub.close);
        expect(await c.read(ordersEntriesProvider(false).future), isEmpty);
        expect(
          await c.read(
            orderDetailsProvider((id: _orderA, sample: false)).future,
          ),
          isNull,
        );
        auth.change('user-b');
        expect(await c.read(ordersEntriesProvider(false).future), isEmpty);
        auth.change(null);
        expect(await c.read(ordersEntriesProvider(false).future), isEmpty);
        expect(rpc.calls, isEmpty);
      },
    );

    test('signed-in configured session uses the live repository', () {
      final rpc = _FakeRpc((_) async => _list(const []));
      expect(
        container(
          _ConnectedAuth()..change('a'),
          rpc,
        ).read(ordersRepositoryProvider),
        isA<SupabaseOrdersRepository>(),
      );
    });

    test('account switch and logout never show the previous orders', () async {
      final auth = _ConnectedAuth()..change('user-a');
      final pendingA = Completer<dynamic>();
      final rpc = _FakeRpc((call) {
        if (auth.currentUser?.id == 'user-a' && !pendingA.isCompleted) {
          return pendingA.future;
        }
        return Future.value(
          _list([
            if (auth.currentUser?.id == 'user-b')
              _order(_orderB, store: 'TEST ONLY B Boutique'),
          ]),
        );
      });
      final c = container(auth, rpc);
      final sub = c.listen(ordersEntriesProvider(false), (_, _) {});
      addTearDown(sub.close);
      await Future<void>.delayed(Duration.zero);
      expect(c.read(ordersEntriesProvider(false)).isLoading, isTrue);

      // Account A's slow response lands after the switch to B.
      auth.change('user-b');
      pendingA.complete(_list([_order(_orderA)]));
      final b = await c.read(ordersEntriesProvider(false).future);
      expect(b.map((o) => o.id), [_orderB]);

      // Details for A's order are re-read as B; the server decides (null).
      final detailsRpcBefore = rpc.calls.length;
      rpc.handler = (_) async => {'order': null};
      expect(
        await c.read(orderDetailsProvider((id: _orderA, sample: false)).future),
        isNull,
      );
      expect(rpc.calls.length, detailsRpcBefore + 1);

      auth.change(null);
      await Future<void>.delayed(Duration.zero);
      expect(c.read(ordersRepositoryProvider), isA<EmptyOrdersRepository>());
      expect(await c.read(ordersEntriesProvider(false).future), isEmpty);
    });
  });

  group('Orders screens', () {
    Future<void> mount(WidgetTester tester, Widget child, _FakeRpc rpc) async {
      final auth = _ConnectedAuth()..change('user-a');
      addTearDown(auth.changes.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(auth),
            ordersBackendEnabledProvider.overrideWithValue(true),
            ordersRpcProvider.overrideWithValue(rpc.call),
          ],
          child: MaterialApp(theme: AppTheme.development, home: child),
        ),
      );
      await tester.pumpAndSettle();
    }

    final notDeployed = _FakeRpc(
      (_) async => throw const PostgrestException(
        message: 'Could not find the function',
        code: 'PGRST202',
      ),
    );

    testWidgets('My Orders shows an explicit unavailable state', (
      tester,
    ) async {
      await mount(tester, const OrdersScreen(), notDeployed);
      expect(
        find.text(
          'Order history is not available yet. No purchases have been changed.',
        ),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsOneWidget);
      expect(find.textContaining('Could not find'), findsNothing);
    });

    testWidgets('Order Details shows an explicit unavailable state', (
      tester,
    ) async {
      await mount(
        tester,
        const OrderDetailsScreen(orderId: _orderA),
        notDeployed,
      );
      expect(find.text('Order details are not available yet'), findsOneWidget);
    });

    testWidgets('generic server errors keep the existing copy', (tester) async {
      await mount(
        tester,
        const OrdersScreen(),
        _FakeRpc(
          (_) async =>
              throw const PostgrestException(message: 'x', code: 'XX000'),
        ),
      );
      expect(
        find.text(
          'Orders could not be loaded. No purchases have been changed.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('live orders render in the existing list design', (
      tester,
    ) async {
      await mount(
        tester,
        const OrdersScreen(),
        _FakeRpc((_) async => _list([_order(_orderA)])),
      );
      expect(find.text('TEST ONLY Boutique'), findsWidgets);
      expect(find.textContaining('Development preview'), findsNothing);
    });

    testWidgets('an empty live history shows the existing empty state', (
      tester,
    ) async {
      await mount(
        tester,
        const OrdersScreen(),
        _FakeRpc((_) async => _list(const [])),
      );
      expect(find.byKey(const Key('orders-load-error')), findsNothing);
      expect(find.text('TEST ONLY Boutique'), findsNothing);
    });
  });
}
