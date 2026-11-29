import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../features/home/data/models/home_metadata.dart';

import '../theme/app_colors.dart';

class HomeRating extends StatelessWidget {
  const HomeRating({
    super.key,
    required this.summary,
    this.compact = false,
    this.noReviewsLabel,
  });

  final RatingSummary? summary;
  final bool compact;
  final String? noReviewsLabel;

  bool get _hasTrustedSource =>
      summary?.source == HomeDataSource.demo ||
      summary?.source == HomeDataSource.verified;

  @override
  Widget build(BuildContext context) {
    final count = summary?.ratingCount ?? 0;
    final average = summary?.averageRating;
    if (summary == null && noReviewsLabel != null) {
      return _message(noReviewsLabel!);
    }
    if (!_hasTrustedSource) return _message('Rating unavailable');
    if (count == 0) return _message(noReviewsLabel ?? 'No ratings yet');
    if (count < 0 ||
        average == null ||
        !average.isFinite ||
        average < 0 ||
        average > 5) {
      return _message('Rating unavailable');
    }

    return Semantics(
      label: '${average.toStringAsFixed(1)} out of 5 from $count ratings',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.star_rounded,
            size: compact ? 11 : 13,
            color: AppColors.ratingStar,
          ),
          const SizedBox(width: 4),
          Text(
            average.toStringAsFixed(1),
            style: GoogleFonts.plusJakartaSans(
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
              height: 1,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            '($count)',
            style: GoogleFonts.plusJakartaSans(
              fontSize: compact ? 10 : 11,
              fontWeight: FontWeight.w400,
              color: AppColors.slate,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _message(String value) => Text(
    value,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: GoogleFonts.plusJakartaSans(
      fontSize: compact ? 10 : 11,
      color: AppColors.textMuted,
    ),
  );
}
