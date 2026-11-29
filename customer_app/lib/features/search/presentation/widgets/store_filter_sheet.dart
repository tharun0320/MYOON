import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/filter_sheet_components.dart';
import '../../domain/models/store_filters.dart';

/// Stores-tab filter sheet: Sort, Category, Distance, Rating and Open Stores
/// Only, over the stores matching the current query. Options the data cannot
/// support are disabled with a reason, never offered as working. The live
/// result count comes from [countFor] (the store search itself).
class StoreFilterSheet extends StatefulWidget {
  const StoreFilterSheet({
    super.key,
    required this.capabilities,
    required this.initial,
    required this.initialCount,
    required this.countFor,
    required this.onApply,
  });

  final StoreFilterCapabilities capabilities;
  final StoreFilters initial;

  /// Result count for [initial] (already known on the Stores tab).
  final int initialCount;

  /// Count for a draft; null when superseded or unavailable.
  final Future<int?> Function(StoreFilters) countFor;
  final ValueChanged<StoreFilters> onApply;

  static Future<void> show(
    BuildContext context, {
    required StoreFilterCapabilities capabilities,
    required StoreFilters initial,
    required int initialCount,
    required Future<int?> Function(StoreFilters) countFor,
    required ValueChanged<StoreFilters> onApply,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    barrierColor: AppColors.scrim,
    backgroundColor: Colors.transparent,
    builder: (_) => StoreFilterSheet(
      capabilities: capabilities,
      initial: initial,
      initialCount: initialCount,
      countFor: countFor,
      onApply: onApply,
    ),
  );

  @override
  State<StoreFilterSheet> createState() => _StoreFilterSheetState();
}

class _StoreFilterSheetState extends State<StoreFilterSheet> {
  late StoreFilters draft = widget.initial.copyWith();
  String? expanded;
  late final caps = widget.capabilities;

  /// Null while the count for the current draft is being fetched.
  late int? count = widget.initialCount;
  int _countRequest = 0;

  void change(StoreFilters next, {bool close = true}) {
    final changed = next != draft;
    setState(() {
      draft = next;
      if (close) expanded = null;
      if (changed) count = null;
    });
    if (changed) _refreshCount(next);
  }

  Future<void> _refreshCount(StoreFilters filters) async {
    final request = ++_countRequest;
    final value = filters == widget.initial
        ? widget.initialCount
        : await widget.countFor(filters);
    if (!mounted || request != _countRequest || value == null) return;
    setState(() => count = value);
  }

  void toggle(String id) =>
      setState(() => expanded = expanded == id ? null : id);

  Widget note(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
    child: Text(
      text,
      style: GoogleFonts.plusJakartaSans(
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
        color: AppColors.textMuted,
      ),
    ),
  );

  String get _sortLabel => switch (draft.sort) {
    StoreSort.recommended => 'Recommended',
    StoreSort.nearest => 'Nearest',
  };

