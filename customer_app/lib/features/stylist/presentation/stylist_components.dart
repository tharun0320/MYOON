import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/product_card.dart';
import '../../wishlist/presentation/providers/wishlist_provider.dart';
import '../domain/stylist_repository.dart';

const _shadow = [
  BoxShadow(color: AppColors.shadowMd, blurRadius: 12, offset: Offset(0, 3)),
];

class StylistWelcomeBanner extends StatelessWidget {
  const StylistWelcomeBanner({super.key});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.lavenderSubtle,
      borderRadius: BorderRadius.circular(20),
      boxShadow: _shadow,
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Stack(
        children: [
          const Positioned(
            right: 10,
            top: 8,
            child: Icon(
              LucideIcons.sparkles,
              size: 17,
              color: AppColors.lavender,
            ),
          ),
          Row(
            children: [
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(16) > 24
                    ? 68
                    : 102,
                height: 108,
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    const Positioned(
                      left: 8,
                      right: 4,
                      bottom: -9,
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppColors.lavenderTint,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: Image.asset(
                        'assets/images/auth/fashion_model.webp',
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ],
                ),
              ),
              const Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(10, 14, 22, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Find your perfect look',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                          height: 1.2,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Get outfit ideas, style suggestions, and handpicked picks from MYOON products.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: AppColors.textBody,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

const _prompts = [
  (
    label: 'College look',
    icon: LucideIcons.graduationCap,
    question: 'Can you suggest an outfit for a college event?',
  ),
  (
    label: 'Office look',
    icon: LucideIcons.briefcase,
    question: 'What can I wear to the office?',
  ),
  (
    label: 'Party look',
    icon: LucideIcons.martini,
    question: 'Can you suggest a look for a party?',
  ),
  (
    label: 'Wedding look',
    icon: LucideIcons.gem,
    question: 'What can I wear to a wedding?',
  ),
  (
    label: 'Casual dresses',
    icon: LucideIcons.sun,
    question: 'Can you show me casual dresses?',
  ),
];

class StylistQuickPrompts extends StatelessWidget {
  const StylistQuickPrompts({super.key, required this.onPrompt});

  final ValueChanged<String>? onPrompt;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Try a quick prompt',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
      const SizedBox(height: 4),
      Wrap(
        spacing: 7,
        runSpacing: 0,
        children: [
          for (final prompt in _prompts)
            ActionChip(
              key: ValueKey('stylist-prompt-${prompt.label}'),
              label: Text(prompt.label),
              avatar: Icon(
                prompt.icon,
                size: 16,
                color: AppColors.secondaryDark,
              ),
              onPressed: onPrompt == null
                  ? null
                  : () => onPrompt!(prompt.question),
              backgroundColor: AppColors.surface,
              disabledColor: AppColors.surface,
              shape: const StadiumBorder(),
              side: const BorderSide(color: AppColors.lavenderBorder),
              elevation: 1,
              shadowColor: AppColors.shadowMd,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              labelPadding: const EdgeInsets.symmetric(horizontal: 3),
              labelStyle: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
        ],
      ),
    ],
  );
}

class StylistMessageBubble extends StatelessWidget {
  const StylistMessageBubble({
    super.key,
    this.isUser = false,
    required this.child,
  });

  final bool isUser;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final avatar = CircleAvatar(
      radius: 14,
      backgroundColor: isUser
          ? AppColors.lavenderSubtle
          : AppColors.secondary.withValues(alpha: .12),
      child: Icon(
        isUser ? LucideIcons.userRound : LucideIcons.bot,
        size: 16,
        color: isUser ? AppColors.primary : AppColors.secondaryDark,
      ),
    );
    return Row(
      mainAxisAlignment: isUser
          ? MainAxisAlignment.end
          : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!isUser) ...[avatar, const SizedBox(width: 8)],
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            decoration: BoxDecoration(
              color: isUser ? AppColors.lavenderTint : AppColors.surface,
              borderRadius: BorderRadius.circular(15),
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: isUser ? AppColors.primaryDark : AppColors.textPrimary,
              ),
              child: child,
            ),
          ),
        ),
        if (isUser) ...[const SizedBox(width: 8), avatar],
      ],
    );
  }
}

class StylistProductCarousel extends ConsumerWidget {
  const StylistProductCarousel({
    super.key,
    required this.reply,
    required this.onOpenProduct,
  });

  final StylistReply reply;
  final ValueChanged<String> onOpenProduct;

