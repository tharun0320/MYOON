# WearNow — Legacy Screen Inventory & UI/UX Architectural Audit

**Document:** `customer_app/docs/legacy_screen_inventory.md`  
**Generated:** October 2026  
**Author:** Senior Flutter Architect, Mobile UI/UX Auditor & Software Documentation Engineer  
**Inspection Target (Read-Only):** `C:\Users\Tharun\WearNow-Development`  
**Authoritative UI Reference (Read-Only):** `C:\Users\Tharun\WN_UI`  
**New Target Application:** `C:\Users\Tharun\customer_app`  
**Audit Scope:** Complete discovery, screen catalog, routing analysis, authentication audit, design system token audit, asset review, and reuse assessment across all legacy Flutter codebases.

---

## 1. Executive Summary

This audit presents a comprehensive architectural and UI/UX inventory of all mobile screens, navigation graphs, design tokens, and digital assets implemented in the legacy `WearNow-Development` project.

### 1.1 Discovered Codebases & Architecture

The legacy workspace `WearNow-Development` contains **two distinct Flutter codebases**:

1. **`frontend/` (V1 Baseline — Git-tracked):** The primary Flutter customer application configured with Riverpod, GoRouter, Firebase Authentication, Dio, and PostgreSQL/Prisma backend connectivity. It contains **137 Dart files**, with full implementations for Authentication, Home, Search, Product Details, Cart, and Location Onboarding, but relies on shell placeholders for Categories, AI Stylist, and Orders.
2. **`frontend-v2/` (V2 Evolution — Workspace Extension):** A prototype evolution containing **149 Dart files** (12 additional files, 16 modified files). It introduces an extensive in-memory customer simulation layer (`lib/core/preview/v2/`) with functional UI implementations for Categories, Nearby Stores, Store Details, Multi-Store Cart & Checkout, Payment simulation, Order Tracking, AI Stylist chat with visual product recommendations, and comprehensive Account sub-screens (Profile, Addresses, Notifications, Settings, Help & Support).

### 1.2 Implementation Status Summary

Across both codebases, **31 distinct screen entities** were identified (including production screens, modal screens, preview implementations, and inline router placeholders).

| Status | Count | Screen Names & Entities |
|---|:---:|---|
| **Implemented** | **17** | `SplashScreen` (v1/v2), `LoginScreen` (Welcome Hub), `PhoneLoginScreen`, `OtpModal` (Dialog), `EmailLoginScreen` (Login/Sign-up), `ResetPasswordScreen`, `SetNewPasswordScreen`, `LocationSetupScreen`, `ManualLocationScreen`, `HomeScreen`, `MainScreen` (Bottom Nav Shell), `SearchScreen`, `ProductDetailsScreen`, `DemoNearbyScreen`, `DemoStoreScreen`, `DemoWishlistScreen`, `DemoStylistScreen` |
| **Partially Implemented** | **2** | `AccountScreen` (v1: only photo, email, sign-out, delete; v2: full demo hub), `CartScreen` (v1: store-grouped cart items, quantity stepper, clear cart, but checkout button explicitly disabled) |
| **Placeholder** | **5** | `/categories` (v1 inline scaffold), `/stylist` (v1 inline scaffold), `/orders` (v1 inline scaffold), `DemoOtpScreen` (v2 visual-only preview form), `OfflinePreviewUnavailableScreen` (v1 generic placeholder viewer) |
| **Preview Implementations (V2 Simulated)** | **7** | `DemoCategoriesScreen`, `StoreCartsScreen`, `DemoCheckoutScreen`, `DemoPaymentScreen`, `DemoOrderSuccessScreen`, `DemoOrdersScreen`, `DemoOrderDetailsScreen` |
| **Broken or Unreachable** | **0 active crashers** | **5 routes unreachable from V1 UI** (Nearby Stores "See all", Store Card tap, Product "See all", Multi-store Checkout, Account sub-screens trigger SnackBars or lack route registrations in V1 `app_router.dart`) |
| **Total Screens Cataloged** | **31** | *(18 in production V1, 13 additional in V2 evolution)* |

### 1.3 Key Architectural Findings

1. **Authentication Architecture:** Authentication in V1 uses a 3-step hub-and-spoke model (`LoginScreen` -> `PhoneLoginScreen` -> `OtpModal` dialog), whereas the visual reference (`WN_UI`) and new `customer_app` use a unified dual-tab (`Mobile` / `Email`) layout on a single screen. V1's `OtpModal` features an industry-standard 6-cell PIN input, countdown timer, resend throttle, and an essential edge-case fix (Step 5.1 once-only/current-route dismissal).
2. **Universal Product Card Contract:** The legacy project strictly standardized on `frontend/lib/core/widgets/product_card.dart` (`ProductCardData`), enforcing a 24px border radius, formatted INR currency, stock badges, distance badges, and synchronized wishlist state across Home and Search.
3. **Cart & Checkout Bottleneck:** While `CartScreen` in V1 flawlessly renders multi-store line items, quantity modification, and price synchronization recovery, checkout was intentionally disabled (`'Checkout unavailable'`) due to the complex business rule: **one order belongs to exactly one boutique**. V2 solved this by introducing store-separated checkouts (`/checkout/:storeId`).
4. **Bottom Navigation Evolution:** V1 configured bottom tabs as `[Home, Categories, Stylist AI, Orders, Account]`. V2 upgraded this to `[Home, Search, AI Stylist, Cart, Account]`, which matches modern high-frequency e-commerce navigation.

---

## 2. Project Structure Discovery

### 2.1 Workspace Layout

