# Myoon Home audit, bottom navigation and layout tokens — 3 November 2026 (Claude)

Owner request with a bottom-navigation reference screenshot (ivory pill bar,
peach rounded highlight behind the active icon and label, terracotta active,
cocoa-brown inactive). Frontend only: routes, branch state, auth, business logic
and backend are unchanged. Builds on the [rebrand](MYOON_REBRAND.md).

## Audit findings (before)
| Area | Finding |
|---|---|
| Navigation | Five tabs and routes already correct (Home, Categories, Stylist AI, Orders, Account; Search/Cart are overlays). Visual did not match the reference: active tab was a floating rotating ring with its label hidden; inactive icons/labels used body grey. Labels could overflow above 1.5× text (known limitation). |
| Home rhythm | Gaps 14 / 18 / 22 / 24 / 24 dp between header, search, hero, categories and sections; 96 dp trailing spacer on top of the shell's reserved bar space (extra blank scroll). |
| Home type | "Categories" heading 16/700 with 8 dp gap vs other section headings 16/600 with 12 dp gap; "See all" at an off-scale 13.5. |
| Touch targets | Header cart/bell circles 42 dp; "See all" link had no minimum height (< 48 dp). |
| Icons | Home header, search bar and hero mixed Material icons (location, chevron, cart, bell, search, close, arrow) with Lucide elsewhere. |
| Tokens | No spacing, radius, icon-size or typography tokens existed. |

## Changes
- **Tokens**: [app_dimensions.dart](../lib/core/theme/app_dimensions.dart) (AppSpacing,
  AppRadius, AppIconSize) and [app_typography.dart](../lib/core/theme/app_typography.dart)
  (scale below). AppTheme maps heading roles only; Material body/label metrics
  already match 14/12/11 and were left so approved text layouts do not shift.
