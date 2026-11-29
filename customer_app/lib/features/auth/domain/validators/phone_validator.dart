import 'package:flutter/services.dart';

/// Configuration for mobile number validation and country specifications.
class CountryCodeConfig {
  final String dialCode;
  final String countryIso;
  final String flagEmoji;
  final int digitLength;
  final List<int> allowedLeadingDigits;

  const CountryCodeConfig({
    required this.dialCode,
    required this.countryIso,
    required this.flagEmoji,
    required this.digitLength,
    required this.allowedLeadingDigits,
  });

  /// Default configuration for India (+91)
  static const india = CountryCodeConfig(
    dialCode: '+91',
    countryIso: 'IN',
    flagEmoji: '🇮🇳',
    digitLength: 10,
    allowedLeadingDigits: [6, 7, 8, 9],
  );
}

/// Reusable validation and normalization utilities for phone numbers.
abstract final class PhoneValidator {
  /// Cleans and normalizes a raw phone string.
  ///
  /// Handles user input and pasted strings with country codes, leading zeros,
  /// dashes, parentheses, and spaces (e.g., "+91 98765 43210", "098765-43210").
  static String normalize(
    String raw, {
    CountryCodeConfig config = CountryCodeConfig.india,
  }) {
    if (raw.trim().isEmpty) return '';

    // Strip whitespace, hyphens, parentheses, and non-digits
    String digits = raw.replaceAll(RegExp(r'\D'), '');

    // Strip leading 0 if 11 digits (common in India: 09876543210)
    if (digits.length == config.digitLength + 1 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }

    // Strip country code digits if prefixed (e.g. 919876543210 -> 9876543210)
    final dialDigits = config.dialCode.replaceAll(RegExp(r'\D'), '');
    if (digits.length == config.digitLength + dialDigits.length &&
        digits.startsWith(dialDigits)) {
      digits = digits.substring(dialDigits.length);
    }

    // Limit to the allowed digit length
    if (digits.length > config.digitLength) {
      digits = digits.substring(0, config.digitLength);
    }

    return digits;
  }

  /// Validates a normalized or raw phone string.
  ///
  /// Returns `null` if valid, or a descriptive validation message.
  static String? validate(
    String input, {
    CountryCodeConfig config = CountryCodeConfig.india,
  }) {
    final normalized = normalize(input, config: config);

    if (normalized.isEmpty) {
      return 'Enter your mobile number';
    }

    if (normalized.length < config.digitLength) {
      return 'Enter a ${config.digitLength}-digit mobile number';
    }

    final firstDigit = int.tryParse(normalized[0]);
    if (firstDigit == null ||
        !config.allowedLeadingDigits.contains(firstDigit)) {
      final allowed = config.allowedLeadingDigits.join(', ');
      return 'Enter a valid mobile number starting with $allowed';
    }

    return null;
  }

  /// Returns `true` if the phone number meets all validation criteria.
  static bool isValid(
    String input, {
    CountryCodeConfig config = CountryCodeConfig.india,
  }) {
    return validate(input, config: config) == null;
  }

  /// Formats 10 digits as a readable pattern (e.g. "98765 43210").
  static String formatDisplay(String normalized) {
    if (normalized.length <= 5) return normalized;
    if (normalized.length <= 10) {
      return '${normalized.substring(0, 5)} ${normalized.substring(5)}';
    }
    return normalized;
  }
}

/// A text input formatter that ensures phone inputs only contain digits,
/// normalizes pasted formats (such as "+91 ..." or "0..."), and caps length at [CountryCodeConfig.digitLength].
class PhoneInputFormatter extends TextInputFormatter {
  final CountryCodeConfig config;

  const PhoneInputFormatter({this.config = CountryCodeConfig.india});

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // If text didn't change, preserve
    if (oldValue.text == newValue.text) {
      return newValue;
    }

    final normalized = PhoneValidator.normalize(newValue.text, config: config);

    return TextEditingValue(
      text: normalized,
      selection: TextSelection.collapsed(offset: normalized.length),
    );
  }
}
