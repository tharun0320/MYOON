import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/categories/domain/models/category_card_model.dart';

void main() {
  group('CategoryCardModel', () {
    test('serializes to and from JSON correctly', () {
      const model = CategoryCardModel(
        id: 'cat-test',
        name: 'Test Category',
        slug: 'test-category',
        count: 120,
        imageAsset: 'assets/images/categories/cat_womenswear.jpg',
        imageUrl: 'https://example.com/image.jpg',
        objectAlignment: Alignment.topCenter,
        subcategories: ['Sub1', 'Sub2'],
      );

      final json = model.toJson();
      expect(json['id'], 'cat-test');
      expect(json['name'], 'Test Category');
      expect(json['slug'], 'test-category');
      expect(json['count'], 120);
      expect(json['imageAsset'], 'assets/images/categories/cat_womenswear.jpg');
      expect(json['imageUrl'], 'https://example.com/image.jpg');
      expect(json['objectAlignment'], 'topCenter');
      expect(json['subcategories'], ['Sub1', 'Sub2']);

      final restored = CategoryCardModel.fromJson(json);
      expect(restored.id, model.id);
      expect(restored.name, model.name);
      expect(restored.slug, model.slug);
      expect(restored.count, model.count);
      expect(restored.imageAsset, model.imageAsset);
      expect(restored.imageUrl, model.imageUrl);
      expect(restored.objectAlignment, Alignment.topCenter);
      expect(restored.subcategories, ['Sub1', 'Sub2']);
    });

    test('defaults objectAlignment to Alignment.center when omitted', () {
      final json = {
        'id': 'cat-default',
        'name': 'Default',
        'slug': 'default',
        'count': 50,
      };

      final model = CategoryCardModel.fromJson(json);
      expect(model.objectAlignment, Alignment.center);
      expect(model.subcategories, isEmpty);
      expect(model.imageAsset, isNull);
      expect(model.imageUrl, isNull);
    });

    test('copyWith produces expected updated instance', () {
      const model = CategoryCardModel(
        id: 'cat-1',
        name: 'Cat 1',
        slug: 'cat-1',
        count: 10,
      );

      final updated = model.copyWith(count: 25, name: 'Updated Name');
      expect(updated.id, 'cat-1');
      expect(updated.name, 'Updated Name');
      expect(updated.count, 25);
      expect(updated.slug, 'cat-1');
    });
  });
}