```
C:\Users\Tharun\WearNow-Development\
├── backend/                             # Express + Prisma 5.22.0 + PostgreSQL API
├── docs/                                # 50+ architectural RFCs, UI audits, and test plans
├── frontend/                            # Primary Flutter Application (Git-tracked)
│   ├── pubspec.yaml                     # SDK ^3.12.2, Riverpod, GoRouter, Dio, Freezed
│   ├── lib/
│   │   ├── main.dart                    # App entry point (ProviderScope -> MyApp)
│   │   ├── main_preview.dart            # Isolated preview entry point
│   │   ├── core/                        # Routing, theme, preview, commerce, shared widgets
│   │   │   ├── commerce/                # Commerce contracts & money models
│   │   │   ├── network/                 # Dio client & auth session interceptors
│   │   │   ├── preview/                 # Offline preview gallery & test drivers
│   │   │   ├── routing/                 # app_router.dart (GoRouter configuration)
│   │   │   ├── theme/                   # AppColors & AppTheme
│   │   │   └── widgets/                 # Universal ProductCard, StoreCard, AppSearchBar
│   │   └── features/                    # Feature-first modular domain slices
│   │       ├── account/                 # Profile & account management
│   │       ├── auth/                    # Firebase Auth, Phone OTP, Email, Password reset
│   │       ├── cart/                    # Multi-store cart repository & controller
│   │       ├── home/                    # Dynamic marketplace feed, carousels, categories
│   │       ├── location/                # GPS geocoding & manual location picker
│   │       ├── products/                # Product details (PDP), gallery, variant selector
│   │       ├── search/                  # Faceted search, autocomplete, filters
│   │       └── wishlist/                # Local/remote wishlist synchronization
│   └── assets/                          # Plus Jakarta Sans fonts, SVG icons, hero images
├── frontend-v2/                         # V2 Evolution Application (Untracked workspace)
│   ├── lib/
│   │   ├── core/preview/v2/             # Complete simulated UI suite (12 files)
│   │   └── features/customer/           # Customer domain models & repository interfaces
└── ui-reference/WN_UI                   # Local copy of authoritative React web prototype
```

### 2.2 Entry Points & Routing Systems

- **Primary Entry Point:** `frontend/lib/main.dart`
  - Initializes Flutter bindings and sets up `ProviderScope`.
  - Mounts `MaterialApp.router` using `routerProvider` from `lib/core/routing/app_router.dart`.
  - Manages deep links and auth state changes through Riverpod `ref.listen(authControllerProvider, ...)`.
- **Preview Entry Point (V1):** `frontend/lib/main_preview.dart`
  - Runs `InteractivePreviewApp` with isolated mock providers and screen picker.
- **Preview Entry Point (V2):** `frontend-v2/lib/core/preview/v2/v2_preview_app.dart`
  - Mounts `V2PreviewApp` with complete in-memory mock repositories (`LocalCustomerCatalogRepository`, `LocalCustomerOrdersRepository`, `LocalCustomerStylistRepository`), enabling full offline exploration of 30 screens.

---

## 3. Complete Screen Inventory

The following table catalogs every screen found in the legacy Flutter source code.