  @override
  Widget build(BuildContext context, WidgetRef ref) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 12.0;
      // Match Home's two columns at standard text size. The carousel can
      // give enlarged text more room without changing the shared card.
      final columnWidth = (constraints.maxWidth - gap) / 2;
      final textScale = MediaQuery.textScalerOf(context).scale(12) / 12;
      final width = (columnWidth * textScale).clamp(
        columnWidth,
        constraints.maxWidth,
      );
      return SingleChildScrollView(
        key: const ValueKey('stylist-products'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: gap,
          children: [
            for (final item in reply.products)
              SizedBox(
                width: width,
                child: ProductCard(
                  key: ValueKey('stylist-product-${item.id}'),
                  data: item.cardData,
                  onTap: () => onOpenProduct(item.id),
                  onFavoriteToggle: () => ref
                      .read(wishlistProvider.notifier)
                      .toggleWishlist(
                        item.id,
                        onError: (message) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context)
                            ..clearSnackBars()
                            ..showSnackBar(SnackBar(content: Text(message)));
                        },
                      ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class StylistCatalogNote extends StatelessWidget {
  const StylistCatalogNote({super.key, required this.preview});

  final bool preview;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const Icon(LucideIcons.info, size: 14, color: AppColors.primary),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          preview
              ? 'Preview · Recommendations use MYOON demo catalog products.'
              : 'Recommendations use catalog products already loaded in MYOON.',
          style: const TextStyle(fontSize: 11, color: AppColors.textBody),
        ),
      ),
    ],
  );
}

class StylistMessageComposer extends StatefulWidget {
  const StylistMessageComposer({
    super.key,
    required this.controller,
    required this.busy,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool busy;
  final ValueChanged<String> onSend;

  @override
  State<StylistMessageComposer> createState() => _StylistMessageComposerState();
}

class _StylistMessageComposerState extends State<StylistMessageComposer>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final FocusNode _focusNode;
  late final AnimationController _primaryRotation;
  late final AnimationController _secondaryRotation;
  late final AnimationController _innerRotation;
  late final AnimationController _focusController;
  late final Animation<double> _focusAnimation;

  bool _hovered = false;
  bool _reduceMotion = false;
  bool _tickerEnabled = true;
  bool _appResumed = true;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    final lifecycle = binding.lifecycleState;
    _appResumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _focusNode = FocusNode()..addListener(_handleFocusChanged);

    // Primary highlight cycle: approximately 8 seconds for a continuous 360° loop.
    _primaryRotation = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    );