- **Bottom navigation** ([original_bottom_navigation_bar.dart](../lib/app/navigation/original_bottom_navigation_bar.dart)):
  ivory 24 dp-radius pill, light divider border and soft shadow; each tab is a
  Lucide 22 dp icon above an 11 dp label; selected tab gets a 16 dp-radius peach
  (#F8DDD0) highlight, terracotta icon (#C8553D, 3.4:1 non-text) and AA-safe
  terracotta label (#A8432F, 4.6:1 on peach); inactive icons/labels are #3E2C23.
  Colour/highlight animate in 220 ms (instant with reduced motion). Labels scale
  with system text up to 1.3× and scale down to fit narrow phones, removing the
  previous large-text overflow. Orders badge kept. Shell geometry (70 dp, 14 dp
  side and 12 dp bottom inset, content reservation) and all routing unchanged.
- **Home**: gaps normalised to tokens (12 header→search, 16 search→hero, 24 between
  sections — the hero's own 12 dp after its dots counts toward its 24, 12 heading→content); trailing spacer 96 → 24; "Categories", "Nearby
  Stores" and "Nearby Products/New Arrivals" use sectionHeading 20/700; "See all"
  uses bodyEmphasized with a 48 dp target; header buttons keep their 42 dp circle
  inside a 48 dp hit area; header, search bar and hero icons are Lucide (mapPin,
  chevronRight, shoppingCart, bell, search, x, arrowUpRight, image).
- **Kept deliberately**: the approved boutique carousel 14 dp gap (tested 102 dp
  peek), ProductCard/StoreCard/HomeBoutiqueStoreCard internals, hero banner and
  category chip designs, existing loading/empty/offline/error/retry states.

## Typography and spacing tokens
| Token | Value |
|---|---|
| display / pageHeading / sectionHeading | 28/700 · 24/700 · 20/700 |
| cardHeading / body / bodyEmphasized | 16/600 · 14/400 · 14/600 |
| caption = metadata / navLabel | 12/400 · 11/500 (600 selected) |
| AppSpacing | 4, 8, 12, 16, 24, 32, 40; screen 16, section 24, heading 12, grid 12, minTapTarget 48 |
| AppRadius / AppIconSize | 8, 12, 16, 24, pill · 16, 20, 22 (nav), 24 |

## Remaining design-system debt (not changed in this task)
- Material icons remain in 31 files outside Home/nav/search bar, including the
  locked ProductCard/StoreCard (fallback and location icons), filter sheets, auth
  screens, Search views, Store Details, Wishlist, Notifications and dev tools.
- Literal spacing, radius and font sizes remain across older screens; 8 off-scale
  fractional font sizes remain in 7 files (for example 12.5 and 13.5 chips).
- `AiStylistBanner` is unused.
- Home has no Myoon wordmark (header shows shopping location); adding one would be
  a layout change and needs owner direction.

- System back on a tab root other than Home has nothing to pop (`canPop` false on
  Orders), so it leaves the app; Home keeps the debug Login entry beneath it.
  Unchanged existing shell behaviour; returning to Home first is a separate
  navigation decision.
- The hero card keeps a 32 dp bottom margin for its shadow above the dots.

## Verification (3 November 2026)
- `flutter analyze`: no issues. `flutter test`: 651 passed
  (`artifacts/myoon_home_nav/flutter_test.log`); bottom-navigation tests rewritten
  for the new highlight, colours, labels, badge and reduced motion; existing
  geometry/320 dp/1.5× overlap tests unchanged and passing.
- Pixel 8 emulator, new `integration_test/myoon_navigation_test.dart`: all five tabs
  tapped with selection and route checked; Search, Cart and Store Details opened
  from Home and closed with system back to Home; Home at 1.3× and 1.5× text with no
  framework exceptions. 24-screen brand tour re-run and passed. Before captures:
  `docs/screenshots/myoon_rebrand/myoon_rebrand_tour_test/`; after:
  `docs/screenshots/myoon_home_nav/`. Loading/empty/error states rely on the
  existing Home/Categories failure tests in the suite; not re-captured on device.
- Owner visual approval pending.

## Category pills with owner icon pack — 3 November 2026 (Claude)
Source: owner's `MYOON_Category_Icons.zip` (24×24 viewBox, 1.75 rounded strokes,
`_default` #3E2C23, `_selected` #C8553D, `_on_primary` #FFFFFF). The 21 SVGs were
copied unchanged to `assets/icons/categories/` (declared in pubspec); PNGs not used.
- Reusable [CategoryPillSelector](../lib/core/widgets/category_pill_selector.dart):
  content-width fully rounded pills, 52 dp tall (grows with text), 20 dp side
  padding, 24 dp icon, 10 dp icon gap, 12 dp pill gap, 15 dp labels (600, 700
  selected), ivory pill with peach border and soft brown shadow, terracotta
  selected pill with soft terracotta shadow and the spring highlight retained.
  Selected uses `<slug>_on_primary.svg`, others `<slug>_default.svg` (cross-faded).
  The selected pill scrolls into view; one unwrapped scrolling row.
- Home "Categories" heading is pageHeading 24/700 per this request (other Home
  section headings remain 20/700). `HomeCategoryTab.icon` now holds the pack slug;
  IDs, labels, order and filtering logic unchanged. The old inline Lucide category
  SVGs (`home_category_icons.dart`) were removed as unused.
- The Categories page uses image cards, not this row, so it was not changed.

Differences from the reference: the pack's `all_items` icon is a 2×2 grid, not
the sparkle shown in the reference, and the pack contains no sparkle file, so the
grid is used. Owner confirmed keeping the pack grid (3 November 2026). Labels keep existing data ("All Items", "Accessories & Bags") and
order (Accessories is last). White label on #C8553D is 4.35:1 (see rebrand report).

Verified: analyze clean; 658 tests (new selector tests: assets/variants, colours,
tap, reveal scroll, 320 dp at 1.5×); Pixel 8 `myoon_categories_test` selected
Womenswear (6→3 products), Accessories (2, auto-scrolled) and back to All (6);
captures `docs/screenshots/myoon_categories/`. Owner visual approval pending.

## Compact category pills — 4 November 2026 (Claude)
Owner refinement of the category row for phones; icons, colours, border, shapes,
scrolling and filtering unchanged.
- Heading back to sectionHeading 20/700; 12 dp heading→pills.
- Pills: 40 dp visual height inside a 48 dp tap target, 14 dp side padding, 20 dp
  icon (AppIconSize.md), 8 dp icon gap and 8 dp pill gap (AppSpacing.xs), 13 dp
  labels (600, 700 selected). Shadows lightened (ivory: 4% brown, blur 6; selected:
  15% terracotta, blur 8). `CategoryPillSelector.topSpace/bottomSpace` expose the
  tap slack and shadow room so Home keeps 12 dp above and 24 dp below the pills.
- Carousel dots → Categories heading box: 20 dp (hero's 12 + 8).
Verified: analyze clean, 658 tests, Pixel 8 category journey (6→3→2→6 products,
reveal scroll). Before: `docs/screenshots/myoon_categories/compact_before/`; after:
`docs/screenshots/myoon_categories/compact_after/`.