| # | Screen Name | Dart Source File Path | Widget / Class Name | Route Path | Implementation Status | Navigation Source / Entry Point | Key Buttons & Interactions | Dependencies |
|---|-------------|----------------------|--------------------|------------|:---------------------:|---------------------------------|---------------------------|--------------|
| 1 | **Splash Screen** | `frontend/lib/features/auth/presentation/screens/splash_screen.dart` | `SplashScreen` | `/splash` | **Implemented** | App launch / initial redirect | "Retry", "Sign out" (shown on network failure) | Riverpod, `authControllerProvider` |
| 2 | **Login Welcome Hub** | `frontend/lib/features/auth/presentation/screens/login_screen.dart` | `LoginScreen` | `/login` | **Implemented** | Splash timeout, auth guards, Account tap | "Continue with Mobile", "Continue with Email", "Continue with Google", Legal links | `PrimaryAuthButton`, `SocialAuthButton`, GoRouter |
| 3 | **Phone Login Screen** | `frontend/lib/features/auth/presentation/screens/phone_login_screen.dart` | `PhoneLoginScreen` | `/login/phone` | **Implemented** | `LoginScreen` -> Mobile button | Back arrow, phone input, "Send OTP" button | `PhoneField`, `authControllerProvider`, HapticFeedback |
| 4 | **OTP Verification Modal** | `frontend/lib/features/auth/presentation/widgets/otp_modal.dart` | `OtpModal` | Modal Dialog | **Implemented** | `PhoneLoginScreen` on `AuthStateOtpVerification` | 6-cell PIN input, "Resend code" (30s timer), "Verify OTP", Auto-dismiss | `authControllerProvider`, `PrimaryAuthButton` |
| 5 | **Email Login & Register** | `frontend/lib/features/auth/presentation/screens/email_login_screen.dart` | `EmailLoginScreen` | `/login/email` | **Implemented** | `LoginScreen` -> Email button | Mode toggle ("Create one" / "Log in"), password visibility toggle, "Forgot password?", "Continue" / "Create Account" | `AuthTextField`, `PasswordField`, Riverpod |
| 6 | **Reset Password** | `frontend/lib/features/auth/presentation/screens/reset_password_screen.dart` | `ResetPasswordScreen` | `/login/reset-password` | **Implemented** | `EmailLoginScreen` -> "Forgot password?" | Back arrow, email input, "Send reset link", "Open email", "Resend email", "Back to login" | `authControllerProvider`, `PrimaryAuthButton` |
| 7 | **Set New Password** | `frontend/lib/features/auth/presentation/screens/set_new_password_screen.dart` | `SetNewPasswordScreen` | `/set-new-password` | **Implemented** | Deep link with `oobCode` query param | New password, confirm password, "Update password", "Continue to login" | `PasswordField`, `PrimaryAuthButton`, GoRouter |
| 8 | **Location Setup** | `frontend/lib/features/location/presentation/screens/location_setup_screen.dart` | `LocationSetupScreen` | `/location-setup` | **Implemented** | Post-auth for new user, Home location tap | "Use Current Location", "Enter location manually", "Continue" (after resolved), "Change location" | `locationControllerProvider`, GPS geocoding |
| 9 | **Manual Location** | `frontend/lib/features/location/presentation/screens/manual_location_screen.dart` | `ManualLocationScreen` | `/location-setup/manual` | **Implemented** | `LocationSetupScreen` -> "Enter manually" | Search field with 400ms debounce, suggestion list tiles, selection callback | `locationSearchControllerProvider` |
| 10 | **Main Shell Navigation** | `frontend/lib/features/home/presentation/screens/main_screen.dart` | `MainScreen` | Shell Route | **Implemented** | App root after splash/login | Floating bottom bar with 5 tabs, badge counters, scale haptic animations, scroll-to-top on re-tap | `StatefulNavigationShell`, Lucide Icons |
| 11 | **Home Screen** | `frontend/lib/features/home/presentation/screens/home_screen.dart` | `HomeScreen` | `/home` (Tab 0) | **Implemented** | MainScreen Tab 0 | Header location tap, search bar tap, hero banner, category chips, nearby stores horizontal carousel, product grid, pull-to-refresh | `homeControllerProvider`, `ProductCard`, `StoreCard` |
| 12 | **Categories Screen (V1)** | `frontend/lib/core/routing/app_router.dart` | Inline `Scaffold` | `/categories` (Tab 1) | **Placeholder** | MainScreen Tab 1 | None (Displays static centered text "Categories") | GoRouter |
| 13 | **Categories Screen (V2)** | `frontend-v2/lib/core/preview/v2/browse_screens.dart` | `DemoCategoriesScreen` | `/categories` | **Implemented** *(Simulated)* | MainScreen Tab 1 or category tap | Category list tiles, sample product counts, navigation to filtered search | `customerCatalogRepositoryProvider` |
| 14 | **Stylist AI Screen (V1)** | `frontend/lib/core/routing/app_router.dart` | Inline `Scaffold` | `/stylist` (Tab 2) | **Placeholder** | MainScreen Tab 2 | None (Displays static centered text "Stylist AI") | GoRouter |
| 15 | **AI Stylist Screen (V2)** | `frontend-v2/lib/core/preview/v2/stylist_screen.dart` | `DemoStylistScreen` | `/stylist` | **Implemented** *(Simulated)* | MainScreen Tab 2 | Suggestion chips ("Dinner in Chennai", etc.), chat bubble history, embedded product recommendation grid, chat input, clear conversation | `customerStylistRepositoryProvider`, `ProductCard` |
| 16 | **Visual Search Screen** | `frontend-v2/lib/core/preview/v2/stylist_screen.dart` | `DemoVisualSearchScreen` | `/visual-search` | **Implemented** *(Simulated)* | AI Stylist camera icon / link | Photo gallery picker simulation, visual match results | `customerStylistRepositoryProvider` |
| 17 | **Nearby Stores (V2)** | `frontend-v2/lib/core/preview/v2/browse_screens.dart` | `DemoNearbyScreen` | `/nearby-stores` | **Implemented** *(Simulated)* | Home -> "See all" Nearby Stores | List / Map segmented toggle, store cards with distance/rating/status, "View store" | `customerStoresProvider`, `StoreCard` |
| 18 | **Store Catalog (V2)** | `frontend-v2/lib/core/preview/v2/browse_screens.dart` | `DemoStoreScreen` | `/store/:id` | **Implemented** *(Simulated)* | Home store card or Nearby store tap | Store banner, address, hours badge, category filter chips, store product grid | `customerProductsProvider`, `ProductCard` |
| 19 | **Search Screen** | `frontend/lib/features/search/presentation/screens/search_screen.dart` | `SearchScreen` | `/search` | **Implemented** | Home search bar, MainScreen Tab 1 (v2) | Search input with live debouncing, recent searches chips, clear search history, autocomplete suggestions, facet filter sheet, pagination scroll | `searchControllerProvider`, `ProductCard`, `SearchFilterSheet` |
| 20 | **Product Details (PDP)** | `frontend/lib/features/products/presentation/screens/product_details_screen.dart` | `ProductDetailsScreen` | `/product/:id` | **Implemented** | Home / Search / Wishlist product tap | Image carousel, color swatches, size selector, quantity stepper, store info card, review breakdown, wishlist toggle, "Add to Cart" with animated state | `productDetailsProvider`, `cartControllerProvider`, `wishlistProvider` |
| 21 | **Wishlist Screen (V2)** | `frontend-v2/lib/core/preview/v2/browse_screens.dart` | `DemoWishlistScreen` | `/wishlist` | **Implemented** *(Simulated)* | Account -> Wishlist tile | Saved products grid, remove button, empty state view | `wishlistProvider`, `ProductCard` |
| 22 | **Cart Screen (V1)** | `frontend/lib/features/cart/presentation/screens/cart_screen.dart` | `CartScreen` | `/cart` | **Partially Implemented** | Header cart icon | Quantity steppers, remove item, clear cart dialog, store grouping panels, pricing refresh, disabled checkout button | `cartControllerProvider`, `CartRecovery` |
| 23 | **Store Carts Screen (V2)** | `frontend-v2/lib/core/preview/v2/commerce_screens.dart` | `StoreCartsScreen` | `/cart` | **Implemented** *(Simulated)* | Bottom Nav Tab 3 (v2) | Store-separated carts, subtotal calculation per boutique, active "Checkout [Store]" button | `cartControllerProvider`, `DemoCartLine` |
| 24 | **Checkout Screen (V2)** | `frontend-v2/lib/core/preview/v2/commerce_screens.dart` | `DemoCheckoutScreen` | `/checkout/:storeId` | **Implemented** *(Simulated)* | Cart -> "Checkout [Store]" | Delivery vs Store Pickup toggle, address selector, payment preference, order bill breakdown, "Place order" button | `previewSessionProvider`, `checkoutEstimateProvider` |
| 25 | **Payment Screen (V2)** | `frontend-v2/lib/core/preview/v2/commerce_screens.dart` | `DemoPaymentScreen` | `/payment/:storeId` | **Implemented** *(Simulated)* | Checkout -> "Continue to Payment" | Payment methods (UPI, Card, NetBanking, COD), simulated payment execution spinner | `previewSessionProvider` |
| 26 | **Order Success Screen (V2)**| `frontend-v2/lib/core/preview/v2/commerce_screens.dart` | `DemoOrderSuccessScreen` | `/order-success/:id` | **Implemented** *(Simulated)* | Payment completion | Animated success icon, Order ID, summary breakdown, "Track Order", "Back to Home" | `previewSessionProvider` |
| 27 | **Orders Screen (V1)** | `frontend/lib/core/routing/app_router.dart` | Inline `Scaffold` | `/orders` (Tab 3) | **Placeholder** | MainScreen Tab 3 | None (Displays static centered text "Orders") | GoRouter |
| 28 | **Orders Screen (V2)** | `frontend-v2/lib/core/preview/v2/commerce_screens.dart` | `DemoOrdersScreen` | `/orders` | **Implemented** *(Simulated)* | Account -> Orders tile | Order history list, status badges (Processing, Out for Delivery, Delivered), item previews | `customerOrdersRepositoryProvider` |
| 29 | **Order Details Screen (V2)**| `frontend-v2/lib/core/preview/v2/commerce_screens.dart` | `DemoOrderDetailsScreen` | `/orders/:id` | **Implemented** *(Simulated)* | Orders list item tap | 4-step progress stepper (Placed -> Confirmed -> Shipped -> Delivered), delivery ETA, address, items, invoice summary | `customerOrdersRepositoryProvider` |
| 30 | **Account Screen (V1)** | `frontend/lib/features/account/presentation/screens/account_screen.dart` | `AccountScreen` | `/account` (Tab 4) | **Partially Implemented** | MainScreen Tab 4 | Avatar display, name/email, "Sign out", "Delete account" dialog | `authControllerProvider`, `authRemoteDataSourceProvider` |
| 31 | **Account Hub & Sub-screens (V2)**| `frontend-v2/lib/core/preview/v2/account_screens.dart` | `DemoAccountScreen`, `DemoProfileScreen`, `DemoAddressesScreen`, `DemoNotificationsScreen`, `DemoSettingsScreen`, `DemoSupportScreen` | `/account/*` | **Implemented** *(Simulated)* | MainScreen Tab 4 | Edit Profile, Saved Addresses with Add/Edit/Delete, Notifications inbox, Settings toggles, Support FAQs & contact form | `previewSessionProvider`, `locationControllerProvider` |

