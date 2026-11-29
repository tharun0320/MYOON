import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../config/app_config.dart';

import '../theme/app_colors.dart';

class HomeNetworkMedia extends StatefulWidget {
  const HomeNetworkMedia({
    super.key,
    required this.url,
    required this.semanticLabel,
    required this.fallbackLabel,
    required this.fallbackIcon,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
  });

  final String url;
  final String semanticLabel;
  final String fallbackLabel;
  final IconData fallbackIcon;
  final BoxFit fit;
  final Alignment alignment;

  @override
  State<HomeNetworkMedia> createState() => _HomeNetworkMediaState();
}

class _HomeNetworkMediaState extends State<HomeNetworkMedia> {
  int _attempt = 0;

  String get _resolvedUrl {
    final value = widget.url.trim();
    if (value.isEmpty) return '';
    final uri = Uri.tryParse(value);
    if (uri != null && uri.hasScheme) return value;
    return Uri.parse(AppConfig.apiBaseUrl).resolve(value).toString();
  }

  bool get _isSvg {
    final uri = Uri.tryParse(_resolvedUrl);
    return uri != null && uri.path.toLowerCase().endsWith('.svg');
  }

  void _retry() => setState(() => _attempt++);

  @override
  Widget build(BuildContext context) {
    if (widget.url.startsWith('assets/')) {
      return Image.asset(
        widget.url,
        fit: widget.fit,
        alignment: widget.alignment,
        semanticLabel: widget.semanticLabel,
        errorBuilder: (_, _, _) =>
            _UnavailableMedia(widget: widget, onRetry: _retry),
      );
    }
    final url = _resolvedUrl;
    if (url.isEmpty) return _UnavailableMedia(widget: widget, onRetry: null);

    return KeyedSubtree(
      key: ValueKey((url, _attempt)),
      child: _isSvg
          ? SvgPicture.network(
              url,
              fit: widget.fit,
              alignment: widget.alignment,
              semanticsLabel: widget.semanticLabel,
              placeholderBuilder: (_) => const _MediaLoading(),
              errorBuilder: (_, _, _) =>
                  _UnavailableMedia(widget: widget, onRetry: _retry),
            )
          : Image.network(
              url,
              fit: widget.fit,
              alignment: widget.alignment,
              semanticLabel: widget.semanticLabel,
              loadingBuilder: (context, child, progress) =>
                  progress == null ? child : const _MediaLoading(),
              errorBuilder: (_, _, _) =>
                  _UnavailableMedia(widget: widget, onRetry: _retry),
            ),
    );
  }
}

class _MediaLoading extends StatelessWidget {
  const _MediaLoading();

  @override
  Widget build(BuildContext context) => Container(
    color: AppColors.surfaceMuted,
    alignment: Alignment.center,
    child: const SizedBox(
      width: 18,
      height: 18,
      child: CircularProgressIndicator(
        strokeWidth: 2,
        color: AppColors.textMuted,
      ),
    ),
  );
}

class _UnavailableMedia extends StatelessWidget {
  const _UnavailableMedia({required this.widget, required this.onRetry});

  final HomeNetworkMedia widget;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.fallbackLabel,
    child: Container(
      color: AppColors.surfaceSubtle,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(widget.fallbackIcon, color: AppColors.textMuted),
          const SizedBox(height: 4),
          Text(
            widget.fallbackLabel,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 10, color: AppColors.textBody),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 2),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 30),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Retry', style: TextStyle(fontSize: 10)),
            ),
          ],
        ],
      ),
    ),
  );
}
