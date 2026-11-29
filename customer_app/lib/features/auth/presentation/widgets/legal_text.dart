import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_colors.dart';
import 'animated_text_link.dart';

import '../../../../core/config/app_config.dart';

class LegalText extends StatelessWidget {
  const LegalText({super.key});

  void _launchUrl(BuildContext context, String title, String urlString) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(
          urlString.isNotEmpty
              ? 'External legal documentation location:\n\n$urlString'
              : 'The official $title will be published prior to commercial launch.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final defaultStyle = GoogleFonts.plusJakartaSans(
      fontSize: 12,
      color: AppColors.textBody,
      height: 1.6,
    );
    final linkStyle = GoogleFonts.plusJakartaSans(
      fontSize: 12,
      color: AppColors.textSecondary,
      fontWeight: FontWeight.w600,
      height: 1.6,
    );

    return Text.rich(
      textAlign: TextAlign.center,
      TextSpan(
        style: defaultStyle,
        children: [
          const TextSpan(text: 'By continuing, you agree to our '),
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: AnimatedTextLink(
              onPressed: () =>
                  _launchUrl(context, 'Terms of Service', AppConfig.termsUrl),
              child: Text(
                'Terms of Service',
                style: linkStyle,
                // WidgetSpan content is already scaled with the paragraph.
                textScaler: TextScaler.noScaling,
              ),
            ),
          ),
          const TextSpan(text: ' and '),
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: AnimatedTextLink(
              onPressed: () =>
                  _launchUrl(context, 'Privacy Policy', AppConfig.privacyUrl),
              child: Text(
                'Privacy Policy',
                style: linkStyle,
                textScaler: TextScaler.noScaling,
              ),
            ),
          ),
          const TextSpan(text: '.'),
        ],
      ),
    );
  }
}