---

## 4. Special Authentication Audit

Because authentication UI is our immediate development milestone, the legacy implementations were subjected to a granular, component-by-component audit.

### 4.1 Comparison Matrix of Discovered Auth Interfaces

| Feature / Attribute | V1 Mobile Login (`phone_login_screen.dart`) | V1 OTP Verification (`otp_modal.dart`) | V1 Email Auth (`email_login_screen.dart`) | V1 Password Reset (`reset_password_screen.dart`) | V2 Demo Auth (`v2_preview_app.dart`) | Reference UI (`WN_UI/LoginScreen.jsx`) |
|---|---|---|---|---|---|---|
| **Design Paradigm** | Dedicated standalone screen | Modal bottom dialog | Standalone screen with toggle | Dual-state screen (Input / Sent) | Top/bottom banner wrapper | Tabbed card (Phone / Email tabs) |
| **Input Fields** | Phone field with fixed `+91` prefix | 6 individual styled text cells | Name (signup only), Email, Password | Email input | None (Phone / OTP bypass) | Dynamic tabbed input fields |
| **Validation Rules** | 10 digits starting with `[6-9]` (`^[6-9]\d{9}$`) | Exact 6 digits, digit-only filter | RFC-compliant email regex, non-empty password, non-empty name | RFC-compliant email regex | Regex digit validation | Length and email format validation |
| **Button Design** | Full-width rounded (16px), 52px height, purple (`#5B21B6`) | Full-width rounded (16px), primary purple, disabled state | Full-width rounded (16px), primary purple | Full-width rounded (16px), primary purple | Preview buttons with purple outline | Full-width gradient pill button |
| **Typography** | `PlusJakartaSans` Bold (28pt) title | `PlusJakartaSans` SemiBold (20pt) | `PlusJakartaSans` Bold (28pt) title | `PlusJakartaSans` Bold (28pt) title | System typography | Plus Jakarta Sans / Inter |
| **Animations** | `EntranceTransition` (fade + slide up 100-300ms) | Smooth modal transition, timer pulse | `AnimatedSize` (300ms) for field expansion, staggered entrance | Staggered entrance transitions | None | Framer Motion layout animations |
| **Error Handling** | Floating SnackBar (red `#EF4444`, 8px radius) | In-dialog red text below PIN cells | Floating SnackBar + inline field errors | Floating SnackBar + enumeration-safe success | Text helper feedback | Inline red alert text |
| **Backend Integration** | Firebase Phone Auth `verifyPhoneNumber` | Firebase `PhoneAuthProvider.credential` + `/users/me` | Firebase `signInWithEmail` / `createUserWithEmail` | Firebase `sendPasswordResetEmail` | Mock local session | Mock simulated timeout |

### 4.2 Detailed Screen-by-Screen Auth Breakdown

#### 4.2.1 Welcome / Choice Screen (`LoginScreen`)
- **Visual Design:** Full-screen layout featuring a top purple gradient tint (`AppColors.primary.withValues(alpha: 0.04)`), centered WearNow `AppMark` logo, and clear hierarchy.
- **Actions:** 
  1. Primary action: "Continue with Mobile" (Primary purple fill).
  2. "OR" divider line.
  3. Secondary action: "Continue with Email" (Outlined button with mail icon).
  4. Tertiary action: "Continue with Google" (Outlined button with authentic SVG Google 'G' logo).
  5. Footer: Terms of Service and Privacy Policy legal text.
- **Architectural Observation:** Clean separation of concerns. Redirect query parameters (`?redirect=...`) are preserved when routing to phone or email screens.

#### 4.2.2 Phone Number Screen (`PhoneLoginScreen`)
- **Input Field:** `PhoneField` provides a dedicated `+91` country code container separated by a vertical divider from the 10-digit number input.
- **Auto-Formatting:** Filters non-digit characters automatically; button remains disabled until valid 10 digits matching Indian mobile format are entered.
- **Haptics:** Light haptic impact on typing and submission errors.

#### 4.2.3 OTP Verification Dialog (`OtpModal`)
- **Component Architecture:** Implemented as a modal dialog (`showDialog`), constrained to 330px width with 24px corner radius.
- **PIN Input UI:** 6 discrete digit boxes with animated border highlighting, driven by a transparent underlying `TextField` with `digitsOnly` input formatter.
- **Countdown & Resend:** 30-second countdown timer. When expired, toggles to an interactive "Resend code" text link.
- **Critical Production Fix (Step 5.1):** Protects against double-dismissal and navigation stack corruption when Firebase verification and router redirect race each other:
  ```dart
  if (!_dismissalStarted) {
    _dismissalStarted = true;
    if (ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop();
    }
  }
  ```

#### 4.2.4 Email Login & Sign-Up Screen (`EmailLoginScreen`)
- **Mode Switching:** Switches between `EmailAuthState.login` and `EmailAuthState.signUp` with zero screen reload using `AnimatedSize` to smoothly reveal the "Full Name" input field.
- **Password Input:** `PasswordField` includes visibility toggle icon, obscure text management, and validation.
- **Forgot Password:** In login mode, displays an aligned "Forgot password?" link directing to `/login/reset-password`.

#### 4.2.5 Password Recovery & Reset (`ResetPasswordScreen` & `SetNewPasswordScreen`)
- **Anti-Enumeration Security:** In `ResetPasswordScreen`, even if Firebase throws `user-not-found`, the UI advances to the "Check your email" success state to prevent account harvesting.
- **Deep Link Handling:** `SetNewPasswordScreen` accepts `oobCode` query parameter from password reset email action URLs, validating password confirmation before committing reset.

### 4.3 Recommended Authentication Design for New Customer App

