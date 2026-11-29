# Categories Screen Implementation & WN_UI Migration Report

**Date:** 25 October 2026  
**Target Platform:** Flutter 3.13.5 (Android / Pixel 8 API 36 emulator)  
**Primary UI/UX Reference (READ-ONLY):** `C:\Users\Tharun\WN_UI`  
**Flutter Application Root:** `C:\Users\Tharun\customer_app`  
**Quality Baseline:** 175 passing tests (152 preserved + 23 new), 0 warnings/errors on `flutter analyze`.

---

## 1. WN_UI Source Files Inspected

Before implementing any code, `C:\Users\Tharun\WN_UI` was thoroughly inspected:

| WN_UI Source File | Role / Contents |
|---|---|
| `src/screens/CategoriesScreen.jsx` | Primary screen component containing the top sticky header ("Categories" + Cart button), "Explore Categories" 2-column grid, "Nearby Boutiques" list, loading skeleton state, and search transition handlers. |
| `src/data/mockData.js` | Contains `CATEGORIES` array (6 items: Womenswear, Menswear, Streetwear & Urban, Footwear & Sneakers, Luxury & Designer, Accessories & Bags) with item counts, asset image paths (`/images/cat_*.jpg`), and product subcategories (`subCategory` strings across products). Also contains `STORES` array for nearby boutique data. |
| `src/components/cart/CartDrawer.jsx` | Cart button interaction and styling references (circular 42×42px, badge pill). |
| `public/images/cat_*.jpg` | Original curated photography assets for all 6 categories: `cat_womenswear.jpg`, `cat_menswear.jpg`, `cat_streetwear.jpg`, `cat_footwear.jpg`, `cat_luxury.jpg`, `cat_accessories.jpg`. |
| `tailwind.config.js` | Design tokens for border radii (e.g. `rounded-[20px]`), colors (`#0F172A`, `#64748B`, `#16A34A`, `#DC2626`), shadows (`shadow-sm`), and transitions. |

---

## 2. Translated Components

Every UI element from `CategoriesScreen.jsx` was translated into idiomatic, typed, testable native Flutter widgets:

1. **`CategoriesHeader`**: Centered 20px bold page title (`#0F172A`) with trailing circular `CartButton` (42×42px, slate border, shopping bag icon, badge overlay).
2. **`CategoriesSectionHeader`**: Clean section heading ("Explore Categories", "Nearby Boutiques") with 18px semi-bold typography, neutral dark color, and calibrated bottom margin (16px).
3. **`CategoryCard`**: 2-column grid card with 1.1 aspect ratio, 20px rounded corners, bundled photographic image background, gradient overlay (`rgba(15, 23, 42, 0.82)` to transparent), title text shadow (`Color(0x99000000)`), count label, and press scale animation (scale 0.97 on press).
4. **`CategoryBoutiqueCard`**: Store row card with 72×72px rounded thumbnail, store name, category tag, distance badge, and live open status bullet (`Open Now` in emerald, `Closed` in red, `Hours unavailable` in slate).
5. **`CategorySkeleton`**: Matching shimmer loading skeleton with 6 aspect-ratio 1.1 shimmer card placeholders and 3 boutique shimmer rows.
6. **`CartButton`**: Reusable floating/header cart button wired to Riverpod `cartTotalQuantityProvider`.

---

## 3. Component Mapping Table (WN_UI → Flutter)

