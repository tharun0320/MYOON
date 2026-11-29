import '../../../../core/commerce/commerce_models.dart';
import '../../../../core/models/product_card_data.dart';
import '../../../home/data/models/product_model.dart';
import '../../../home/data/models/store_model.dart';
import '../../domain/models/product_details.dart';

/// Isolated, explicitly labeled DEBUG-ONLY product variant preview scenarios.
/// Used for visual and automated verification of color/size combinations,
/// stock states, gallery synchronization, and reviews.
/// Outside debug mode, this data cannot be accessed.
abstract final class ProductVariantPreviewFixtures {
  static ProductDetails? getById(String id) {
    return switch (id) {
      'prod-preview-variants' || 'prod-1' => _doubleBreastedBlazer,
      'prod-preview-no-size' => _leatherToteBag,
      'prod-preview-no-color' => _tennisSneakers,
      'prod-preview-unknown-stock' => _chanderiDupatta,
      'prod-preview-empty-meta' => _emptyMetadataProduct,
      _ => null,
    };
  }

  // Common preview store
  static const _previewStore = StoreModel(
    id: 'store-preview-01',
    name: 'Maison Atelier Boutique',
    imageUrl: 'assets/images/categories/cat_luxury.jpg',
    category: 'Luxury & Womenswear',
    rating: 4.9,
    reviewCount: 142,
    address: 'Panagal Park, T. Nagar, Chennai',
    distanceKm: 0.8,
    isOpen: true,
  );

  static const _previewStoreSnippet = StoreSnippet(
    id: 'store-preview-01',
    name: 'Maison Atelier Boutique',
  );

