import 'package:flutter/material.dart';

import '../../domain/repositories/auth_repository.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/config/supabase_config.dart';
import '../../../../core/theme/app_colors.dart';
import 'otp_verification_screen.dart';
import '../../domain/auth_state.dart';
import '../../domain/validators/auth_validators.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_preview_notice.dart';

import '../../../../shared/widgets/entrance_transition.dart';
import '../widgets/auth_text_field.dart';
import '../widgets/password_field.dart';
import '../widgets/primary_auth_button.dart';
import '../widgets/auth_flow_chrome.dart';
import '../widgets/legal_text.dart';
import '../widgets/animated_text_link.dart';

enum EmailAuthState { login, signUp }

class EmailLoginScreen extends ConsumerStatefulWidget {
  const EmailLoginScreen({super.key});

  @override
  ConsumerState<EmailLoginScreen> createState() => _EmailLoginScreenState();
}

class _EmailLoginScreenState extends ConsumerState<EmailLoginScreen> {
  EmailAuthState _currentState = EmailAuthState.login;

  final TextEditingController _fullNameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  final FocusNode _emailFocusNode = FocusNode();
  final FocusNode _passwordFocusNode = FocusNode();

  bool _obscurePassword = true;
  String? _fullNameError;
  String? _emailError;
  String? _passwordError;
  bool _hasAttemptedSubmit = false;

  @override
  void initState() {
    super.initState();
    _emailFocusNode.addListener(_onEmailFocusChanged);
    _passwordFocusNode.addListener(_onPasswordFocusChanged);
  }

  @override
  void dispose() {
    _emailFocusNode.removeListener(_onEmailFocusChanged);
    _passwordFocusNode.removeListener(_onPasswordFocusChanged);
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    _fullNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _onEmailFocusChanged() {
    if (!_emailFocusNode.hasFocus && _hasAttemptedSubmit) {
      _validateEmail();
    }
  }

  void _onPasswordFocusChanged() {
    if (!_passwordFocusNode.hasFocus && _hasAttemptedSubmit) {
      _validatePassword();
    }
  }

  bool _validateEmail() {
    final error = AuthValidators.email(_emailController.text);
    setState(() => _emailError = error);
    return error == null;
  }

  bool _validatePassword() {
    final error = AuthValidators.password(_passwordController.text);
    setState(() => _passwordError = error);
    return error == null;
  }

  bool _validateFullName() {
    final error = _currentState == EmailAuthState.signUp
        ? AuthValidators.fullName(_fullNameController.text)
        : null;
    setState(() => _fullNameError = error);
    return error == null;
  }

  bool get _isFormValid {
    if (_emailController.text.trim().isEmpty ||
        _passwordController.text.isEmpty) {
      return false;
    }
    if (_currentState == EmailAuthState.signUp &&
        _fullNameController.text.trim().isEmpty) {
      return false;
    }
    return _emailError == null &&
        _passwordError == null &&
        _fullNameError == null;
  }

  void _toggleState() {
    setState(() {
      _currentState = _currentState == EmailAuthState.login
          ? EmailAuthState.signUp
          : EmailAuthState.login;

      // Clear errors on toggle
      _fullNameError = null;
      _emailError = null;
      _passwordError = null;
      _hasAttemptedSubmit = false;
    });
  }

  void _handleSubmit() {
    setState(() => _hasAttemptedSubmit = true);

    final bool isEmailValid = _validateEmail();
    final bool isPasswordValid = _validatePassword();
    final bool isFullNameValid = _validateFullName();

    if (!isEmailValid || !isPasswordValid || !isFullNameValid) {
      HapticFeedback.lightImpact();
      return;
    }

    final fullName = _fullNameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (_currentState == EmailAuthState.login) {
      ref
          .read(authControllerProvider.notifier)
          .signInWithEmail(email, password);
    } else {
      ref
          .read(authControllerProvider.notifier)
          .signUpWithEmail(email, password, fullName);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final isLoading = authState is AuthLoading;

    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if (next is AuthEmailVerificationRequired &&
          ModalRoute.of(context)?.isCurrent == true) {
        OtpVerificationScreen.showEmail(
          context,
          next.email,
          length: SupabaseDevelopmentConfig.emailOtpLength,
        );
      } else if (next is AuthPreviewNotice &&
          ModalRoute.of(context)?.isCurrent == true) {
        showAuthPreviewNotice(context, next.message);
      } else if (next is AuthAuthenticated) {
        // Router handles navigation
      } else if (next is AuthError &&
          ModalRoute.of(context)?.isCurrent == true) {
        // The code step reports its own errors inline.
        HapticFeedback.mediumImpact();

        String cleanMessage = ref.read(authRepositoryProvider).isConfigured
            ? next.message
            : 'We couldn\'t sign you in right now. Please try again.';
        final errorLower = next.message.toLowerCase();

        if (errorLower.contains('user-not-found')) {
          cleanMessage = 'Account not found. Create an account instead.';
        } else if (errorLower.contains('wrong-password') ||
            errorLower.contains('invalid-credential')) {
          cleanMessage = 'Email or password is incorrect.';
        } else if (errorLower.contains('invalid-email')) {
          cleanMessage = 'Enter a valid email address.';
        } else if (errorLower.contains('network') ||
            errorLower.contains('offline')) {
          cleanMessage =
              'You\'re offline. Check your connection and try again.';
        } else if (errorLower.contains('email-already-in-use')) {
          cleanMessage = 'An account already exists for this email.';
        } else if (errorLower.contains('weak-password')) {
          cleanMessage = 'Password does not meet the required security rules.';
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
          ),
        );
      }
    });

