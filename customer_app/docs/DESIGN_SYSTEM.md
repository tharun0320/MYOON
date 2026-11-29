# WearNow V2 — Mobile Design System Specification

**Document:** `customer_app/docs/DESIGN_SYSTEM.md`  
**Version:** 2.0.0  
**Target Platform:** Flutter (Android initial, iOS ready)  
**Primary Brand Identity:** Location-Aware Fashion Marketplace, Chennai Pilot  

---

## 1. Brand & Design Principles

1. **Editorial Fashion Elegance:** High-contrast typography, generous negative space, and curated boutique presentation elevate fashion imagery above discount clutter.
2. **Location-Centric Clarity:** Distance, neighborhood context (e.g., T. Nagar, Nungambakkam), and store proximity indicators are first-class visual elements.
3. **Purposeful Purple Branding:** Deep Royal Violet (`#5B21B6`) anchors primary actions and branding; Coral Orange (`#FF6B4A`) signals immediacy ("Live", proximity, notifications, discounts).
4. **Fluid Native Feel:** Android gesture support, soft pill contours, spring physics, and rounded elevation cards ensure an intuitive tactile experience.

---

## 2. Color System Tokens

```dart
// Core Flutter Token Mapping: lib/core/theme/app_colors.dart
```

### 2.1 Brand Colors
| Token Name | Hex Code | Flutter Color | Role & Usage |
|------------|----------|---------------|--------------|
| `primary` | `#5B21B6` | `Color(0xFF5B21B6)` | Primary Brand Purple. Main buttons, active nav, focus rings |
| `primaryDark` | `#4C1D95` | `Color(0xFF4C1D95)` | Gradient stop, pressed states, high-contrast borders |
| `primaryLight` | `#F3E8FF` | `Color(0xFFF3E8FF)` | Subtle purple tint for chips, active highlights |
| `primarySubtle` | `#FAF5FF` | `Color(0xFFFAF5FF)` | Light background highlight |
| `secondary` | `#FF6B4A` | `Color(0xFFFF6B4A)` | Live Orange. Distance tags, sale badges, notifications |
| `secondaryDark` | `#E05333` | `Color(0xFFE05333)` | Secondary pressed / deep contrast |
| `secondaryLight` | `#FFF1ED` | `Color(0xFFFFF1ED)` | Location icon background, tag container |

### 2.2 Neutral Canvas & Surface Colors
| Token Name | Hex Code | Flutter Color | Role & Usage |
|------------|----------|---------------|--------------|
| `scaffoldBg` | `#FAFAFA` | `Color(0xFFFAFAFA)` | App-wide screen background |
| `cardBg` | `#FFFFFF` | `Color(0xFFFFFFFF)` | Product, store, and modal card surfaces |
| `surfaceMuted` | `#F8FAFC` | `Color(0xFFF8FAFC)` | Placeholder background, neutral chips |
| `surfaceSubtle` | `#F1F5F9` | `Color(0xFFF1F5F9)` | Divider lines, card outlines, search unfocused fill |

### 2.3 Typography Color Hierarchy
| Token Name | Hex Code | Flutter Color | Role & Usage |
|------------|----------|---------------|--------------|
| `textPrimary` | `#0F172A` | `Color(0xFF0F172A)` | Slate 900. Titles, prices, headings, bold labels |
| `textSecondary` | `#475569` | `Color(0xFF475569)` | Slate 600. Body text, descriptions, active filters |
| `textMuted` | `#94A3B8` | `Color(0xFF94A3B8)` | Slate 400. Inactive captions, strikethrough prices, placeholders |
| `textInverse` | `#FFFFFF` | `Color(0xFFFFFFFF)` | White. Text on primary buttons, badges |

### 2.4 Status & Feedback Colors
| Token Name | Hex Code | Flutter Color | Role & Usage |
|------------|----------|---------------|--------------|
| `success` | `#10B981` | `Color(0xFF10B981)` | "Open Now", "In Stock", order confirmed |
| `warning` | `#F59E0B` | `Color(0xFFF59E0B)` | Ratings stars, low stock warning |
| `error` | `#EF4444` | `Color(0xFFEF4444)` | Validation errors, "Closed" store status |
| `info` | `#3B82F6` | `Color(0xFF3B82F6)` | Rider transit updates, information tips |

---

## 3. Typography Scale (Plus Jakarta Sans)

```dart
// Core Flutter Token Mapping: lib/core/theme/app_typography.dart
```

WearNow uses Google Fonts' **Plus Jakarta Sans** with clean system fallbacks.

