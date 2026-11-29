import 'package:flutter/material.dart';

/// Myoon colour tokens: the single source of truth for app colours.
///
/// The eight client-approved brand values (5 November 2026) are fixed. Every
/// other token is derived from them for accessibility (WCAG AA) or semantic
/// meaning; widgets use these names instead of raw hex values. Contrast
/// ratios are against Pearl White [surface] / Icy Glaze [background] unless
/// stated.
abstract final class AppColors {
  // Approved Myoon brand palette — do not alter.
  /// Blueberry Purple: primary CTAs, active navigation, selected icons and
  /// states, key brand elements (8.9:1 / 8.1:1; white on it 9.5:1).
  static const primary = Color(0xFF433B88);

  /// Turquoise Blue: secondary accents, indicators and small highlights.
  /// 2.8:1 on Pearl White, so never text or white-on-turquoise; text and
  /// links use [secondaryDark].
  static const secondary = Color(0xFF00A8A8);

  /// Chocolate Brown: headings, product/store names, high-emphasis text
  /// (12.3:1 / 11.1:1).
  static const textPrimary = Color(0xFF462A20);

  /// Icy Glaze: scaffolds and page backgrounds.
  static const background = Color(0xFFE9EDF8);

  /// Pearl White: cards, sheets, dialogs, fields, navigation and other
  /// raised surfaces.
  static const surface = Color(0xFFF8F8FC);

  /// Slate Gray swatch for control outlines and rating review counts.
  /// Other small text uses the darker [textBody] and [textMuted].
  static const slate = Color(0xFF788397);

  /// Silver: borders, dividers, input outlines and card boundaries.
  static const border = Color(0xFFDDE3EF);

  /// Soft Lavender: selected navigation background, soft highlights and
  /// decorative surfaces (purple on it 5.0:1, chocolate 6.9:1).
  static const lavender = Color(0xFFB7B9E6);

  // Derived brand variants.
  static const onPrimary = Color(0xFFFFFFFF);

  /// Pressed purple and purple text on lavender tints (11.2:1).
  static const primaryDark = Color(0xFF352E6E);

  /// Deepest purple for gradient depth behind white text (13.3:1).
  static const primaryDeep = Color(0xFF2A2457);

  /// Light purple for gradient highlights and glows only.
  static const primarySoft = Color(0xFF7E77C4);

  /// Turquoise for links and secondary text (5.4:1 / 4.9:1; white on it
  /// 5.7:1).
  static const secondaryDark = Color(0xFF007373);

  /// Lavender tint: selected chips/options, icon wells, badges and soft
  /// highlight backgrounds. Never a text colour.
  static const lavenderTint = Color(0xFFE3E4F6);

  /// Faint lavender for very subtle highlights and decorative washes.
  static const lavenderSubtle = Color(0xFFEFEFF9);

  /// Outline for lavender containers and deeper decorative lavender.
  static const lavenderBorder = Color(0xFFCBCDEE);

  /// Transparent lavender tint end stop for fading gradients.
  static const lavenderClear = Color(0x00E3E4F6);

  // Slate-derived neutrals for the secondary text hierarchy.
  static const textSecondary = Color(0xFF3E4658); // 8.9:1
  static const textBody = Color(0xFF525C70); // 6.4:1, 5.3:1 on lavenderTint
  static const textMuted = Color(0xFF5F697D); // 5.2:1 / 4.7:1: hints, captions
  static const textDisabled = Color(0xFFA3ABBB); // disabled icons and text

  // Borders, dividers and quiet fills.
  static const borderStrong = slate; // 3.6:1 control outlines
  static const divider = Color(0xFFE4E8F2);
  static const surfaceMuted = Color(0xFFECEFF7); // chips, tracks, placeholders
  static const surfaceSubtle = Color(0xFFF1F3FA); // inset panels on surface
  static const mediaBackdrop = Color(0xFF0E0C1C); // full-screen image viewer

  // Semantic status colours, deliberately distinct from the brand hues.
  static const success = Color(0xFF27704A); // 5.7:1
  static const successLight = Color(0xFFE5F1E8);
  static const warning = Color(0xFF9A5B0B); // 5.1:1
  static const warningLight = Color(0xFFFDF1DC);
  static const warningBorder = Color(0xFFF2D49B);
  static const error = Color(0xFFB42340); // crimson, 6.1:1
  static const errorLight = Color(0xFFFBE8EB);
  static const ratingStar = Color(0xFFF5B301);

  // Store open-status pill: text and dot on its own tint (all >= 4.5:1).
  static const statusOpen = Color(0xFF237A52);
  static const statusOpenBg = Color(0xFFE8F5EC);
  static const statusClosed = Color(0xFFA04545);
  static const statusClosedBg = Color(0xFFFBECEC);
  static const statusUnknown = Color(0xFF5F6B7A);
  static const statusUnknownBg = Color(0xFFEEF0F4);

  // Distinct, consistent Order status badge colors (MYOON Stage 3 specification)
  static const orderPlaced = Color(0xFF433B88);
  static const orderPlacedBg = Color(0xFFEDEBFA);
  static const orderConfirmed = Color(0xFF18733D);
  static const orderConfirmedBg = Color(0xFFE5F4E8);
  static const orderPacking = Color(0xFF995800);
  static const orderPackingBg = Color(0xFFFFF1D6);
  static const orderReadyForDelivery = Color(0xFF087C7C);
  static const orderReadyForDeliveryBg = Color(0xFFDEF5F3);
  static const orderOutForDelivery = Color(0xFF235DA6);
  static const orderOutForDeliveryBg = Color(0xFFE5F0FD);
  static const orderDelivered = Color(0xFF116B49);
  static const orderDeliveredBg = Color(0xFFDDF3E8);
  static const orderCancelled = Color(0xFFB42332);
  static const orderCancelledBg = Color(0xFFFBE7E7);
  static const orderCancellationRequested = Color(0xFF995800);
  static const orderCancellationRequestedBg = Color(0xFFFFF1D6);

  // Elevation shadows and modal scrim tinted with deep purple.
  static const shadowXs = Color(0x052A2457); // 2%
  static const shadowSm = Color(0x0A2A2457); // 4%
  static const shadowMd = Color(0x142A2457); // 8%
  static const shadowLg = Color(0x1A2A2457); // 10%
  static const shadowXl = Color(0x262A2457); // 15%
  static const scrim = Color(0xA62A2457); // 65%

  // Dark chocolate overlays on photography for readable text and pills.
  static const imageScrimStrong = Color(0xD1462A20); // 82%, photo text
  static const imageScrimMedium = Color(0x61462A20); // 38%

  // Purple glows under primary controls and accents.
  static const primaryShadowSm = Color(0x1A433B88); // 10%
  static const primaryShadowMd = Color(0x26433B88); // 15%
  static const primaryShadowLg = Color(0x40433B88); // 25%
}
