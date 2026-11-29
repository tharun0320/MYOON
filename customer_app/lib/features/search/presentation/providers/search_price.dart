/// Exact INR input conversion; doubles are used only for slider coordinates.
class SearchPrice {
  static const maxMinor = 9999999999;
  static int? parse(String text) {
    final value = text.trim();
    if (value.isEmpty) return null;
    final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(value);
    if (match == null || value.length > 12) {
      throw const FormatException(
        'Use a non-negative price with at most 2 decimals.',
      );
    }
    final minor =
        BigInt.parse(match[1]!) * BigInt.from(100) +
        BigInt.parse((match[2] ?? '').padRight(2, '0'));
    if (minor > BigInt.from(maxMinor)) {
      throw const FormatException('Price exceeds the supported range.');
    }
    return minor.toInt();
  }

  static String rupees(int minor) =>
      '${minor ~/ 100}.${(minor % 100).toString().padLeft(2, '0')}';
  static String? validate(String min, String max) {
    try {
      final low = parse(min), high = parse(max);
      if (low != null && high != null && low > high) {
        return 'Minimum price cannot exceed maximum price.';
      }
    } on FormatException catch (e) {
      return e.message;
    }
    return null;
  }
}
