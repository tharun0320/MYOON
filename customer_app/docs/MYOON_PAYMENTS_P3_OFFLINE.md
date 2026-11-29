# Payments P3 — offline Flutter preparation

10 November 2026. Canonical checkout: `C:/Users/Tharun/customer_app`.
Owner review required before P4. Cashfree Easy Split remains the preferred first
sandbox candidate, conditional on merchant eligibility and technical verification;
Razorpay remains an alternative. No gateway selection is silently activated.

## Implementation

The existing Checkout Payment section reuses CheckoutChoiceTile/CheckoutCard with
UPI, debit/credit card, net banking and COD in disconnected debug preview. The
approved Checkout header, delivery/address/store/items, GST summary, navigation
and ordering footer remain unchanged. Existing payment selection keys remain
compatible (online key selects UPI). Unsupported capability configurations keep
the existing unavailable state. Configured/signed-in sessions retain the disabled
payment integration; no preview attempt is created there.

New files:

```text
lib/features/payments/payment_repository.dart
lib/features/payments/payment_provider.dart
lib/features/payments/payment_preview_panel.dart
test/features/checkout/payment_preview_test.dart
test/features/checkout/payment_states_test.dart
test/features/checkout/payment_ui_test.dart
integration_test/payments_p3_test.dart
test_driver/payments_p3_driver.dart
```

Modified application file:
`lib/features/checkout/presentation/screens/checkout_screen.dart`.
This report and small append-only shared status/handoff updates document P3.
Checkpoint and execution evidence: `artifacts/payments_p3/` (ignored by Git).

## Repository and state architecture

PaymentRepository accepts quote ID, mandatory request UUID and payment method.
It deliberately accepts **no payment amount** from widgets. Initiation retries
with the same UUID/binding return the original attempt; mismatched reuse fails.
There is no Supabase payment adapter, SDK, provider API key, launcher, webhook
signature input or private database function in the Flutter interface.

OfflinePaymentRepository returns deterministic, explicitly fictional fixtures.
Its INR 160,000-paise sample is labelled separately from Checkout's payable
total. It never replaces, recalculates or supplies Checkout's server-authoritative
quote. No money is transferred and no Cart or Orders state is mutated.

The auto-disposed, store-keyed Riverpod controller subscribes to the existing Auth
projection. It drops in-flight results on scope changes, clears attempt/request
state and removes the offline repository when preview is unauthorized. The gate
requires debug mode, an unconfigured Auth repository and no signed-in identity.
Repository injection supports tests. There is no polling or automatic retry loop.
Repeated method taps while loading are ignored before changing the Checkout draft.
Explicit retry retains the original method and UUID; changing the method uses a
new UUID. Scenario selection is visibly marked developer-only offline testing.

## UI states and trust boundary

Initiated → awaiting customer action → pending backend verification → simulated
verified success. Other scenarios cover failed, customer-cancelled, timed-out,
refund-pending, refund-processing and refunded. COD remains selected/uncollected;
refreshing it never simulates an online capture or refund.

A client callback can only advance an eligible attempt to pending verification.
It cannot promote failure/cancellation or create an order. A timeout is uncertain,
not proof of failure: explicit refresh returns it to pending verification before
the fictional verification result. Pending verification cannot be falsely cancelled.
Generic failure messages omit raw request/exception content. No delivery codes,
gateway tokens, phone numbers or payment credentials are collected or logged.

These are **presentation states**, not newly invented SQL statuses. P2 021 has
initiated/awaiting_provider_order/pending_customer_action, authorized/captured,
reconciliation_pending/order_created, failed/expired, refund_required/
refund_processing/refunded and review/reconciliation-failure states. A future
adapter must reconcile these through trusted backend evidence. An authorized or
captured provider callback alone does not prove a fulfillable MYOON order exists.
Customer cancellation and client timeout must not be written as fictitious P2
database statuses. No executable SQL or existing proposal was modified.

## Verification and evidence