  /// 1. Complete Product with Colors, Sizes, Variant Stock & Reviews
  static final _doubleBreastedBlazer = ProductDetails(
    listing: ProductCardData.fromMoney(
      const ProductModel(
        id: 'prod-preview-variants',
        name: 'Oversized Double-Breasted Wool Blazer',
        brand: 'Maison Atelier',
        store: _previewStoreSnippet,
        category: 'Womenswear',
        subCategory: 'Jackets & Blazers',
        price: 2450.00,
        originalPrice: 3200.00,
        currency: 'INR',
        isWishlisted: false,
        rating: 4.9,
        reviewCount: 84,
        imageUrl: 'assets/images/categories/cat_womenswear.jpg',
        isDemoData: true,
      ),
      money: const Money(
        currency: 'INR',
        unitMinor: 245000,
        originalUnitMinor: 320000,
      ),
      availability: ProductCardAvailability.available,
    ),
    store: _previewStore,
    description: 'Crafted from 100% Australian merino virgin wool, this structured oversized blazer features notch lapels, padded shoulders, and tortoiseshell button fastenings. Ideal for layering over tailored pants or casual denim.',
    fabricCare: '100% Australian Merino Wool. Dry clean only. Warm iron under damp cloth.',
    fit: 'Oversized tailored drape with structured shoulder padding',
    style: 'Modern Parisian tailoring',
    features: const [
      'Australian Merino Wool',
      'Double-Breasted',
      'Tortoiseshell Buttons',
      'Full Satin Lining',
    ],
    // Base fallback images
    images: const [
      'assets/images/categories/cat_womenswear.jpg',
      'assets/images/categories/cat_streetwear.jpg',
    ],
    // Colors with dedicated color-specific images
    colors: const [
      ProductColor(
        name: 'Charcoal Black',
        hex: '#1E293B',
        images: [
          'assets/images/categories/cat_streetwear.jpg',
          'assets/images/categories/cat_menswear.jpg',
        ],
      ),
      ProductColor(
        name: 'Warm Oat',
        hex: '#E2D4C9',
        images: [
          'assets/images/categories/cat_womenswear.jpg',
          'assets/images/categories/cat_luxury.jpg',
        ],
      ),
      ProductColor(
        name: 'Deep Sage',
        hex: '#3B4E43',
        images: ['assets/images/categories/cat_footwear.jpg'],
      ),
    ],
    sizes: const ['S', 'M', 'L', 'XL'],
    variants: const [
      // Charcoal Black variants: S, M are in stock; L, XL are out of stock
      ProductVariant(
        id: 'var-blazer-black-s',
        productId: 'prod-preview-variants',
        name: 'Charcoal Black / S',
        size: 'S',
        colorName: 'Charcoal Black',
        colorArgb: 0xFF1E293B,
        availability: ProductCardAvailability.available,
        stockQuantity: 4,
        images: ['assets/images/categories/cat_streetwear.jpg'],
      ),
      ProductVariant(
        id: 'var-blazer-black-m',
        productId: 'prod-preview-variants',
        name: 'Charcoal Black / M',
        size: 'M',
        colorName: 'Charcoal Black',
        colorArgb: 0xFF1E293B,
        availability: ProductCardAvailability.available,
        stockQuantity: 2,
        images: ['assets/images/categories/cat_streetwear.jpg'],
      ),
      ProductVariant(
        id: 'var-blazer-black-l',
        productId: 'prod-preview-variants',
        name: 'Charcoal Black / L',
        size: 'L',
        colorName: 'Charcoal Black',
        colorArgb: 0xFF1E293B,
        availability: ProductCardAvailability.outOfStock,
        stockQuantity: 0,
        images: ['assets/images/categories/cat_streetwear.jpg'],
      ),
      ProductVariant(
        id: 'var-blazer-black-xl',
        productId: 'prod-preview-variants',
        name: 'Charcoal Black / XL',
        size: 'XL',
        colorName: 'Charcoal Black',
        colorArgb: 0xFF1E293B,
        availability: ProductCardAvailability.outOfStock,
        stockQuantity: 0,
        images: ['assets/images/categories/cat_streetwear.jpg'],
      ),

      // Warm Oat variants: S is out of stock; M, L, XL are in stock
      ProductVariant(
        id: 'var-blazer-oat-s',
        productId: 'prod-preview-variants',
        name: 'Warm Oat / S',
        size: 'S',
        colorName: 'Warm Oat',
        colorArgb: 0xFFE2D4C9,
        availability: ProductCardAvailability.outOfStock,
        stockQuantity: 0,
        images: ['assets/images/categories/cat_womenswear.jpg'],
      ),
      ProductVariant(
        id: 'var-blazer-oat-m',
        productId: 'prod-preview-variants',
        name: 'Warm Oat / M',
        size: 'M',
        colorName: 'Warm Oat',
        colorArgb: 0xFFE2D4C9,
        availability: ProductCardAvailability.available,
        stockQuantity: 5,
        images: ['assets/images/categories/cat_womenswear.jpg'],
      ),
      ProductVariant(
        id: 'var-blazer-oat-l',
        productId: 'prod-preview-variants',
        name: 'Warm Oat / L',
        size: 'L',
        colorName: 'Warm Oat',
        colorArgb: 0xFFE2D4C9,
        availability: ProductCardAvailability.available,
        stockQuantity: 3,
        images: ['assets/images/categories/cat_womenswear.jpg'],
      ),
      ProductVariant(
        id: 'var-blazer-oat-xl',
        productId: 'prod-preview-variants',
        name: 'Warm Oat / XL',
        size: 'XL',
        colorName: 'Warm Oat',
        colorArgb: 0xFFE2D4C9,
        availability: ProductCardAvailability.available,
        stockQuantity: 1,
        images: ['assets/images/categories/cat_womenswear.jpg'],
      ),

      // Deep Sage variants: All sold out
      ProductVariant(
        id: 'var-blazer-sage-s',
        productId: 'prod-preview-variants',
        name: 'Deep Sage / S',
        size: 'S',
        colorName: 'Deep Sage',
        colorArgb: 0xFF3B4E43,
        availability: ProductCardAvailability.outOfStock,
        stockQuantity: 0,
      ),
      ProductVariant(
        id: 'var-blazer-sage-m',
        productId: 'prod-preview-variants',
        name: 'Deep Sage / M',
        size: 'M',
        colorName: 'Deep Sage',
        colorArgb: 0xFF3B4E43,
        availability: ProductCardAvailability.outOfStock,
        stockQuantity: 0,
      ),
      ProductVariant(
        id: 'var-blazer-sage-l',
        productId: 'prod-preview-variants',
        name: 'Deep Sage / L',
        size: 'L',
        colorName: 'Deep Sage',
        colorArgb: 0xFF3B4E43,
        availability: ProductCardAvailability.outOfStock,
        stockQuantity: 0,
      ),
      ProductVariant(
        id: 'var-blazer-sage-xl',
        productId: 'prod-preview-variants',
        name: 'Deep Sage / XL',
        size: 'XL',
        colorName: 'Deep Sage',
        colorArgb: 0xFF3B4E43,
        availability: ProductCardAvailability.outOfStock,
        stockQuantity: 0,
      ),
    ],
    sampleReviews: const [
      ProductReview(
        id: 'rev-101',
        productId: 'prod-preview-variants',
        author: 'Sophia L.',
        rating: 5,
        date: '2 days ago',
        comment: 'The 100% Australian merino virgin wool feels incredibly soft and structured. Notch lapels and shoulder padding give it a sharp, elegant silhouette over denim or tailored trousers.',
        helpfulCount: 14,
        verifiedPurchase: true,
      ),
      ProductReview(
        id: 'rev-102',
        productId: 'prod-preview-variants',
        author: 'Elena R.',
        rating: 5,
        date: '1 week ago',
        comment: 'Impeccable tailoring from Maison Atelier. The oversized fit drapes beautifully without feeling boxy. Ready for pickup at the Panagal Park boutique in 15 mins!',
        helpfulCount: 9,
        verifiedPurchase: false,
      ),
    ],
    reviewCount: 84,
    averageRating: 4.9,
    isDemoData: true,
  );

