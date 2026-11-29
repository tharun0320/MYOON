import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Centralized design tokens and typography for Myoon filter sheets.
class FilterThemeTokens {
  static const primary = AppColors.primary;
  static const primaryText = AppColors.primaryDark;
  static const selectedSurface = AppColors.lavenderTint;
  static const ink = AppColors.textPrimary;
  static const secondary = AppColors.textBody;
  static const muted = AppColors.textMuted;
  static const surface = AppColors.surfaceSubtle;
  static const border = AppColors.border;
  static const divider = AppColors.divider;
  static const starGold = AppColors.ratingStar;
  static const radioBorder = AppColors.borderStrong;
  static const activeRadioBg = AppColors.lavenderTint;

  static const curve = Cubic(.25, 1, .5, 1);

  static TextStyle text(
    double size, [
    FontWeight weight = FontWeight.w500,
    Color color = ink,
  ]) => TextStyle(
    fontFamily: 'PlusJakartaSans',
    fontSize: size,
    fontWeight: weight,
    color: color,
  );
}

/// Modal container wrapper that standardizes rounded top corners, background color,
/// keyboard insets, and max height.
class FilterSheetContainer extends StatelessWidget {
  const FilterSheetContainer({
    super.key,
    required this.header,
    required this.body,
    required this.footer,
    this.maxHeightFraction = 0.9,
  });

  final Widget header;
  final Widget body;
  final Widget footer;
  final double maxHeightFraction;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: Material(
        color: FilterThemeTokens.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight:
                (MediaQuery.sizeOf(context).height - inset) * maxHeightFraction,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              header,
              Flexible(child: body),
              footer,
            ],
          ),
        ),
      ),
    );
  }
}

/// Standardized filter sheet header with centered title, top drag handle,
/// and optional close button.
class FilterSheetHeader extends StatelessWidget {
  const FilterSheetHeader({
    super.key,
    this.title = 'Filters',
    this.showCloseButton = false,
    this.onClose,
  });