    // Secondary layer cycle: approximately 11 seconds for independent, slower flow.
    _secondaryRotation = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 11),
    );

    // Inner soft highlight cycle: approximately 9.5 seconds for multi-phase sheen.
    _innerRotation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 9500),
    );

    // Focus emphasis: 400ms smooth transition modulating highlight and glow intensity.
    _focusController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _focusAnimation = CurvedAnimation(
      parent: _focusController,
      curve: const Cubic(.25, .1, .25, 1),
      reverseCurve: const Cubic(.25, .1, .25, 1),
    );

    _syncPlayback();
  }

  void _handleFocusChanged() {
    _syncFocusTarget();
  }

  void _setHovered(bool hovered) {
    if (_hovered == hovered) return;
    _hovered = hovered;
    _syncFocusTarget();
  }

  void _syncFocusTarget() {
    if (_reduceMotion) {
      _focusController.value = _focusNode.hasFocus ? 1.0 : 0.0;
      return;
    }
    if (_focusNode.hasFocus) {
      _focusController.forward();
    } else if (_hovered) {
      _focusController.animateTo(0.25);
    } else {
      _focusController.reverse();
    }
  }

  void _syncPlayback() {
    if (_reduceMotion) {
      _primaryRotation.stop();
      _secondaryRotation.stop();
      _innerRotation.stop();
      _focusController.value = _focusNode.hasFocus ? 1.0 : 0.0;
    } else if (!_tickerEnabled || !_appResumed) {
      _primaryRotation.stop();
      _secondaryRotation.stop();
      _innerRotation.stop();
      _focusController.stop();
    } else {
      if (!_primaryRotation.isAnimating) {
        _primaryRotation.repeat();
      }
      if (!_secondaryRotation.isAnimating) {
        _secondaryRotation.repeat();
      }
      if (!_innerRotation.isAnimating) {
        _innerRotation.repeat();
      }
      _syncFocusTarget();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _syncPlayback();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    _syncPlayback();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focusNode
      ..removeListener(_handleFocusChanged)
      ..dispose();
    _primaryRotation.dispose();
    _secondaryRotation.dispose();
    _innerRotation.dispose();
    _focusController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
    child: MouseRegion(
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: const _StylistComposerSurfacePainter(),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  key: const ValueKey('stylist-composer-shell'),
                  painter: StylistComposerBorderPainter(
                    primaryRotation: _primaryRotation,
                    secondaryRotation: _secondaryRotation,
                    innerRotation: _innerRotation,
                    focusProgress: _focusAnimation,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
            child: Row(
              children: [
                Expanded(
                  child: ConstrainedBox(
                    // Keep long drafts scrollable in short keyboard viewports.
                    constraints: const BoxConstraints(maxHeight: 72),
                    child: TextField(
                      key: const ValueKey('stylist-input'),
                      controller: widget.controller,
                      focusNode: _focusNode,
                      minLines: 1,
                      maxLines: 3,
                      keyboardType: TextInputType.multiline,
                      textInputAction: TextInputAction.send,
                      textAlignVertical: TextAlignVertical.center,
                      textCapitalization: TextCapitalization.sentences,
                      onSubmitted: widget.busy ? null : widget.onSend,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textPrimary,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'Ask about outfits or styles...',
                        hintMaxLines: 1,
                        hintStyle: TextStyle(color: AppColors.textMuted),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        isCollapsed: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 5),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: widget.controller,
                  builder: (context, value, _) {
                    final canSend =
                        !widget.busy && value.text.trim().isNotEmpty;
                    return SizedBox.square(
                      dimension: 48,
                      child: IconButton(
                        key: const ValueKey('stylist-send'),
                        tooltip: 'Send message',
                        onPressed: canSend
                            ? () => widget.onSend(value.text)
                            : null,
                        icon: const Center(
                          child: Icon(LucideIcons.send, size: 22),
                        ),
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.onPrimary,
                          disabledBackgroundColor: AppColors.primary.withValues(
                            alpha: .72,
                          ),
                          disabledForegroundColor: AppColors.onPrimary,
                          padding: EdgeInsets.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: const CircleBorder(),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

const _composerEase = Cubic(.25, .1, .25, 1);

class _ComposerGradientLayer {
  const _ComposerGradientLayer({
    required this.restAngle,
    required this.focusTravel,
    required this.timing,
    required this.inset,
    required this.width,
    required this.blur,
    required this.colors,
    required this.stops,
    required this.restOpacity,
    required this.focusOpacity,
  });

  final double restAngle, focusTravel, inset, width, blur;
  final Curve timing;
  final List<Color> colors;
  final List<double> stops;
  final double restOpacity, focusOpacity;
}

// Uiverse.io by Lakshay-art. The CSS glow, darkBorderBg, border and white
// pseudo-elements map to four compact stadium strokes in back-to-front order.
const _composerLayers = [
  _ComposerGradientLayer(
    restAngle: 60,
    focusTravel: 360,
    timing: Interval(0, 1, curve: _composerEase),
    inset: -1.8,
    width: 3.6,
    blur: 2.5,
    colors: [
      Colors.transparent,
      AppColors.lavender,
      AppColors.primary,
      AppColors.primary,
      AppColors.lavender,
      Colors.transparent,
      Colors.transparent,
      AppColors.lavender,
      AppColors.secondary,
      AppColors.secondary,
      AppColors.lavender,
      Colors.transparent,
    ],
    stops: [0, .06, .10, .22, .28, .46, .50, .54, .58, .70, .76, 1],
    restOpacity: .16,
    focusOpacity: .42,
  ),
  _ComposerGradientLayer(
    restAngle: 82,
    focusTravel: 348,
    timing: Interval(.06, .99, curve: _composerEase),
    inset: -.3,
    width: 2.2,
    blur: .6,
    colors: [
      Colors.transparent,
      AppColors.lavender,
      AppColors.primary,
      AppColors.primary,
      AppColors.lavender,
      Colors.transparent,
      Colors.transparent,
      AppColors.lavender,
      AppColors.secondary,
      AppColors.secondary,
      AppColors.lavender,
      Colors.transparent,
    ],
    stops: [0, .06, .10, .22, .28, .46, .50, .54, .58, .70, .76, 1],
    restOpacity: .32,
    focusOpacity: .72,
  ),
  _ComposerGradientLayer(
    restAngle: 70,
    focusTravel: 370,
    timing: Interval(.02, .96, curve: _composerEase),
    inset: 1.0,
    width: 2.0,
    blur: 0,
    colors: [
      Color(0x47CBCDEE),
      AppColors.lavender,
      AppColors.primary,
      AppColors.primary,
      AppColors.lavender,
      Color(0x47CBCDEE),
      AppColors.lavender,
      AppColors.secondary,
      AppColors.secondary,
      AppColors.lavender,
      Color(0x47CBCDEE),
    ],
    stops: [0, .04, .08, .24, .29, .48, .52, .56, .72, .78, 1],
    restOpacity: .85,
    focusOpacity: 1,
  ),
  _ComposerGradientLayer(
    restAngle: 83,
    focusTravel: 354,
    timing: Interval(.10, 1, curve: _composerEase),
    inset: 1.6,
    width: 1.4,
    blur: .5,
    colors: [
      Colors.transparent,
      AppColors.lavender,
      AppColors.primary,
      AppColors.primary,
      AppColors.lavender,
      Colors.transparent,
      Colors.transparent,
      AppColors.lavender,
      AppColors.secondary,
      AppColors.secondary,
      AppColors.lavender,
      Colors.transparent,
    ],
    stops: [0, .04, .08, .22, .28, .45, .50, .54, .60, .72, .78, 1],
    restOpacity: .30,
    focusOpacity: .68,
  ),
];

@visibleForTesting
class StylistComposerBorderPainter extends CustomPainter {
  StylistComposerBorderPainter({
    required this.primaryRotation,
    required this.secondaryRotation,
    required this.innerRotation,
    required this.focusProgress,
  }) : super(
         repaint: Listenable.merge([
           primaryRotation,
           secondaryRotation,
           innerRotation,
           focusProgress,
         ]),
       );

  final Animation<double> primaryRotation;
  final Animation<double> secondaryRotation;
  final Animation<double> innerRotation;
  final Animation<double> focusProgress;

  double get highlight => focusProgress.value;

  Animation<double> get transition => primaryRotation;

  bool get isAnimating =>
      primaryRotation.isAnimating ||
      secondaryRotation.isAnimating ||
      innerRotation.isAnimating ||
      focusProgress.isAnimating;

  double layerAngle(int index) {
    final layer = _composerLayers[index];
    final progress = switch (index) {
      0 => secondaryRotation.value,
      1 => secondaryRotation.value,
      2 => primaryRotation.value,
      3 => innerRotation.value,
      _ => primaryRotation.value,
    };
    return (layer.restAngle + 360.0 * progress) % 360.0;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final pill = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.height / 2),
    );
    final strength = highlight;

    for (var i = 0; i < _composerLayers.length; i++) {
      final layer = _composerLayers[i];
      final opacity =
          layer.restOpacity +
          (layer.focusOpacity - layer.restOpacity) * strength;
      final sweep = SweepGradient(
        colors: [
          for (final color in layer.colors)
            color.withValues(alpha: color.a * opacity),
        ],
        stops: layer.stops,
        transform: GradientRotation((layerAngle(i) - 90) * math.pi / 180),
      );
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = layer.width
        ..shader = sweep.createShader(rect);
      if (layer.blur > 0) {
        paint.maskFilter = MaskFilter.blur(BlurStyle.normal, layer.blur);
      }
      canvas.drawRRect(pill.deflate(layer.inset), paint);
    }
  }

  @override
  bool shouldRepaint(covariant StylistComposerBorderPainter oldDelegate) =>
      oldDelegate.primaryRotation != primaryRotation ||
      oldDelegate.secondaryRotation != secondaryRotation ||
      oldDelegate.innerRotation != innerRotation ||
      oldDelegate.focusProgress != focusProgress;
}

class _StylistComposerSurfacePainter extends CustomPainter {
  const _StylistComposerSurfacePainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final pill = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.height / 2),
    );
    final shadowPath = Path()..addRRect(pill.shift(const Offset(0, 1.5)));
    canvas.drawShadow(shadowPath, AppColors.shadowXs, 1.5, false);
    canvas.drawRRect(pill, Paint()..color = AppColors.surface);
  }

  @override
  bool shouldRepaint(covariant _StylistComposerSurfacePainter oldDelegate) =>
      false;
}
