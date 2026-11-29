import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_colors.dart';

/// Shared presentation for the phone sign-in steps (number, then code).
/// Purely visual: no auth state lives here.
abstract final class AuthFlowPalette {
  static const canvas = AppColors.background;
  static const tint = AppColors.lavenderTint;
  static const tintSoft = AppColors.lavenderSubtle;
  static const tintDeep = AppColors.lavenderBorder;
  static const tintField = AppColors.lavenderSubtle;
  static const dot = AppColors.lavenderBorder;
}

/// [form] serves the email sign-in, registration and reset screens.
enum AuthFlowStep { number, code, form }

/// Soft organic corner shapes behind a phone sign-in step. Decorative only:
/// it ignores pointers and is excluded from semantics.
class AuthFlowBackground extends StatelessWidget {
  const AuthFlowBackground({super.key, required this.step});

  final AuthFlowStep step;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          // Screen height, not the box: an open keyboard shrinks the box and
          // must not push the shapes up behind the form.
          final h = MediaQuery.sizeOf(context).height;
          Widget blob(
            double left,
            double top,
            double width,
            double height,
            List<Color> colors, {
            Alignment begin = Alignment.topLeft,
            Alignment end = Alignment.bottomRight,
          }) => Positioned(
            left: left * w,
            top: top * h,
            width: width * w,
            height: height * h,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(width * w),
                gradient: LinearGradient(
                  colors: colors,
                  begin: begin,
                  end: end,
                ),
              ),
            ),
          );
          final shapes = switch (step) {
            AuthFlowStep.number => [
              blob(0.74, -0.05, 0.40, 0.13, const [
                AuthFlowPalette.tintDeep,
                AuthFlowPalette.tint,
              ]),
              blob(0.88, 0.09, 0.26, 0.11, const [
                AppColors.lavenderBorder,
                AuthFlowPalette.tint,
              ]),
              blob(
                -0.22,
                0.30,
                0.30,
                0.24,
                const [AppColors.lavenderClear, AuthFlowPalette.tint],
                begin: Alignment.centerRight,
                end: Alignment.centerLeft,
              ),
              blob(-0.20, 0.86, 0.48, 0.20, const [
                AuthFlowPalette.tint,
                AuthFlowPalette.tintDeep,
              ]),
            ],
            AuthFlowStep.code => [
              blob(0.80, -0.04, 0.34, 0.14, const [
                AuthFlowPalette.tint,
                AuthFlowPalette.tintSoft,
              ]),
              blob(
                -0.30,
                0.50,
                0.52,
                0.26,
                const [AuthFlowPalette.tint, AuthFlowPalette.tintDeep],
                begin: Alignment.centerRight,
                end: Alignment.centerLeft,
              ),
              blob(0.50, 0.72, 0.72, 0.26, const [
                AppColors.lavenderClear,
                AppColors.lavenderBorder,
              ]),
            ],
            AuthFlowStep.form => [
              blob(0.78, -0.03, 0.36, 0.15, const [
                AuthFlowPalette.tint,
                AppColors.lavenderBorder,
              ]),
              blob(0.90, 0.10, 0.22, 0.10, const [
                AuthFlowPalette.tintDeep,
                AuthFlowPalette.tint,
              ]),
              blob(-0.30, 0.84, 0.42, 0.22, const [
                AuthFlowPalette.tint,
                AuthFlowPalette.tintDeep,
              ]),
              blob(0.62, 0.86, 0.56, 0.22, const [
                AppColors.lavenderClear,
                AppColors.lavenderBorder,
              ]),
            ],
          };
          return Stack(children: shapes);
        },
      ),
    ),
  );
}

/// Back control with the three-step progress dots centred on the same row.
class AuthStepHeader extends StatelessWidget {
  const AuthStepHeader({
    super.key,
    required this.activeDots,
    required this.backTooltip,
    required this.onBack,
  });

  /// How many of the three dots are filled (1 = number, 2 = code); null
  /// shows only the back control.
  final int? activeDots;
  final String backTooltip;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 56,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: IconButton(
            tooltip: backTooltip,
            onPressed: onBack,
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: AppColors.secondary,
            ),
          ),
        ),
        if (activeDots case final active?)
          Semantics(
            label: 'Step $active of 3',
            child: ExcludeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < active
                            ? AppColors.primary
                            : AuthFlowPalette.dot,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

/// Centred title with a dark lead and a brand-purple emphasis, either on one
/// wrapped line or stacked as two lines.
class AuthTwoToneTitle extends StatelessWidget {
  const AuthTwoToneTitle({
    super.key,
    required this.lead,
    required this.emphasis,
    this.stacked = false,
    this.fontSize = 30,
    this.align = TextAlign.center,
  });

  final String lead;
  final String emphasis;
  final bool stacked;
  final double fontSize;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    final style = GoogleFonts.plusJakartaSans(
      fontSize: fontSize,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.8,
      height: 1.18,
      color: AppColors.textPrimary,
    );
    return Semantics(
      header: true,
      label: '$lead $emphasis',
      child: ExcludeSemantics(
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: stacked ? '$lead\n' : '$lead '),
              TextSpan(
                text: emphasis,
                style: const TextStyle(color: AppColors.primaryDark),
              ),
            ],
          ),
          textAlign: align,
          style: style,
        ),
      ),
    );
  }
}

/// Muted centred supporting copy under a step title.
class AuthStepSubtitle extends StatelessWidget {
  const AuthStepSubtitle(
    this.text, {
    super.key,
    this.maxWidth = 300,
    this.align = TextAlign.center,
  });

  final String text;

  /// Measure that sets where the copy breaks.
  final double maxWidth;
  final TextAlign align;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: maxWidth),
    child: Text(
      text,
      textAlign: align,
      style: GoogleFonts.plusJakartaSans(
        fontSize: 15,
        height: 1.5,
        color: AppColors.textBody,
      ),
    ),
  );
}
