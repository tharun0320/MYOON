import '../../data/models/category_model.dart';

/// Existing presentation; group keys are the backend's canonical enum values.
class HomeCategoryTab {
  final String id;
  final String label;

  /// Slug of the owner-supplied icon pack in assets/icons/categories.
  final String icon;
  final Set<String> backendSlugs;

  const HomeCategoryTab(this.id, this.label, this.icon, this.backendSlugs);

  List<CategoryModel> resolve(List<CategoryModel> categories) => id == 'all'
      ? categories
      : categories
            .where(
              (category) =>
                  category.fashionGroup == id ||
                  backendSlugs.contains(category.slug),
            )
            .toList();
}

const homeCategoryTabs = [
  HomeCategoryTab('all', 'All Items', 'all_items', {}),
  HomeCategoryTab('womenswear', 'Womenswear', 'womenswear', {'womenswear'}),
  HomeCategoryTab('menswear', 'Menswear', 'menswear', {'menswear'}),
  HomeCategoryTab('streetwear', 'Streetwear & Urban', 'streetwear', {
    'streetwear',
    'streetwear-urban',
  }),
  HomeCategoryTab('footwear', 'Footwear & Sneakers', 'footwear', {
    'footwear',
    'footwear-sneakers',
  }),
  HomeCategoryTab('luxury', 'Luxury & Designer', 'luxury', {
    'luxury',
    'luxury-designer',
  }),
  HomeCategoryTab('accessories', 'Accessories & Bags', 'accessories', {
    'accessories',
    'accessories-bags',
  }),
];
