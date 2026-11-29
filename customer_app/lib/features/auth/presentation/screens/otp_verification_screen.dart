import '../../domain/repositories/auth_repository.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/entrance_transition.dart';
import '../../data/repositories/dev_otp_simulation_repository.dart';
import '../../domain/auth_state.dart';
import '../../domain/validators/phone_validator.dart';
import '../providers/auth_provider.dart';
import '../widgets/animated_text_link.dart';
import '../widgets/auth_flow_chrome.dart';
import '../widgets/primary_auth_button.dart';

/// Full-screen six-digit verification step, opened by [PhoneLoginScreen]
/// when the controller reports [AuthOtpPreview]. It reuses that controller
/// for resend and verify; the disconnected preview sends no SMS and never
/// signs anyone in, and the copy says so.
class OtpVerificationScreen extends ConsumerStatefulWidget {
  const OtpVerificationScreen({
    super.key,
    this.phoneNumber = '',
    this.email,
    this.length = codeLength,
  });

  /// E.164 number from the previous step, e.g. +919876543210.
  final String phoneNumber;

  /// When set, this step verifies a NEW email registration instead of a phone.
  final String? email;

  /// Digits in the code (the hosted OTP length setting; default six).
  final int length;

  bool get isEmail => email != null;

  static const codeLength = 6;

  /// Local cooldown before another code may be requested.
  static const resendCooldown = Duration(seconds: 30);

  /// Supabase allows one email per user every 60 seconds by default.
  static const emailResendCooldown = Duration(seconds: 60);

  /// Requests allowed from this screen before the customer must edit the
  /// number or come back later.
  static const maxResends = 3;

  static Future<void> showEmail(
    BuildContext context,
    String email, {
    int length = codeLength,
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => OtpVerificationScreen(email: email, length: length),
    ),
  );

