# AGENTS.md — WearNow V2 Customer App Project Guidelines

## Current stage override — direct Flutter authentication migration

The owner's corrected migration request supersedes the earlier fresh-start and
recreated-screen directions for authentication. The intended auth UI is the
actual Flutter code in `WearNow-Development/frontend`, copied and integrated
under `lib/features/auth/`, with necessary service isolation documented in
`docs/AUTH_SCREEN_MIGRATION_REPORT.md`. Do not redesign these screens or use
WN_UI/React as their source.

- Login, Phone, Email/registration, reset and new-password screens are integrated.
- OTP remains the original six-cell modal; do not replace it with a full page.
- All auth services remain unavailable through the existing preview repository.
  Do not fabricate successful sessions, OTP challenges, SMS/email delivery or
  password-update success. Keep the explicit frontend-preview notices.
- Preserve original layout, typography, colors, animations and validators.
  Keep branding/configuration centralized; document necessary differences.
- Both old projects remain read-only. No shopping screens or backend integration
  are authorized by this migration. Snapshot current work before replacing it.

The fresh-start override below is a historical phase; its single-placeholder
restriction no longer describes the current authentication implementation.

## Current stage override — fresh frontend start (25 October 2026)

The project owner's fresh-start request supersedes the earlier screen, branding,
mock-data and navigation specifications below for the current stage:

- Keep only the technical development placeholder at `/`: "Customer App" and
  "Frontend ready for new UI development". Do not recreate product screens,
  authentication forms, demo data, previews, or a bottom-navigation shell.
- Use neutral Material 3 styling. The final brand and visual design are undecided;
  keep the application name configurable. Retain bundled Plus Jakarta Sans with
  system fallbacks, GoRouter and Riverpod as small application foundations.
- Implement new screens only from subsequent explicit owner requirements.
- Add feature/shared/utility modules when needed; do not keep empty scaffolds or
  unused contracts, repositories, controllers and design tokens.
- Modify only `customer_app`. Both `WN_UI` and `WearNow-Development` are read-only.
  The verified backup outside the active project is recorded in
  `docs/FRESH_START_CLEANUP_REPORT.md`.
- Preserve Flutter/Android configuration, Git history, licenses and historical
  architecture documentation. The old design/migration documents are historical,
  not the specification for the next screen.
- Keep the frontend-only restrictions and quality checks below in effect.

The remaining sections preserve earlier project context and future architectural
conventions. Their former screens and branded components have been removed.

## 1. Application Purpose & Scope
WearNow V2 is a location-aware fashion shopping marketplace launching initially in **Chennai, India**.
The customer application enables shoppers to:
- Discover curated nearby clothing boutiques across Chennai neighborhoods (T. Nagar, Nungambakkam, Anna Nagar, Alwarpet, Velachery, Besant Nagar).
- Browse trending local apparel, accessories, and designer collections with live availability.
- Consult an AI Stylist for conversational outfit recommendations.
- Maintain separate shopping carts per boutique with a single-store checkout workflow.
- Opt for WearNow-managed local rider delivery or in-store pickup.

---

## 2. Mandatory Boundaries & Restrictions

### 2.1 WN_UI Read-Only Boundary
- The directory `C:\Users\Tharun\WN_UI` is strictly **READ-ONLY**.
- **NEVER** modify, rename, delete, add, or migrate files inside `WN_UI`.
- `WN_UI` serves exclusively as a visual reference. All new implementation must reside in `C:\Users\Tharun\customer_app`.

### 2.2 Frontend-Only Stage Restrictions
- **Development Preview Mode Only:** We are deliberately building the frontend before the backend.
- **NO backend integrations:** Do not configure Firebase, Supabase, AWS, or custom HTTP APIs at this stage.
- **NO live authentication:** No phone/SMS OTP verification or real logins. The app launches directly into the development preview shell.
- **NO real payment gateways:** Razorpay, Stripe, or Paytm SDKs must not be initialized with real credentials.
- All dynamic data is supplied via mock repositories adhering to abstract repository interfaces.