> [!IMPORTANT]
> **Architectural Recommendation: Adopt `WN_UI` / `customer_app` Tabbed Layout with V1's Robust Validation & OTP Logic.**
> 
> - **Login Screen:** The unified tabbed layout (`Mobile` / `Email` switcher) currently being built in `customer_app` is significantly faster for users than V1's multi-hop navigation (`Login` -> `PhoneLogin` -> `OtpModal`). It eliminates an entire navigation transition.
> - **OTP Screen:** Adopt a dedicated full-page OTP screen (as prototyped in `WN_UI/src/screens/OTPScreen.jsx`) rather than a floating dialog. Full-page OTP provides better keyboard reliability on Android and iOS devices.
> - **Logic Reuse:** Port the exact regex validators, 30s countdown state machine, masked phone display (`+91 98××× ×××××`), and Step 5.1 dismissal guards from V1's `phone_login_screen.dart` and `otp_modal.dart`.

---

## 5. Navigation Analysis & Mermaid Flowchart

### 5.1 Navigation Architecture Comparison

- **V1 Production Routing (`frontend/lib/core/routing/app_router.dart`):**
  - Declarative GoRouter configuration with `refreshListenable` watching `authControllerProvider`.
  - Nested `StatefulShellRoute` with 5 bottom branches (`/home`, `/categories`, `/stylist`, `/orders`, `/account`).
  - Strict auth guards redirecting unauthenticated requests for `/cart`, `/account`, `/orders`, or `/wishlist` to `/login?redirect=...`.
- **V2 Preview Routing (`frontend-v2/lib/core/preview/v2/v2_preview_app.dart`):**
  - Updated 5 bottom branches (`/home`, `/search`, `/stylist`, `/cart`, `/account`).
  - Added dedicated routes for `/categories`, `/nearby-stores`, `/store/:id`, `/checkout/:storeId`, `/payment/:storeId`, `/order-success/:id`, and `/account/*`.

### 5.2 Navigation Flow Diagram

```mermaid
flowchart TD
    Splash["/splash<br/>SplashScreen"] --> AuthCheck{"Authenticated?"}
    
    AuthCheck -- No --> Login["/login<br/>LoginScreen (Welcome)"]
    AuthCheck -- Yes (New User) --> LocSetup["/location-setup<br/>LocationSetupScreen"]
    AuthCheck -- Yes (Existing) --> Shell["/home<br/>MainScreen (Shell)"]
    
    subgraph Auth_Flow ["Authentication Subsystem"]
        Login --> PhoneLogin["/login/phone<br/>PhoneLoginScreen"]
        Login --> EmailLogin["/login/email<br/>EmailLoginScreen"]
        Login --> GoogleAuth["Firebase Google<br/>Sign-In"]
        
        PhoneLogin --> OTP["OtpModal (Dialog)<br/>6-Cell PIN Verification"]
        OTP --> AuthCheck
        
        EmailLogin --> ForgotPass["/login/reset-password<br/>ResetPasswordScreen"]
        ForgotPass --> SentState["Email Sent State"]
        
        DeepLink["/set-new-password?oobCode=..."] --> NewPass["SetNewPasswordScreen"]
        NewPass --> EmailLogin
    end
    
    subgraph Location_Flow ["Location Onboarding"]
        LocSetup --> ManualLoc["/location-setup/manual<br/>ManualLocationScreen"]
        ManualLoc --> Shell
        LocSetup --> Shell
    end
    
    subgraph Shell_Tabs ["MainScreen Shell (5 Tabs)"]
        Shell --> TabHome["Tab 0: /home<br/>HomeScreen"]
        Shell --> TabCat["Tab 1: /categories<br/>Categories (V1: Placeholder / V2: Demo)"]
        Shell --> TabStylist["Tab 2: /stylist<br/>Stylist AI (V1: Placeholder / V2: Demo)"]
        Shell --> TabOrders["Tab 3: /orders<br/>Orders (V1: Placeholder / V2: Demo)"]
        Shell --> TabAccount["Tab 4: /account<br/>AccountScreen"]
    end
    
    subgraph Marketplace_Flow ["Browsing & Commerce Journey"]
        TabHome --> Search["/search<br/>SearchScreen"]
        TabHome --> PDP["/product/:id<br/>ProductDetailsScreen"]
        Search --> PDP
        
        PDP --> Cart["/cart<br/>CartScreen"]
        
        TabHome -.->|"Broken in V1 / Working in V2"| Nearby["/nearby-stores<br/>NearbyStoresScreen"]
        TabHome -.->|"Broken in V1 / Working in V2"| Store["/store/:id<br/>StoreDetailsScreen"]
        Nearby --> Store
        Store --> PDP
        
        Cart -.->|"Disabled in V1 / Working in V2"| Checkout["/checkout/:storeId<br/>DemoCheckoutScreen"]
        Checkout --> Payment["/payment/:storeId<br/>DemoPaymentScreen"]
        Payment --> OrderSuccess["/order-success/:id<br/>DemoOrderSuccessScreen"]
        OrderSuccess --> OrderTracking["/orders/:id<br/>DemoOrderDetailsScreen"]
    end
    
    subgraph Account_Subscreens ["Account Sub-screens (V2 Preview)"]
        TabAccount --> Profile["/account/profile<br/>Edit Profile"]
        TabAccount --> Addresses["/account/addresses<br/>Saved Addresses"]
        TabAccount --> Notifications["/account/notifications<br/>Notifications"]
        TabAccount --> Settings["/account/settings<br/>Settings"]
        TabAccount --> Support["/account/support<br/>Help & Support"]
        TabAccount --> Wishlist["/wishlist<br/>WishlistScreen"]
    end
    
    classDef implemented fill:#E8F5E9,stroke:#2E7D32,stroke-width:2px;
    classDef partial fill:#FFF3E0,stroke:#EF6C00,stroke-width:2px;
    classDef placeholder fill:#FFEBEE,stroke:#C62828,stroke-width:2px;
    classDef v2preview fill:#EDE7F6,stroke:#512DA8,stroke-width:2px;
    
    class Splash,Login,PhoneLogin,OTP,EmailLogin,ForgotPass,NewPass,LocSetup,ManualLoc,TabHome,Search,PDP implemented;
    class Cart,TabAccount partial;
    class TabCat,TabStylist,TabOrders placeholder;
    class Nearby,Store,Checkout,Payment,OrderSuccess,OrderTracking,Profile,Addresses,Notifications,Settings,Support,Wishlist v2preview;
```

