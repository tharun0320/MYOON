import '../../search/domain/models/search_product_model.dart';

/// A reply to one stylist prompt. [products] are real catalog items only.
class StylistReply {
  const StylistReply({
    required this.message,
    this.products = const [],
    this.options = const {},
  });

  final String message;
  final List<SearchProductModel> products;

  /// Confirmed option labels keyed by the existing catalog product ID.
  final Map<String, String> options;
}

/// Source of stylist replies. No live AI service is connected yet; a future
/// backend adapter implements this interface without changing the screen.
abstract interface class StylistRepository {
  Future<StylistReply> reply(String prompt);
}
