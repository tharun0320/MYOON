import 'dart:async';

import '../../domain/models/search_cancellation.dart';

import 'package:flutter/material.dart';

import '../../../../core/commerce/commerce_models.dart';
import '../../../../core/widgets/filter_sheet_components.dart';
import '../../domain/models/search_page_model.dart';
import '../providers/search_price.dart';
import '../providers/search_state.dart';

import '../../../../core/theme/app_colors.dart';

typedef SearchFacetLoader = Future<SearchFacetsModel> Function(
  SearchSpec draft,
  SearchCancellation token,
);

class SearchFilterSheet extends StatefulWidget {
  final SearchSpec initialSpec;
  final SearchFacetsModel? facets;
  final SearchFacetLoader? loadFacets;
  final ValueChanged<SearchSpec> onApply;
  final Set<String>? supportedSorts;
  final bool catalogFiltersOnly;
  const SearchFilterSheet({
    super.key,
    required this.initialSpec,
    this.facets,
    this.loadFacets,
    required this.onApply,
    this.supportedSorts,
    this.catalogFiltersOnly = false,
  });
  static Future<void> show(
    BuildContext context, {
    required SearchSpec initialSpec,
    SearchFacetsModel? facets,
    SearchFacetLoader? loadFacets,
    required ValueChanged<SearchSpec> onApply,
    Set<String>? supportedSorts,
    bool catalogFiltersOnly = false,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    barrierColor: AppColors.scrim,
    backgroundColor: Colors.transparent,
    builder: (_) => SearchFilterSheet(
      initialSpec: initialSpec,
      facets: facets,
      loadFacets: loadFacets,
      onApply: onApply,
      supportedSorts: supportedSorts,
      catalogFiltersOnly: catalogFiltersOnly,
    ),
  );
  @override
  State<SearchFilterSheet> createState() => _SearchFilterSheetState();
}

class _SearchFilterSheetState extends State<SearchFilterSheet> {
  static const primary = AppColors.primary,
      ink = AppColors.textPrimary,
      secondary = AppColors.textBody,
      muted = AppColors.textMuted,
      surface = AppColors.surfaceSubtle,
      border = AppColors.border;
  static const curve = Cubic(.25, 1, .5, 1);
  late SearchSpec draft;
  SearchFacetsModel? facets;
  final min = TextEditingController(), max = TextEditingController();
  final minFocus = FocusNode(), maxFocus = FocusNode();
  final scroll = ScrollController();
  final Map<String, GlobalKey> keys = {};
  String? open, priceError, facetError;
  bool loading = false;
  Timer? debounce;
  SearchCancellation? request;
  int revision = 0;
  Duration get duration => MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 220);
  TextStyle text(
    double size, [
    FontWeight weight = FontWeight.w500,
    Color color = ink,
  ]) => TextStyle(
    fontFamily: 'PlusJakartaSans',
    fontSize: size,
    fontWeight: weight,
    color: color,
  );
  @override
  void initState() {
    super.initState();
    draft = widget.initialSpec.forCustomerSearch();
    facets = widget.facets;
    min.text = draft.minPrice ?? '';
    max.text = draft.maxPrice ?? '';
    minFocus.addListener(priceFocusChanged);
    maxFocus.addListener(priceFocusChanged);
    if (widget.loadFacets != null) refresh();
  }

  @override
  void dispose() {
    debounce?.cancel();
    request?.cancel();
    min.dispose();
    max.dispose();
    minFocus.dispose();
    maxFocus.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (widget.loadFacets == null || priceError != null) return;
    final version = ++revision;
    request?.cancel();
    final token = SearchCancellation();
    request = token;
    setState(() {
      loading = true;
      facetError = null;
    });
    try {
      final result = await widget.loadFacets!(draft, token);
      if (!mounted || token.isCancelled || version != revision) return;
      setState(() {
        facets = result;
        loading = false;
      });
    } catch (_) {
      if (!mounted || token.isCancelled || version != revision) return;
      setState(() {
        loading = false;
        facetError = 'Could not refresh filter options.';
      });
    }
  }

  void change(SearchSpec next, {bool close = false, bool fetch = true}) {
    setState(() {
      draft = next.forCustomerSearch();
      if (close) open = null;
    });
    if (fetch && widget.loadFacets != null) {
      debounce?.cancel();
      request?.cancel();
      revision++;
      debounce = Timer(const Duration(milliseconds: 300), refresh);
    }
  }