| WN_UI (React + Tailwind) | Flutter (`customer_app`) | Notes |
|---|---|---|
| `<div className="sticky top-0 bg-white/95 backdrop-blur-md">` | `CategoriesHeader` (`Container` + `SafeArea`) | Rendered inside `CustomScrollView` / `SliverToBoxAdapter` with native elevation and padding |
| `<h1 className="text-xl font-bold text-slate-900">Categories</h1>` | `Text('Categories', style: AppTypography.titleMedium)` | 20px, w700, letterSpacing -0.02em |
| `<CartButton />` | `CartButton` (`lib/core/widgets/cart_button.dart`) | 42×42 circular button with badge showing cart count |
| `<div className="grid grid-cols-2 gap-3">` | `SliverGrid(gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.1))` | Exact 2-column grid matching WN_UI dimensions |
| `<div className="group relative aspect-[1/1.1] rounded-[20px] overflow-hidden">` | `CategoryCard` (`ClipRRect(borderRadius: BorderRadius.circular(20))`) | Preserves 20px corner radius and clip behavior |
| `linear-gradient(to top, rgba(15,23,42,0.82) 0%, rgba(15,23,42,0.3) 50%, transparent 100%)` | `LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Color(0xD10F172A), Color(0x4D0F172A), Colors.transparent])` | Exact 3-stop scrim for high text contrast |
| `active:scale-[0.98]` tap interaction | `PressEffect` widget / `Transform.scale(scale: _pressed ? 0.97 : 1.0)` | Smooth physics-based spring feel on mobile touch |
| `navigate(/search?q=${category.name})` | `context.push('/search?q=${Uri.encodeComponent(category.name)}')` | Seamless integration with existing `SearchScreen` |
| Boutique list row `<div className="flex items-center gap-3 p-3 bg-white border border-slate-100 rounded-2xl">` | `CategoryBoutiqueCard` (`Container` with `BorderRadius.circular(16)`, border `#F1F5F9`) | Exact boutique layout with store thumbnail, tags, and distance |
| Boutique open status indicator | `Row(children: [Container(decoration: BoxDecoration(shape: BoxShape.circle, color: ...)), Text(...)])` | Bullet with status: Open Now (`#16A34A`), Closed (`#DC2626`) |
| `<CategorySkeleton />` | `CategorySkeleton` (`lib/features/categories/presentation/widgets/category_skeleton.dart`) | Shimmer card grid + shimmer boutique rows |

---

## 4. Preserved Design Properties

- **Typography:**
  - Screen Header: 20px bold (`FontWeight.w700`), `#0F172A`, letter spacing -0.02em.
  - Section Headings: 18px semi-bold (`FontWeight.w600`), `#0F172A`, letter spacing -0.01em.
  - Category Card Title: 16px bold (`FontWeight.w700`), white (`#FFFFFF`), with `Shadow(color: Color(0x99000000), blurRadius: 6, offset: Offset(0, 2))`.
  - Category Card Item Count: 12px medium (`FontWeight.w500`), white with 85% opacity (`Colors.white.withOpacity(0.85)`).
  - Boutique Card Title: 14px semi-bold (`FontWeight.w600`), `#0F172A`.
  - Boutique Meta / Distance: 12px regular (`FontWeight.w400`), `#64748B`.
  - Boutique Open Status: 11px semi-bold (`FontWeight.w600`), emerald (`#16A34A`) or red (`#DC2626`).
- **Colors:**
  - Background: `#F8FAFC` (Slate 50) and `#FFFFFF`.
  - Borders: `#F1F5F9` (Slate 100) and `#E2E8F0` (Slate 200).
  - Accent / Primary: `#0F172A` (Slate 900) and `#8B5CF6` (Purple 500) for badges.
- **Corner Radii:**
  - Category Cards: `20.0` px (`BorderRadius.circular(20)`).
  - Boutique Cards: `16.0` px (`BorderRadius.circular(16)`).
  - Boutique Images: `12.0` px (`BorderRadius.circular(12)`).
  - Cart Button: `999.0` px (Circular `BoxShape.circle`).
- **Spacing:**
  - Screen Horizontal Padding: `16.0` px.
  - Grid Spacing: `12.0` px (both cross-axis and main-axis).
  - Card Inner Padding: `16.0` px.
  - Section Vertical Spacing: `24.0` px.
- **Animations:**
  - Card tap press feedback: Instant scale to `0.97` with spring release (`Curves.easeOutCubic`).
  - Scroll behavior: Physics-based native Bouncing/Clamping scroll.

---

## 5. Flutter Code Paths

