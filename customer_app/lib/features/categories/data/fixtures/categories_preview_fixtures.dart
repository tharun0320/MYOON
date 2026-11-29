import 'package:flutter/widgets.dart';

import '../../domain/models/category_card_model.dart';

abstract final class CategoriesPreviewFixtures {
  static const categories = <CategoryCardModel>[
    CategoryCardModel(
      id: 'cat-womenswear',
      fashionGroup: 'womenswear',
      name: 'Womenswear',
      slug: 'womenswear',
      count: 1240,
      imageAsset: 'assets/images/categories/cat_womenswear.jpg',
      objectAlignment: Alignment.topCenter,
      subcategories: [
        'Dresses',
        'Jackets & Blazers',
        'Tops & Blouses',
        'Skirts',
        'Knitwear',
      ],
    ),
    CategoryCardModel(
      id: 'cat-menswear',
      fashionGroup: 'menswear',
      name: 'Menswear',
      slug: 'menswear',
      count: 890,
      imageAsset: 'assets/images/categories/cat_menswear.jpg',
      objectAlignment: Alignment.center,
      subcategories: [
        'Pants & Trousers',
        'Shirts',
        'Suits & Tailoring',
        'Jackets & Coats',
        'Polo Shirts',
      ],
    ),
    CategoryCardModel(
      id: 'cat-streetwear',
      fashionGroup: 'streetwear',
      name: 'Streetwear & Urban',
      slug: 'streetwear',
      count: 650,
      imageAsset: 'assets/images/categories/cat_streetwear.jpg',
      objectAlignment: Alignment.center,
      subcategories: [
        'Hoodies & Sweats',
        'Outerwear',
        'Graphic Tees',
        'Cargo Pants',
        'Denim',
      ],
    ),
    CategoryCardModel(
      id: 'cat-footwear',
      fashionGroup: 'footwear',
      name: 'Footwear & Sneakers',
      slug: 'footwear',
      count: 420,
      imageAsset: 'assets/images/categories/cat_footwear.jpg',
      objectAlignment: Alignment.center,
      subcategories: [
        'Sneakers',
        'Boots',
        'Loafers & Dress Shoes',
        'Slides & Sandals',
      ],
    ),
    CategoryCardModel(
      id: 'cat-luxury',
      fashionGroup: 'luxury',
      name: 'Luxury & Designer',
      slug: 'luxury',
      count: 310,
      imageAsset: 'assets/images/categories/cat_luxury.jpg',
      objectAlignment: Alignment.center,
      subcategories: [
        'Runway Collections',
        'Bespoke Tailoring',
        'Evening Wear',
        'Silk & Cashmere',
      ],
    ),
    CategoryCardModel(
      id: 'cat-accessories',
      fashionGroup: 'accessories',
      name: 'Accessories & Bags',
      slug: 'accessories',
      count: 540,
      imageAsset: 'assets/images/categories/cat_accessories.jpg',
      objectAlignment: Alignment.center,
      subcategories: [
        'Leather Bags',
        'Belts & Small Leather',
        'Jewelry',
        'Eyewear',
        'Scarves',
      ],
    ),
  ];
}
