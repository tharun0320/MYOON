import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/validators/phone_validator.dart';
import 'auth_flow_chrome.dart';

/// Reference-style mobile number field: flag and dial code, a purple
/// divider, then the number. Only India (+91) is supported today, so there is
/// no country picker and no dropdown affordance.
///
/// The field accepts paste, SMS/contact autofill and hardware keys; set
/// [useSystemKeyboard] to false when an on-screen [PhoneKeypad] drives it so
/// the two keyboards never compete.
class PhoneField extends StatelessWidget {
  final TextEditingController controller;
  final String? errorText;
  final ValueChanged<String> onChanged;
  final FocusNode? focusNode;
  final bool useSystemKeyboard;
  final CountryCodeConfig country;

  const PhoneField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.errorText,
    this.focusNode,
    this.useSystemKeyboard = true,
    this.country = CountryCodeConfig.india,
  });

  @override
  Widget build(BuildContext context) {
    final hasError = errorText != null;
    final accent = hasError ? AppColors.error : AppColors.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 58),
          decoration: BoxDecoration(
            color: AuthFlowPalette.tintField,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accent, width: 1.4),
          ),
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 16, right: 12),
                child: Semantics(
                  label: 'Country code ${country.dialCode}',
                  child: ExcludeSemantics(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          country.flagEmoji,
                          style: const TextStyle(fontSize: 20),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          country.dialCode,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Container(width: 1.4, height: 28, color: accent),
              Expanded(
                child: Semantics(
                  label: 'Mobile number',
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    onChanged: onChanged,
                    keyboardType: useSystemKeyboard
                        ? TextInputType.phone
                        : TextInputType.none,
                    autofillHints: const [
                      AutofillHints.telephoneNumberNational,
                    ],
                    // Normalises pasted "+91 98765 43210" or "098765..." forms
                    // and caps the length at the country's digit count.
                    inputFormatters: [PhoneInputFormatter(config: country)],
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.4,
                      color: AppColors.textPrimary,
                    ),
                    cursorColor: AppColors.primary,
                    decoration: InputDecoration(
                      hintText: '98765 43210',
                      hintStyle: GoogleFonts.plusJakartaSans(
                        fontSize: 17,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textMuted,
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 16,
                      ),
                      semanticCounterText: '',
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 4),
            child: Text(
              errorText!,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.error,
              ),
            ),
          ),
      ],
    );
  }
}
