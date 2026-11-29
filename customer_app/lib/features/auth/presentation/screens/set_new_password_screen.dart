import 'package:flutter/material.dart';

import '../../domain/repositories/auth_repository.dart';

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
import '../widgets/password_field.dart';
import '../widgets/primary_auth_button.dart';
import '../widgets/animated_text_link.dart';
import '../widgets/auth_flow_chrome.dart';

enum SetNewPasswordState { input, success }

class SetNewPasswordScreen extends ConsumerStatefulWidget {
  final String oobCode;

  const SetNewPasswordScreen({super.key, required this.oobCode});

  @override
  ConsumerState<SetNewPasswordScreen> createState() =>
      _SetNewPasswordScreenState();
}

class _SetNewPasswordScreenState extends ConsumerState<SetNewPasswordScreen> {
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();

  final FocusNode _newPasswordFocusNode = FocusNode();
  final FocusNode _confirmPasswordFocusNode = FocusNode();

  SetNewPasswordState _currentState = SetNewPasswordState.input;
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;

  String? _newPasswordError;
  String? _confirmPasswordError;
  bool _hasAttemptedSubmit = false;

  @override
  void initState() {
    super.initState();
    _newPasswordFocusNode.addListener(_onNewPasswordFocusChanged);
    _confirmPasswordFocusNode.addListener(_onConfirmPasswordFocusChanged);
  }

  @override
  void dispose() {
    _newPasswordFocusNode.removeListener(_onNewPasswordFocusChanged);
    _confirmPasswordFocusNode.removeListener(_onConfirmPasswordFocusChanged);
    _newPasswordFocusNode.dispose();
    _confirmPasswordFocusNode.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _onNewPasswordFocusChanged() {
    if (!_newPasswordFocusNode.hasFocus && _hasAttemptedSubmit) {
      _validateNewPassword();
    }
  }

  void _onConfirmPasswordFocusChanged() {
    if (!_confirmPasswordFocusNode.hasFocus && _hasAttemptedSubmit) {
      _validateConfirmPassword();
    }
  }

  bool _validateNewPassword() {
    final error = AuthValidators.password(
      _newPasswordController.text,
      emptyMessage: 'Enter a new password',
    );
    setState(() => _newPasswordError = error);
    return error == null;
  }

  bool _validateConfirmPassword() {
    final error = AuthValidators.confirmPassword(
      _newPasswordController.text,
      _confirmPasswordController.text,
    );
    setState(() => _confirmPasswordError = error);
    return error == null;
  }

  bool get _isFormValid {
    if (_newPasswordController.text.isEmpty ||
        _confirmPasswordController.text.isEmpty) {
      return false;
    }
    return _newPasswordError == null &&
        _confirmPasswordError == null &&
        _newPasswordController.text == _confirmPasswordController.text;
  }

  void _handleSubmit() {
    setState(() => _hasAttemptedSubmit = true);

    final bool isNewValid = _validateNewPassword();
    final bool isConfirmValid = _validateConfirmPassword();

    if (!isNewValid || !isConfirmValid) {
      HapticFeedback.lightImpact();
      return;
    }

    ref
        .read(authControllerProvider.notifier)
        .confirmPasswordReset(widget.oobCode, _newPasswordController.text);
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final isLoading = authState is AuthLoading;

    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if (next is AuthPreviewNotice &&
          ModalRoute.of(context)?.isCurrent == true) {
        showAuthPreviewNotice(context, next.message);
      } else if (next is AuthPasswordResetCompleted) {
        setState(() {
          _currentState = SetNewPasswordState.success;
        });
      } else if (next is AuthError) {
        HapticFeedback.mediumImpact();

        String cleanMessage = ref.read(authRepositoryProvider).isConfigured
            ? next.message
            : 'Your password couldn\'t be updated. Please try again.';
        final errorLower = next.message.toLowerCase();

        if (errorLower.contains('expired-action-code')) {
          cleanMessage = 'This reset link has expired. Request a new one.';
        } else if (errorLower.contains('invalid-action-code')) {
          cleanMessage =
              'This reset link is no longer valid. Request a new one.';
        } else if (errorLower.contains('weak-password')) {
          cleanMessage = 'Password does not meet the required security rules.';
        } else if (errorLower.contains('network') ||
            errorLower.contains('offline')) {
          cleanMessage =
              'You\'re offline. Check your connection and try again.';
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
                    backTooltip: 'Back to login',
                    onBack: () => context.go('/login/email'),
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
                            child: _currentState == SetNewPasswordState.input
                                ? _buildInputState(isLoading)
                                : _buildSuccessState(),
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
        const SizedBox(height: 24),
        const EntranceTransition(
          delay: Duration(milliseconds: 80),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AuthTwoToneTitle(
                lead: 'Create a new',
                emphasis: 'password',
                stacked: true,
                fontSize: 32,
                align: TextAlign.start,
              ),
              SizedBox(height: 10),
              AuthStepSubtitle(
                'Set a strong password to secure your account.',
                maxWidth: double.infinity,
                align: TextAlign.start,
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
        PasswordField(
          focusNode: _newPasswordFocusNode,
          controller: _newPasswordController,
          errorText: _newPasswordError,
          label: 'New password',
          obscureText: _obscureNewPassword,
          onToggleVisibility: () {
            setState(() {
              _obscureNewPassword = !_obscureNewPassword;
            });
          },
          onChanged: (val) {
            setState(() {
              if (_newPasswordError != null || _hasAttemptedSubmit) {
                _validateNewPassword();
              }
            });
          },
        ),
        const SizedBox(height: 18),
        PasswordField(
          focusNode: _confirmPasswordFocusNode,
          controller: _confirmPasswordController,
          errorText: _confirmPasswordError,
          label: 'Confirm password',
          obscureText: _obscureConfirmPassword,
          onToggleVisibility: () {
            setState(() {
              _obscureConfirmPassword = !_obscureConfirmPassword;
            });
          },
          onChanged: (val) {
            setState(() {
              if (_confirmPasswordError != null || _hasAttemptedSubmit) {
                _validateConfirmPassword();
              }
            });
          },
        ),
        const SizedBox(height: 28),
        PrimaryAuthButton(
          text: 'Update password',
          icon: Icons.chevron_right_rounded,
          isLoading: isLoading,
          disabled: !_isFormValid,
          onPressed: _handleSubmit,
        ),
        const SizedBox(height: 22),
        Center(
          child: AnimatedTextLink(
            onPressed: () => context.go('/login/email'),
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

  Widget _buildSuccessState() {
    return Column(
      key: const ValueKey('success'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        Center(
          child: EntranceTransition(
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle_outline,
                color: AppColors.success,
                size: 40,
              ),
            ),
          ),
        ),
        const SizedBox(height: 32),
        EntranceTransition(
          delay: const Duration(milliseconds: 100),
          child: Text(
            'Password updated',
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
            'Your password has been changed successfully.',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              color: AppColors.textSecondary,
              height: 1.5,
            ),
          ),
        ),
        const SizedBox(height: 48),
        EntranceTransition(
          delay: const Duration(milliseconds: 200),
          child: PrimaryAuthButton(
            text: 'Continue to login',
            onPressed: () {
              context.go('/login/email');
            },
          ),
        ),
      ],
    );
  }
}
