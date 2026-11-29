import 'package:flutter/foundation.dart';

import '../../../../core/commerce/commerce_models.dart';
import '../../../checkout/domain/checkout_models.dart';
import '../../domain/models/order_list_entry.dart';
import '../../domain/repositories/orders_repository.dart';

/// Exact WN_UI MOCK_ORDERS snapshots. These are NOT customer purchases.
class WnUiSampleOrdersRepository implements OrdersRepository {
  const WnUiSampleOrdersRepository();
  @override
  Future<List<OrderListEntry>> getOrders() async {
    if (!kDebugMode) throw UnsupportedError('Sample orders are debug-only');
    await Future<void>.delayed(const Duration(milliseconds: 800));
    return [
      OrderListEntry(
        id: 'WN-89241',
        storeId: 'store-1',
        storeName: 'Vogue Studio SoHo',
        storeAddress: '452 Broome St, SoHo',
        dateLabel: 'Today, 10:15 AM',
        status: OrderListStatus.outForDelivery,
        statusLabel: 'In Transit',
        estimatedDelivery: '25 - 35 mins',
        total: const Money(currency: 'USD', unitMinor: 42000),
        courier: const OrderCourier(
          name: 'Marcus Vance',
          avatar: 'https://i.pravatar.cc/150?u=marcus_vance',
        ),
        fulfillment: FulfillmentMethod.homeDelivery,
        isSample: true,
        // Exact example timeline from WN_UI OrderTrackingScreen.jsx. No live events.
        events: const [
          OrderEventSnapshot(
            id: 'placed',
            label: 'Order Placed',
            state: OrderEventState.completed,
            timeLabel: '10:15 AM',
          ),
          OrderEventSnapshot(
            id: 'confirmed',
            label: 'Store Confirmed',
            state: OrderEventState.completed,
            timeLabel: '10:17 AM',
          ),
          OrderEventSnapshot(
            id: 'preparing',
            label: 'Preparing Item',
            state: OrderEventState.completed,
            timeLabel: '10:22 AM',
          ),
          OrderEventSnapshot(
            id: 'out_for_delivery',
            label: 'Out for Delivery',
            state: OrderEventState.current,
            timeLabel: '10:28 AM',
          ),
          OrderEventSnapshot(
            id: 'delivered',
            label: 'Delivered',
            state: OrderEventState.upcoming,
            timeLabel: 'Est. 10:45 AM',
          ),
        ],
        items: const [
          OrderListItem(
            productId: 'prod-1',
            storeId: 'store-1',
            name: 'Oversized Double-Breasted Wool Blazer',
            color: 'Charcoal Black',
            size: 'M',
            quantity: 1,
            unitPrice: Money(currency: 'USD', unitMinor: 24500),
            image: 'https://images.unsplash.com/photo-1539571696357-5a69c17a67c6?auto=format&fit=crop&w=400&q=80',
          ),
          OrderListItem(
            productId: 'prod-6',
            storeId: 'store-1',
            name: 'Pleated Tailored Trousers in Beige',
            color: 'Warm Beige',
            size: '32',
            quantity: 1,
            unitPrice: Money(currency: 'USD', unitMinor: 17500),
            image: 'https://images.unsplash.com/photo-1479064555552-3ef4979f8908?auto=format&fit=crop&w=400&q=80',
          ),
        ],
      ),
      OrderListEntry(
        id: 'WN-78190',
        storeId: 'store-2',
        storeName: 'Sole Vault Tribeca',
        storeAddress: '172 Franklin St, Tribeca',
        dateLabel: 'Aug 21, 2026',
        placedAt: DateTime(2026, 8, 21),
        status: OrderListStatus.delivered,
        statusLabel: 'Delivered',
        estimatedDelivery: 'Delivered at 2:30 PM',
        total: const Money(currency: 'USD', unitMinor: 16500),
        fulfillment: FulfillmentMethod.homeDelivery,
        isSample: true,
        items: const [
          OrderListItem(
            productId: 'prod-3',
            storeId: 'store-2',
            name: 'Retro High-Top Leather Sneakers',
            color: 'Crimson Red / White',
            size: 'US 10',
            quantity: 1,
            unitPrice: Money(currency: 'USD', unitMinor: 16500),
            image: 'https://images.unsplash.com/photo-1542291026-7eec264c27ff?auto=format&fit=crop&w=400&q=80',
          ),
        ],
      ),
    ];
  }
}
