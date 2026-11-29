# WearNow V2 — Reference UI Audit (WN_UI)

**Document:** `customer_app/docs/WN_UI_REFERENCE_AUDIT.md`  
**Date:** October 2026  
**Auditor:** Principal Flutter Architect & Mobile UI/UX Engineer  
**Reference Workspace:** `C:\Users\Tharun\WN_UI` (READ-ONLY)  
**Target Workspace:** `C:\Users\Tharun\customer_app`  

---

## 1. Executive Summary

The `WN_UI` reference project is a React 19 + Tailwind CSS + Framer Motion mobile web prototype configured to demonstrate 18 screen layouts of a fashion marketplace.

This audit evaluates the architectural, visual, and user-experience components of `WN_UI` to determine what should be preserved, enhanced, or replaced in **WearNow V2** — a native Flutter customer application launching in **Chennai, India**.

### Key Findings
1. **Strong Visual Identity:** The color palette (WearNow Deep Violet `#5B21B6`, Coral Orange `#FF6B4A`, Slate typography) and floating rounded bottom navigation provide an appealing, modern identity for a fashion app.
2. **Geographical & Business Delta:** `WN_UI` was modeled with generic New York City mock data (SoHo, Tribeca, US Dollars `$`, US phone numbers). WearNow V2 is purpose-built for the Chennai pilot (T. Nagar, Nungambakkam, Anna Nagar, Express Avenue, Velachery) using Indian Rupee (`₹`), Indian addresses, multi-store shopping baskets, and local rider delivery / store pickup.
3. **Navigation Differences:** `WN_UI` utilized a bottom navigation layout with tabs: *Home*, *Categories*, *Stylist AI*, *Orders*, *Account*. WearNow V2 requirements define the 5 primary tabs as:
   - **Home**
   - **Search**
   - **AI Stylist**
   - **Cart**
   - **Account**
   Categories and Orders become dedicated full-screen navigable routes, optimizing shopping convenience by promoting Search and Cart to primary navigation bars.
4. **Architectural Gap:** `WN_UI` relied on React client-side monolithic context (`AppContext.jsx`) with inline arrays and `setTimeout` delays. WearNow V2 introduces a clean feature-first Flutter architecture with typed domain models, abstract repository interfaces, Riverpod state management, and declarative GoRouter navigation.

---

## 2. Comprehensive Inventory of Screens in WN_UI

