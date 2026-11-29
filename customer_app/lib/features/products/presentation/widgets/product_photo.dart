import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import 'product_details_style.dart';

/// Bounded decode, an actual image aspect ratio, and recoverable media errors.
class ProductPhoto extends StatefulWidget {
  const ProductPhoto({
    super.key,
    required this.url,
    required this.label,
    this.onAspectRatio,
    this.fit = BoxFit.contain,
  });
  final String url, label;
  final ValueChanged<double>? onAspectRatio;
  final BoxFit fit;
  @override
  State<ProductPhoto> createState() => _ProductPhotoState();
}

class _ProductPhotoState extends State<ProductPhoto> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ImageProvider? _provider;
  int _attempt = 0;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(ProductPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _resolve();
  }

  void _resolve() {
    if (_listener != null) _stream?.removeListener(_listener!);
    final uri = Uri.tryParse(widget.url);
    if (widget.url.startsWith('assets/')) {
      _provider = AssetImage(widget.url);
    } else if (uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty) {
      _provider = ResizeImage.resizeIfNeeded(
        (MediaQuery.sizeOf(context).width *
                MediaQuery.devicePixelRatioOf(context))
            .ceil()
            .clamp(1, 1600),
        null,
        NetworkImage(widget.url),
      );
    } else {
      _provider = null;
      return;
    }
    _stream = _provider!.resolve(createLocalImageConfiguration(context));
    _listener = ImageStreamListener((info, _) {
      final ratio = info.image.width / info.image.height;
      info.dispose();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ratio.isFinite && ratio > 0) {
          widget.onAspectRatio?.call(ratio);
        }
      });
    }, onError: (Object error, StackTrace? stack) {});
    _stream!.addListener(_listener!);
  }

  @override
  void dispose() {
    if (_listener != null) _stream?.removeListener(_listener!);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _provider == null
      ? _failure()
      : Image(
          key: ValueKey((widget.url, _attempt)),
          image: _provider!,
          width: double.infinity,
          height: double.infinity,
          fit: widget.fit,
          alignment: widget.fit == BoxFit.cover
              ? const Alignment(0, -.35)
              : Alignment.center,
          semanticLabel: widget.label,
          frameBuilder: (context, child, frame, wasSync) =>
              frame != null || wasSync
              ? child
              : ColoredBox(
                  color: ProductDetailsStyle.mediaSurface,
                  child: Center(
                    child: Semantics(
                      label: 'Loading product image',
                      child: const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
                ),
          errorBuilder: (context, error, stack) => _failure(),
        );
  Widget _failure() => ColoredBox(
    color: ProductDetailsStyle.mediaSurface,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              LucideIcons.imageOff,
              size: 32,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: 8),
            Text(
              'Image unavailable',
              style: ProductDetailsStyle.text(13, color: AppColors.textBody),
            ),
            TextButton(
              onPressed: () async {
                final url = widget.url;
                await _provider?.evict(
                  configuration: createLocalImageConfiguration(context),
                );
                if (!mounted || widget.url != url) return;
                setState(() {
                  _attempt++;
                  _resolve();
                });
              },
              child: const Text('Retry image'),
            ),
          ],
        ),
      ),
    ),
  );
}
