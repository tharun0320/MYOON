import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../../features/home/data/models/store_model.dart';

/// A store's own logo in a round Pearl White frame. Missing, loading and failed
/// logos all show the Myoon storefront mark, so a broken image never breaks
/// the surrounding card or list.
class StoreLogo extends StatelessWidget {
  const StoreLogo({super.key, required this.logoUrl, this.size = 32});

  StoreLogo.forStore(StoreModel store, {Key? key, double size = 32})
    : this(
        key: key ?? ValueKey('store-logo-${store.id}'),
        logoUrl: store.logoUrl,
        size: size,
      );

  final String? logoUrl;
  final double size;

  bool get _hasLogo => (logoUrl ?? '').trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final url = (logoUrl ?? '').trim();
    final inner = size * .72;
    // Decode at the displayed size to avoid full-resolution logo bitmaps.
    final cacheSize = (inner * MediaQuery.devicePixelRatioOf(context)).ceil();
    final fallback = _StorefrontMark(size: size);
    Widget logo;
    if (!_hasLogo) {
      logo = fallback;
    } else {
      final isAsset = url.startsWith('assets/');
      Widget errorFallback(BuildContext _, Object _, StackTrace? _) => fallback;
      final image = isAsset
          ? Image.asset(
              url,
              width: inner,
              height: inner,
              fit: BoxFit.contain,
              cacheWidth: cacheSize,
              errorBuilder: errorFallback,
            )
          : Image.network(
              url,
              width: inner,
              height: inner,
              fit: BoxFit.contain,
              cacheWidth: cacheSize,
              errorBuilder: errorFallback,
              loadingBuilder: (context, child, progress) =>
                  progress == null ? child : fallback,
            );
      logo = Center(child: image);
    }
    return Semantics(
      image: true,
      label: _hasLogo ? 'Store logo' : 'Store',
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.surface,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.border),
        ),
        child: logo,
      ),
    );
  }
}

class _StorefrontMark extends StatelessWidget {
  const _StorefrontMark({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => ColoredBox(
    key: const ValueKey('store-logo-fallback'),
    color: AppColors.lavenderSubtle,
    child: Center(
      child: Icon(LucideIcons.store, size: size * .5, color: AppColors.primary),
    ),
  );
}

/// Shown only for `isVerified == true` from a trusted source.
class StoreVerifiedBadge extends StatelessWidget {
  const StoreVerifiedBadge({super.key, this.size = 16});
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Verified store',
    child: Semantics(
      label: 'Verified store: identity confirmed by Myoon',
      excludeSemantics: true,
      child: Icon(LucideIcons.badgeCheck, size: size, color: AppColors.primary),
    ),
  );
}