See execution logs under `artifacts/payments_p3/` for current exact results:
`checkout_tests.log`, `ui_tests.log`, `full_tests.log`, `analyze.log` and
`emulator_final_native.log`. Early red tests and intermediate harness failures are retained.
Final results are appended below after verification completes; overlapping runs
must not be added together.

Source SHA comparison against the pre-task manifest confirms the only changed
pre-existing lib/SQL file is the intended Checkout screen. All Proposals 011–021
and frozen screens are preserved. No hosted access, database operations, new
packages, physical-phone operations, Git staging/reset/commit/push, SDK integration,
real orders, COD collection, refunds, payouts, FCM or Cron activation occurred.

## Remaining P4 sandbox requirements — separate authorization

1. Verify Cashfree merchant/marketplace eligibility, Easy Split sandbox support,
   seller onboarding and technical constraints; retain Razorpay as an alternative.
2. Review exact P2 provider allowlist/defaults and explicitly configure an approved
   provider server-side; P2's Razorpay default is not Cashfree activation.
3. Implement approved server-side provider-order creation, secret custody, verified
   webhooks, owner-scoped status/refund reads and reconciliation. No Flutter boolean
   is sufficient evidence that a provider signature was verified.
4. Bind real attempt IDs, amount, currency, quote/account/store identity and expiry;
   preserve immutable server totals. Define safe retry/timeout and application-restart
   recovery using backend idempotency contracts before any SDK callback wiring.
5. Verify inventory reservation expiry, late capture/refund compensation, duplicate
   webhooks, account isolation and auditability against the actual authorized sandbox.
6. Separately approve SDK/dependency installation, test merchant credentials, UI flow,
   device acceptance and any database deployment. No hosted migration or real Place
   Order permission follows from this offline milestone. Existing hosted Orders HOLD
   and the owner's PostgREST runtime decision remain in force.

Stop at P3 owner UI review; do not begin P4 from this report.

## Executed final results

- Full Flutter suite on current application code: **1,160 passed, 0 failed** (`full_current.log`).
- Checkout regression run: **146 passed, 0 failed**; the three additional payment UI/account-switch tests also passed and are included in the full suite.
- Added payment tests: **14** unit/provider/widget cases, including all scenarios, UUID replay, COD separation, late callbacks, account switching and 320dp/2x text.
- Analyzer (`lib test` plus new integration target/driver): clean, zero issues.
- Source preservation: all **123 pre-existing SQL files unchanged**. Of pre-existing application files, only the intended Checkout screen changed; its checkpoint delta is imports plus the payment-section branch. No existing test files were edited.
- Git HEAD remains `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e`; no stage, reset, commit or push.
- Earlier emulator harness failures are retained in logs: ambiguous scrollable selection and Flutter screenshot-bridge timeout. The revised test targets Checkout's scrollable and uses verified-foreground native ADB screenshots, without converting/freezing the Flutter surface.

Screenshot evidence is under `docs/screenshots/myoon_payments_p3/`. These are synthetic offline Checkout screenshots, not a live payment or gateway sandbox. UI owner approval is pending. No P4 implementation is authorized.


### Emulator and visual review evidence

Pixel 8 emulator: **one end-to-end offline Checkout journey passed**, including
UPI selection, simulated customer action and a client callback remaining pending
verification. The framework also reports teardown as a second successful entry;
it is not a second business test. Final log: `artifacts/payments_p3/emulator_final_native.log`.
Native ADB captures were taken only after MYOON foreground verification. Both images
were opened and visually inspected: four payment rows fit, pending verification is
legible, and the original summary/preview ordering footer remains intact. No overflow
was observed. Capture transport fallback did not change application behavior.

- [Checkout methods](screenshots/myoon_payments_p3/01_checkout_methods.png)
- [Pending backend verification](screenshots/myoon_payments_p3/02_checkout_pending_verification.png)

Formatting: 9 task Dart files, zero changes on final check. Documentation/skills
validator passed. No new dependencies; pubspec and lockfile unchanged. Final readiness:
**P3 offline implementation and local verification PASS; owner UI approval pending.**
P4 and all real gateway/hosted/payment activation remain unapproved.