### 5.3 Unreachable Screens & Missing Routes in V1 Production

1. **Nearby Stores Screen (`/nearby-stores`):** Tapping "See all" on the Home Nearby Stores section displays a SnackBar (`"Nearby stores is not available yet"`). The route was never registered in V1 `app_router.dart`.
2. **Store Catalog Screen (`/store/:id`):** Tapping any `StoreCard` on Home triggers `"Store catalog is not available yet"`. The route `/store/:id` does not exist in V1.
3. **Product Search "See All":** Tapping "See all" on Nearby Products triggers `"Product search is not available yet"` instead of navigating to `/search`.
4. **Checkout Route (`/checkout`):** The "Checkout" button in `CartScreen` is permanently disabled with the label `"Checkout unavailable"`.
5. **Dedicated Wishlist Screen (`/wishlist`):** Although product cards have an interactive heart icon wired to `wishlistProvider`, there is no screen in V1 to view favorited items.
6. **Account Sub-screens:** In V1, `AccountScreen` has no links to edit profile, addresses, orders, or support.

---

## 6. UI/UX Design System Audit

### 6.1 Color Tokens (`frontend/lib/core/theme/app_colors.dart`)

| Token | Hex Value | Flutter Definition | Usage in Legacy Codebase |
|---|---|---|---|
| `primary` | `#5B21B6` | `Color(0xFF5B21B6)` | Brand Royal Violet. Primary auth buttons, active category pills, header accents. |
| `primaryDark` | `#4C1D95` | `Color(0xFF4C1D95)` | Gradient stop, pressed states, high-contrast borders. |
| `primaryLight` | `#F3E8FF` | `Color(0xFFF3E8FF)` | Subtle purple tint for icon circles, banner containers. |
| `secondary` | `#FF6B4A` | `Color(0xFFFF6B4A)` | Live Coral Orange. Location icon tags, badge countdowns, active links. |
| `secondaryDark` | `#E05333` | `Color(0xFFE05333)` | Pressed state for secondary elements. |
| `secondaryLight`| `#FFF1EE` | `Color(0xFFFFF1EE)` | Light container for tags and notification badges. |
| `background` | `#FAFAFA` | `Color(0xFFFAFAFA)` | App-wide scaffold background canvas. |
| `card` | `#FFFFFF` | `Color(0xFFFFFFFF)` | Pure white for cards, bottom sheets, and dialogs. |
| `textPrimary` | `#0F172A` | `Color(0xFF0F172A)` | Slate 900. Screen titles, item titles, prices, bold headings. |
| `textSecondary`| `#475569` | `Color(0xFF475569)` | Slate 600. Secondary body copy, subtitle descriptions. |
| `textMuted` | `#94A3B8` | `Color(0xFF94A3B8)` | Slate 400. Inactive labels, strikethrough MRP, placeholders. |
| `textBody` | `#64748B` | `Color(0xFF64748B)` | Slate 500. Bottom navigation inactive text. |
| `border` | `#E2E8F0` | `Color(0xFFE2E8F0)` | Slate 200. Universal divider lines, input field borders. |
| `success` | `#10B981` | `Color(0xFF10B981)` | Green. Store "Open now" badges, order confirmed status. |
| `warning` | `#F59E0B` | `Color(0xFFF59E0B)` | Amber. Rating star icons, low stock warnings. |
| `error` | `#EF4444` | `Color(0xFFEF4444)` | Red. Validation error text, snackbars, delete buttons. |

### 6.2 Typography & Bundled Fonts

- **Primary Font Family:** `PlusJakartaSans` (Google Fonts & local bundled TTF files).
- **Bundled Font Files:**
  - `PlusJakartaSans-Regular.ttf` (Weight 400)
  - `PlusJakartaSans-Medium.ttf` (Weight 500)
  - `PlusJakartaSans-SemiBold.ttf` (Weight 600)
  - `PlusJakartaSans-Bold.ttf` (Weight 700)
  - `PlusJakartaSans-ExtraBold.ttf` (Weight 800)
- **Hierarchy Scale:**
  - Screen Titles: 28pt, Bold (700), height 1.2, letterSpacing -0.5
  - Section Headings: 16–18pt, SemiBold (600), height 1.375
  - Body Text: 14–15pt, Regular (400) / Medium (500), height 1.5
  - Captions & Meta: 11–12pt, Regular (400) / SemiBold (600)
  - Button Text: 16pt, SemiBold (600)

### 6.3 Component Patterns & Radii

- **Universal Product Card (`product_card.dart`):** `BorderRadius.circular(24)` with `Color(0xFFF1F5F9)` border and subtle shadow (`Color(0xFF0F172A).withAlpha(10)`).
- **Store Card (`store_card.dart`):** `BorderRadius.circular(18)` with horizontal width 280px.
- **Buttons (`primary_auth_button.dart`):** `BorderRadius.circular(16)` with minimum height 52px.
- **Input Fields (`phone_field.dart`, `auth_text_field.dart`):** `BorderRadius.circular(12)` with `AppColors.border`.
- **Modals & Dialogs (`otp_modal.dart`):** `BorderRadius.circular(24)`.
- **Bottom Navigation Capsule (`main_screen.dart`):** Floating capsule container with `BorderRadius.circular(36)`.

---

## 7. Asset Inventory

All discovered digital assets are stored locally in the legacy workspace. No assets were copied or modified during this audit.

| Asset File Path | Format | Size / Dimensions | Description & Provenance | Licensing Information | Reusability in Customer App |
|---|:---:|:---:|---|---|:---:|
| `frontend/assets/fonts/PlusJakartaSans-*.ttf` | TTF | ~100 KB each (5 files) | Complete Plus Jakarta Sans font family | SIL Open Font License 1.1 (`OFL.txt` present) | **Direct Reuse** |
| `frontend/assets/icons/google_logo.svg` | SVG | 1.8 KB | Multi-color official Google 'G' brand vector | Google Brand Guidelines | **Direct Reuse** |
| `frontend/assets/icons/heart-filled.svg` | SVG | 850 B | Custom filled heart vector for wishlist state | MIT / Lucide License (`lucide-LICENSE.txt` present) | **Direct Reuse** |
| `frontend/assets/images/hero.png` | PNG | ~450 KB (High-res) | Curated editorial fashion banner for Home Hero | Proprietary WearNow Marketing Asset | **Direct Reuse** |
| `WN_UI/public/images/cat_*.jpg` | JPEG | ~80 KB each (6 files) | Category photography (Menswear, Womenswear, Footwear, Streetwear, Luxury, Accessories) | Unsplash / Pexels Curated License | **Visual Reference** |
| `WN_UI/public/images/ai_stylist_yellow_look.jpg` | JPEG | 120 KB | AI Stylist editorial look recommendation image | Unsplash Curated Fashion Asset | **Visual Reference** |
| `frontend/lib/features/home/presentation/widgets/home_category_icons.dart` | In-code SVG | 7 inline strings | Custom lightweight category vector icons | Internal WearNow Design Asset | **Code Port** |
| `frontend/lib/features/auth/presentation/widgets/app_mark.dart` | In-code SVG | 1 inline string | WearNow stylized 'W' lettermark with purple gradient | Internal WearNow Brand Identity | **Code Port** |

