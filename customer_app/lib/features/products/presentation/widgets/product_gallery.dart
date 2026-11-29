import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'product_details_style.dart';
import 'product_photo.dart';

import '../../../../core/theme/app_colors.dart';

class ProductGallery extends StatefulWidget {
  const ProductGallery({
    super.key,
    required this.images,
    required this.productName,
    required this.onAspectRatio,
  });

  final List<String> images;
  final String productName;
  final ValueChanged<double> onAspectRatio;

  @override
  State<ProductGallery> createState() => _ProductGalleryState();
}

class _ProductGalleryState extends State<ProductGallery> {
  int index = 0;
  final ratios = <int, double>{};
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void didUpdateWidget(ProductGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.images != oldWidget.images) {
      setState(() => index = 0);
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.images.isEmpty) {
      return const ColoredBox(
        color: ProductDetailsStyle.mediaSurface,
        child: Center(
          child: Text(
            'No product images supplied',
            style: TextStyle(
              fontSize: 13,
              color: AppColors.textBody,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
    }

    return ColoredBox(
      color: ProductDetailsStyle.mediaSurface,
      child: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            key: const ValueKey('product-gallery'),
            controller: _pageController,
            itemCount: widget.images.length,
            onPageChanged: (page) {
              setState(() => index = page);
              widget.onAspectRatio(ratios[page] ?? .8);
            },
            itemBuilder: (context, page) => Semantics(
              button: true,
              label:
                  'View image ${page + 1} of ${widget.images.length} full screen',
              child: GestureDetector(
                onTap: () => showDialog<void>(
                  context: context,
                  useSafeArea: false,
                  builder: (_) => ProductImageViewer(
                    images: widget.images,
                    productName: widget.productName,
                    initialIndex: index,
                  ),
                ),
                child: ProductPhoto(
                  url: widget.images[page],
                  fit: BoxFit.cover,
                  label: '${widget.productName}, image ${page + 1}',
                  onAspectRatio: (ratio) {
                    if (ratios[page] != ratio) {
                      ratios[page] = ratio;
                      if (index == page) widget.onAspectRatio(ratio);
                    }
                  },
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 14,
            right: 14,
            child: Semantics(
              liveRegion: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.scrim,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  child: Text(
                    '${index + 1}/${widget.images.length}',
                    key: const ValueKey('gallery-count'),
                    style: ProductDetailsStyle.text(
                      11,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (widget.images.length > 1)
            Positioned(
              bottom: 14,
              left: 14,
              child: Row(
                children: [
                  for (var page = 0; page < widget.images.length; page++)
                    AnimatedContainer(
                      duration: ProductDetailsStyle.motion(context),
                      margin: const EdgeInsets.only(right: 5),
                      width: page == index ? 18 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: page == index
                            ? AppColors.primary
                            : AppColors.surface,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class ProductImageViewer extends StatefulWidget {
  const ProductImageViewer({
    super.key,
    required this.images,
    required this.productName,
    required this.initialIndex,
  });

  final List<String> images;
  final String productName;
  final int initialIndex;

  @override
  State<ProductImageViewer> createState() => _ProductImageViewerState();
}

class _ProductImageViewerState extends State<ProductImageViewer> {
  late int index = widget.initialIndex;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Dialog.fullscreen(
      backgroundColor: AppColors.mediaBackdrop,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Close image viewer',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, color: Colors.white),
                  ),
                  const Spacer(),
                  Text(
                    'Image ${index + 1} of ${widget.images.length}',
                    style: ProductDetailsStyle.text(
                      14,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const Spacer(),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            Expanded(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Center(
                  child: ProductPhoto(
                    url: widget.images[index],
                    label: '${widget.productName}, image ${index + 1}',
                  ),
                ),
              ),
            ),
            if (widget.images.length > 1)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'Previous image',
                      onPressed: index > 0
                          ? () => setState(() => index--)
                          : null,
                      icon: const Icon(
                        LucideIcons.chevronLeft,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 16),
                    IconButton(
                      tooltip: 'Next image',
                      onPressed: index < widget.images.length - 1
                          ? () => setState(() => index++)
                          : null,
                      icon: const Icon(
                        LucideIcons.chevronRight,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
