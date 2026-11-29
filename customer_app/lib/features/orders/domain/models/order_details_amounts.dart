import '../../../../core/commerce/commerce_models.dart';
import 'order_list_entry.dart';

/// Read-only projection of historical snapshots, never a current catalog quote.
class OrderDetailsAmounts {
  const OrderDetailsAmounts._({
    this.subtotal,
    this.recordedTotal,
    this.charges,
  });
  final Money? subtotal, recordedTotal;
  final HistoricalOrderCharges? charges;

  factory OrderDetailsAmounts.fromOrder(OrderListEntry order) {
    Money? subtotal;
    try {
      final lines = order.items.map((item) => item.lineTotal).toList();
      final currencies = lines.map((line) => line?.currency).toSet();
      if (lines.isNotEmpty &&
          currencies.length == 1 &&
          !currencies.contains(null)) {
        final minor = lines.fold<int>(
          0,
          (sum, line) => jsonInteger(sum + line!.unitMinor),
        );
        subtotal = Money(currency: currencies.single!, unitMinor: minor);
      }
    } on FormatException {
      subtotal = null;
    }
    final currency = subtotal?.currency ?? order.total?.currency;
    bool valid(Money? value) {
      if (value == null) return true;
      try {
        jsonInteger(value.unitMinor);
      } on FormatException {
        return false;
      }
      return value.currency == currency;
    }

    final supplied = order.charges;
    final charges =
        supplied != null &&
            [
              supplied.fulfillmentFee,
              supplied.tax,
              supplied.otherCharges,
              supplied.discount,
            ].every(valid)
        ? supplied
        : null;
    return OrderDetailsAmounts._(
      subtotal: subtotal,
      recordedTotal: valid(order.total) ? order.total : null,
      charges: charges,
    );
  }
}
