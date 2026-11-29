abstract final class CheckoutQuoteBackendConfig {
  static const bool enabled =
      bool.fromEnvironment('MYOON_CHECKOUT_QUOTE_BACKEND') &&
      bool.fromEnvironment('WEARNOW_NEW_DEV_AUTH_APPROVED');
}