  final String title;
  final bool showCloseButton;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.surface,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(60, 26, 60, 14),
            child: Text(
              title,
              style: FilterThemeTokens.text(18, FontWeight.w700),
            ),
          ),
          Positioned(
            top: 8,
            child: Semantics(
              button: true,
              label: 'Dismiss filters',
              onTap: onClose ?? () => Navigator.of(context).pop(),
              child: Container(
                key: const ValueKey('filter-drag-handle'),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.borderStrong,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
          ),
          if (showCloseButton)
            Positioned(
              right: 12,
              top: 0,
              bottom: 0,
              child: Center(
                child: IconButton(
                  tooltip: 'Dismiss filters',
                  icon: const Icon(
                    Icons.close,
                    size: 20,
                    color: AppColors.secondary,
                  ),
                  onPressed: onClose ?? () => Navigator.of(context).pop(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// White card container with 22dp radius and soft shadow.
class FilterCard extends StatelessWidget {
  const FilterCard({super.key, this.cardKey, required this.children});

  final String? cardKey;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: cardKey != null ? ValueKey('filter-card-$cardKey') : null,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: FilterThemeTokens.border),
        boxShadow: const [
          BoxShadow(
            color: AppColors.shadowXs,
            offset: Offset(0, 2),
            blurRadius: 6,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// 1px divider for separating accordion items within a FilterCard.
class FilterDivider extends StatelessWidget {
  const FilterDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 18),
      child: Divider(height: 1, thickness: 1, color: FilterThemeTokens.divider),
    );
  }
}

/// Smooth accordion with animated rotation chevron and AnimatedSize expansion.
class FilterAccordion extends StatelessWidget {
  const FilterAccordion({
    super.key,
    required this.id,
    required this.title,
    required this.value,
    required this.expanded,
    required this.onToggle,
    required this.child,
    this.isHighlightValue = false,
  });

  final String id;
  final String title;
  final String value;
  final bool expanded;
  final VoidCallback onToggle;
  final Widget child;
  final bool isHighlightValue;

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 220);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: expanded,
          child: InkWell(
            key: ValueKey('accordion-$id'),
            onTap: onToggle,
            borderRadius: BorderRadius.circular(22),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: LayoutBuilder(
                builder: (context, constraints) => Row(
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth / 2,
                      ),
                      child: Text(
                        title,
                        style: FilterThemeTokens.text(14.5, FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        value,
                        textAlign: TextAlign.right,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: FilterThemeTokens.text(
                          13.5,
                          isHighlightValue ? FontWeight.w600 : FontWeight.w500,
                          isHighlightValue
                              ? FilterThemeTokens.primaryText
                              : FilterThemeTokens.secondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedRotation(
                      turns: expanded ? .25 : 0,
                      duration: duration,
                      curve: FilterThemeTokens.curve,
                      child: const Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: FilterThemeTokens.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        ClipRect(
          child: disableAnimations
              ? (expanded
                    ? Padding(
                        key: ValueKey('content-$id'),
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                        child: child,
                      )
                    : const SizedBox(width: double.infinity))
              : AnimatedSize(
                  duration: duration,
                  curve: FilterThemeTokens.curve,
                  alignment: Alignment.topCenter,
                  child: expanded
                      ? TweenAnimationBuilder<double>(
                          key: ValueKey('content-$id'),
                          tween: Tween(begin: 0, end: 1),
                          duration: duration,
                          builder: (_, v, c) => Opacity(
                            opacity: v,
                            child: Transform.translate(
                              offset: Offset(0, -4 * (1 - v)),
                              child: c,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                            child: child,
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),
        ),
      ],
    );
  }
}

/// Radio row option for single-select lists like Sort or Rating.
class FilterRadioOption extends StatelessWidget {
  const FilterRadioOption({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.star = false,
    this.check = false,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool star;
  final bool check;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? FilterThemeTokens.activeRadioBg
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 15,
                  color: star
                      ? FilterThemeTokens.starGold
                      : onTap == null
                      ? FilterThemeTokens.muted
                      : selected
                      ? FilterThemeTokens.primary
                      : FilterThemeTokens.secondary,
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  label,
                  style: FilterThemeTokens.text(
                    13,
                    selected ? FontWeight.w700 : FontWeight.w500,
                    onTap == null
                        ? FilterThemeTokens.muted
                        : selected
                        ? FilterThemeTokens.primaryText
                        : FilterThemeTokens.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (check)
                SizedBox(
                  width: 16,
                  height: 16,
                  child: selected
                      ? const Icon(
                          Icons.check,
                          size: 15,
                          color: FilterThemeTokens.primary,
                        )
                      : null,
                )
              else
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      width: selected ? 2 : 1.5,
                      color: selected
                          ? FilterThemeTokens.primary
                          : FilterThemeTokens.radioBorder,
                    ),
                  ),
                  child: selected
                      ? Center(
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: FilterThemeTokens.primary,
                            ),
                          ),
                        )
                      : null,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pill chip button for categories, brands, sizes, etc.
class FilterOptionChip extends StatelessWidget {
  const FilterOptionChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? FilterThemeTokens.selectedSurface
                : FilterThemeTokens.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? FilterThemeTokens.primary
                  : FilterThemeTokens.border,
            ),
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: FilterThemeTokens.text(
                12.5,
                selected ? FontWeight.w700 : FontWeight.w500,
                selected ? FilterThemeTokens.ink : AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Checkbox/switch row for boolean filters like Open Stores Only or In Stock Only.
class FilterSwitchRow extends StatelessWidget {
  const FilterSwitchRow({
    super.key,
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.onChanged,
  });

  final String label;
  final String subtitle;
  final bool selected;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: selected,
      enabled: onChanged != null,
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!selected),
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: FilterThemeTokens.text(
                        14.5,
                        FontWeight.w700,
                        onChanged == null
                            ? FilterThemeTokens.secondary
                            : FilterThemeTokens.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: FilterThemeTokens.text(
                        11.5,
                        FontWeight.w500,
                        FilterThemeTokens.secondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: selected
                      ? FilterThemeTokens.primary
                      : AppColors.surface,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: selected
                        ? FilterThemeTokens.primary
                        : FilterThemeTokens.radioBorder,
                    width: 1.5,
                  ),
                ),
                child: selected
                    ? const Icon(Icons.check, size: 13, color: Colors.white)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Standardized sticky bottom footer with Clear All and Show Results buttons.
class FilterSheetFooter extends StatelessWidget {
  const FilterSheetFooter({
    super.key,
    required this.onClear,
    required this.onApply,
    required this.clearChild,
    required this.applyChild,
    this.canApply = true,
  });

  final VoidCallback onClear;
  final VoidCallback? onApply;
  final Widget clearChild;
  final Widget applyChild;
  final bool canApply;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: FilterThemeTokens.surface,
        border: Border(top: BorderSide(color: FilterThemeTokens.border)),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadowMd,
            offset: Offset(0, -4),
            blurRadius: 16,
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: onClear,
                style: OutlinedButton.styleFrom(
                  backgroundColor: AppColors.surface,
                  foregroundColor: FilterThemeTokens.ink,
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 12,
                  ),
                  side: const BorderSide(color: FilterThemeTokens.border),
                  shape: const StadiumBorder(),
                  textStyle: FilterThemeTokens.text(14, FontWeight.w700),
                ),
                child: FittedBox(fit: BoxFit.scaleDown, child: clearChild),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: canApply ? onApply : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: FilterThemeTokens.primary,
                  foregroundColor: AppColors.onPrimary,
                  elevation: 3,
                  shadowColor: FilterThemeTokens.primary.withValues(alpha: .28),
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 12,
                  ),
                  shape: const StadiumBorder(),
                  textStyle: FilterThemeTokens.text(14, FontWeight.w700),
                ),
                child: FittedBox(fit: BoxFit.scaleDown, child: applyChild),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
