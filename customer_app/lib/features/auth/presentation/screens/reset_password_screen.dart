import '../../domain/repositories/auth_repository.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/auth_state.dart';
import '../../domain/validators/auth_validators.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_preview_notice.dart';

import '../../../../shared/widgets/entrance_transition.dart';
import '../widgets/auth_text_field.dart';
import '../widgets/primary_auth_button.dart';
import '../widgets/animated_text_link.dart';
import '../widgets/auth_flow_chrome.dart';

enum ResetPasswordState { input, sent }

class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final TextEditingController _emailController = TextEditingController();
  final FocusNode _emailFocusNode = FocusNode();

  ResetPasswordState _currentState = ResetPasswordState.input;
  String? _emailError;
  bool _hasAttemptedSubmit = false;

  @override
  void initState() {
    super.initState();
    _emailFocusNode.addListener(_onEmailFocusChanged);
  }

  @override
  void dispose() {
    _emailFocusNode.removeListener(_onEmailFocusChanged);
    _emailFocusNode.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _onEmailFocusChanged() {
    if (!_emailFocusNode.hasFocus && _hasAttemptedSubmit) {
      _validateEmail();
    }
  }

  /// "Forgot password?" arrives here with `go`, so popping would skip past
  /// Email Login to the welcome screen. Return to Email Login explicitly,
  /// keeping any post-sign-in redirect.
  void _backToEmailLogin(BuildContext context) {
    final redirect = GoRouterState.of(context).uri.queryParameters['redirect'];
    context.go(
      redirect == null
          ? '/login/email'
          : '/login/email?redirect=${Uri.encodeComponent(redirect)}',
    );
  }

  bool _validateEmail() {
    final error = AuthValidators.email(_emailController.text);
    setState(() => _emailError = error);
    return error == null;
  }

  bool get _isFormValid {
    if (_emailController.text.trim().isEmpty) return false;
    return _emailError == null;
  }

  void _handleSubmit() {
    setState(() => _hasAttemptedSubmit = true);

    if (!_validateEmail()) {
      HapticFeedback.lightImpact();
      return;
    }

    final email = _emailController.text.trim();
    ref.read(authControllerProvider.notifier).requestPasswordReset(email);
  }

  String _maskEmail(String email) {
    if (email.isEmpty || !email.contains('@')) return email;
    final parts = email.split('@');
    final local = parts[0];
    final domain = parts[1];
    if (local.length <= 2) {
      return '${local.substring(0, 1)}••••@$domain';
    }
    return '${local.substring(0, 1)}••••${local.substring(local.length - 1)}@$domain';
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final isLoading = authState is AuthLoading;

    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if (next is AuthPreviewNotice &&
          ModalRoute.of(context)?.isCurrent == true) {
        showAuthPreviewNotice(context, next.message);
      } else if (next is AuthPasswordResetPreview) {
        setState(() {
          _currentState = ResetPasswordState.sent;
        });
      } else if (next is AuthError) {
        HapticFeedback.mediumImpact();

        String cleanMessage = ref.read(authRepositoryProvider).isConfigured
            ? next.message
            : 'We couldn\'t send the reset email. Please try again.';
        final errorLower = next.message.toLowerCase();

        if (errorLower.contains('invalid-email')) {
          cleanMessage = 'Enter a valid email address.';
        } else if (errorLower.contains('network') ||
            errorLower.contains('offline')) {
          cleanMessage =
              'You\'re offline. Check your connection and try again.';
        } else if (errorLower.contains('user-not-found')) {
          // Neutral success message even if not found to prevent enumeration
          setState(() {
            _currentState = ResetPasswordState.sent;
          });
          return;
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              cleanMessage,
              style: GoogleFonts.plusJakartaSans(color: Colors.white),
            ),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            margin: const EdgeInsets.only(bottom: 24, left: 16, right: 16),
          ),
        );
      }
    });

    void handleBack() => _backToEmailLogin(context);

    return Scaffold(
      backgroundColor: AuthFlowPalette.canvas,
      body: Stack(
        children: [
          const Positioned.fill(
            child: AuthFlowBackground(step: AuthFlowStep.form),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: AuthStepHeader(
                    activeDots: null,
                    backTooltip: 'Back',
                    onBack: handleBack,
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: AnimatedSize(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOutCubic,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 300),
                            child: _currentState == ResetPasswordState.input
                                ? _buildInputState(isLoading)
                                : _buildSentState(isLoading),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputState(bool isLoading) {
    return Column(
      key: const ValueKey('input'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 48),
        const EntranceTransition(
          delay: Duration(milliseconds: 80),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AuthTwoToneTitle(
                lead: 'Reset',
                emphasis: 'your password',
                fontSize: 32,
                align: TextAlign.start,
              ),
              SizedBox(height: 10),
              AuthStepSubtitle(
                'Enter the email address associated with your account and '
                'we\'ll send you a reset link.',
                maxWidth: double.infinity,
                align: TextAlign.start,
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
        AuthTextField(
          focusNode: _emailFocusNode,
          label: 'Email address',
          hintText: 'alex@example.com',
          controller: _emailController,
          icon: Icons.mail_outline,
          errorText: _emailError,
          onChanged: (val) {
            setState(() {
              if (_emailError != null || _hasAttemptedSubmit) {
                _validateEmail();
              }
            });
          },
        ),
        const SizedBox(height: 24),
        PrimaryAuthButton(
          text: 'Send reset link',
          icon: Icons.chevron_right_rounded,
          isLoading: isLoading,
          disabled: !_isFormValid,
          onPressed: _handleSubmit,
        ),
        const SizedBox(height: 22),
        Center(
          child: AnimatedTextLink(
            onPressed: () => _backToEmailLogin(context),
            child: Text(
              'Back to login',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryDark,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSentState(bool isLoading) {
    return Column(
      key: const ValueKey('sent'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        Center(
          child: EntranceTransition(
            child: Container(
              width: 80,
              height: 80,
              decoration: const BoxDecoration(
                color: AppColors.lavenderTint,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.mark_email_unread_outlined,
                color: AppColors.secondary,
                size: 40,
              ),
            ),
          ),
        ),
        const SizedBox(height: 32),
        EntranceTransition(
          delay: const Duration(milliseconds: 100),
          child: Text(
            ref.read(authRepositoryProvider).isConfigured
                ? 'Check your email'
                : 'Reset link preview',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              height: 1.2,
            ),
          ),
        ),
        const SizedBox(height: 16),
        EntranceTransition(
          delay: const Duration(milliseconds: 150),
          child: Text(
            ref.read(authRepositoryProvider).isConfigured
                ? 'If eligible, a reset link has been requested for'
                : 'Frontend preview: no reset email was sent to',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              color: AppColors.textSecondary,
              height: 1.5,
            ),
          ),
        ),
        const SizedBox(height: 8),
        EntranceTransition(
          delay: const Duration(milliseconds: 200),
          child: Text(
            _maskEmail(_emailController.text.trim()),
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              height: 1.5,
            ),
          ),
        ),
        const SizedBox(height: 32),
        EntranceTransition(
          delay: const Duration(milliseconds: 250),
          child: Text(
            ref.read(authRepositoryProvider).isConfigured
                ? 'Open the link in your email to choose a new password.'
                : 'You can inspect the original new-password form. Password updates are unavailable.',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15,
              color: AppColors.textSecondary,
              height: 1.5,
            ),
          ),
        ),
        const SizedBox(height: 48),
        if (!ref.read(authRepositoryProvider).isConfigured)
          EntranceTransition(
            delay: const Duration(milliseconds: 300),
            child: PrimaryAuthButton(
              text: 'Preview new password',
              icon: Icons.open_in_new,
              onPressed: () => context.push('/set-new-password'),
            ),
          ),
        const SizedBox(height: 16),
        EntranceTransition(
          delay: const Duration(milliseconds: 350),
          child: OutlinedButton(
            onPressed: isLoading ? null : _handleSubmit,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              side: const BorderSide(color: AppColors.border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.primary,
                    ),
                  )
                : Text(
                    'Resend email',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryDark,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 24),
        EntranceTransition(
          delay: const Duration(milliseconds: 400),
          child: TextButton(
            onPressed: () => _backToEmailLogin(context),
            child: Text(
              'Back to login',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryDark,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
