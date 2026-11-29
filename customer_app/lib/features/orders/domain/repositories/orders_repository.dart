import '../models/order_list_entry.dart';
import '../models/orders_api_contract.dart';

abstract interface class OrdersRepository {
  Future<List<OrderListEntry>> getOrders();
}

/// Optional capability keeps existing injected list repositories compatible.
/// Mirrors public orders_list, order_details and customer cancellation contracts.
/// No order-creation, collection, rider, or private helper operations are exposed.
abstract interface class PagedOrdersRepository implements OrdersRepository {
  Future<OrdersPage> getPage({int limit = 20, int offset = 0});
  Future<OrderListEntry?> getOrder(String id);
  Future<OrderCancellationResult> cancelOrder(String id, String reason);
}

/// Frontend has no authenticated order records or order service yet.
class EmptyOrdersRepository implements OrdersRepository {
  const EmptyOrdersRepository();
  @override
  Future<List<OrderListEntry>> getOrders() async => const [];
}
