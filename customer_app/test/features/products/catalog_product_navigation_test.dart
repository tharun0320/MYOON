import 'package:flutter_test/flutter_test.dart';

import '../../support/catalog_product_journey.dart';

void main() {
  testWidgets(
    'real Home and Search products expose variants, media and honest actions',
    (tester) => catalogProductJourney(tester),
  );
}