  static Future<void> show(BuildContext context, String phoneNumber) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => OtpVerificationScreen(phoneNumber: phoneNumber),
        ),
      );

  @override
  ConsumerState<OtpVerificationScreen> createState() =>
      _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends ConsumerState<OtpVerificationScreen> {
  final TextEditingController _otpController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  late int _secondsLeft;
  int _resendsUsed = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCooldown();
    _focusNode.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(
      () => _secondsLeft =
          (widget.isEmail
                  ? OtpVerificationScreen.emailResendCooldown
                  : OtpVerificationScreen.resendCooldown)
              .inSeconds,
    );
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      if (_secondsLeft > 0) {
        setState(() => _secondsLeft--);
      } else {
        timer.cancel();
      }
    });
  }

  bool get _canResend =>
      _secondsLeft == 0 && _resendsUsed < OtpVerificationScreen.maxResends;

  void _handleResend() {
    if (!_canResend || ref.read(authControllerProvider) is AuthLoading) return;
    _resendsUsed++;
    _otpController.clear();
    _startCooldown();
    final controller = ref.read(authControllerProvider.notifier);
    if (widget.isEmail) {
      controller.resendSignupCode(widget.email!);
    } else {
      controller.verifyPhoneNumber(widget.phoneNumber);
    }
  }

  void _handleVerify() {
    final otp = _otpController.text.trim();
    if (otp.length == widget.length &&
        ref.read(authControllerProvider) is! AuthLoading) {
      final controller = ref.read(authControllerProvider.notifier);
      if (widget.isEmail) {
        controller.verifySignupCode(widget.email!, otp);
      } else {
        controller.verifyOTP(otp);
      }
    }
  }

  void _setCode(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    final code = digits.length > widget.length
        ? digits.substring(0, widget.length)
        : digits;
    _otpController.value = TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
    ref.read(authControllerProvider.notifier).clearNotice();
    setState(() {});
  }

  Future<void> _pasteCode() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (!mounted || text == null) return;
    if (text.replaceAll(RegExp(r'\D'), '').isEmpty) return;
    HapticFeedback.selectionClick();
    _setCode(text);
  }

  String get _displayNumber {
    if (widget.isEmail) return widget.email!;
    const dial = '+91';
    final phone = widget.phoneNumber;
    if (phone.startsWith(dial) && phone.length == 13) {
      return '$dial ${PhoneValidator.formatDisplay(phone.substring(3))}';
    }
    return phone;
  }

  String _clock(int seconds) =>
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:'
      '${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final isLoading = authState is AuthLoading;
    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if (next is AuthOtpSimulationAccepted) {
        ref.read(authControllerProvider.notifier).clearNotice();
        context.go('/home');
      } else if (previous is AuthLoading && next is! AuthAuthenticated) {
        // The field is disabled while loading, which drops its focus; bring
        // the keyboard back so the customer can correct the code.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _focusNode.requestFocus();
        });
      }
    });
    final simulating =
        DevOtpSimulationRepository.available &&
        ref.read(authRepositoryProvider) is DevOtpSimulationRepository;
    final errorMessage = switch (authState) {
      AuthError(:final message) => message,
      AuthPreviewNotice(:final message) => message,
      _ => null,
    };
    final code = _otpController.text;

    final content = Column(
      children: [
        const SizedBox(height: 8),
        const EntranceTransition(
          delay: Duration(milliseconds: 60),
          child: _SendIllustration(),
        ),
        const SizedBox(height: 18),
        const EntranceTransition(
          delay: Duration(milliseconds: 120),
          child: AuthTwoToneTitle(
            lead: 'Enter',
            emphasis: 'verification code',
            fontSize: 27,
          ),
        ),
        const SizedBox(height: 10),
        // Truthful preview copy: nothing is sent until a service exists.
        AuthStepSubtitle(
          widget.isEmail
              ? 'Enter the code emailed to'
              : ref.read(authRepositoryProvider).isConfigured
              ? 'Enter the code sent to'
              : 'Frontend preview: no SMS was sent to',
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                _displayNumber,
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryDark,
                ),
              ),
            ),
            IconButton(
              tooltip: widget.isEmail ? 'Change email' : 'Change mobile number',
              onPressed: isLoading ? null : () => Navigator.of(context).pop(),
              icon: const Icon(
                Icons.edit_outlined,
                size: 18,
                color: AppColors.secondary,
              ),
            ),
          ],
        ),
        if (simulating)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'DEV SIMULATION: use ${DevOtpSimulationRepository.acceptedCode}. '
              '${DevOtpSimulationRepository.expiredCode} shows an expired code.',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.primaryDark,
              ),
            ),
          ),
        const SizedBox(height: 18),
        _OtpBoxes(
          length: widget.length,
          controller: _otpController,
          focusNode: _focusNode,
          enabled: !isLoading,
          hasError: errorMessage != null,
          onChanged: _setCode,
          onPaste: _pasteCode,
        ),
        if (errorMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(
              errorMessage,
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.error,
              ),
            ),
          ),
        const SizedBox(height: 22),
        if (_secondsLeft > 0)
          Text.rich(
            TextSpan(
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                color: AppColors.textBody,
              ),
              children: [
                const TextSpan(text: 'Resend code in '),
                TextSpan(
                  text: _clock(_secondsLeft),
                  style: const TextStyle(
                    color: AppColors.primaryDark,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          )
        else if (_canResend)
          AnimatedTextLink(
            onPressed: isLoading ? null : _handleResend,
            child: Text(
              'Resend code',
              style: GoogleFonts.plusJakartaSans(
                color: AppColors.primaryDark,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        else
          Text(
            widget.isEmail
                ? 'Resend limit reached. Edit your email or try again later.'
                : 'Resend limit reached. Edit your number or try again later.',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: AppColors.textBody,
            ),
          ),
        const SizedBox(height: 24),
      ],
    );

    return Scaffold(
      backgroundColor: AuthFlowPalette.canvas,
      body: Stack(
        children: [
          const Positioned.fill(
            child: AuthFlowBackground(step: AuthFlowStep.code),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: AuthStepHeader(
                    activeDots: 2,
                    backTooltip: widget.isEmail
                        ? 'Back to email'
                        : 'Back to mobile number',
                    onBack: isLoading
                        ? null
                        : () => Navigator.of(context).pop(),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: content,
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: PrimaryAuthButton(
                      text: 'Verify & Continue',
                      icon: Icons.chevron_right_rounded,
                      disabled: code.length != widget.length,
                      isLoading: isLoading,
                      onPressed: _handleVerify,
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

/// Six visual cells over one hidden field: the controller is the only source
/// of truth, so ordering, deletion, paste and SMS autofill stay consistent.
class _OtpBoxes extends StatelessWidget {
  const _OtpBoxes({
    required this.length,
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.hasError,
    required this.onChanged,
    required this.onPaste,
  });

  final int length;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final bool hasError;
  final ValueChanged<String> onChanged;
  final VoidCallback onPaste;

  static const _gap = 10.0;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, c) {
        final cell = ((c.maxWidth - _gap * (length - 1)) / length).clamp(
          36.0,
          54.0,
        );
        final text = controller.text;
        return Semantics(
          label: 'Verification code, $length digits',
          value: '${text.length} of $length entered',
          hint: 'Long press to paste a code',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: enabled ? focusNode.requestFocus : null,
            onLongPress: enabled ? onPaste : null,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // The input sits beneath the cells and ignores pointers, so
                // tap (focus) and long press (paste) reach the cells' handler
                // while the field still receives keys, autofill and semantics.
                Positioned.fill(
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: 0,
                      child: TextField(
                        key: const Key('otp_input'),
                        controller: controller,
                        focusNode: focusNode,
                        enabled: enabled,
                        keyboardType: TextInputType.number,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        autocorrect: false,
                        enableSuggestions: false,
                        showCursor: false,
                        enableInteractiveSelection: false,
                        maxLength: length,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        onChanged: onChanged,
                        decoration: const InputDecoration(
                          counterText: '',
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                  ),
                ),
                ExcludeSemantics(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < length; i++) ...[
                        if (i > 0) const SizedBox(width: _gap),
                        _cell(i, text, cell, reduceMotion),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _cell(int index, String text, double size, bool reduceMotion) {
    final filled = index < text.length;
    final active =
        focusNode.hasFocus &&
        (index == text.length ||
            (index == length - 1 && text.length == length));
    final border = hasError
        ? AppColors.error
        : (active || filled)
        ? AppColors.primary
        : AppColors.primary.withValues(alpha: 0.55);
    return AnimatedContainer(
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 180),
      width: size,
      height: size * 1.12,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: active || filled ? AuthFlowPalette.tintField : AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: active ? 2 : 1.4),
        boxShadow: active
            ? const [
                BoxShadow(
                  color: AppColors.primaryShadowMd,
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Text(
        filled ? text[index] : '',
        style: GoogleFonts.plusJakartaSans(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: hasError ? AppColors.error : AppColors.primary,
        ),
      ),
    );
  }
}

/// Paper plane in a lavender disc, with a dotted purple flight path ending in
/// a sparkle. Decorative only.
class _SendIllustration extends StatelessWidget {
  const _SendIllustration();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: 200,
      height: 96,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Positioned.fill(child: CustomPaint(painter: _FlightPath())),
          Positioned(
            left: 46,
            top: 14,
            child: Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AuthFlowPalette.tint,
              ),
              child: Transform.rotate(
                angle: -0.5,
                child: const Icon(
                  Icons.send_rounded,
                  size: 34,
                  color: AppColors.secondary,
                ),
              ),
            ),
          ),
          const Positioned(
            right: 4,
            top: 0,
            child: Icon(Icons.auto_awesome, size: 22, color: AppColors.primary),
          ),
        ],
      ),
    ),
  );
}

class _FlightPath extends CustomPainter {
  const _FlightPath();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * 0.60, size.height * 0.52)
      ..cubicTo(
        size.width * 0.74,
        size.height * 0.92,
        size.width * 0.86,
        size.height * 0.62,
        size.width * 0.84,
        size.height * 0.40,
      )
      ..quadraticBezierTo(
        size.width * 0.86,
        size.height * 0.18,
        size.width * 0.93,
        size.height * 0.16,
      );
    final paint = Paint()
      ..color = AppColors.primary.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 7) {
        canvas.drawPath(metric.extractPath(d, d + 3.5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_FlightPath oldDelegate) => false;
}