  /// 2. Product With Colors But NO Size Requirements (e.g. Leather Bag)
  /// Also includes pure White (with outline) and pure Red colors to verify swatch rendering!
  static final _leatherToteBag = ProductDetails(
    listing: ProductCardData.fromMoney(
      const ProductModel(
        id: 'prod-preview-no-size',
        name: 'Structured Minimalist Leather Tote',
        brand: 'Maison Atelier',
        store: _previewStoreSnippet,
        category: 'Accessories & Bags',
        subCategory: 'Totes & Handbags',
        price: 3999.00,
        originalPrice: 4999.00,
        currency: 'INR',
        isWishlisted: false,
        rating: 4.8,
        reviewCount: 36,
        imageUrl: 'assets/images/categories/cat_accessories.jpg',
        isDemoData: true,
      ),
      money: const Money(
        currency: 'INR',
        unitMinor: 399900,
        originalUnitMinor: 499900,
      ),
      availability: ProductCardAvailability.available,
    ),
    store: _previewStore,
    description: 'Italian full-grain calfskin tote with suede interior lining, reinforced base, and interior zip compartment. Sized to fit a 14-inch laptop seamlessly.',
    fabricCare: '100% Full-Grain Leather. Wipe clean with soft damp cloth.',
    features: const [
      'Full-Grain Calfskin',
      'Laptop Compatible',
      'Magnetic Closure',
    ],
    images: const ['assets/images/categories/cat_accessories.jpg'],
    colors: const [
      ProductColor(
        name: 'White',
        hex: '#FFFFFF',
        images: ['assets/images/categories/cat_luxury.jpg'],
      ),
      ProductColor(
        name: 'Red',
        hex: '#EF4444',
        images: ['assets/images/categories/cat_womenswear.jpg'],
      ),
      ProductColor(
        name: 'Black',
        hex: '#000000',
        images: ['assets/images/categories/cat_streetwear.jpg'],
      ),
      ProductColor(
        name: 'Camel Tan',
        hex: '#D27D2D',
        images: ['assets/images/categories/cat_accessories.jpg'],
      ),
    ],
    sizes: const [], // No sizes required!
    variants: const [
      ProductVariant(
        id: 'var-bag-white',
        productId: 'prod-preview-no-size',
        name: 'White',
        colorName: 'White',
        colorArgb: 0xFFFFFFFF,
        availability: ProductCardAvailability.available,
        stockQuantity: 3,
        images: ['assets/images/categories/cat_luxury.jpg'],
      ),
      ProductVariant(
        id: 'var-bag-red',
        productId: 'prod-preview-no-size',
        name: 'Red',
        colorName: 'Red',
        colorArgb: 0xFFEF4444,
        // Synthetic available option for the requested Red selection capture.
        // Deep Sage on the blazer remains the sold-out color scenario.
        availability: ProductCardAvailability.available,
        stockQuantity: 3,
        images: ['assets/images/categories/cat_womenswear.jpg'],
      ),
      ProductVariant(
        id: 'var-bag-black',
        productId: 'prod-preview-no-size',
        name: 'Black',
        colorName: 'Black',
        colorArgb: 0xFF000000,
        availability: ProductCardAvailability.available,
        stockQuantity: 5,
        images: ['assets/images/categories/cat_streetwear.jpg'],
      ),
      ProductVariant(
        id: 'var-bag-tan',
        productId: 'prod-preview-no-size',
        name: 'Camel Tan',
        colorName: 'Camel Tan',
        colorArgb: 0xFFD27D2D,
        availability: ProductCardAvailability.available,
        stockQuantity: 4,
        images: ['assets/images/categories/cat_accessories.jpg'],
      ),
    ],
    sampleReviews: const [
      ProductReview(
        id: 'rev-201',
        productId: 'prod-preview-no-size',
        author: 'Priya S.',
        rating: 5,
        date: '3 days ago',
        comment: 'The leather quality is exceptional. Holds my laptop and daily essentials comfortably.',
        helpfulCount: 7,
        verifiedPurchase: true,
      ),
    ],
    reviewCount: 36,
    averageRating: 4.8,
    isDemoData: true,
  );

