import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_colors.dart';

class DataProvenanceBadge extends StatelessWidget {
  const DataProvenanceBadge({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Demonstration data',
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 5 : 7,
          vertical: compact ? 2 : 3,
        ),
        decoration: BoxDecoration(
          color: AppColors.lavenderTint,
          borderRadius: BorderRadius.circular(9999),
          border: Border.all(color: AppColors.lavenderBorder),
        ),
        child: Text(
          'DEMO',
          style: GoogleFonts.plusJakartaSans(
            fontSize: compact ? 8 : 9,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
            color: AppColors.primaryDark,
            height: 1,
          ),
        ),
      ),
    );
  }
}
