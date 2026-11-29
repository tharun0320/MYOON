import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';
import '../theme/app_typography.dart';
import 'press_effect.dart';

/// One pill in a [CategoryPillSelector]. [iconSlug] names the owner-supplied
/// icon pack in assets/icons/categories (`<slug>_default.svg`, drawn in the
/// theme's text colour, and `<slug>_on_primary.svg`, white on the purple
/// selected pill).
class CategoryPillItem {
  const CategoryPillItem({
    required this.id,
    required this.label,
    required this.iconSlug,
  });
  final String id;
  final String label;
  final String iconSlug;
}

/// Myoon category row: one horizontally scrolling line of content-width
/// pills, a softly animated purple selection, and the
/// selected pill scrolled into view.
class CategoryPillSelector extends StatefulWidget {
  const CategoryPillSelector({
    super.key,
    required this.items,
    required this.selectedId,
    required this.onSelected,
  });

  final List<CategoryPillItem> items;
  final String selectedId;
  final ValueChanged<String> onSelected;

  static const iconDirectory = 'assets/icons/categories';
  static String iconAsset(String slug, {required bool selected}) =>
      '$iconDirectory/${slug}_${selected ? 'on_primary' : 'default'}.svg';

  /// Unselected icons follow the theme text colour rather than the colour
  /// baked into the asset, so a palette change never needs new artwork.
  static const iconTint = ColorFilter.mode(
    AppColors.textPrimary,
    BlendMode.srcIn,
  );

  // Compact mobile pill: 40 dp visual height inside a 48 dp tap target.
  static const _height = 40.0;
  static const _horizontalPadding = 14.0;
  static const _iconSize = AppIconSize.md;
  static const _iconGap = AppSpacing.xs;
  static const _pillGap = AppSpacing.xs;
  static const _touchHeight = AppSpacing.minTapTarget;
  static const _touchSlack = (_touchHeight - _height) / 2;

  // Room inside the clipped scroll view so pill shadows are not cut off.
  static const _shadowRoom = EdgeInsets.only(bottom: 6);

  /// Space above / below the visible pills (tap slack plus shadow room) at
  /// default text size, for parents that align the row to section spacing.
  static const topSpace = _touchSlack;
  static const bottomSpace = _touchSlack + 6;

  static const labelStyle = TextStyle(
    fontFamily: AppTypography.fontFamily,
    fontSize: 13,
    height: 1.3,
  );

  @override
  State<CategoryPillSelector> createState() => _CategoryPillSelectorState();
}

class _CategoryPillSelectorState extends State<CategoryPillSelector> {
  final _keys = <String, GlobalKey>{};
  final _scroll = ScrollController();
  int _revealRevision = 0;
  bool _dragging = false;
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  GlobalKey _keyFor(String id) => _keys.putIfAbsent(id, GlobalKey.new);