---

## 3. Architecture Conventions

WearNow V2 follows a clean, feature-first modular architecture:

```
lib/
├── app/                  # Application bootstrap, root widget, GoRouter setup
├── core/                 # Shared foundations
│   ├── constants/        # App name, currency (₹), route paths
│   ├── theme/            # Colors, typography, spacing, ThemeData
│   └── config/           # Preview mode configuration and environment flags
├── features/             # Feature modules (Feature-First)
│   ├── home/             # Location bar, banner carousel, nearby stores, trending grid
│   ├── search/           # Search bar, query history, filter sheets
│   ├── ai_stylist/       # Conversational AI wardrobe assistant
│   ├── cart/             # Boutique-specific carts and summary
│   ├── account/          # Customer profile, addresses, settings
│   ├── store/            # Store models, repositories, details, catalog
│   ├── product/          # Product models, repositories, details
│   ├── checkout/         # Single-store delivery/pickup checkout
│   ├── orders/           # Order tracking and history
│   ├── auth/             # Visual-only login & OTP screens
│   └── location/         # Chennai neighborhood and GPS selector
└── shared/               # Reusable components & widgets
    └── widgets/          # Shell, buttons, search bars, store/product cards
```

### 3.1 Separation of Concerns
1. **Domain / Model Layer:** Pure Dart classes with typed fields, `fromJson`/`toJson` or manual factory constructors.
2. **Repository Layer:** Abstract interfaces (e.g. `abstract class StoreRepository`) declaring domain operations, implemented initially by `MockStoreRepository`.
3. **Presentation Layer:** Lean UI widgets with stateless/stateful separation. Complex logic lives in Riverpod providers.

---

## 4. Flutter & Dart Coding Standards

1. **Material 3:** Always use Material 3 with WearNow's custom design tokens (`AppColors`, `AppTypography`, `AppSpacing`).
2. **Typography:** Google Fonts `plusJakartaSans` with fallbacks.
3. **Navigation:** Declarative routing via `GoRouter` using `ShellRoute` for the 5-tab persistent bottom navigation bar.
4. **State Management:** Riverpod (`flutter_riverpod`). Keep business logic out of `build()` methods.
5. **Effective Dart:**
   - 2-space indentation.
   - Prefer `const` constructors wherever possible to maximize render performance.
   - Avoid `print()` statements in production code; use structured logging or debug prints.
   - Use pattern matching and switch expressions idiomatically.

---

## 5. Navigation Conventions

The 5 primary bottom navigation tabs are:
1. `/home` — Home Screen
2. `/search` — Search & Filter Screen
3. `/stylist` — AI Stylist Screen
4. `/cart` — Cart Screen (Boutique-grouped)
5. `/account` — Account & Profile Screen

Subroutes (opened on top of the shell or replacing it) include:
- `/store/:id` — Boutique Details & Catalog
- `/product/:id` — Product Details
- `/checkout` — Checkout Flow
- `/order-tracking/:id` — Live Rider & Order Tracking
- `/location` — Neighborhood Selector
- `/login` & `/otp` — Visual-only authentication screens

---

## 6. Testing & Quality Expectations

- **Static Analysis:** Code must pass `flutter analyze` with 0 warnings and 0 errors.
- **Formatting:** All Dart files must be formatted with `dart format`.
- **Widget Testing:** Every feature should have component and navigation tests (`flutter test`) testing key user interactions and route transitions.
- **Layout Robustness:** Test with variable screen heights and text scaling factors to ensure zero `RenderFlex overflowed` exceptions.

---

## 7. Change Review Requirements
- Never commit backend keys or sensitive credentials.
- Do not create or push to remote Git repositories without explicit user authorization.
- Verify changes on the local Android emulator (`WearNow_Pixel_8_API_36`) prior to concluding any development stage.
