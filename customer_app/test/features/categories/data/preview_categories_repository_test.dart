import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/categories/data/repositories/preview_categories_repository.dart';

void main() {
  group('PreviewCategoriesRepository', () {
    test(
      'returns exact 6 WN_UI categories with correct counts and assets',
      () async {
        const repo = PreviewCategoriesRepository();
        final categories = await repo.getCategories();

        expect(categories.length, 6);
        expect(categories.map((c) => c.name), [
          'Womenswear',
          'Menswear',
          'Streetwear & Urban',
          'Footwear & Sneakers',
          'Luxury & Designer',
          'Accessories & Bags',
        ]);

        expect(categories.map((c) => c.count), [1240, 890, 650, 420, 310, 540]);

        expect(categories.first.objectAlignment, Alignment.topCenter);
        expect(categories.every((c) => c.imageAsset != null), isTrue);
      },
    );
  });
}