  @override
  Widget build(BuildContext context) {
    return FilterSheetContainer(
      header: FilterSheetHeader(
        title: 'Filters',
        onClose: () => Navigator.of(context).pop(),
      ),
      body: SingleChildScrollView(
        key: const ValueKey('store-filter-body'),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          children: [
            FilterCard(
              cardKey: 'store-main',
              children: [
                FilterAccordion(
                  id: 'store-sort',
                  title: 'Sort',
                  value: _sortLabel,
                  isHighlightValue: true,
                  expanded: expanded == 'sort',
                  onToggle: () => toggle('sort'),
                  child: Column(
                    children: [
                      FilterRadioOption(
                        label: 'Recommended',
                        icon: Icons.tune,
                        selected: draft.sort == StoreSort.recommended,
                        onTap: () =>
                            change(draft.copyWith(sort: StoreSort.recommended)),
                      ),
                      FilterRadioOption(
                        label: 'Nearest',
                        icon: Icons.near_me_outlined,
                        selected: draft.sort == StoreSort.nearest,
                        onTap: caps.distances
                            ? () => change(
                                draft.copyWith(sort: StoreSort.nearest),
                              )
                            : null,
                      ),
                      if (!caps.distances)
                        note('Nearest needs a shopping location.'),
                    ],
                  ),
                ),
                const FilterDivider(),
                FilterAccordion(
                  id: 'store-category',
                  title: 'Category',
                  value: draft.category ?? 'All',
                  expanded: expanded == 'category',
                  onToggle: () => toggle('category'),
                  child: Column(
                    children: [
                      FilterRadioOption(
                        label: 'All',
                        check: true,
                        selected: draft.category == null,
                        onTap: () =>
                            change(draft.copyWith(clearCategory: true)),
                      ),
                      for (final c in caps.categories)
                        FilterRadioOption(
                          label: c,
                          check: true,
                          selected: draft.category == c,
                          onTap: () => change(draft.copyWith(category: c)),
                        ),
                    ],
                  ),
                ),
                const FilterDivider(),
                FilterAccordion(
                  id: 'store-distance',
                  title: 'Distance',
                  value: draft.maxDistanceKm == null
                      ? 'Any distance'
                      : 'Within ${draft.maxDistanceKm!.toStringAsFixed(0)} km',
                  expanded: expanded == 'distance',
                  onToggle: () => toggle('distance'),
                  child: Column(
                    children: [
                      FilterRadioOption(
                        label: 'Any distance',
                        selected: draft.maxDistanceKm == null,
                        onTap: () =>
                            change(draft.copyWith(clearDistance: true)),
                      ),
                      for (final km in StoreFilters.distanceOptions)
                        FilterRadioOption(
                          label: 'Within ${km.toStringAsFixed(0)} km',
                          selected: draft.maxDistanceKm == km,
                          onTap: caps.distances
                              ? () => change(draft.copyWith(maxDistanceKm: km))
                              : null,
                        ),
                      if (!caps.distances)
                        note(
                          'Set a shopping location to filter by distance. '
                          'Distances are never estimated.',
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            FilterCard(
              cardKey: 'store-rating',
              children: [
                FilterAccordion(
                  id: 'store-rating',
                  title: 'Rating',
                  value: draft.minRating == null
                      ? 'Any rating'
                      : '★ ${draft.minRating!.toStringAsFixed(1)}+',
                  expanded: expanded == 'rating',
                  onToggle: () => toggle('rating'),
                  child: Column(
                    children: [
                      FilterRadioOption(
                        label: 'Any rating',
                        selected: draft.minRating == null,
                        onTap: () => change(draft.copyWith(clearRating: true)),
                      ),
                      for (final r in StoreFilters.ratingOptions)
                        FilterRadioOption(
                          label: '${r.toStringAsFixed(1)} and above',
                          star: true,
                          selected: draft.minRating == r,
                          onTap: caps.ratings
                              ? () => change(draft.copyWith(minRating: r))
                              : null,
                        ),
                      if (!caps.ratings)
                        note(
                          'Ratings are unavailable: these stores have no '
                          'published reviews yet.',
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            FilterCard(
              cardKey: 'store-open',
              children: [
                FilterSwitchRow(
                  label: 'Open Stores Only',
                  subtitle: caps.openStatus
                      ? 'Show boutiques currently open'
                      : 'Opening hours unavailable for these stores',
                  selected: draft.openOnly,
                  onChanged: caps.openStatus || draft.openOnly
                      ? (v) => change(draft.copyWith(openOnly: v), close: false)
                      : null,
                ),
              ],
            ),
          ],
        ),
      ),
      footer: FilterSheetFooter(
        onClear: () => change(const StoreFilters()),
        onApply: () {
          widget.onApply(draft);
          Navigator.of(context).pop();
        },
        clearChild: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.refresh_rounded, size: 18),
            SizedBox(width: 6),
            Flexible(child: Text('Clear All', textAlign: TextAlign.center)),
          ],
        ),
        applyChild: Text(
          count == null ? 'Show Results' : 'Show Results ($count)',
          key: const ValueKey('store-filter-apply'),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
