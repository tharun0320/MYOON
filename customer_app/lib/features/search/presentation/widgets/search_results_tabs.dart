import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_colors.dart';

enum SearchResultsTab { products, stores }

/// Two rounded tabs above submitted results. Selected: Blueberry Purple with
/// white text; unselected: Pearl White with a Silver outline.
class SearchResultsTabs extends StatelessWidget {
  const SearchResultsTabs({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final SearchResultsTab selected;
  final ValueChanged<SearchResultsTab> onSelected;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    Widget tab(SearchResultsTab value, String label) {
      final isSelected = value == selected;
      return Expanded(
        child: Semantics(
          button: true,
          selected: isSelected,
          label: '$label results',
          excludeSemantics: true,
          child: GestureDetector(
            key: ValueKey('search-tab-${value.name}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => onSelected(value),
            child: AnimatedContainer(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              constraints: const BoxConstraints(minHeight: 40),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected ? AppColors.primary : AppColors.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: isSelected ? AppColors.primary : AppColors.border,
                ),
                boxShadow: isSelected
                    ? const [
                        BoxShadow(
                          color: AppColors.primaryShadowMd,
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ]
                    : const [],
              ),
              child: TweenAnimationBuilder<Color?>(
                tween: ColorTween(
                  end: isSelected ? AppColors.onPrimary : AppColors.textBody,
                ),
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                builder: (context, color, child) => ColorFiltered(
                  colorFilter: ColorFilter.mode(
                    color ?? AppColors.textBody,
                    BlendMode.srcIn,
                  ),
                  child: child!,
                ),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      key: const ValueKey('search-results-tabs'),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Row(
        children: [
          tab(SearchResultsTab.products, 'Products'),
          const SizedBox(width: 10),
          tab(SearchResultsTab.stores, 'Stores'),
        ],
      ),
    );
  }
}