| Style Name | Font Size | Font Weight | Line Height | Tracking | Visual Target |
|------------|-----------|-------------|-------------|----------|---------------|
| `displayLarge` | 28px | 800 (Extrabold) | 34px | -0.02em | Onboarding & Hero Headlines |
| `displayMedium` | 24px | 700 (Bold) | 30px | -0.02em | Screen Major Titles |
| `headlineSmall` | 20px | 700 (Bold) | 26px | -0.015em | Store Details & Catalog Names |
| `titleLarge` | 18px | 700 (Bold) | 24px | -0.01em | Section Headers ("Nearby Stores") |
| `titleMedium` | 16px | 600 (SemiBold) | 22px | 0.0em | Subheadings, Modal titles |
| `titleSmall` | 14px | 600 (SemiBold) | 20px | 0.0em | Product Card Titles, Boutique names |
| `bodyLarge` | 15px | 400 (Regular) | 22px | 0.0em | Editorial descriptions, Product stories |
| `bodyMedium` | 13px | 500 (Medium) | 18px | 0.0em | Metadata, store addresses, filter labels |
| `bodySmall` | 12px | 400 (Regular) | 16px | 0.0em | Subtitles, helper text, ratings count |
| `labelLarge` | 14px | 700 (Bold) | 18px | 0.02em | Primary Button text |
| `labelSmall` | 10px | 700 (Bold) | 12px | 0.08em | UPPERCASE Badges, category sub-caps |
| `priceLarge` | 18px | 800 (Extrabold) | 22px | -0.01em | Cart & Product Detail Price |
| `priceCard` | 14px | 800 (Extrabold) | 16px | 0.0em | Product Grid Price (`₹1,499`) |

---

## 4. Spacing Tokens

```dart
// Core Flutter Token Mapping: lib/core/theme/app_spacing.dart
```

| Spacing Token | Value | Standard Usage |
|---------------|-------|----------------|
| `space2xs` | 2.0 | Tight micro-alignment (icon to rating text) |
| `spaceXs` | 4.0 | Inner pill padding, badge margins |
| `spaceSm` | 8.0 | Spacing between small items, category chip gap |
| `spaceMd` | 12.0 | Grid gap (2-column products), search bar inner padding |
| `spaceLg` | 16.0 | Standard screen edge horizontal padding |
| `spaceXl` | 20.0 | Section spacing, card internal padding |
| `space2xl` | 24.0 | Spacing above section titles ("Nearby Stores") |
| `space3xl` | 32.0 | Form group vertical spacing |
| `spaceBottomNavClearance` | 96.0 | Bottom list padding to prevent floating nav overlap |

---

## 5. Border Radius & Shadows

### 5.1 Border Radii
- `radiusXs`: `6.0` (Small badge counters, indicators)
- `radiusSm`: `8.0` (Color swatches, compact buttons)
- `radiusMd`: `12.0` (Form inputs, notification cards)
- `radiusLg`: `16.0` (Search bar, standard modals)
- `radiusStoreCard`: `18.0` (Boutique carousel card)
- `radiusProductCard`: `24.0` (Trending fashion grid card)
- `radiusNav`: `28.0` (Floating capsule bottom navigation bar)
- `radiusPill`: `999.0` (Pill buttons, category chips, discount badges)

### 5.2 Shadows & Elevation
- **Card Subtle:** `BoxShadow(color: Color(0x0D0F172A), blurRadius: 8, offset: Offset(0, 2))`
- **Nav Floating:** `BoxShadow(color: Color(0x1A0F172A), blurRadius: 24, offset: Offset(0, 8))`
- **Primary Button Glow:** `BoxShadow(color: Color(0x405B21B6), blurRadius: 16, offset: Offset(0, 6))`
- **Orange Live Glow:** `BoxShadow(color: Color(0x40FF6B4A), blurRadius: 12, offset: Offset(0, 4))`

---

## 6. Core Component Standards

### 6.1 Buttons
- **WearNowButton.primary:**
  - Background: `#5B21B6` (Gradient to `#4C1D95` supported)
  - Text: White, 14px Bold
  - Shape: StadiumBorder (Pill)
  - Height: 48px or 52px
- **WearNowButton.secondary:**
  - Background: White
  - Border: 1.5px solid `#E2E8F0`
  - Text: `#0F172A`, 14px SemiBold
- **WearNowButton.ghost / text:**
  - Background: Transparent
  - Text: `#5B21B6`, 13.5px SemiBold

### 6.2 Search Bar (`WearNowSearchBar`)
- Height: 46px
- Unfocused Background: `rgba(241, 245, 249, 0.90)`
- Border: `1px solid #E2E8F0`
- Focused: White background with `#5B21B6` border and soft glow
- Prefix: Search icon (`#94A3B8`)
- Suffix: Optional clear or filter icon

### 6.3 Store Card (`StoreCard`)
- Width: 280px in horizontal carousels; full width in list view
- Image Height: 148px with 18px top-corner radius
- Top-right floating chip: "Open" (green) or "Closed" (red) with blurred backdrop
- Bottom-left floating chip: Distance from user (e.g. `0.8 km • T. Nagar`)
- Body: Category label (uppercase), store name, star rating, address

### 6.4 Product Card (`ProductCard`)
- Grid Layout: 2 equal columns with 12px gap
- Card Radius: 24px with 1px border `#F1F5F9`
- Image Height: 180px–185px
- Badges:
  - Top-right: Heart wishlist toggle (32x32px circle)
  - Bottom-left: Discount tag (e.g., `-20%`)
- Body: Uppercase brand, truncated title (2 lines max), bold INR price (`₹1,499`), strikethrough original price, star rating, and "Available Nearby" green pulse indicator

### 6.5 Floating Capsule Bottom Navigation
- Fixed 12px above bottom safe area, inset 14px on left and right
- Height: 70px with 28px border radius and 24px blur shadow
- Elevated 40px circular active indicator with purple-to-orange gradient ring
- 5 Primary Tabs: **Home**, **Search**, **AI Stylist**, **Cart**, **Account**
- Badge support on Cart tab showing active items
