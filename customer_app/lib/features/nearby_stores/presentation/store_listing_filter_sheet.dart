import 'package:flutter/material.dart';

import '../../../core/widgets/filter_sheet_components.dart';
import '../../home/data/models/home_metadata.dart';
import '../../home/data/models/store_model.dart';
import '../domain/store_listing_filters.dart';

/// Store listing filter sheet unified with Myoon's approved Search filter UI.
/// Draft selections are committed only when "Show results" is tapped.
class StoreListingFilterSheet extends StatefulWidget {
  const StoreListingFilterSheet({
    super.key,
    required this.initialFilters,
    required this.stores,
  });

  final StoreListingFilters initialFilters;
  final List<StoreModel> stores;

  static Future<StoreListingFilters?> show(
    BuildContext context, {
    required StoreListingFilters initialFilters,
    required List<StoreModel> stores,
  }) => showModalBottomSheet<StoreListingFilters>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    barrierColor: Colors.black.withValues(alpha: .5),
    backgroundColor: Colors.transparent,
    builder: (_) =>
        StoreListingFilterSheet(initialFilters: initialFilters, stores: stores),
  );

  @override
  State<StoreListingFilterSheet> createState() =>
      _StoreListingFilterSheetState();
}

class _StoreListingFilterSheetState extends State<StoreListingFilterSheet> {
  late StoreListingFilters draft;
  String? open = 'sort';
  final ScrollController scroll = ScrollController();
  final Map<String, GlobalKey> keys = {};

  @override
  void initState() {
    super.initState();
    draft = widget.initialFilters;
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void toggle(String id) {
    setState(() => open = open == id ? null : id);
    if (open == null) return;
    final delay = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    Future<void>.delayed(delay, () {
      if (!mounted || open != id) return;
      final target = keys[id]?.currentContext;
      if (target != null && target.mounted) {
        Scrollable.ensureVisible(
          target,
          duration: delay,
          curve: FilterThemeTokens.curve,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final categories = widget.stores
        .map((s) => s.category)
        .where((s) => s.isNotEmpty)
        .toSet();
    final hasDistance = widget.stores.any((s) => listingDistance(s) != null);
    final hasRating = widget.stores.any((s) => listingRating(s) != null);
    final hasStatus = widget.stores.any(
      (s) => listingOpenState(s) != StoreOpenState.unknown,
    );

    return FilterSheetContainer(
      header: FilterSheetHeader(
        title: 'Filters',
        showCloseButton: true,
        onClose: () => Navigator.of(context).pop(),
      ),
      body: SingleChildScrollView(
        key: const ValueKey('store-filter-body'),
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Preview values only · no live distances, ratings or hours',
                style: FilterThemeTokens.text(
                  11.5,
                  FontWeight.w500,
                  FilterThemeTokens.secondary,
                ),
              ),
            ),
            FilterCard(
              cardKey: 'main',
              children: [
                Container(
                  key: keys.putIfAbsent('sort', GlobalKey.new),
                  child: FilterAccordion(
                    id: 'sort',
                    title: 'Sort',
                    value: draft.sort.label,
                    expanded: open == 'sort',
                    onToggle: () => toggle('sort'),
                    isHighlightValue: true,
                    child: Column(
                      children: [
                        FilterRadioOption(
                          label: StoreListingSort.recommended.label,
                          selected: draft.sort == StoreListingSort.recommended,
                          onTap: () => setState(() {
                            draft = draft.copyWith(
                              sort: StoreListingSort.recommended,
                            );
                            open = null;
                          }),
                          icon: Icons.tune,
                        ),
                        if (hasDistance)
                          FilterRadioOption(
                            label: StoreListingSort.distance.label,
                            selected: draft.sort == StoreListingSort.distance,
                            onTap: () => setState(() {
                              draft = draft.copyWith(
                                sort: StoreListingSort.distance,
                              );
                              open = null;
                            }),
                            icon: Icons.near_me_outlined,
                          ),
                        if (hasRating) ...[
                          FilterRadioOption(
                            label: StoreListingSort.rating.label,
                            selected: draft.sort == StoreListingSort.rating,
                            onTap: () => setState(() {
                              draft = draft.copyWith(
                                sort: StoreListingSort.rating,
                              );
                              open = null;
                            }),
                            icon: Icons.star_outline,
                          ),
                          FilterRadioOption(
                            label: StoreListingSort.reviews.label,
                            selected: draft.sort == StoreListingSort.reviews,
                            onTap: () => setState(() {
                              draft = draft.copyWith(
                                sort: StoreListingSort.reviews,
                              );
                              open = null;
                            }),
                            icon: Icons.rate_review_outlined,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (categories.isNotEmpty || draft.category != null) ...[
                  const FilterDivider(),
                  Container(
                    key: keys.putIfAbsent('category', GlobalKey.new),
                    child: FilterAccordion(
                      id: 'category',
                      title: 'Boutique category',
                      value: draft.category ?? 'All categories',
                      expanded: open == 'category',
                      onToggle: () => toggle('category'),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilterOptionChip(
                            label: 'All categories',
                            selected: draft.category == null,
                            onTap: () => setState(
                              () => draft = draft.copyWith(clearCategory: true),
                            ),
                          ),
                          for (final category in {
                            ...categories,
                            ?draft.category,
                          })
                            FilterOptionChip(
                              label: category,
                              selected: draft.category == category,
                              onTap: () => setState(
                                () => draft = draft.copyWith(
                                  category: category,
                                  clearCategory: draft.category == category,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (hasRating) ...[
              const SizedBox(height: 14),
              FilterCard(
                cardKey: 'quality',
                children: [
                  Container(
                    key: keys.putIfAbsent('rating', GlobalKey.new),
                    child: FilterAccordion(
                      id: 'rating',
                      title: 'Rating',
                      value: draft.minRating == null
                          ? 'Any rating'
                          : '★ ${draft.minRating}+',
                      expanded: open == 'rating',
                      onToggle: () => toggle('rating'),
                      child: Column(
                        children: [
                          FilterRadioOption(
                            label: 'Any rating',
                            selected: draft.minRating == null,
                            onTap: () => setState(() {
                              draft = draft.copyWith(clearRating: true);
                              open = null;
                            }),
                          ),
                          for (final rating in [4.0, 4.5, 4.8])
                            FilterRadioOption(
                              label: '${rating.toStringAsFixed(1)} & above',
                              selected: draft.minRating == rating,
                              onTap: () => setState(() {
                                draft = draft.copyWith(minRating: rating);
                                open = null;
                              }),
                              icon: Icons.star,
                              star: true,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (hasStatus) ...[
              const SizedBox(height: 14),
              FilterCard(
                cardKey: 'availability',
                children: [
                  FilterSwitchRow(
                    label: 'Open stores only',
                    subtitle: 'Sample status · not live opening hours',
                    selected: draft.openOnly,
                    onChanged: (value) =>
                        setState(() => draft = draft.copyWith(openOnly: value)),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      footer: FilterSheetFooter(
        onClear: () => setState(() => draft = const StoreListingFilters()),
        onApply: () => Navigator.pop(context, draft),
        clearChild: const Text('Clear all', textAlign: TextAlign.center),
        applyChild: const Text('Show results', textAlign: TextAlign.center),
      ),
    );
  }
}