| # | Screen Name | File Path in WN_UI | Status in Reference | Observations & Recommendations for V2 |
|---|-------------|---------------------|---------------------|---------------------------------------|
| 1 | **Splash** | `src/screens/SplashScreen.jsx` | Complete | Minimal animated logo screen. In Flutter V2, maintain smooth branded splash with instant transition to Dev Preview Mode. |
| 2 | **Login** | `src/screens/LoginScreen.jsx` | Complete | Dual phone/email tabs with input validation. Recommend Indian mobile format (+91 10-digit number) and clean visual states. |
| 3 | **OTP Verification** | `src/screens/OTPScreen.jsx` | Complete | 6-digit pin input with 30s countdown timer. In V2, keep UI layout ready while supporting frontend-only bypass for dev preview. |
| 4 | **Location Setup** | `src/screens/LocationSetupScreen.jsx` | Complete | GPS permission card + Chennai neighborhood selector (T. Nagar, Anna Nagar, Nungambakkam, Alwarpet, Velachery). |
| 5 | **Home** | `src/screens/HomeScreen.jsx` | Complete & Highly Polished | Strongest reference screen. Features location bar, search entry, hero banner carousel, category pills, nearby boutique carousel, and 2-column trending product grid. |
| 6 | **Categories** | `src/screens/CategoriesScreen.jsx` | Complete | Hierarchical taxonomy view (Womenswear, Menswear, Streetwear, Footwear, Accessories, Ethnic, Luxury). Recommended as dedicated push route. |
| 7 | **WearNow AI (Stylist)** | `src/screens/WearNowAIScreen.jsx` | Complete UI | Conversational AI style advisor with prompt chips, visual outfit recommendations, and product cards. Preserved as Tab 3. |
| 8 | **Nearby Stores** | `src/screens/NearbyStoresScreen.jsx` | Complete | List and interactive map toggle view. Shows boutique distance, rating, delivery time, and live opening status. |
| 9 | **Store Catalog** | `src/screens/StoreCatalogScreen.jsx` | Complete | Store header, rating badge, address, category tabs, and store-specific inventory grid. |
| 10 | **Product Details** | `src/screens/ProductDetailsScreen.jsx` | Complete & Detailed | Full-bleed gallery, store badge, color swatches, size selectors, fabric details, customer reviews, and floating "Add to Bag" bar. |
| 11 | **Search** | `src/screens/SearchScreen.jsx` | Complete | Search bar with recent queries, trending searches, filter bottom sheet (price, distance, rating, categories). Promoted to Tab 2 in V2. |
| 12 | **Cart** | `src/screens/CartScreen.jsx` | Complete | Groups items by boutique. Single-store checkout requirement must be clearly visually emphasized. Promoted to Tab 4 in V2. |
| 13 | **Checkout** | `src/screens/CheckoutScreen.jsx` | Complete | Delivery vs Pickup toggle, address card, delivery speed options, bill breakdown. |
| 14 | **Payment** | `src/screens/PaymentScreen.jsx` | Complete | Payment options (UPI, GPay, PhonePe, Cards, NetBanking, Cash on Delivery for eligible orders). |
| 15 | **Order Success** | `src/screens/OrderSuccessScreen.jsx` | Complete | Celebratory confirmation screen with order summary and "Track Delivery" action. |
| 16 | **Order Tracking** | `src/screens/OrderTrackingScreen.jsx` | Complete | Step-by-step order lifecycle tracker (Confirmed → Store Packing → Rider Dispatched → Delivered) with live map representation. |
| 17 | **Orders History** | `src/screens/OrdersScreen.jsx` | Complete | List of past and active orders with re-order and tracking buttons. |
| 18 | **Account** | `src/screens/AccountScreen.jsx` | Complete | User profile, saved addresses, wishlist, order history, payment methods, settings, and support links. |
| 19 | **Design Inspector** | `src/screens/DesignSystemInspector.jsx` | Complete | Utility screen showcasing tokens, typography, and buttons. |

---

## 3. Design System Token Analysis

### 3.1 Color Palette
- **Primary Violet:** `#5B21B6` (700 Purple) — Used for core branding, active navigation indicators, primary buttons, and focused borders.
- **Deep Violet Accent:** `#4C1D95` — Gradient stop and pressed state.
- **Secondary Orange / "Live" Accent:** `#FF6B4A` — Used for notification badges, urgent tags, discount callouts, and location markers.
- **Background Root:** `#FAFAFA` (Off-white neutral) — Clean, modern canvas that makes fashion photography pop.
- **Surface / Card Background:** `#FFFFFF` — Solid pure white for product and store cards.
- **Text Color Hierarchy:**
  - Primary Text: `#0F172A` (Slate 900)
  - Secondary Text: `#475569` (Slate 600)
  - Muted Meta Text: `#94A3B8` (Slate 400)
  - Inverted Text: `#FFFFFF`
- **Border Gradients and Outlines:** `#E2E8F0` and `#F1F5F9`.
- **Status Colors:**
  - Success: `#10B981` (Open store badge, in-stock indicator)
  - Warning: `#F59E0B` (Star ratings, low-stock warnings)
  - Error: `#EF4444` (Validation alerts, closed store indicator)