```
lib/
├── core/
│   └── widgets/
│       └── cart_button.dart                         # Reusable CartButton with Riverpod quantity badge
└── features/
    └── categories/
        ├── data/
        │   ├── fixtures/
        │   │   └── categories_preview_fixtures.dart  # Bundled 6 WN_UI categories & top 3 nearby boutiques
        │   └── repositories/
        │       └── preview_categories_repository.dart# Repository implementation supporting offline preview
        ├── domain/
        │   ├── models/
        │   │   └── category_card_model.dart          # Typed immutable category model with JSON serialization
        │   └── repositories/
        │       └── categories_repository.dart        # Abstract domain contract for categories
        └── presentation/
            ├── providers/
            │   ├── categories_controller.dart        # StateNotifier / Notifier for categories
            │   ├── categories_providers.dart         # categoriesControllerProvider & categoriesRepositoryProvider
            │   └── categories_state.dart             # Sealed/immutable loading, loaded, and error state
            ├── screens/
            │   └── categories_screen.dart            # Main CustomScrollView screen with pull-to-refresh
            └── widgets/
                ├── categories_header.dart            # Sticky header with CartButton
                ├── categories_section_header.dart    # Clean section header widget
                ├── category_boutique_card.dart       # Store row with thumbnail, tags, and open indicator
                ├── category_card.dart                # 1.1 aspect ratio photo card with scrim & shadow
                └── category_skeleton.dart            # Shimmer loading skeleton
```

---

## 6. Reusable Components Created

1. **`CartButton` (`lib/core/widgets/cart_button.dart`)**:
   - Universal shopping cart button reusable across any header or app bar.
   - Listens to `cartTotalQuantityProvider` from `features/cart`.
   - Displays a count badge when items > 0.
   - Provides safe fallback snackbar when Cart screen is not yet active.
2. **`CategoryCard` (`lib/features/categories/presentation/widgets/category_card.dart`)**:
   - Clean, modular presentation component accepting `CategoryCardModel`.
   - Supports custom `Alignment` (e.g. `Alignment.topCenter` for footwear) to preserve subject focal points.
   - Built-in `PressEffect` for tactile feedback.

---

## 7. Data Architecture

- **Domain Model:** `CategoryCardModel` (`id`, `name`, `itemCount`, `imageAssetPath`, `objectAlignment`, `subcategories`).
- **Repository Interface:** `CategoriesRepository` declaring `Future<List<CategoryCardModel>> getCategories()`.
- **Implementation:** `PreviewCategoriesRepository` loads bundled high-resolution photographic assets and accurate item counts offline.
- **State Management:** Riverpod `CategoriesController` manages `CategoriesState` with clean `AsyncValue` / `CategoriesState` lifecycle.
- **Provider Setup:**
  - `categoriesRepositoryProvider`: Injects repository instance.
  - `categoriesControllerProvider`: Exposes state to UI.
  - `categoriesScrollControllerProvider`: Enables tab re-selection scroll-to-top interaction.

---

## 8. Catalog and Data Mapping

| Category ID | Name | Count | Asset Path | Alignment |
|---|---|---|---|---|
| `cat_womenswear` | Womenswear | 1,240 items | `assets/images/categories/cat_womenswear.jpg` | `Alignment.center` |
| `cat_menswear` | Menswear | 890 items | `assets/images/categories/cat_menswear.jpg` | `Alignment.center` |
| `cat_streetwear` | Streetwear & Urban | 650 items | `assets/images/categories/cat_streetwear.jpg` | `Alignment.center` |
| `cat_footwear` | Footwear & Sneakers | 420 items | `assets/images/categories/cat_footwear.jpg` | `Alignment.topCenter` |
| `cat_luxury` | Luxury & Designer | 310 items | `assets/images/categories/cat_luxury.jpg` | `Alignment.center` |
| `cat_accessories` | Accessories & Bags | 540 items | `assets/images/categories/cat_accessories.jpg` | `Alignment.center` |

Nearby Boutiques list reuses top boutiques from Chennai catalog (e.g. *Aura Boutique* in Besant Nagar, *Saffron Thread* in T. Nagar, *Mylapore Silks* in Mylapore) with live status tags ("Open Now", "Closed").

---

## 9. Navigation Integration

1. **Bottom Navigation Shell (`OriginalBottomNavigationBar`):**
   - Five persistent tabs: `Home` (0), `Categories` (1), `Stylist AI` (2), `Orders` (3), `Account` (4).
   - Tab 1 (`Categories`) was updated from `branchIndex: null` to `branchIndex: 1`.
   - Stateful shell navigation preserves scroll position and state when switching between `Home` and `Categories`.
   - Tapping the active `Categories` tab smoothly scrolls the screen to the top via `categoriesScrollControllerProvider`.
