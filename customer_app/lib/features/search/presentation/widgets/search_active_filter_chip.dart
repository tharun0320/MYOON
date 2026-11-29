import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_colors.dart';

/// Shared removable chip for applied Search filters.
class SearchActiveFilterChip extends StatelessWidget {
  const SearchActiveFilterChip({
    super.key,
    required this.label,
    required this.onRemove,
  });

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: AppColors.surfaceMuted,
      borderRadius: BorderRadius.circular(9999),
      border: Border.all(color: AppColors.border),
    ),
    padding: const EdgeInsets.only(left: 10, right: 4, top: 3, bottom: 3),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(width: 4),
        Semantics(
          button: true,
          label: 'Remove $label filter',
          excludeSemantics: true,
          child: InkWell(
            onTap: onRemove,
            borderRadius: BorderRadius.circular(999),
            child: const Padding(
              padding: EdgeInsets.all(3),
              child: Icon(
                Icons.close_rounded,
                size: 12,
                color: AppColors.secondary,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// One applied filter shown as a removable chip.
typedef SearchFilterChipItem = ({
  Key? key,
  String label,
  VoidCallback onRemove,
});

/// The applied-filter row shared by the Products and Stores tabs: wrapping
/// chips 6 dp apart and the inline "Clear all" link, 16 dp from the edges.
/// Renders nothing when no filter is active.
class SearchActiveFilterChips extends StatelessWidget {
  const SearchActiveFilterChips({
    super.key,
    required this.items,
    required this.onClearAll,
    this.clearAllKey,
  });

  final List<SearchFilterChipItem> items;
  final VoidCallback onClearAll;
  final Key? clearAllKey;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final item in items)
            SearchActiveFilterChip(
              key: item.key,
              label: item.label,
              onRemove: item.onRemove,
            ),
          Semantics(
            button: true,
            label: 'Reset all filters',
            child: InkWell(
              key: clearAllKey,
              onTap: onClearAll,
              borderRadius: BorderRadius.circular(999),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  'Clear all',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
