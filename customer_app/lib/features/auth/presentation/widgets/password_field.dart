import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_colors.dart';
import 'auth_text_field.dart';

class PasswordField extends StatelessWidget {
  final TextEditingController controller;
  final String? errorText;
  final bool obscureText;
  final VoidCallback onToggleVisibility;
  final ValueChanged<String>? onChanged;
  final String? label;
  final FocusNode? focusNode;
  final bool enabled;

  const PasswordField({
    super.key,
    required this.controller,
    required this.obscureText,
    required this.onToggleVisibility,
    this.errorText,
    this.onChanged,
    this.label,
    this.focusNode,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AuthFieldLabel(label ?? 'Password'),
      const SizedBox(height: 8),
      TextField(
        controller: controller,
        focusNode: focusNode,
        obscureText: obscureText,
        onChanged: onChanged,
        enabled: enabled,
        // Tapping outside the form clears focus and the outline.
        onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        style: GoogleFonts.plusJakartaSans(
          fontSize: 15,
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w600,
        ),
        decoration: authFieldDecoration(
          hintText: 'Enter your password',
          enabled: enabled,
          icon: Icons.lock_outline,
          errorText: errorText,
          // Part of the field: showing the password keeps focus and keyboard.
          suffixIcon: TextFieldTapRegion(
            child: IconButton(
              tooltip: obscureText ? 'Show password' : 'Hide password',
              icon: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(scale: animation, child: child),
                ),
                child: Icon(
                  obscureText
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  key: ValueKey<bool>(obscureText),
                  color: enabled ? AppColors.secondary : AppColors.textMuted,
                ),
              ),
              onPressed: enabled ? onToggleVisibility : null,
            ),
          ),
        ),
      ),
    ],
  );
}
