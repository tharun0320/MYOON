import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/checkout/domain/checkout_models.dart';

void main() {
  const valid = DeliveryAddress(
    name: 'Fixture',
    phone: '9000000000',
    line1: 'Fixture road',
    city: 'Chennai',
    region: 'Tamil Nadu',
    postalCode: '600001',
  );
  test('shared address validation enforces bounded fields and Indian PIN', () {
    expect(valid.copyWith(name: 'x' * 101).errors, contains('name'));
    expect(valid.copyWith(line1: 'x' * 201).errors, contains('line1'));
    expect(valid.copyWith(city: 'x' * 101).errors, contains('city'));
    expect(valid.copyWith(region: 'x' * 101).errors, contains('region'));
    expect(valid.copyWith(postalCode: '000001').errors, contains('postalCode'));
    expect(valid.copyWith(name: 'Fixture\nInjected').errors, contains('name'));
  });
}