---

## 8. Existing Functionality Audit (What Actually Works)

| Feature / Domain | Working Code Capabilities | Tested / Evidenced In Source Code |
|---|---|---|
| **Authentication** | Full Firebase Phone OTP flow with SMS dispatch and verification; Email registration and login; Google Sign-In; Password recovery emails; Deep-linked password resets; Step 5.1 modal dismissal protection. | `frontend/lib/features/auth/presentation/providers/auth_provider.dart` |
| **Location** | Geolocation permission resolution via `geolocator`; Reverse geocoding to city and area; Manual location search with 400ms debounce. | `frontend/lib/features/location/presentation/controllers/location_controller.dart` |
| **Home Feed** | Pull-to-refresh; Header address and notifications trigger; Hero banner; Dynamic category filtering; Horizontal store carousel with open/closed status; 2-column product grid with INR currency. | `frontend/lib/features/home/presentation/screens/home_screen.dart` |
| **Search & Discovery** | Instant query debouncing; Local recent search history (add, remove, clear all); Dynamic autocomplete suggestions; Faceted filter sheet; Pagination on scroll threshold (300px from bottom). | `frontend/lib/features/search/presentation/screens/search_screen.dart` |
| **Product Details** | Variant attribute selection (Color & Size); Dynamic price calculation (MRP vs discounted); Real-time stock validation against inventory; Store details display; Wishlist sync; Animated "Add to Cart". | `frontend/lib/features/products/presentation/screens/product_details_screen.dart` |
| **Cart Management** | Multi-store grouping; Cart versioning and concurrency conflict resolution; Quantity steppers with inventory bounds; Cart clearing; Auto price-change recovery notifications. | `frontend/lib/features/cart/presentation/screens/cart_screen.dart` |
| **Wishlist** | Shared reactive wishlist IDs across Home, Search, and PDP; Guest-prompt redirect to login. | `frontend/lib/features/wishlist/presentation/providers/wishlist_provider.dart` |
| **Simulated V2 Commerce** | Multi-store separate checkout; Delivery vs Store Pickup toggle; Payment simulation (UPI/Cards); Simulated order creation; Order tracking stepper; AI Stylist deterministic style chat. | `frontend-v2/lib/core/preview/v2/` |

---

## 9. Problems, Technical Debt & Missing Screens

1. **Unreachable Flows from Home:**
   - "Nearby Stores" header has a "See all" button that displays a SnackBar instead of navigating to a dedicated screen.
   - "Store Catalog" screen is completely missing from V1 routes, making it impossible to browse a specific boutique from Home.
2. **Checkout Blocked in V1:**
   - In `frontend/lib/features/cart/presentation/screens/cart_screen.dart`, line 593: `label: 'Checkout unavailable'`. Users in V1 could build a cart but could never proceed to checkout.
3. **Shell Tab Placeholders:**
   - Tabs 1 (`Categories`), 2 (`Stylist AI`), and 3 (`Orders`) in V1 `app_router.dart` render empty scaffolds (`Center(child: Text(...))`).
4. **Account Screen Deficiencies:**
   - V1 `AccountScreen` only features sign-out and account deletion. It lacks addresses, order history, payment methods, notifications, and customer support.
5. **No Dedicated Wishlist Screen in V1:**
   - While users can heart items, there is no screen to view the collected wishlist.
6. **Authentication Multi-Hop Friction:**
   - V1 requires 3 screen navigations to log in with a phone number (`LoginScreen` -> `PhoneLoginScreen` -> `OtpModal`). This creates unnecessary cognitive overhead compared to a unified login screen.

---

## 10. Reuse Recommendations

| Discovered Screen / Component | Recommendation | Implementation Strategy (Visual vs Code Reuse) |
|---|:---:|---|
| **Universal Product Card** | **Reuse Design with Minimal Changes** | Port the visual layout, 24px radius, and price formatting directly from `frontend/lib/core/widgets/product_card.dart` into `customer_app/lib/shared/widgets/product_card.dart`. |
| **Search Screen & Filter Sheet** | **Reuse Design with Minimal Changes** | The 3-phase state machine (Empty -> Suggestions -> Results) in `search_screen.dart` and `search_filter_sheet.dart` is production-ready. Reuse the design and architecture. |
| **Product Details (PDP)** | **Reuse Design with Minimal Changes** | The PDP layout (`product_details_screen.dart`), variant selectors, and purchase bar represent the highest quality code in the legacy project. Reuse visual hierarchy. |
| **Cart Screen** | **Adapt Design for V2** | Adapt the multi-store grouping from V1 `cart_screen.dart`, but adopt V2's per-store checkout button pattern (`StoreCartsScreen`) to unblock commerce. |
| **Login Screen** | **Adapt Design for V2** | **Do not reuse V1's multi-screen hop.** Implement the unified tabbed phone/email card as specified in `WN_UI/LoginScreen.jsx` and currently being drafted in `customer_app/lib/features/auth/presentation/screens/login_screen.dart`. |
| **OTP Verification** | **Adapt Design for V2** | Port the 6-cell PIN input, 30s countdown, and Step 5.1 dismissal logic from `otp_modal.dart`, but render it as a full-page screen (`otp_screen.dart`) rather than a modal dialog. |
| **Location Setup** | **Reuse Design with Minimal Changes** | Port `location_setup_screen.dart` and `manual_location_screen.dart` directly; clean, intuitive, and properly debounced. |
| **Home Screen** | **Reuse Design with Minimal Changes** | Port the Home layout from V1, but wire the "See all" and store card taps to the new dedicated routes (`/nearby-stores` and `/store/:id`). |
| **Categories Screen** | **Adapt Design for V2** | Port `DemoCategoriesScreen` from `frontend-v2/lib/core/preview/v2/browse_screens.dart` to replace the V1 placeholder. |
| **Nearby Stores & Store Details** | **Adapt Design for V2** | Port `DemoNearbyScreen` and `DemoStoreScreen` from `frontend-v2` into first-class feature screens. |
| **Checkout & Payment Flow** | **Adapt Design for V2** | Port `DemoCheckoutScreen`, `DemoPaymentScreen`, and `DemoOrderSuccessScreen` from `frontend-v2/lib/core/preview/v2/commerce_screens.dart`. |
| **Order Tracking** | **Adapt Design for V2** | Port `DemoOrderDetailsScreen` with its 4-stage tracking timeline. |
| **AI Stylist Screen** | **Adapt Design for V2** | Port `DemoStylistScreen` from `frontend-v2/lib/core/preview/v2/stylist_screen.dart` (conversational bubbles + product recommendation grid). |
| **Account Screen Hub** | **Redesign / Adapt V2** | Discard V1's bare-bones `AccountScreen`. Adopt `DemoAccountScreen` and its sub-screens (`profile`, `addresses`, `notifications`, `settings`, `support`). |

