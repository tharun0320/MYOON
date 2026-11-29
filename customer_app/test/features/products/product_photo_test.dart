import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/products/presentation/widgets/product_photo.dart';

class RecoveringImageBundle extends CachingAssetBundle {
  int requests = 0;
  @override
  Future<ByteData> load(String key) async {
    if (key == 'assets/recoverable-product.jpg') {
      if (++requests == 1) throw StateError('Transient test media failure');
      return rootBundle.load('assets/images/categories/cat_womenswear.jpg');
    }
    return rootBundle.load(key);
  }
}

void main() {
  testWidgets(
    'image retry recovers from a failed load without leaving the page',
    (t) async {
      final bundle = RecoveringImageBundle();
      await t.pumpWidget(
        MaterialApp(
          home: DefaultAssetBundle(
            bundle: bundle,
            child: const Scaffold(
              body: SizedBox(
                width: 300,
                height: 400,
                child: ProductPhoto(
                  url: 'assets/recoverable-product.jpg',
                  label: 'Supplied product photo',
                ),
              ),
            ),
          ),
        ),
      );
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      expect(find.text('Image unavailable'), findsOneWidget);
      expect(bundle.requests, 1);
      await t.tap(find.text('Retry image'));
      await t.pump();
      await t.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await precacheImage(
          AssetImage('assets/recoverable-product.jpg', bundle: bundle),
          t.element(find.byType(ProductPhoto)),
        );
      });
      await t.pumpAndSettle();
      expect(bundle.requests, 2);
      expect(find.text('Image unavailable'), findsNothing);
      expect(find.byType(Image), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