  @override
  void didUpdateWidget(CategoryPillSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedId != widget.selectedId) _reveal(widget.selectedId);
  }

  void _reveal(String id) {
    final revision = ++_revealRevision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          revision != _revealRevision ||
          _dragging ||
          !_scroll.hasClients) {
        return;
      }
      final pill = _keys[id]?.currentContext?.findRenderObject();
      if (pill == null) return;
      // Stop an older reveal even when the latest choice is already visible.
      if (_scroll.position.isScrollingNotifier.value) {
        _scroll.jumpTo(_scroll.offset);
      }
      final viewport = RenderAbstractViewport.of(pill);
      final start =
          viewport.getOffsetToReveal(pill, 0).offset - AppSpacing.screen;
      final end =
          viewport.getOffsetToReveal(pill, 1).offset + AppSpacing.screen;
      final current = _scroll.offset;
      if (current >= end && current <= start) return;
      final target = (current < end ? end : start).clamp(
        _scroll.position.minScrollExtent,
        _scroll.position.maxScrollExtent,
      );
      if (MediaQuery.disableAnimationsOf(context)) {
        _scroll.jumpTo(target);
      } else {
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final textScaler = MediaQuery.textScalerOf(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    // Measure at the bold weight so a pill never changes width on selection.
    final measureStyle = DefaultTextStyle.of(context).style.merge(
      CategoryPillSelector.labelStyle.copyWith(fontWeight: FontWeight.w700),
    );
    final widths = <double>[];
    var height = CategoryPillSelector._height;
    for (final item in items) {
      final painter = TextPainter(
        text: TextSpan(text: item.label, style: measureStyle),
        textDirection: Directionality.of(context),
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      widths.add(
        painter.width.ceilToDouble() +
            CategoryPillSelector._horizontalPadding * 2 +
            CategoryPillSelector._iconSize +
            CategoryPillSelector._iconGap,
      );
      height = math.max(height, painter.height + 16);
      painter.dispose();
    }

    if (items.isEmpty) return const SizedBox.shrink();
    final touch = math.max(CategoryPillSelector._touchHeight, height);

    final totalWidth =
        widths.fold<double>(0, (sum, w) => sum + w) +
        CategoryPillSelector._pillGap * (widths.length - 1);
    final pillRadius = BorderRadius.circular(AppRadius.pill);

    Widget row(Widget Function(int i) pill) => Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: CategoryPillSelector._pillGap),
          pill(i),
        ],
      ],
    );

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is ScrollStartNotification &&
            notification.dragDetails != null) {
          _dragging = true;
          _revealRevision++;
        }
        if (notification is ScrollEndNotification) _dragging = false;
        return false;
      },
      child: SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        padding:
            const EdgeInsets.symmetric(horizontal: AppSpacing.screen) +
            CategoryPillSelector._shadowRoom,
        child: SizedBox(
          width: totalWidth,
          height: touch,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              row((i) {
                final item = items[i];
                final selected = item.id == widget.selectedId;
                return Semantics(
                  button: true,
                  selected: selected,
                  label: 'Category ${item.label}',
                  child: PressEffect(
                    key: _keyFor(item.id),
                    scale: 0.98,
                    releaseDuration: const Duration(milliseconds: 100),
                    onTap: () {
                      widget.onSelected(item.id);
                    },
                    child: SizedBox(
                      width: widths[i],
                      height: touch,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          AnimatedContainer(
                            key: ValueKey('category_bg_${item.id}'),
                            width: widths[i],
                            height: height,
                            duration: reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 200),
                            curve: Curves.easeInOut,
                            decoration: BoxDecoration(
                              color: selected
                                  ? AppColors.primary
                                  : AppColors.surface,
                              borderRadius: pillRadius,
                              border: Border.all(
                                color: selected
                                    ? AppColors.primary
                                    : AppColors.border,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: selected
                                      ? AppColors.primaryShadowMd
                                      : AppColors.shadowSm,
                                  blurRadius: selected ? 8 : 6,
                                  offset: Offset(0, selected ? 3 : 2),
                                ),
                              ],
                            ),
                          ),
                          TweenAnimationBuilder<double>(
                            tween: Tween<double>(end: selected ? 1 : 0),
                            duration: reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 200),
                            curve: Curves.easeInOut,
                            builder: (context, active, _) => Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                // Owner icon artwork, unchanged: the outline
                                // is tinted with the theme's chocolate text
                                // colour and cross-fades to the white
                                // on-primary variant.
                                SizedBox.square(
                                  dimension: CategoryPillSelector._iconSize,
                                  child: Stack(
                                    children: [
                                      for (final on in [false, true])
                                        Opacity(
                                          opacity: on ? active : 1 - active,
                                          child: SvgPicture.asset(
                                            CategoryPillSelector.iconAsset(
                                              item.iconSlug,
                                              selected: on,
                                            ),
                                            width:
                                                CategoryPillSelector._iconSize,
                                            height:
                                                CategoryPillSelector._iconSize,
                                            colorFilter: on
                                                ? null
                                                : CategoryPillSelector.iconTint,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(
                                  width: CategoryPillSelector._iconGap,
                                ),
                                Text(
                                  item.label,
                                  maxLines: 1,
                                  softWrap: false,
                                  style: CategoryPillSelector.labelStyle
                                      .copyWith(
                                        fontWeight: selected
                                            ? FontWeight.w700
                                            : FontWeight.w600,
                                        color: Color.lerp(
                                          AppColors.textPrimary,
                                          AppColors.onPrimary,
                                          active,
                                        ),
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
              }),
            ],
          ),
        ),
      ),
    );
  }
}