### 3.2 Typography System
- **Font Family:** `Plus Jakarta Sans` across all headings, labels, prices, and body copy.
- **Type Scale:**
  - Display / Hero: 24px–28px, Bold / Extrabold (800)
  - Section Titles: 16px–18px, SemiBold / Bold (600–700)
  - Card Titles: 14px–17px, SemiBold (600)
  - Editorial Badges / Micro-labels: 10px–11px, Bold (700) uppercase with `0.08em` tracking
  - Standard Body: 13px–15px, Regular / Medium (400–500)
  - Price Tag: 14px–18px, Extrabold (800)

### 3.3 Radii & Elevation
- **Buttons / Chips:** `9999px` (Fully rounded pills).
- **Store Cards:** `18px`.
- **Product Cards:** `24px`.
- **Floating Bottom Nav:** `28px`.
- **Modals / Sheets:** `24px–28px` top radius.
- **Elevation / Shadows:** Soft slate shadows (`rgba(15, 23, 42, 0.05)` to `0.10`) with zero harsh black drop shadows.

---

## 4. Reusable Visual Patterns & Components

1. **Floating Capsule Bottom Navigation:**
   - 70px height, 28px border radius, resting 12px above safe area with subtle shadow.
   - Circular elevated active indicator (40px) with animated gradient accent and active icon.
2. **Location Header:**
   - Soft coral circle enclosing a location pin, "SHOPPING LOCATION" editorial label, neighborhood name, and chevron.
   - Right-side actions: cart badge and notifications button.
3. **Hero Banner Carousel:**
   - High-contrast editorial fashion card with 92% viewport width, headline, badge, and CTA pill button.
4. **Nearby Store Carousel Card:**
   - 280px width, landscape photography, store hours badge (top-right), distance badge (bottom-left), rating and category tags.
5. **Trending Product Grid Card:**
   - 2-column layout, 185px image aspect, discount tag, floating wishlist heart, brand, title, bold price, and live nearby availability indicator.

---

## 5. Inconsistencies & Flaws in WN_UI to Correct in V2

1. **Currency Inconsistency:** WN_UI used USD (`$`) throughout. V2 must use INR (`₹`) formatted according to Indian numbering standards (e.g., `₹1,499`, `₹2,999`).
2. **Missing Local Chennai Geography:** Mock stores were situated in Manhattan and Brooklyn. V2 mock data should highlight prominent Chennai fashion hubs:
   - *T. Nagar* (Boutiques, silk sarees, contemporary fusion)
   - *Nungambakkam* (Designer studios, high-end western fashion)
   - *Anna Nagar* (Streetwear, premium apparel, sneaker stores)
   - *Velachery / Phoenix Marketcity* (Modern lifestyle & footwear)
3. **Multi-Store Cart Rules:** In WN_UI, all items appeared in one cart view without enforcing single-store checkout. In V2, items must be grouped per boutique with an explicit single-store checkout workflow.
4. **Lack of Native Android Navigation & Gestures:** WN_UI web navigation did not integrate with Android system back button or predictive back gestures. V2's GoRouter ShellRoute handles back-navigation cleanly.
5. **Heavy External Image Dependencies:** WN_UI loaded Unsplash URLs without local fallbacks, leading to broken images if offline. V2 will include clean color-tinted asset fallbacks and shimmer placeholders.

---

## 6. Recommendations for WearNow V2 Flutter Architecture

1. **Adopt Clean Feature-First Directory Structure:**
   Organize into `app/`, `core/`, `features/`, `shared/`, `assets/`, `docs/`, and `test/`.
2. **Material 3 Foundation:**
   Build on Flutter's Material 3 theme engine, customized with WearNow's exact tokens for buttons, cards, text styles, and inputs.
3. **Riverpod State Management:**
   Use clean `Notifier` and `StateNotifier` providers for cart state, location state, boutique selection, and filters.
4. **Abstract Repository Pattern:**
   Define abstract classes (`StoreRepository`, `ProductRepository`, `OrderRepository`) implemented by mock demo classes today and ready for future REST/GraphQL backend replacement.
5. **Development Preview Mode:**
   Launch straight into a fully interactive preview shell with no authentication barrier, enabling frictionless UI and widget testing on Android emulators.
