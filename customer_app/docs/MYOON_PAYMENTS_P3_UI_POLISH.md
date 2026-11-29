# Payments P3 final UI polish

10 November 2026. Local-only; awaiting owner visual approval before P4.

Changes are confined to the requested Payment selection, demo description and
ordering footer. Existing Checkout header, address/store/items, summary/GST,
navigation, card dimensions and typography are preserved.

- UPI uses a QR icon; cards use the credit-card icon; net banking uses a bank
  building; COD retains its cash icon. No new assets/dependencies.
- Payment selections use the centralized turquoise token for the radio/check
  indicator and border, plus a subtle 7% turquoise fill. Shared choice controls
  accept optional selection colors; their defaults preserve other consumers.
- The fictional amount is removed from the status description. It now says
  “Developer demo only · no payment is being processed. Checkout amounts remain
  unchanged.” Repository fixtures and authoritative Checkout prices are unchanged.
- Place Order is genuinely disabled (`onPressed: null`), grey with a dark lock and
  readable label. Previously its offline callback performed demo validation, not
  ordering. That existing demo-only action remains on an explicitly labelled
  “Review checkout preview” link; no order submission or payment path was added.

## Exact changed files

```text
lib/features/payments/payment_preview_panel.dart
lib/features/checkout/presentation/widgets/checkout_sections.dart
lib/features/checkout/presentation/screens/checkout_screen.dart
test/features/checkout/payment_ui_test.dart
integration_test/payments_p3_test.dart
```

This report and appended shared handoff/status notes record the result.
Before-images and test logs: `artifacts/payments_p3_polish/` (Git-ignored).
The working tree was already dirty; unrelated work is preserved.

## Verification

- Payment unit/provider/widget tests: **14 passed, 0 failed**.
- Complete affected Checkout suite: **149 passed, 0 failed**. This overlaps the
  payment suite; counts must not be summed. Narrow/2x text, selection, demo
  validation, live unavailable mode, Cart preservation and navigation covered.
- Analyzer (`lib test` plus updated emulator test): **clean**, zero issues.
- Full Flutter suite was not rerun for this visual-only polish. The earlier P3
  1,160-test full-suite result remains historical evidence, not a fresh claim here.
- Pixel 8 journey asserts Place Order is disabled and checks the callback remains
  pending verification. Native screenshots are captured only with MYOON verified
  in the foreground; final evidence is appended after capture completes.

No payment model/repository/provider logic, authoritative totals, gateway SDK,
Supabase resources, SQL, authentication, physical phone, Orders, payments/refunds,
payouts, packages or Git staging/commit/push changed. No P4 authorization is implied.

## Final emulator and preservation evidence

Pixel 8 offline Checkout journey **PASS** (one business test; framework teardown
is an additional reported entry). It explicitly verifies disabled Place Order,
UPI selection and callback remaining pending verification. Three native screenshots
were captured with MYOON foreground verification:

- [Payment methods and disabled footer](screenshots/myoon_payments_p3_polish/01_checkout_methods.png)
- [Selected UPI](screenshots/myoon_payments_p3_polish/03_selected_payment.png)
- [Pending verification without a fixture amount](screenshots/myoon_payments_p3_polish/02_checkout_pending_verification.png)

Selected and pending states were opened and visually inspected: QR/card/bank icons
are distinct, turquoise selection is clear, the grey locked button is unmistakable,
and developer wording replaces the fictional amount. No visible overflow.
All 123 existing SQL hashes remain unchanged. Final formatting check: five task
Dart files, zero changes. Documentation validator passed. No commits or pushes.
Stopped for owner approval.
