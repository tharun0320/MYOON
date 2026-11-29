import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/press_effect.dart';
import '../../domain/models/category_card_model.dart';

/// Short card title and subtitle for a category. Fixed browsing copy for the
/// six known categories (no counts or inventory claims); any other category
/// falls back to its own name and subcategories.
abstract final class CategoryCardCopy {
  static const _bySlug = {
    'womenswear': ('Women', 'Dresses, Tops, Ethnic & more'),
    // U+2011 (non-breaking hyphen) keeps "T-shirts" on one line.
    'menswear': ('Men', 'Shirts, T‑shirts, Jackets & more'),
    'streetwear': ('Streetwear', 'Urban styles & essentials'),
    'footwear': ('Footwear', 'Sneakers, Casuals & more'),
    'luxury': ('Luxury', 'Premium fashion & brands'),
    'accessories': ('Accessories', 'Watches, Bags, Jewellery & more'),
  };

  /// Slugs shown as the two large cards, in this order, when present.
  static const featuredSlugs = ['womenswear', 'menswear'];

  static (String title, String subtitle) of(CategoryCardModel category) {
    final known = _bySlug[category.slug];
    if (known != null) return known;
    final subs = category.subcategories.take(3).join(', ');
    return (category.name, subs.isEmpty ? '' : '$subs & more');
  }
}

/// Approved bundled photos for the six categories, keyed by catalog slug.
/// Used until the catalog supplies approved category images.
abstract final class CategoryArtwork {
  static const _bySlug = {
    'womenswear': ('cat_womenswear.jpg', Alignment.topCenter),
    'menswear': ('cat_menswear.jpg', Alignment.center),
    'streetwear': ('cat_streetwear.jpg', Alignment.center),
    'footwear': ('cat_footwear.jpg', Alignment.center),
    'luxury': ('cat_luxury.jpg', Alignment.center),
    'accessories': ('cat_accessories.jpg', Alignment.center),
  };

  static (String, Alignment)? of(CategoryCardModel category) {
    final own = category.imageAsset;
    if (own != null && own.isNotEmpty) return (own, category.objectAlignment);
    final known = _bySlug[category.slug];
    return known == null
        ? null
        : ('assets/images/categories/${known.$1}', known.$2);
  }
}

/// Image-based category card. [featured] is the tall top-row card with text
/// over a Blueberry Purple gradient; otherwise a compact card with the photo
/// above a Pearl White text panel. Both carry a Turquoise arrow action.
class CategoryCard extends StatelessWidget {
  final CategoryCardModel category;
  final VoidCallback onTap;
  final bool featured;

  const CategoryCard({
    super.key,
    required this.category,
    required this.onTap,
    this.featured = false,
  });

  static const radius = 20.0;

  @override
  Widget build(BuildContext context) {
    final (title, subtitle) = CategoryCardCopy.of(category);
    return PressEffect(
      onTap: onTap,
      scale: 0.98,
      child: Semantics(
        button: true,
        label: subtitle.isEmpty
            ? 'Explore $title'
            : 'Explore $title. $subtitle',
        excludeSemantics: true,
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: AppColors.border),
            boxShadow: const [
              BoxShadow(
                color: AppColors.shadowMd,
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: featured
              ? _featured(title, subtitle)
              : _compact(title, subtitle),
        ),
      ),
    );
  }

  Widget _featured(String title, String subtitle) => AspectRatio(
    aspectRatio: 0.84,
    child: Stack(
      fit: StackFit.expand,
      children: [
        _image(),
        // Brand gradient keeps white text readable on any photo.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppColors.primary.withValues(alpha: 0),
                AppColors.primary.withValues(alpha: .45),
                AppColors.primary.withValues(alpha: .88),
              ],
              stops: const [0.38, 0.62, 1.0],
            ),
          ),
        ),
        Positioned(
          left: 14,
          right: 12,
          bottom: 14,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      key: ValueKey('category-title-${category.slug}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                        letterSpacing: -0.3,
                        color: AppColors.onPrimary,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          height: 1.3,
                          color: AppColors.onPrimary.withValues(alpha: .92),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const _ArrowAction(onImage: true),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _compact(String title, String subtitle) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AspectRatio(aspectRatio: 1.7, child: _image()),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      key: ValueKey('category-title-${category.slug}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                        letterSpacing: -0.2,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          height: 1.3,
                          color: AppColors.slate,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const _ArrowAction(onImage: false),
            ],
          ),
        ),
      ),
    ],
  );

  /// A backend image when the catalog provides one; otherwise the approved
  /// bundled photo for the category (explicit presentation fallback).
  Widget _image() {
    final bundled = CategoryArtwork.of(category);
    final url = category.imageUrl;
    Widget asset() => bundled == null
        ? _fallback()
        : Image.asset(
            bundled.$1,
            fit: BoxFit.cover,
            alignment: bundled.$2,
            errorBuilder: (_, _, _) => _fallback(),
          );
    if (url != null && url.isNotEmpty) {
      return Image.network(
        url,
        fit: BoxFit.cover,
        alignment: category.objectAlignment,
        errorBuilder: (_, _, _) => asset(),
      );
    }
    return asset();
  }

  // Soft Lavender placeholder when a photo is missing or fails.
  Widget _fallback() => const ColoredBox(
    color: AppColors.lavenderTint,
    child: Center(
      child: Icon(Icons.image_outlined, size: 30, color: AppColors.lavender),
    ),
  );
}

/// Small circular arrow: Pearl White on photos, a pale Turquoise disc on
/// the Pearl White panel; the arrow itself is always Turquoise.
class _ArrowAction extends StatelessWidget {
  const _ArrowAction({required this.onImage});
  final bool onImage;

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 32,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: onImage
          ? AppColors.surface
          : AppColors.secondary.withValues(alpha: .12),
    ),
    child: Icon(
      Icons.arrow_forward_rounded,
      size: 18,
      color: AppColors.secondary,
    ),
  );
}

/// Featured + grid layout: the two featured categories as tall cards, the
/// rest two per row as compact cards of equal height.
class CategoryFeaturedGrid extends StatelessWidget {
  const CategoryFeaturedGrid({
    super.key,
    required this.categories,
    required this.onTap,
  });

  final List<CategoryCardModel> categories;
  final ValueChanged<CategoryCardModel> onTap;

  static const gap = 12.0;

  @override
  Widget build(BuildContext context) {
    var featured = [
      for (final slug in CategoryCardCopy.featuredSlugs)
        ...categories.where((c) => c.slug == slug),
    ];
    if (featured.isEmpty) featured = categories.take(2).toList();
    final rest = categories.where((c) => !featured.contains(c)).toList();

    Widget card(CategoryCardModel c, {bool isFeatured = false}) => CategoryCard(
      key: ValueKey('category-card-${c.slug}'),
      category: c,
      featured: isFeatured,
      onTap: () => onTap(c),
    );

    Widget row(List<Widget> children) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: children[0]),
          const SizedBox(width: gap),
          Expanded(child: children.length > 1 ? children[1] : const SizedBox()),
        ],
      ),
    );

    // Each row takes its taller card's natural height, so text never
    // overflows at any size and neighbours line up.
    return Column(
      children: [
        row([for (final c in featured) card(c, isFeatured: true)]),
        for (var i = 0; i < rest.length; i += 2) ...[
          const SizedBox(height: gap),
          row([for (final c in rest.skip(i).take(2)) card(c)]),
        ],
      ],
    );
  }
}
