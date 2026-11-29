abstract final class AppConfig {
  /// Customer-facing brand; override with --dart-define=APP_NAME="Your App".
  static const appName = String.fromEnvironment(
    'APP_NAME',
    defaultValue: 'Myoon',
  );

  /// Configurable legal and support URLs.
  /// Obsolete WearNow links are removed; official URLs must be configured for production via --dart-define.
  static const termsUrl = String.fromEnvironment('TERMS_URL', defaultValue: '');

  static const privacyUrl = String.fromEnvironment(
    'PRIVACY_URL',
    defaultValue: '',
  );

  /// Configurable customer support contact email.
  /// Must be configured via --dart-define=SUPPORT_EMAIL="support@example.com" for production.
  static const supportEmail = String.fromEnvironment(
    'SUPPORT_EMAIL',
    defaultValue: '',
  );

  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://wearnow.fashion',
  );
}
