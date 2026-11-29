/// Original Flutter form rules, extracted without changing accepted values.
abstract final class AuthValidators {
  static String? phone(String raw) {
    final phone = raw.replaceAll(RegExp(r'\D'), '');
    if (phone.isEmpty) return 'Enter your mobile number';
    if (phone.length != 10 || !RegExp(r'^[6-9]\d{9}$').hasMatch(phone)) {
      return 'Enter a valid mobile number';
    }
    return null;
  }

  static String? email(String raw) {
    final email = raw.trim();
    if (email.isEmpty) return 'Enter an email address';
    if (!RegExp(
      r"^[a-zA-Z0-9.!#$%&’*+/=?^_`{|}~-]+@[a-zA-Z0-9-]+(?:\.[a-zA-Z0-9-]+)+$",
    ).hasMatch(email)) {
      return 'Enter a valid email address';
    }
    return null;
  }

  static String? password(
    String value, {
    String emptyMessage = 'Enter your password',
  }) {
    return value.isEmpty ? emptyMessage : null;
  }

  static String? fullName(String value) =>
      value.trim().isEmpty ? 'Enter your full name' : null;

  static String? confirmPassword(String password, String confirmation) {
    if (confirmation.isEmpty) return 'Confirm your new password';
    if (confirmation != password) return "Your passwords don't match";
    return null;
  }
}