  /// 3. Product With Sizes But NO Color Options (e.g. Footwear / Sneakers)
  static final _tennisSneakers = ProductDetails(
    listing: ProductCardData.fromMoney(
      const ProductModel(
        id: 'prod-preview-no-color',
        name: 'Court Classic Leather Tennis Sneakers',
        brand: 'Kith & Thread',
        store: _previewStoreSnippet,
        category: 'Footwear & Sneakers',
        subCategory: 'Sneakers',
        price: 4200.00,
        originalPrice: null, // No discount
        currency: 'INR',
        isWishlisted: false,
        rating: 4.7,
        reviewCount: 52,
        imageUrl: 'assets/images/categories/cat_footwear.jpg',
        isDemoData: true,
      ),
      money: const Money(currency: 'INR', unitMinor: 420000),
      availability: ProductCardAvailability.available,
    ),
    store: _previewStore,
    description: 'Low-top court sneakers constructed with smooth calf leather, vulcanized rubber cupsole, and cushioned OrthoLite insole for all-day comfort.',
    fabricCare: 'Leather upper with rubber sole. Use leather cleaner.',
    features: const [
      'Smooth Calf Leather',
      'OrthoLite Insole',
      'Vulcanized Cupsole',
    ],
    images: const ['assets/images/categories/cat_footwear.jpg'],
    colors: const [], // No colors!
    sizes: const ['UK 7', 'UK 8', 'UK 9', 'UK 10', 'UK 11'],
    variants: const [
      ProductVariant(
        id: 'var-shoe-7',
        productId: 'prod-preview-no-color',
        name: 'UK 7',
        size: 'UK 7',
        availability: ProductCardAvailability.available,
      ),
      ProductVariant(
        id: 'var-shoe-8',
        productId: 'prod-preview-no-color',
        name: 'UK 8',
        size: 'UK 8',
        availability: ProductCardAvailability.available,
      ),
      ProductVariant(
        id: 'var-shoe-9',
        productId: 'prod-preview-no-color',
        name: 'UK 9',
        size: 'UK 9',
        availability: ProductCardAvailability.available,
      ),
      ProductVariant(
        id: 'var-shoe-10',
        productId: 'prod-preview-no-color',
        name: 'UK 10',
        size: 'UK 10',
        availability: ProductCardAvailability.outOfStock, // Sold out
      ),
      ProductVariant(
        id: 'var-shoe-11',
        productId: 'prod-preview-no-color',
        name: 'UK 11',
        size: 'UK 11',
        availability: ProductCardAvailability.outOfStock, // Sold out
      ),
    ],
    reviews: const [],
    reviewCount: 52,
    averageRating: 4.7,
    isDemoData: true,
  );

