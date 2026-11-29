class SupabaseDevelopmentConfig {
  const SupabaseDevelopmentConfig({
    required this.enabled,
    required this.projectRef,
    required this.url,
    required this.publishableKey,
  });
  const SupabaseDevelopmentConfig.environment()
    : enabled = const bool.fromEnvironment('WEARNOW_NEW_DEV_AUTH_APPROVED'),
      projectRef = const String.fromEnvironment('SUPABASE_PROJECT_REF'),
      url = const String.fromEnvironment('SUPABASE_URL'),
      publishableKey = const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  final bool enabled;
  final String projectRef, url, publishableKey;

  /// Must equal the hosted Auth "Email OTP length" (Supabase default: 6).
  static const emailOtpLength = int.fromEnvironment(
    'SUPABASE_EMAIL_OTP_LENGTH',
    defaultValue: 6,
  );
  static const callback = 'com.wearnow.customer.dev://auth/callback';
  void validate() {
    final uri = Uri.tryParse(url);
    if (!enabled ||
        !RegExp(r'^[a-z]{20}$').hasMatch(projectRef) ||
        uri?.scheme != 'https' ||
        uri?.host != '$projectRef.supabase.co' ||
        uri!.userInfo.isNotEmpty ||
        uri.port != 443 ||
        uri.path.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !publishableKey.startsWith('sb_publishable_')) {
      throw StateError(
        'Approved new development project configuration is required.',
      );
    }
    // Explicitly refuse the known legacy compatibility project; never retrieve its keys.
    if (projectRef == 'cwqglcjymkdkpyqyovxp') {
      throw StateError('Legacy projects are not permitted.');
    }
  }
}