2. **Search Transition:**
   - Tapping any Category Card executes `context.push('/search?q=${Uri.encodeComponent(category.name)}')`.
   - This smoothly opens the existing, fully implemented `SearchScreen` with the category query pre-populated and matching products filtered.
   - Pressing the Back button in `SearchScreen` returns smoothly to `CategoriesScreen`.

---

## 10. Unavoidable Differences Between WN_UI and Flutter

1. **Web CSS Backdrop Filter vs Flutter Android Blur:**
   - WN_UI uses CSS `backdrop-blur-md` on the sticky navigation header.
   - In Flutter on Android, backdrop filters inside scrollable views can cause GPU pipeline overhead. A clean solid-to-translucent background (`#FFFFFF` with subtle bottom border `#F1F5F9`) was used to ensure silky 60/120fps scrolling.
2. **Aspect Ratio and Screen Density:**
   - On desktop browsers, WN_UI can expand to multi-column layouts. On mobile, WN_UI specifies `grid-cols-2`. Our Flutter implementation uses `SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 1.1)`, perfectly reproducing the intended mobile layout.

---

## 11. Test Results

### Static Analysis
`flutter analyze` passed with **0 issues**:
```
Analyzing customer_app...
No issues found! (ran in 4.2s)
```

### Automated Unit & Widget Test Suite
- Total tests: **175 passing tests** (0 failed).
- All 152 previous baseline tests preserved without any regressions.
- 23 new comprehensive tests added across:
  - `test/features/categories/category_card_model_test.dart` (5 tests)
  - `test/features/categories/categories_repository_test.dart` (3 tests)
  - `test/features/categories/categories_controller_test.dart` (3 tests)
  - `test/features/categories/category_widgets_test.dart` (5 tests)
  - `test/features/categories/categories_screen_test.dart` (5 tests)
  - `test/features/categories/categories_navigation_test.dart` (2 tests)

### Device Integration Test
`integration_test/categories_migration_test.dart` was executed directly on `WearNow_Pixel_8_API_36` (`emulator-5554`) and passed completely.

---

## 12. Emulator Verification

- **Device:** Android Emulator `WearNow_Pixel_8_API_36` (`emulator-5554`).
- **Screen Specs:** 1080 × 2400 px, 420 dpi, Android 16 (API 36).
- **Verification Performed:**
  - Smooth cold launch into app.
  - Entry to Home and bottom navigation switching to Categories tab.
  - Verified active tab indicator on tab 1 (Categories).
  - Verified 2-column grid rendering of all 6 category cards with bundled imagery.
  - Verified smooth vertical scroll down to "Nearby Boutiques" list.
  - Tapped "Womenswear" category card → verified route push to `/search?q=Womenswear`.
  - Tapped Back arrow on Search → verified return to Categories screen.
  - Verified switching between Home and Categories preserves scroll positions.

---

## 13. Screenshots Captured & Verified

The following screenshots were captured on `emulator-5554` and saved to `docs/screenshots/categories/`:

1. `01_initial_categories_screen.png`: Top view showing sticky Categories header, CartButton, "Explore Categories" section, and 2-column grid of photographic category cards with active tab 1 in bottom navigation.
2. `02_scrolled_categories_content.png`: Scrolled view displaying bottom of category grid and "Nearby Boutiques" boutique rows with live status badges.
3. `03_category_to_search_navigation.png`: Search screen opened with category query pre-populated from card tap.
4. `04_home_categories_switching.png`: Switching between Home screen and Categories screen verifying bottom navigation state persistence.

---

## 14. Known Limitations & Frontend-Preview Constraints

1. **Frontend-Only Offline Data:** Real inventory counts, live boutique operating hours, and remote catalog updates are mocked using preview fixtures.
2. **Cart Screen Placeholder:** Cart button shows badge with item count, but full checkout flow remains in preview mode.
3. **Store Details Screen:** Tapping a nearby boutique displays debug preview snackbar until Store Details screen is implemented in a subsequent stage.

---

## 15. Future Backend Requirements

When the backend services (NestJS / GraphQL / REST) are ready for integration:
1. **`GET /api/v1/categories`**: Return category list with IDs, names, localized labels, image URLs, item counts, and hierarchical subcategories.
2. **`GET /api/v1/stores/nearby`**: Return nearby boutiques filtered by user coordinates, including operating status (`isOpenNow`), distance, and categories.
3. **`GET /api/v1/cart/count`**: Return real-time active customer cart item count for header badge.
