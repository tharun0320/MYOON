# UI design system
New shopping UI follows read-only WN_UI. Compare the actual source screen and its component dependencies before porting. Existing migrated auth is preserved in place; WN_UI is not its replacement specification.

## Verified foundations — Myoon final palette (client-approved, 5 November 2026)
[AppColors](../../lib/core/theme/app_colors.dart) is the single colour source; widgets use tokens, not raw hex. The eight approved values are fixed (pinned by `test/core/theme/app_colors_test.dart`); the rest are derived for AA contrast or meaning. Ratios are against Pearl White / Icy Glaze. Supersedes the 3 November Terracotta & Cream palette. Details: [palette report](../MYOON_PALETTE_PURPLE.md).

| Token | Value | Use |
|---|---|---|
| primary | #433B88 Blueberry Purple | CTAs, active nav icon/label, selected states, progress (8.9:1; white on it 9.5:1) |
| secondary | #00A8A8 Turquoise Blue | Accents and indicators only (2.8:1: never text) |
| secondaryDark | #007373 | Turquoise text and links, `TextButton` default, ColorScheme.secondary (5.4:1 / 4.9:1) |
| textPrimary | #462A20 Chocolate Brown | Headings, product/store names, high-emphasis text (12.3:1) |
| background | #E9EDF8 Icy Glaze | Scaffolds, Android launch window |
| surface | #F8F8FC Pearl White | Cards, sheets, dialogs, fields, bottom bar |
| slate / borderStrong | #788397 Slate Gray | Rating review counts and control outlines |
| border | #DDE3EF Silver | Borders, dividers, card and pill outlines |
| lavender | #B7B9E6 Soft Lavender | Decorative accents |
| lavenderTint / lavenderSubtle / lavenderBorder / lavenderClear | #E3E4F6 / #EFEFF9 / #CBCDEE / 0x00E3E4F6 | Selected chips/options, icon wells, DEMO badge; faint washes; tint outlines; gradient stop. Never text |
| onPrimary / primaryDark / primaryDeep / primarySoft | #FFFFFF / #352E6E / #2A2457 / #7E77C4 | Labels on purple; pressed purple and purple text on tints; gradient depth; glows only |
| textSecondary / textBody / textMuted / textDisabled | #3E4658 / #525C70 / #5F697D / #A3ABBB | Slate-derived secondary text: 8.9:1 / 6.4:1 / 5.2:1 (4.7:1 on Icy) / disabled |
| divider / surfaceMuted / surfaceSubtle | #E4E8F2 / #ECEFF7 / #F1F3FA | Lines; chips, tracks, placeholders; inset panels |
| success / warning / error | #27704A / #9A5B0B / #B42340 | Status |
| ratingStar | #F5B301 Yellow Gold | Stars that show a rating or rating threshold |
| statusOpen / statusClosed | #237A52 / #69473D | Store Open now (green) / Closed, unchanged |
| shadow*, scrim | deep purple alpha | Elevation and modal barrier |
| imageScrimStrong / Medium, primaryShadow* | chocolate alpha / purple alpha | Text and pills over photos; glows |

[AppTheme](../../lib/core/theme/app_theme.dart) maps these to an explicit Material 3 ColorScheme (colour roles only, no shape changes) and bundled PlusJakartaSans, weights 400/500/600/700/800. Layout and type tokens (owner, 3 November 2026):
[app_dimensions.dart](../../lib/core/theme/app_dimensions.dart) — AppSpacing 4/8/12/16/24/32/40 (screen 16, section 24, heading 12, grid 12, minTapTarget 48), AppRadius 8/12/16/24/pill, AppIconSize 16/20/22/24;
[app_typography.dart](../../lib/core/theme/app_typography.dart) — display 28/700, pageHeading 24/700, sectionHeading 20/700, cardHeading 16/600, body 14/400, bodyEmphasized 14/600, caption/metadata 12/400, navLabel 11/500 (600 selected). Theme maps only heading roles; Material body/label metrics are unchanged so approved text layouts do not shift. Use tokens in new or updated widgets; locked components keep their approved literal metrics.

Icons: Lucide (`lucide_icons_flutter`) is the app icon family. Material icons remaining outside Home/navigation/search bar are listed in the [Home/nav report](../MYOON_HOME_NAVIGATION.md).

## Component-specific conventions
There is no universal radius/shadow scale yet. Typical inspected values: 16 dp content margins, 24 dp detail sections, 14–16 dp form corners, 16 dp summary corners, 20 dp Account cards, 28 dp detail-sheet top corners. Copy the relevant source, not these examples as universal constants. Account icon tiles use the peach `secondary` tone.

Use existing PressEffect and entrance/branch transitions. Respect reduced motion. Buttons need semantic labels, keyboard focus when applicable and at least 48 dp targets. The shared bottom bar uses the restored circular design: a Pearl White shell, a rotating Blueberry Purple and Turquoise ring around the purple active icon, and chocolate inactive icons and labels. [Locked component inventory](LOCKED_COMPONENTS.md) identifies actual paths.

Headers, button colors, border/shadow opacity and label weights are screen-specific. Example sources in WN_UI: AccountScreen.jsx, CartScreen.jsx, CheckoutScreen.jsx, OrdersScreen.jsx, OrderTrackingScreen.jsx, components/ui/AppIcon.jsx. No standalone Order Details page exists; [detail report](../ORDER_DETAILS_WN_UI_IMPLEMENTATION.md) records its supported composition.

## Forms and state
Use visible labels, purple focus, Silver borders, keyboard-safe scrolling and existing validators. Do not restyle auth inputs as a shopping form. Reuse repository-driven loading/error/retry/empty states rather than hiding unavailable data behind sample claims. Unknown totals stay visibly pending; unknown profile data uses a neutral fallback.

## Accessibility and review
Check narrow devices, long names/labels, keyboard, contrast, semantics, touch targets and large text. Account content passes independent layout tests up to 3×. The unchanged fixed-height bottom bar has known overflow above 1.5×; [Account report](../ACCOUNT_WN_UI_IMPLEMENTATION.md) and [nav report](../BOTTOM_NAVIGATION_MIGRATION.md) describe the limitation. Do not fix another screen or locked bar without scoped authorization. Pixel screenshots are evidence, not automated visual regression; one golden (approved ProductCard/StoreCard) exists under test/features/nearby_products/goldens. Owner approval remains distinct from automated checks.
