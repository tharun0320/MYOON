import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../providers/product_selection_controller.dart';

abstract final class ProductDetailsStyle {
  static const boutiqueSurface = AppColors.lavenderSubtle;
  static const boutiqueBorder = AppColors.lavenderBorder;
  static const mediaSurface = AppColors.surfaceSubtle;
  static TextStyle text(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color color = AppColors.textPrimary,
  }) => TextStyle(
    fontFamily: 'PlusJakartaSans',
    fontSize: size,
    fontWeight: weight,
    color: color,
  );
  static Duration motion(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 200);
  static String feedback(ProductActionFeedback feedback) => switch (feedback) {
    ProductActionFeedback.selectionRequired =>
      'Choose the available size and color options first.',
    ProductActionFeedback.variantUnavailable =>
      'This option is unavailable. Nothing was added to cart.',
    ProductActionFeedback.stockUnknown => 'Stock is unknown. Cart and checkout are unavailable in this preview; nothing was added or purchased.',
    ProductActionFeedback.cartUnavailable => 'Cart is not connected yet in preview mode; nothing was added or purchased.',
    ProductActionFeedback.checkoutUnavailable => 'Checkout is not implemented yet in preview mode; nothing was added or purchased.',
  };
}
