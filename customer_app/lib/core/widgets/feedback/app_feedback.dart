import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../errors/app_error.dart';
import '../../theme/app_colors.dart';

IconData _iconFor(AppErrorKind kind) => switch (kind) {
  AppErrorKind.offline => Icons.wifi_off_rounded,
  AppErrorKind.timeout => Icons.hourglass_empty_rounded,
  AppErrorKind.unauthorized => Icons.lock_outline_rounded,
  AppErrorKind.forbidden => Icons.block_rounded,
  AppErrorKind.notFound => Icons.search_off_rounded,
  _ => Icons.error_outline_rounded,
};

/// Primary retry action. Label is kept to one phrase across the app.
class AppRetryButton extends StatelessWidget {
  const AppRetryButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ElevatedButton(
    onPressed: onPressed,
    style: ElevatedButton.styleFrom(
      backgroundColor: AppColors.primary,
      foregroundColor: AppColors.onPrimary,
      minimumSize: const Size(120, 48),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: GoogleFonts.plusJakartaSans(
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    ),
    child: const Text('Try Again'),
  );
}

class _ErrorAction extends StatelessWidget {
  const _ErrorAction({required this.error, this.onRetry, this.onSignIn});

  final AppError error;
  final VoidCallback? onRetry;
  final VoidCallback? onSignIn;

  @override
  Widget build(BuildContext context) {
    if (error.kind == AppErrorKind.unauthorized && onSignIn != null) {
      return OutlinedButton(
        onPressed: onSignIn,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primaryDark,
          side: const BorderSide(color: AppColors.primary),
          minimumSize: const Size(120, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: const Text('Sign In'),
      );
    }
    if (error.isRetryable && onRetry != null) {
      return AppRetryButton(onPressed: onRetry!);
    }
    return const SizedBox.shrink();
  }
}

/// Whole-screen failure, used only when nothing useful can be shown. It
/// scrolls, so it never overflows on small screens or at large text sizes.
class AppFullScreenError extends StatelessWidget {
  const AppFullScreenError({
    super.key,
    required this.error,
    this.onRetry,
    this.onSignIn,
  });

  final AppError error;
  final VoidCallback? onRetry;
  final VoidCallback? onSignIn;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: constraints.maxHeight),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Semantics(
              container: true,
              liveRegion: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      _iconFor(error.kind),
                      size: 48,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    error.title,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    error.message,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      height: 1.45,
                      color: AppColors.textBody,
                    ),
                  ),
                  const SizedBox(height: 20),
                  _ErrorAction(
                    error: error,
                    onRetry: onRetry,
                    onSignIn: onSignIn,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Failure of one part of a screen; everything around it stays usable.
class AppSectionError extends StatelessWidget {
  const AppSectionError({
    super.key,
    required this.sectionName,
    required this.error,
    this.onRetry,
    this.onSignIn,
  });

  /// Lower-case noun phrase, e.g. "nearby stores".
  final String sectionName;
  final AppError error;
  final VoidCallback? onRetry;
  final VoidCallback? onSignIn;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          ExcludeSemantics(
            child: Icon(
              _iconFor(error.kind),
              size: 28,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Couldn’t load $sectionName',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            error.message,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              height: 1.4,
              color: AppColors.textBody,
            ),
          ),
          const SizedBox(height: 12),
          _ErrorAction(error: error, onRetry: onRetry, onSignIn: onSignIn),
        ],
      ),
    ),
  );
}

/// No results. This is a normal outcome, so it offers no retry and no error.
class AppEmptyState extends StatelessWidget {
  const AppEmptyState({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.border),
    ),
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: GoogleFonts.plusJakartaSans(
        color: AppColors.textSecondary,
        fontSize: 14,
      ),
    ),
  );
}

/// Slim notice shown when a request could not reach the network.
class AppOfflineNotice extends StatelessWidget {
  const AppOfflineNotice({super.key, this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.lavenderTint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const ExcludeSemantics(
            child: Icon(
              Icons.wifi_off_rounded,
              size: 18,
              color: AppColors.primaryDark,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'You’re offline. Check your connection.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryDark,
              ),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primaryDark,
                minimumSize: const Size(48, 40),
                textStyle: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('Retry'),
            ),
        ],
      ),
    ),
  );
}

/// Earlier results stayed on screen after a failed refresh. Prices, stock and
/// delivery must not read as verified current data while this shows.
class AppStaleContentNotice extends StatelessWidget {
  const AppStaleContentNotice({super.key, this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.warningLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warningBorder),
      ),
      child: Row(
        children: [
          const ExcludeSemantics(
            child: Icon(
              Icons.history_rounded,
              size: 18,
              color: AppColors.warning,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Showing earlier results. Prices, stock and delivery may have '
              'changed.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                height: 1.35,
                fontWeight: FontWeight.w500,
                color: AppColors.warning,
              ),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primaryDark,
                minimumSize: const Size(48, 40),
                textStyle: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('Retry'),
            ),
        ],
      ),
    ),
  );
}

/// Small nonblocking notification; replaces any notice already showing.
void showAppErrorNotice(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
    ?..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.plusJakartaSans()),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
}

bool _sessionPromptOpen = false;

/// Asks the customer to sign in again. Only one prompt shows at a time, even
/// when several sections report an expired session together.
Future<void> showSessionExpiredPrompt(
  BuildContext context, {
  required VoidCallback onSignIn,
}) async {
  if (_sessionPromptOpen) return;
  _sessionPromptOpen = true;
  try {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          'Session expired',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        content: Text(
          'Please sign in again to continue.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            color: AppColors.textBody,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Not now'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              onSignIn();
            },
            child: const Text('Sign In'),
          ),
        ],
      ),
    );
  } finally {
    _sessionPromptOpen = false;
  }
}
