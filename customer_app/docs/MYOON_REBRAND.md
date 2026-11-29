# Myoon rebrand and colour-system migration — 3 November 2026 (Claude)

Owner request: the customer-facing brand is **Myoon** with a fixed five-colour
palette. This is a branding and visual-theme migration, not a redesign: layouts,
navigation, state, authentication and business rules are unchanged. Internal
project/agent documentation keeps the "WearNow" codename until a planned
identifier migration (see below).

## Palette and derived tokens
Single source: [app_colors.dart](../lib/core/theme/app_colors.dart), mapped into an
explicit Material 3 `ColorScheme` in [app_theme.dart](../lib/core/theme/app_theme.dart)
(colour roles only). Token table: [UI design system](ai/UI_DESIGN_SYSTEM.md).

| Approved | Hex | Role |
|---|---|---|
| Primary | #C8553D | CTAs, active nav, selected icons, active borders, progress |
| Secondary | #F8DDD0 | Selected chips/options, highlights, decorative backgrounds |
| Background | #F4EDE4 | Scaffolds |
| Text | #3E2C23 | Headings, body, labels |
| Surface | #FFF9F4 | Cards, sheets, dialogs, fields, search containers |

### WCAG AA contrast (computed, relative luminance)
| Pair | Ratio | Result |
|---|---|---|
| Text #3E2C23 on background / surface / secondary | 11.38 / 12.65 / 10.22 | AA |
| White on primary #C8553D | 4.35 | AA large text and UI 3:1; **0.15 short of 4.5 for normal-size labels** |
| Primary on background / surface (as text) | 3.75 / 4.17 | Large text only |
| primaryDark #A8432F on background / surface / secondary | 5.15 / 5.73 / 4.63 | AA — used for all terracotta text, links, status text |
| White on primaryDark | 5.98 | AA |
| textBody #6E5A4F on background / secondary | 5.58 / 5.02 | AA |
| textMuted #8C786C on surface / background | 4.01 / 3.60 | Non-text 3:1 (hints, icons) |
| error #B42340 / success #27704A / warning #9A5B0B on background | 5.55 / 5.16 / 4.67 | AA |

The approved base values were not altered. Primary buttons use #C8553D with a
white label as specified; whether to accept 4.35:1 for normal-size labels, enlarge
labels, or use primaryDark fills is an owner decision.

## Migration method
- Old tokens were remapped by meaning: purple primary and orange accent → terracotta;
  light purple/orange tints → peach; slate neutrals → warm brown neutrals; white
  cards/sheets → ivory surface; page backgrounds → cream; slate/purple shadows →
  brown/terracotta alpha tokens. Error is crimson so failures never read as brand.
- Feature-local palettes (filter sheet, auth chrome, Login, Account, Product
  Details) now reference AppColors; misleading names (purple, coral, lavender,
  violet) were removed.
- Terracotta text uses primaryDark for AA; icons/borders/fills keep primary.
- Filters: selected chip = peach + terracotta border + brown label; active Search
  "Filters" trigger follows the same rule.
- Kept deliberately: white→transparent mask gradients, black text shadows and
  modal barriers over photos, and the near-black hero shadow (neutral, not brand).

## Brand text
Login wordmark "Myoon."; AppConfig.appName default "Myoon" (MaterialApp title);
"About Myoon"; "Myoon Support & FAQ"; cart empty state; "Myoon AI Stylist",
"Try asking Myoon", "Ask Myoon anything..."; Android `android:label` and iOS
`CFBundleDisplayName` "Myoon"; Android launch/window background cream.
Product, boutique and third-party names are unchanged.

## Technical identifiers needing a separate, planned migration
| Identifier | Current | Why not renamed |
|---|---|---|
| Dart package | `wearnow_customer` (every import, `.iml`) | Package rename touches all imports |
| Android namespace / applicationId | `com.wearnow.wearnow_customer` | Google OAuth client/SHA binding, store listing, `run_app.bat` |
| Auth deep link | `com.wearnow.customer.dev://auth/callback` (manifest, SupabaseConfig) | Supabase redirect allow-list and Google sign-in |
| iOS bundle id / CFBundleName | `com.wearnow.wearnowCustomer`, `wearnow_customer` | Signing, provisioning, OAuth |
| dart-defines | `WEARNOW_NEW_DEV_AUTH_APPROVED`, `WEARNOW_DEV_OTP_SIMULATION`, `WEARNOW_DEV_FAILURE_CONTROLS`, `WEARNOW_STOCK_*` | Developer commands and docs |
| Legal/API URLs | `wearnow.fashion/terms`, `/privacy`, base URL (AppConfig) | Needs owner-provided Myoon domain; **customer-visible when legal links open** |
| Supabase project / Google Cloud project | `wearnow-customer-dev` | Remote resources; changes need approval |
| Google OAuth consent app name, Supabase email templates | Hosted settings (not in repo) | **Customer-visible during Google sign-in and auth emails**; owner must update in dashboards |
| Repository, folders, AVD, skills | `wearnow-customer-app-v2`, `WearNow_Pixel_8_API_36`, `wearnow-*` skills | Tooling/history |

## Missing Myoon brand assets
No Myoon logo, wordmark artwork, launcher icon or splash artwork was supplied, so
none was invented. Current: Flutter default launcher icons (Android mipmaps, iOS
AppIcon set), text wordmark on Login, neutral AppMark glyph. The Login hero
artwork (model, hoodie, handbag, sneaker) is unchanged raster art and still
carries its original orange/purple product colours.

## Verification
Analyzer clean; 650 unit/widget tests pass; Pixel 8 tour of 24 screens and the
Login, Phone/OTP, simulated OTP, Email, auth-focus and Order Tracking journeys pass.
Google: widget tests pass; the configured Android gate journey was not rerun because
the private gate is now enabled and it would start real Google OAuth. Details:
[current handoff](ai/HANDOFF.md#3-november-2026--myoon-rebrand-claude).