  void toggle(String id) {
    setState(() => open = open == id ? null : id);
    if (open == null) return;
    final delay = duration;
    Future<void>.delayed(delay, () {
      if (!mounted || open != id) return;
      final target = keys[id]?.currentContext;
      if (target != null && target.mounted) {
        Scrollable.ensureVisible(
          target,
          duration: delay,
          curve: curve,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      }
    });
  }

  void priceFocusChanged() {
    if (!minFocus.hasFocus &&
        !maxFocus.hasFocus &&
        priceError == null &&
        widget.loadFacets != null) {
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 300), refresh);
    }
  }

  void input(String _) {
    debounce?.cancel();
    request?.cancel();
    revision++;
    loading = false;
    final error = SearchPrice.validate(min.text, max.text);
    setState(() => priceError = error);
    if (error != null) {
      debounce?.cancel();
      request?.cancel();
      return;
    }
    change(
      draft.copyWith(
        clearPrice: true,
        minPrice: min.text.trim().isEmpty ? null : min.text.trim(),
        maxPrice: max.text.trim().isEmpty ? null : max.text.trim(),
      ),
      fetch: false,
    );
  }

  void clear() {
    min.clear();
    max.clear();
    setState(() => priceError = null);
    change(
      SearchSpec(
        query: draft.query,
        lat: draft.lat,
        lng: draft.lng,
        radiusKm: draft.radiusKm,
      ),
    );
  }

  void apply() {
    input('');
    if (priceError != null) return;
    widget.onApply(draft.forCustomerSearch());
    Navigator.of(context).pop();
  }

  List<String> toggled(List<String> values, String value) =>
      values.contains(value)
      ? values.where((v) => v != value).toList()
      : [...values, value];
  String summary(
    List<String> values,
    String all, [
    Map<String, String> labels = const {},
  ]) => values.isEmpty
      ? all
      : values.length == 1
      ? labels[values.first] ?? values.first
      : '${values.length} selected';
  Widget divider() => const FilterDivider();

  Widget card(String id, List<Widget> children) =>
      FilterCard(cardKey: id, children: children);

  Widget accordion(String id, String title, String value, Widget child) =>
      Container(
        key: keys.putIfAbsent(id, GlobalKey.new),
        child: FilterAccordion(
          id: id,
          title: title,
          value: value,
          expanded: open == id,
          onToggle: () => toggle(id),
          isHighlightValue: id == 'sort',
          child: child,
        ),
      );

  Widget radio(
    String label,
    bool selected,
    VoidCallback? tap, {
    IconData? icon,
    bool star = false,
    bool check = false,
  }) => FilterRadioOption(
    label: label,
    selected: selected,
    onTap: tap,
    icon: icon,
    star: star,
    check: check,
  );

  Widget chip(String label, bool selected, VoidCallback tap) =>
      FilterOptionChip(label: label, selected: selected, onTap: tap);

  Widget chips(
    List<SearchFacetOption> options,
    List<String> values,
    String all,
    ValueChanged<List<String>> changed,
  ) {
    final merged = {
      for (final o in options) o.value: o.label,
      for (final v in values)
        v: options.where((o) => o.value == v).firstOrNull?.label ?? v,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            chip(all, values.isEmpty, () => changed([])),
            for (final o in merged.entries)
              chip(
                o.value,
                values.contains(o.key),
                () => changed(toggled(values, o.key)),
              ),
          ],
        ),
        if (options.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'No eligible options for this search.',
              style: text(12, FontWeight.w500, secondary),
            ),
          ),
      ],
    );
  }

  List<SearchFacetOption> get categories {
    final values = facets?.categories ?? [];
    return [
      for (final c in values)
        SearchFacetOption(value: 'category:${c.id}', label: c.name),
      for (final g in facets?.fashionGroups ?? <String>[])
        if (!values.any((c) => c.fashionGroup == g))
          SearchFacetOption(
            value: 'group:$g',
            label:
                {
                  'womenswear': 'Womenswear',
                  'menswear': 'Menswear',
                  'streetwear': 'Streetwear',
                  'footwear': 'Footwear',
                  'luxury': 'Luxury',
                  'accessories': 'Accessories',
                }[g] ??
                g,
          ),
    ];
  }

  Widget sizes() {
    final values = facets?.sizes ?? [];
    final groups = {...values.map((s) => s.group ?? 'OTHER SIZES')};
    final visible = {...values.map((s) => s.value)};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        chip(
          'All Sizes',
          draft.sizes.isEmpty,
          () => change(draft.copyWith(sizes: [])),
        ),
        for (final group in groups) ...[
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 8),
            child: Text(
              group,
              style: text(
                11,
                FontWeight.w700,
                muted,
              ).copyWith(letterSpacing: .44),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in values.where(
                (s) => (s.group ?? 'OTHER SIZES') == group,
              ))
                chip(
                  s.label,
                  draft.sizes.contains(s.value),
                  () => change(
                    draft.copyWith(sizes: toggled(draft.sizes, s.value)),
                  ),
                ),
            ],
          ),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in draft.sizes.where((s) => !visible.contains(s)))
              chip(
                s,
                true,
                () => change(draft.copyWith(sizes: toggled(draft.sizes, s))),
              ),
          ],
        ),
        if (values.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'No eligible sizes for this search.',
              style: text(12, FontWeight.w500, secondary),
            ),
          ),
      ],
    );
  }

  Widget priceField(
    TextEditingController controller,
    FocusNode focus,
    String label,
  ) => TextField(
    key: ValueKey('price-$label'),
    controller: controller,
    focusNode: focus,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    onChanged: input,
    style: text(14, FontWeight.w700),
    onTap: () {
      Future<void>.delayed(const Duration(milliseconds: 300), () {
        if (mounted && focus.hasFocus && focus.context != null) {
          final target = focus.context!;
          if (target.mounted) {
            Scrollable.ensureVisible(target, duration: duration);
          }
        }
      });
    },
    decoration: InputDecoration(
      labelText: label,
      prefixText: '₹ ',
      hintText: 'Any',
      labelStyle: text(12, FontWeight.w500, secondary),
      prefixStyle: text(13.5, FontWeight.w700, secondary),
      filled: true,
      fillColor: surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: primary),
      ),
    ),
  );
  Widget price() {
    final range = facets?.priceRange;
    final valid =
        range != null &&
        range.currency == 'INR' &&
        range.minUnitMinor >= 0 &&
        range.maxUnitMinor >= range.minUnitMinor &&
        range.maxUnitMinor <= SearchPrice.maxMinor;
    final low = valid ? range.minUnitMinor : 0,
        high = valid ? range.maxUnitMinor : 0;
    int? parsed(TextEditingController c) {
      try {
        return SearchPrice.parse(c.text);
      } catch (_) {
        return null;
      }
    }

    final start = (parsed(min) ?? low).clamp(low, high),
        end = (parsed(max) ?? high).clamp(low, high);
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Price', style: text(14.5, FontWeight.w700)),
          const SizedBox(height: 14),
          if (valid) ...[
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                // Price range in the secondary Turquoise on a Silver track.
                activeTrackColor: AppColors.secondary,
                inactiveTrackColor: AppColors.border,
                disabledActiveTrackColor: AppColors.secondary.withValues(
                  alpha: .5,
                ),
                disabledInactiveTrackColor: AppColors.border,
                trackHeight: 6,
                rangeThumbShape: const _CoralThumb(),
                overlayColor: AppColors.secondary.withValues(alpha: .12),
                showValueIndicator: ShowValueIndicator.never,
                minThumbSeparation: 0,
              ),
              child: RangeSlider(
                key: const ValueKey('price-slider'),
                min: low.toDouble(),
                max: high.toDouble(),
                values: RangeValues(
                  start.toDouble(),
                  (end < start ? start : end).toDouble(),
                ),
                onChangeEnd: (_) => refresh(),
                semanticFormatterCallback: (v) =>
                    Money(currency: 'INR', unitMinor: v.toInt()).formatted,
                onChanged: low == high
                    ? null
                    : (v) {
                        min.text = SearchPrice.rupees(v.start.toInt());
                        max.text = SearchPrice.rupees(v.end.toInt());
                        input('');
                      },
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    Money(currency: 'INR', unitMinor: low).formatted,
                    style: text(12, FontWeight.w600, muted),
                  ),
                ),
                Expanded(
                  child: Text(
                    Money(currency: 'INR', unitMinor: high).formatted,
                    textAlign: TextAlign.right,
                    style: text(12, FontWeight.w600, muted),
                  ),
                ),
              ],
            ),
          ] else
            Text(
              'Price range unavailable for this search.',
              style: text(12, FontWeight.w500, secondary),
            ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: priceField(min, minFocus, 'Minimum')),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 16),
                child: Text('–'),
              ),
              Expanded(child: priceField(max, maxFocus, 'Maximum')),
            ],
          ),
          if (priceError != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  priceError!,
                  style: text(12, FontWeight.w500, AppColors.error),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget availabilityRow(
    String label,
    String subtitle,
    bool selected,
    ValueChanged<bool>? changed,
  ) => FilterSwitchRow(
    label: label,
    subtitle: subtitle,
    selected: selected,
    onChanged: changed,
  );

  @override
  Widget build(BuildContext context) {
    final categoryValues = [
      ...draft.allCategoryIds.map((id) => 'category:$id'),
      ...draft.allFashionGroups.map((g) => 'group:$g'),
    ];
    final cats = categories;
    final labels = {
      'recommended': 'Recommended',
      'relevance': 'Recommended',
      'price_asc': 'Price: Low to High',
      'price_desc': 'Price: High to Low',
      'newest': 'Newest',
      'nearest': 'Nearest',
    };
    final ratings = facets?.verifiedRatings == true,
        hours = facets?.verifiedStoreHours == true,
        inventory = facets?.verifiedInventory == true;
    final stores = {
      for (final o in facets?.stores ?? <SearchFacetOption>[]) o.value: o.label,
      if (draft.storeId != null)
        draft.storeId!:
            draft.storeName ??
            facets?.stores
                .where((s) => s.value == draft.storeId)
                .firstOrNull
                ?.label ??
            draft.storeId!,
    };
    return FilterSheetContainer(
      header: FilterSheetHeader(
        title: 'Filters',
        showCloseButton: false,
        onClose: () => Navigator.of(context).pop(),
      ),
      body: SingleChildScrollView(
        key: const ValueKey('filter-body'),
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          children: [
            if (loading)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: LinearProgressIndicator(minHeight: 2, color: primary),
              ),
            if (facetError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        facetError!,
                        style: text(12, FontWeight.w500, secondary),
                      ),
                    ),
                    TextButton(onPressed: refresh, child: const Text('Retry')),
                  ],
                ),
              ),
            card('main', [
              accordion(
                'sort',
                'Sort',
                labels[draft.sort] ?? 'Recommended',
                Column(
                  children: [
                    for (final o in <(String, IconData)>[
                      ('recommended', Icons.tune),
                      ('price_asc', Icons.trending_up),
                      ('price_desc', Icons.trending_down),
                      ('newest', Icons.schedule),
                      if (draft.lat != null && draft.lng != null)
                        ('nearest', Icons.near_me_outlined),
                    ])
                      if (widget.supportedSorts == null ||
                          widget.supportedSorts!.contains(o.$1))
                        radio(
                          labels[o.$1]!,
                          draft.sort == o.$1 ||
                              o.$1 == 'recommended' &&
                                  draft.sort == 'relevance',
                          () => change(
                            draft.copyWith(sort: o.$1),
                            close: true,
                            fetch: false,
                          ),
                          icon: o.$2,
                        ),
                  ],
                ),
              ),
              divider(),
              accordion(
                'category',
                'Category',
                summary(categoryValues, 'All Categories', {
                  for (final o in cats) o.value: o.label,
                }),
                chips(cats, categoryValues, 'All Categories', (values) {
                  final next = draft.copyWith(
                    clearCategory: true,
                    clearFashionGroup: true,
                  );
                  change(
                    next.copyWith(
                      categoryIds: values
                          .where((v) => v.startsWith('category:'))
                          .map((v) => v.substring(9))
                          .toList(),
                      fashionGroups: values
                          .where((v) => v.startsWith('group:'))
                          .map((v) => v.substring(6))
                          .toList(),
                    ),
                  );
                }),
              ),
              divider(),
              accordion(
                'brand',
                'Brand',
                summary(draft.brands, 'All Brands'),
                chips(
                  facets?.brands ?? [],
                  draft.brands,
                  'All Brands',
                  (v) => change(draft.copyWith(brands: v)),
                ),
              ),
              // The catalog has no size data yet: no Size filter to offer.
              if (!widget.catalogFiltersOnly &&
                  ((facets?.sizes.isNotEmpty ?? false) ||
                      draft.sizes.isNotEmpty)) ...[
                divider(),
                accordion(
                  'size',
                  'Size',
                  summary(draft.sizes, 'All Sizes'),
                  sizes(),
                ),
              ],
            ]),
            const SizedBox(height: 14),
            card('price', [price()]),
            const SizedBox(height: 14),
            card('quality', [
              if (!widget.catalogFiltersOnly) ...[
                accordion(
                  'rating',
                  'Rating',
                  draft.minRating == null
                      ? 'Any rating'
                      : '★ ${draft.minRating}+',
                  Column(
                    children: [
                      radio(
                        'Any rating',
                        draft.minRating == null,
                        () => change(
                          draft.copyWith(clearRating: true),
                          close: true,
                        ),
                      ),
                      for (final rating in [3.0, 4.0, 4.5])
                        radio(
                          '${rating.toStringAsFixed(1)} & above',
                          draft.minRating == rating,
                          ratings
                              ? () => change(
                                  draft.copyWith(minRating: rating),
                                  close: true,
                                )
                              : null,
                          icon: Icons.star,
                          star: true,
                        ),
                      if (!ratings)
                        Text(
                          'Verified product ratings are unavailable for this search.',
                          style: text(11.5, FontWeight.w500, secondary),
                        ),
                    ],
                  ),
                ),
                divider(),
              ],
              accordion(
                'store',
                'Retailer / Store',
                draft.storeId == null
                    ? 'All Stores'
                    : stores[draft.storeId] ?? 'Selected store',
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        radio(
                          'All Stores',
                          draft.storeId == null,
                          () => change(
                            draft.copyWith(clearStore: true),
                            close: true,
                          ),
                          check: true,
                        ),
                        for (final store in stores.entries)
                          radio(
                            store.value,
                            draft.storeId == store.key,
                            () => change(
                              draft.copyWith(
                                storeId: store.key,
                                storeName: store.value,
                              ),
                              close: true,
                            ),
                            check: true,
                          ),
                        if (stores.isEmpty)
                          Text(
                            'No eligible stores for this search.',
                            style: text(12, FontWeight.w500, secondary),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ]),
            if (!widget.catalogFiltersOnly) ...[
              const SizedBox(height: 14),
              card('availability', [
                availabilityRow(
                  'In Stock Only',
                  inventory
                      ? 'Confirmed purchasable inventory'
                      : 'Stock availability unavailable',
                  draft.inStockOnly,
                  inventory || draft.inStockOnly
                      ? (v) => change(draft.copyWith(inStockOnly: v))
                      : null,
                ),
                divider(),
                availabilityRow(
                  'Open Stores Only',
                  hours
                      ? 'Based on verified store operating hours'
                      : 'Verified operating hours unavailable',
                  draft.openStoresOnly,
                  hours || draft.openStoresOnly
                      ? (v) => change(draft.copyWith(openStoresOnly: v))
                      : null,
                ),
              ]),
            ],
            if (facets?.truncated.values.any((v) => v == true) == true)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  'Showing a limited set of options. Narrow your search to discover more.',
                  style: text(11.5, FontWeight.w500, secondary),
                ),
              ),
          ],
        ),
      ),
      footer: FilterSheetFooter(
        onClear: clear,
        onApply: apply,
        canApply: priceError == null,
        clearChild: Text(
          'Clear All (${draft.activeFilterCount})',
          textAlign: TextAlign.center,
        ),
        applyChild: const Text('Show Results', textAlign: TextAlign.center),
      ),
    );
  }
}

class _CoralThumb extends RangeSliderThumbShape {
  const _CoralThumb();
  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(22, 22);
  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    bool isDiscrete = false,
    bool isEnabled = false,
    bool isOnTop = false,
    TextDirection textDirection = TextDirection.ltr,
    required SliderThemeData sliderTheme,
    Thumb thumb = Thumb.start,
    bool isPressed = false,
  }) {
    context.canvas.drawShadow(
      Path()..addOval(Rect.fromCircle(center: center, radius: 11)),
      AppColors.shadowXl,
      2,
      false,
    );
    // Pearl White centre inside a Turquoise ring.
    context.canvas.drawCircle(center, 11, Paint()..color = AppColors.surface);
    context.canvas.drawCircle(
      center,
      9.75,
      Paint()
        ..color = AppColors.secondary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }
}
