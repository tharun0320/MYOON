import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../domain/models/search_suggestion_model.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/distance_formatter.dart';
import 'search_store_row.dart';

class SearchSuggestionsView extends StatelessWidget {
  final String query;
  final List<SearchSuggestionItem> suggestions;
  final bool isLoading;
  final String? errorMessage;
  final ValueChanged<SearchSuggestionItem> onSelect;
  final ValueChanged<String> onSubmitDirect;

  /// Opens Store Details for a store suggestion; without it, store rows keep
  /// the store-scoped search action.
  final ValueChanged<String>? onOpenStore;

  const SearchSuggestionsView({
    super.key,
    required this.query,
    required this.suggestions,
    required this.isLoading,
    this.errorMessage,
    required this.onSelect,
    required this.onSubmitDirect,
    this.onOpenStore,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading && suggestions.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 36),
        child: Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
            ),
          ),
        ),
      );
    }

    if (errorMessage != null && suggestions.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Center(
          child: Column(
            children: [
              Text(
                errorMessage!,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textBody,
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => onSubmitDirect(query),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text('Search for "$query"'),
              ),
            ],
          ),
        ),
      );
    }

    if (suggestions.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
        child: Center(
          child: InkWell(
            onTap: () => onSubmitDirect(query),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Press Enter to search for "$query"',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textBody,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      );
    }

    final phrases = suggestions
        .where((s) => s.kind == SuggestionKind.phrase)
        .toList();
    final brands = suggestions
        .where((s) => s.kind == SuggestionKind.brand)
        .toList();
    final categories = suggestions
        .where((s) => s.kind == SuggestionKind.category)
        .toList();
    final stores = suggestions
        .where((s) => s.kind == SuggestionKind.store)
        .toList();

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        if (phrases.isNotEmpty) ...[
          _buildSectionHeader('SUGGESTIONS'),
          ...phrases.map(
            (item) =>
                _buildRow(item, Icons.search_rounded, AppColors.secondary),
          ),
        ],
        if (brands.isNotEmpty) ...[
          const SizedBox(height: 8),
          _buildSectionHeader('BRANDS'),
          ...brands.map(
            (item) => _buildRow(item, Icons.sell_outlined, AppColors.secondary),
          ),
        ],
        if (categories.isNotEmpty) ...[
          const SizedBox(height: 8),
          _buildSectionHeader('CATEGORIES'),
          ...categories.map(
            (item) =>
                _buildRow(item, Icons.grid_view_rounded, AppColors.secondary),
          ),
        ],
        if (stores.isNotEmpty) ...[
          const SizedBox(height: 8),
          _buildSectionHeader('NEARBY STORES'),
          ...stores.map(
            (item) => item.store == null
                ? _buildRow(
                    item,
                    Icons.location_on_rounded,
                    AppColors.secondary,
                  )
                : SearchStoreRow(
                    store: item.store!,
                    onTap: () {
                      final id = item.action.storeId ?? item.store!.id;
                      onOpenStore != null ? onOpenStore!(id) : onSelect(item);
                    },
                  ),
          ),
        ],
      ],
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Text(
        title,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppColors.textMuted,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildRow(SearchSuggestionItem item, IconData icon, Color iconColor) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onSelect(item),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.divider)),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: iconColor),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  item.label,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (DistanceFormatter.format(item.distanceKm) != null) ...[
                const SizedBox(width: 8),
                Text(
                  DistanceFormatter.format(item.distanceKm)!,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textBody,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
