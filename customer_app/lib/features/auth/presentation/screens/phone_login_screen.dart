import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/auth_state.dart';
import '../../domain/validators/auth_validators.dart';
import '../../domain/validators/phone_validator.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_preview_notice.dart';

import '../../../../shared/widgets/entrance_transition.dart';
import '../widgets/auth_flow_chrome.dart';
import '../widgets/phone_field.dart';
import '../widgets/phone_keypad.dart';
import '../widgets/primary_auth_button.dart';
import 'otp_verification_screen.dart';

class PhoneLoginScreen extends ConsumerStatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  ConsumerState<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends ConsumerState<PhoneLoginScreen> {
  static const _country = CountryCodeConfig.india;

  final TextEditingController _phoneController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  String? _phoneError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
    _focusNode.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (!_focusNode.hasFocus) {
      _validate();
    }
  }

  void _validate() {
    setState(() => _phoneError = AuthValidators.phone(_phoneController.text));
  }

  bool get _isPhoneValid => AuthValidators.phone(_phoneController.text) == null;

  void _onPhoneChanged(String value) {
    setState(() {
      // A complete number with an invalid lead digit is wrong already;
      // anything shorter is still being typed.
      _phoneError = value.length >= _country.digitLength
          ? AuthValidators.phone(value)
          : null;
    });
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _handlePhoneSubmit() {
    if (!_isPhoneValid) {
      _validate();
      HapticFeedback.lightImpact();
      return;
    }
    setState(() => _phoneError = null);

    final phone = _phoneController.text.replaceAll(RegExp(r'\D'), '');
    final formattedPhone = '${_country.dialCode}$phone';

    ref.read(authControllerProvider.notifier).verifyPhoneNumber(formattedPhone);
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final isLoading = authState is AuthLoading;

    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if (next is AuthOtpPreview && ModalRoute.of(context)?.isCurrent == true) {
        OtpVerificationScreen.show(context, next.phoneNumber);
      }
      if (next is AuthPreviewNotice &&
          ModalRoute.of(context)?.isCurrent == true) {
        showAuthPreviewNotice(context, next.message);
      } else if (next is AuthError) {
        // The verification screen shows its own errors inline.
        if (ModalRoute.of(context)?.isCurrent == true) {
          HapticFeedback.mediumImpact();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                next.message,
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
      }
    });

    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        const EntranceTransition(
          delay: Duration(milliseconds: 80),
          child: Column(
            children: [
              AuthTwoToneTitle(
                lead: 'Enter your',
                emphasis: 'mobile number',
                stacked: true,
              ),
              SizedBox(height: 12),
              AuthStepSubtitle(
                'We’ll send you a verification code on this number.',
                maxWidth: 255,
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        PhoneField(
          controller: _phoneController,
          focusNode: _focusNode,
          errorText: _phoneError,
          useSystemKeyboard: false,
          country: _country,
          onChanged: _onPhoneChanged,
        ),
        const SizedBox(height: 18),
        PrimaryAuthButton(
          text: 'Send OTP',
          icon: Icons.chevron_right_rounded,
          isLoading: isLoading,
          disabled: !_isPhoneValid,
          onPressed: _handlePhoneSubmit,
        ),
        const SizedBox(height: 20),
      ],
    );

    return Scaffold(
      backgroundColor: AuthFlowPalette.canvas,
      body: Stack(
        children: [
          const Positioned.fill(
            child: AuthFlowBackground(step: AuthFlowStep.number),
          ),
          SafeArea(
            bottom: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final textScale = MediaQuery.textScalerOf(context).scale(1);
                // Tall phones at moderate text sizes match the reference:
                // form near the top, pad filling the lower part. Otherwise
                // the form scrolls and the keys shrink to keep it in view.
                final roomy = constraints.maxHeight >= 700 && textScale <= 1.3;
                final keyHeight =
                    (constraints.maxHeight * (roomy ? 0.07 : 0.06)).clamp(
                      36.0,
                      roomy ? 60.0 : 52.0,
                    );
                final header = Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: AuthStepHeader(
                    activeDots: 1,
                    backTooltip: 'Back to welcome',
                    onBack: isLoading ? null : () => context.pop(),
                  ),
                );
                final sizedForm = Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: form,
                    ),
                  ),
                );
                final keypad = Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: PhoneKeypad(
                      controller: _phoneController,
                      maxDigits: _country.digitLength,
                      enabled: !isLoading,
                      keyHeight: keyHeight,
                      onChanged: _onPhoneChanged,
                      bottomPadding: MediaQuery.paddingOf(context).bottom,
                    ),
                  ),
                );
                if (roomy) {
                  return Column(
                    children: [
                      header,
                      const Spacer(),
                      sizedForm,
                      const Spacer(flex: 2),
                      keypad,
                    ],
                  );
                }
                return Column(
                  children: [
                    header,
                    Expanded(child: SingleChildScrollView(child: sizedForm)),
                    keypad,
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
