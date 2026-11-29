import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/cart/data/cart_repository.dart';

void main() {
  test('actual local PostgreSQL cart_get response hydrates Flutter cart', () {
    final payload = jsonDecode(
      File('test/features/cart/fixtures/cart_get_local_contract.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>;
    final snapshot = CartRepository.parse(payload);
    expect(snapshot.lines, hasLength(payload['line_count'] as int));
    final line = snapshot.lines.single;
    expect(line.selection.offerId, 'cart-race-offer-1');
    expect(line.selection.variantId, 'cart-race-variant-1');
    expect(line.quantity, 3);
    expect(line.unitPrice.unitMinor, 10002);
    expect(line.totalMinor, 30006);
    expect(line.issue, isNull);
    expect(payload['can_checkout'], false);
    // Original price must reach the approved Cart discount/strikethrough UI.
    final first = (payload['lines'] as List).single as Map<String, dynamic>;
    first['original_price_paise'] = 15000;
    final discounted = CartRepository.parse(payload).lines.single;
    expect(discounted.unitPrice.originalUnitMinor, 15000);
  });
}