---

## 11. Recommended Development Order for Customer App

To ensure the fastest time-to-value and unblock core customer shopping journeys, follow this screen-by-screen development sequence:

```mermaid
flowchart LR
    Phase1["Phase 1: Foundation & Auth<br/>(1. Splash, 2. Tabbed Login, 3. Full-Page OTP, 4. Location)"]
    Phase2["Phase 2: Core Browsing<br/>(5. Home Shell, 6. Search & Filters, 7. PDP, 8. Categories)"]
    Phase3["Phase 3: Boutique & Wishlist<br/>(9. Nearby Stores, 10. Store Catalog, 11. Wishlist)"]
    Phase4["Phase 4: Commerce & Checkout<br/>(12. Multi-Store Cart, 13. Checkout, 14. Payment, 15. Success)"]
    Phase5["Phase 5: Orders & Post-Purchase<br/>(16. Orders History, 17. Order Tracking Lifecycle)"]
    Phase6["Phase 6: AI Stylist & Account<br/>(18. Stylist Chat, 19. Account Hub & Sub-screens)"]
    
    Phase1 --> Phase2 --> Phase3 --> Phase4 --> Phase5 --> Phase6
```

### Milestone Breakdown
1. **Milestone 1 — Authentication & Onboarding (Immediate Next Step):**
   - Screen 01: `SplashScreen` (Branded logo + auth token bootstrap).
   - Screen 02: `LoginScreen` (Unified Phone & Email tabbed card, Google Sign-In).
   - Screen 03: `OTPScreen` (Full-page 6-digit PIN input, 30s resend timer, masked phone).
   - Screen 04: `LocationSetupScreen` & `ManualLocationScreen` (Chennai GPS & neighborhood selector).
2. **Milestone 2 — Discovery & Browsing:**
   - Screen 05: `MainScreen` (Bottom nav capsule with 5 branches: Home, Search, Stylist, Cart, Account).
   - Screen 06: `HomeScreen` (Hero banner, category chips, nearby stores carousel, trending product grid).
   - Screen 07: `SearchScreen` & `SearchFilterSheet` (Autocomplete, recent searches, faceted filters).
   - Screen 08: `ProductDetailsScreen` (Image gallery, color/size swatches, dynamic pricing, store card, add to cart).
   - Screen 09: `CategoriesScreen` (Taxonomy browser).
3. **Milestone 3 — Boutique Exploration & Wishlist:**
   - Screen 10: `NearbyStoresScreen` (List and interactive map toggle).
   - Screen 11: `StoreCatalogScreen` (Boutique profile, categories, boutique inventory).
   - Screen 12: `WishlistScreen` (Saved products grid).
4. **Milestone 4 — Commerce & Checkout:**
   - Screen 13: `CartScreen` (Multi-store grouped carts with per-store checkout actions).
   - Screen 14: `CheckoutScreen` (Delivery vs Pickup, address selector, speed options, price breakdown).
   - Screen 15: `PaymentScreen` (UPI, Cards, NetBanking, COD simulation).
   - Screen 16: `OrderSuccessScreen` (Celebratory confirmation, order number, tracking CTA).
5. **Milestone 5 — Post-Purchase & Retention:**
   - Screen 17: `OrdersScreen` (Active and completed orders).
   - Screen 18: `OrderTrackingScreen` (Live 4-step rider/pickup status tracker).
6. **Milestone 6 — Value-Added Features & Profile Hub:**
   - Screen 19: `AIStylistScreen` (Style advisor chat with outfit recommendation cards).
   - Screen 20: `AccountScreen` (Profile hub, addresses management, notifications, settings, support).

---

## 12. Evidence & Audit Limitations

### 12.1 Code Locations Cited

- Routing configurations: `frontend/lib/core/routing/app_router.dart` and `frontend-v2/lib/core/preview/v2/v2_preview_app.dart`.
- Auth implementations: `frontend/lib/features/auth/presentation/screens/` and `frontend/lib/features/auth/presentation/widgets/otp_modal.dart`.
- Universal product card: `frontend/lib/core/widgets/product_card.dart` and `frontend/lib/core/models/product_card_data.dart`.
- Cart implementation: `frontend/lib/features/cart/presentation/screens/cart_screen.dart` and `frontend-v2/lib/core/preview/v2/commerce_screens.dart`.
- Search implementation: `frontend/lib/features/search/presentation/screens/search_screen.dart`.
- Preview destination catalog: `frontend/lib/core/preview/preview_screen_picker.dart`.
- Design tokens: `frontend/lib/core/theme/app_colors.dart` and `app_theme.dart`.
- Brand reference: `WN_UI/src/screens/` and `customer_app/docs/DESIGN_SYSTEM.md`.

### 12.2 Limitations

1. **Static Analysis & Inspection:** This audit was conducted via rigorous recursive code inspection, AST pattern matching, and file-diff analysis across `WearNow-Development/frontend` and `WearNow-Development/frontend-v2`. Live emulator execution was not initiated to preserve zero-mutation constraints.
2. **Read-Only Invariance:** Neither `WearNow-Development` nor `WN_UI` was modified, reconfigured, or rebuilt in any way.
3. **Simulated Commerce in V2:** Screens classified under "Preview Implementations" (`commerce_screens.dart`, `browse_screens.dart`, `stylist_screen.dart`) use in-memory repositories (`LocalCustomerCatalogRepository`, etc.) rather than live backend endpoints.
