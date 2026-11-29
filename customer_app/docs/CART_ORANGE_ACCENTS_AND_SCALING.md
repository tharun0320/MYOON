# WearNow Customer App — Orange Boutique Accents and Scalable Cart Layout

## Executive Summary

This update enhances the WearNow Customer App Cart screen with subtle orange accents (`#FF6B4A`) and scalable layout mechanisms that efficiently support many boutique carts (1, 2, 3, up to 10+) and many products (1, 10, 30, 50+) per boutique, while preserving the approved WN_UI visual target and frontend preview boundaries.

---

## 1. Orange Accent Implementation (Part 1)

All colors reuse centralized tokens in `AppColors`:
- `AppColors.secondary` (`Color(0xFFFF6B4A)`): WearNow brand orange
- `AppColors.secondaryLight` (`Color(0xFFFFF1EE)`): Light coral surface
- `AppColors.primary` (`Color(0xFF5B21B6)`): WN_UI deep purple
- `AppColors.primaryLight` (`Color(0xFFF3E8FF)`): Soft lavender selected surface

### Subtle Orange Application Points:
1. **"Your Boutiques" Header Icon:** The store icon in the switcher card header is colored with `AppColors.secondary` (`#FF6B4A`).
2. **Selected Boutique Icon:** The circular icon background of the selected boutique row uses `AppColors.secondaryLight` (`#FFF1EE`) with the store icon in `AppColors.secondary` (`#FF6B4A`).
3. **Active Boutique Header Icon:** In `CartStoreHeader`, the active boutique's icon circle uses `AppColors.secondaryLight` with the store icon in `AppColors.secondary`.
4. **Preserved Purple & Lavender Identities:** The selected boutique card retains its purple border (`AppColors.primary`), lavender background (`AppColors.primaryLight`), and purple checkmark (`LucideIcons.circleCheck`). Unselected boutique rows maintain neutral card surfaces with muted icons.

---

## 2. Scalable Boutique Selector (Part 2)

Customers can shop from multiple boutiques with separate carts. The selector scales smoothly based on boutique count:

| Boutique Count | Display Strategy | Behavior |
|---|---|---|
| **1 Boutique** | Hidden (`SizedBox.shrink()`) | Zero clutter when shopping from a single store. |
| **2 to 3 Boutiques** | Direct Selectable Rows | Direct tap on boutique cards within the main page. |
| **>3 Boutiques (e.g. 5, 10+)** | Compact Selector + Modal Bottom Sheet | Compact card displays active boutique, summary counts, and an outlined "View all X boutiques" action opening a scrollable `_BoutiqueSelectionSheet`. |

### Modal Bottom Sheet (`_BoutiqueSelectionSheet`):
- Rounded top corners (`Radius.circular(20)`) and centered drag handle.
- Header with orange boutique icon, "Select Boutique", subtitle (`X boutiques · Y items`), and close button.
- Scrollable `ListView.separated` listing all boutiques with checkmarks and coral store icons.
- Selecting a boutique updates `activeStoreId`, closes the sheet, and updates Order Summary immediately.

---

## 3. Scalable Product List & Lazy Rendering (Part 3)

- **Lazy SliverList:** Replaced eager lists with `SliverList.builder`.
- **Item Identity Stability:** Implemented `findChildIndexCallback` keyed to `CartSelection` to guarantee element stability during quantity updates and line removals in large carts (10–50+ items).
- **Smooth Scrolling:** Verified 50 items scrolling without exceptions or unbounded constraint errors.
- **Order Summary Inset:** Scroll padding ensures `CartOrderSummary` can be scrolled entirely into view above the fixed sticky checkout CTA button.

---

## 4. Verification & Quality Gates

- **Static Analysis:** `flutter analyze` reports **0 warnings, 0 errors**.
- **Unit & Widget Tests:** Expanded test suite with **376 passing tests** across unit, widget, and screen suites.
  - Verified 1, 2, 3, and 10 boutique configurations.
  - Verified bottom sheet opening, store switching, and sheet dismissal.
  - Verified 10 and 50 product lists, lazy loading, and order summary stability.
- **Android Integration Verification:** Executed on `WearNow_Pixel_8_API_36` (`emulator-5554`) with 5 captured screenshots in `docs/screenshots/cart_scaling/`.
