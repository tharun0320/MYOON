import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_colors.dart';

/// Shared look of the email auth fields. Border state comes only from
/// Flutter's focus-aware InputDecoration: purple means the field has focus
/// right now, never that it holds text or was visited earlier.
InputDecoration authFieldDecoration({
  required String hintText,
  required bool enabled,
  IconData? icon,
  Widget? suffixIcon,
  String? errorText,
  String? helperText,
}) {
  OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: color, width: width),
  );
  return InputDecoration(
    hintText: hintText,
    hintStyle: GoogleFonts.plusJakartaSans(
      color: AppColors.textMuted,
      fontWeight: FontWeight.w500,
    ),
    errorText: errorText,
    errorMaxLines: 3,
    errorStyle: GoogleFonts.plusJakartaSans(
      color: AppColors.error,
      fontSize: 12,
      fontWeight: FontWeight.w500,
    ),
    helperText: helperText,
    helperMaxLines: 3,
    helperStyle: GoogleFonts.plusJakartaSans(
      color: AppColors.textMuted,
      fontSize: 12,
    ),
    filled: true,
    fillColor: WidgetStateColor.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? AppColors.lavenderSubtle
          : AppColors.surface,
    ),
    prefixIcon: icon == null
        ? null
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Icon(
              icon,
              size: 20,
              color: enabled ? AppColors.secondary : AppColors.textMuted,
            ),
          ),
    prefixIconConstraints: const BoxConstraints(),
    suffixIcon: suffixIcon,
    contentPadding: EdgeInsetsDirectional.fromSTEB(
      icon == null ? 16 : 0,
      16,
      16,
      16,
    ),
    enabledBorder: border(AppColors.border, 1),
    focusedBorder: border(AppColors.primary, 1.8),
    errorBorder: border(AppColors.error, 1.5),
    focusedErrorBorder: border(AppColors.error, 2),
    disabledBorder: border(AppColors.border.withValues(alpha: 0.6), 1),
  );
}

/// Uppercase label shown above an auth field.
class AuthFieldLabel extends StatelessWidget {
  const AuthFieldLabel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label.toUpperCase(),
    style: GoogleFonts.plusJakartaSans(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      color: AppColors.textSecondary,
      letterSpacing: 0.5,
    ),
  );
}

class AuthTextField extends StatelessWidget {
  final String label;
  final String hintText;
  final TextEditingController controller;
  final String? errorText;
  final IconData? icon;
  final ValueChanged<String>? onChanged;
  final String? helperText;
  final FocusNode? focusNode;
  final bool enabled;

  const AuthTextField({
    super.key,
    required this.label,
    required this.hintText,
    required this.controller,
    this.errorText,
    this.icon,
    this.onChanged,
    this.helperText,
    this.focusNode,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AuthFieldLabel(label),
      const SizedBox(height: 8),
      TextField(
        focusNode: focusNode,
        controller: controller,
        onChanged: onChanged,
        enabled: enabled,
        keyboardType: TextInputType.emailAddress,
        // Tapping outside the form clears focus and the outline.
        onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        style: GoogleFonts.plusJakartaSans(
          fontSize: 15,
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w600,
        ),
        decoration: authFieldDecoration(
          hintText: hintText,
          enabled: enabled,
          icon: icon,
          errorText: errorText,
          helperText: helperText,
        ),
      ),
    ],
  );
}