    final isLogin = _currentState == EmailAuthState.login;
    final (titleLead, titleEmphasis, subtitle) = isLogin
        ? ('Welcome', 'back', 'Enter your details to continue')
        : ('Create', 'an account', 'Enter your details to get started');

    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        EntranceTransition(
          key: ValueKey('header_$isLogin'),
          delay: const Duration(milliseconds: 80),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AuthTwoToneTitle(
                lead: titleLead,
                emphasis: titleEmphasis,
                fontSize: 32,
                align: TextAlign.start,
              ),
              const SizedBox(height: 8),
              AuthStepSubtitle(
                subtitle,
                maxWidth: double.infinity,
                align: TextAlign.start,
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
        AnimatedSize(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          child: !isLogin
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: AuthTextField(
                    label: 'Full Name',
                    hintText: 'Your full name',
                    controller: _fullNameController,
                    icon: Icons.person_outline,
                    errorText: _fullNameError,
                    onChanged: (val) {
                      setState(() {
                        if (_fullNameError != null) {
                          _validateFullName();
                        }
                      });
                    },
                  ),
                )
              : const SizedBox.shrink(),
        ),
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
        const SizedBox(height: 18),
        PasswordField(
          controller: _passwordController,
          focusNode: _passwordFocusNode,
          errorText: _passwordError,
          obscureText: _obscurePassword,
          onToggleVisibility: () {
            setState(() {
              _obscurePassword = !_obscurePassword;
            });
          },
          onChanged: (val) {
            setState(() {
              if (_passwordError != null || _hasAttemptedSubmit) {
                _validatePassword();
              }
            });
          },
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 300),
          child: isLogin
              ? Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: AnimatedTextLink(
                      onPressed: isLoading
                          ? null
                          : () {
                              final redirect = GoRouterState.of(context)
                                  .uri
                                  .queryParameters['redirect'];
                              if (redirect != null) {
                                context.go(
                                  '/login/reset-password?redirect=${Uri.encodeComponent(redirect)}',
                                );
                              } else {
                                context.go('/login/reset-password');
                              }
                            },
                      child: Text(
                        'Forgot password?',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        SizedBox(height: isLogin ? 28 : 32),
        PrimaryAuthButton(
          text: isLogin ? 'Continue' : 'Create Account',
          icon: Icons.chevron_right_rounded,
          isLoading: isLoading,
          disabled: !_isFormValid,
          onPressed: _handleSubmit,
        ),
        const SizedBox(height: 22),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              isLogin ? 'Don\'t have an account?' : 'Already have an account?',
              style: GoogleFonts.plusJakartaSans(
                color: AppColors.textBody,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: AnimatedTextLink(
                onPressed: isLoading ? null : _toggleState,
                child: Text(
                  isLogin ? 'Create one' : 'Log in',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );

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
                    onBack: isLoading ? null : () => context.pop(),
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                            maxWidth: 480,
                          ),
                          child: IntrinsicHeight(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                form,
                                const Spacer(),
                                // As in the reference, the legal line appears
                                // when creating an account; sign-in consent is
                                // already on the welcome screen.
                                if (!isLogin)
                                  const Padding(
                                    padding: EdgeInsets.only(
                                      top: 24,
                                      bottom: 16,
                                    ),
                                    child: LegalText(),
                                  )
                                else
                                  const SizedBox(height: 16),
                              ],
                            ),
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
}
