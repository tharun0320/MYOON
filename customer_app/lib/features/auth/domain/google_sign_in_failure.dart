enum GoogleSignInFailureReason {
  configuration,
  cancelled,
  network,
  incomplete,
  busy,
}

/// Safe feedback only; provider URLs, codes and tokens must never reach the UI.
class GoogleSignInFailure implements Exception {
  const GoogleSignInFailure(this.reason);
  final GoogleSignInFailureReason reason;

  String get message => switch (reason) {
    GoogleSignInFailureReason.configuration =>
      'Google sign-in is not configured for this development build.',
    GoogleSignInFailureReason.cancelled => 'Google sign-in was cancelled.',
    GoogleSignInFailureReason.network =>
      'Google sign-in could not connect. Check your connection and try again.',
    GoogleSignInFailureReason.incomplete =>
      'Google sign-in did not finish. Return to Login and try again.',
    GoogleSignInFailureReason.busy => 'Google sign-in is already in progress.',
  };
}