  /// 4. Product With Unknown Stock
  static final _chanderiDupatta = ProductDetails(
    listing: ProductCardData.fromMoney(
      const ProductModel(
        id: 'prod-preview-unknown-stock',
        name: 'Handloom Chanderi Silk Zari Dupatta',
        brand: 'Aura Boutique',
        store: _previewStoreSnippet,
        category: 'Womenswear',
        subCategory: 'Dupattas & Scarves',
        price: 1850.00,
        originalPrice: 2200.00,
        currency: 'INR',
        isWishlisted: false,
        rating: 4.6,
        reviewCount: 18,
        imageUrl: 'assets/images/categories/cat_luxury.jpg',
        isDemoData: true,
      ),
      money: const Money(
        currency: 'INR',
        unitMinor: 185000,
        originalUnitMinor: 220000,
      ),
      availability: ProductCardAvailability.unknown,
    ),
    store: _previewStore,
    description: 'Pure Chanderi silk dupatta with delicate woven gold zari borders and floral motifs.',
    fabricCare: 'Dry clean only.',
    images: const ['assets/images/categories/cat_luxury.jpg'],
    colors: const [
      ProductColor(name: 'Gold Zari', hex: '#D4AF37'),
      ProductColor(name: 'Emerald Green', hex: '#059669'),
    ],
    variants: const [
      ProductVariant(
        id: 'var-dupatta-gold',
        productId: 'prod-preview-unknown-stock',
        name: 'Gold Zari',
        colorName: 'Gold Zari',
        colorArgb: 0xFFD4AF37,
        availability: ProductCardAvailability.unknown,
      ),
      ProductVariant(
        id: 'var-dupatta-emerald',
        productId: 'prod-preview-unknown-stock',
        name: 'Emerald Green',
        colorName: 'Emerald Green',
        colorArgb: 0xFF059669,
        availability: ProductCardAvailability.unknown,
      ),
    ],
    isDemoData: true,
  );

  /// 5. Product With Absent Description and Written Reviews (Honest Empty States)
  static final _emptyMetadataProduct = ProductDetails(
    listing: ProductCardData.fromMoney(
      const ProductModel(
        id: 'prod-preview-empty-meta',
        name: 'Sample Raw Fabric Swatch Card',
        brand: 'Studio Chennai',
        store: _previewStoreSnippet,
        category: 'Accessories',
        subCategory: 'Samples',
        price: 350.00,
        currency: 'INR',
        isWishlisted: false,
        rating: null,
        reviewCount: 0,
        imageUrl: 'assets/images/categories/cat_streetwear.jpg',
        isDemoData: true,
      ),
      money: const Money(currency: 'INR', unitMinor: 35000),
      availability: ProductCardAvailability.available,
    ),
    store: _previewStore,
    description: null, // Absent description
    fabricCare: null, // Absent fabric care
    images: const ['assets/images/categories/cat_streetwear.jpg'],
    colors: const [],
    sizes: const [],
    variants: const [],
    reviews: const [], // Absent reviews
    reviewCount: 0,
    averageRating: null,
    isDemoData: true,
  );
}
