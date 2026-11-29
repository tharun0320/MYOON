import '../../../core/models/product_card_data.dart';
import '../../products/domain/repositories/product_repository.dart';
import '../../search/domain/models/search_product_model.dart';
import '../domain/stylist_repository.dart';

const _ignoredWords = {
  'the',
  'for',
  'and',
  'with',
  'make',
  'more',
  'find',
  'keep',
  'under',
  'change',
  'style',
  'look',
  'outfit',
  'can',
  'you',
  'suggest',
  'some',
  'ideas',
  'event',
  'please',
  'my',
  'me',
  'it',
  'want',
  'about',
  'show',
  'college',
  'office',
  'party',
  'wedding',
  'casual',
};

/// Local keyword matching over supplied catalog data. No generated style claims.
class PreviewStylistRepository implements StylistRepository {
  const PreviewStylistRepository({
    required this.load,
    required this.preview,
    this.details,
  });
  final Future<List<SearchProductModel>> Function() load;
  final bool preview;
  final ProductRepository? details;

  @override
  Future<StylistReply> reply(String prompt) async {
    final query = prompt.toLowerCase();
    final keywords = query
        .split(RegExp(r'[^a-z]+'))
        .where((word) => word.length > 2 && !_ignoredWords.contains(word))
        .toSet();
    if (query.contains('college')) {
      keywords.addAll(['shacket', 'kurta', 'sliders']);
    }
    if (query.contains('office')) keywords.addAll(['linen', 'jacket']);
    if (query.contains('party')) keywords.addAll(['saree', 'dupatta']);
    if (query.contains('wedding')) keywords.addAll(['silk', 'saree']);
    if (keywords.contains('dresses')) keywords.add('dress');
    final budgetText = RegExp(r'under\s*₹?\s*([0-9,]+)')
        .firstMatch(query)
        ?.group(1);
    final budget = int.tryParse(budgetText?.replaceAll(',', '') ?? '');
    final products = (await load())
        .where((item) {
          final p = item.product;
          if (p.id.isEmpty || (!preview && (p.isDemoData || p.isSeedData))) {
            return false;
          }
          final amount = item.money;
          if (budget != null &&
              (amount == null ||
                  amount.currency != 'INR' ||
                  amount.unitMinor ~/ 100 >= budget)) {
            return false;
          }
          final text = [
            p.name,
            p.category,
            p.subCategory,
            ...p.styleTags,
            ...p.fashionGroups,
          ].join(' ').toLowerCase();
          return keywords.any(text.contains);
        })
        .take(4)
        .toList(growable: false);
    final options = <String, String>{};
    final detailSource = details;
    if (detailSource != null) {
      for (final item in products) {
        final data = await detailSource.getById(item.id);
        final variant = data?.variants
            .where(
              (variant) =>
                  variant.availability == ProductCardAvailability.available &&
                  (variant.stockQuantity ?? 0) > 0,
            )
            .firstOrNull;
        if (variant == null) continue;
        final label = [variant.colorName, variant.size]
            .whereType<String>()
            .where((value) => value.trim().isNotEmpty)
            .join(' · ');
        if (label.isNotEmpty) options[item.id] = label;
      }
    }
    final source = preview ? 'demo catalog' : 'loaded catalog';
    return StylistReply(
      message: products.isEmpty
          ? 'No $source pieces matched that request. Try a product, colour or category.'
          : 'Here are pieces from the $source that match your request.',
      products: List.unmodifiable(products),
      options: Map.unmodifiable(options),
    );
  }
}
