# MYOON — Checkout Stage 2: Local Implementation Status

Updated 8 November 2026 after the owner-approved F1–F6 contract corrections. Repository: `C:/Users/Tharun/customer_app`; baseline `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e`.

This report supersedes the earlier implementation claims. The [original contract audit](MYOON_CHECKOUT_STAGE2_CONTRACT_RECONCILIATION.md) preserves the defects found before correction. The [contract-fixes report](MYOON_CHECKOUT_STAGE2_CONTRACT_FIXES_LOCAL.md) is the authority for current executed tests, remaining risks and verdict. The pre-correction implementation report is retained locally at `artifacts/checkout_contract_fixes/baseline_local_report.md` for comparison.

## Current local implementation

Proposal 010 remains an **unversioned local proposal**, not a hosted migration. It defines eight public tables: delivery policies, zones, PIN mappings, tax profiles, HSN rules, product tax classifications, quote headers and quote lines. A private revision table supplies conservative monotonic dependency tracking. Existing versioned migrations 001–006, 008 and 009 are unchanged; proposal 007 is unrelated and untouched.

The public API remains:

- `public.checkout_quote(p_store_id text, p_address_id uuid, p_request_id uuid) returns jsonb`
- `public.checkout_quote_status(p_quote_id uuid) returns jsonb`

Public wrappers are SECURITY INVOKER with fixed empty search paths. Narrow private SECURITY DEFINER entries derive identity and enforce ownership. Private helpers/revision data are denied to customer roles. Existing owner RLS and direct-write restrictions remain in place. These statements describe local source and role-simulated tests, not genuine hosted JWT acceptance or a complete deployment security certification.

## Corrected monetary and READY contract

All money is exact integer paise within the shared safe range. Included goods and delivery tax are informational; only additional tax contributes to payable. The server total is accepted only after complete required fields, component sums and the payable equation reconcile. The reproduced inclusive response is 250000 subtotal + 10000 delivery = **260000 paise (₹2,600.00)**, rather than 261525. Existing currency presentation may omit the `.00` suffix.

READY now requires supported version 1, UUID quote/request/address identities, matching store/request/saved address, CURRENT lifecycle, valid creation/server/expiry timestamps, unexpired conservative lifetime and complete reconciled pricing. Missing fields, fractional numbers, unsupported versions and inconsistent totals fail closed. Store IDs remain the existing text identifiers.

No GST rates, classifications, statutory interpretation, merchant tax profiles or commercial delivery amounts were changed by the correction. Existing tax business/legal approvals are separate; this report makes no legal-compliance or production-grade claim. A quote reserves no inventory and enables no order/payment operation.

## Lifecycle and idempotency

Canonical SHA-256 request binding includes owner/store/address, canonical cart/address dependencies, monotonic revisions and tax evaluation date. This is a comparison fingerprint, not an HMAC signature or customer authorization token. Retained successfully issued requests are revalidated; changed dependencies conflict; identical valid retries retain quote ID and expiry. Expired or superseded requests cannot return valid READY. Non-READY validation attempts are not journaled.

AFTER-row revision triggers cover Cart parent/lines, saved addresses, stores/products/offers/variants/stock, delivery policy/zone/PIN and tax profile/rules/classifications. Timestamp-only/no-op updates do not bump revisions. Revision tombstones survive deleted/recreated dependencies and detect A→B→A changes. Quote/request binding survives address deletion; issuance still checks authenticated ownership and status checks detect deletion.

Existing Cart/Address RPCs retain profile-first serialization. Quote validation acquires ordered revision SHARE locks and reads committed source snapshots. Expiry is checked again after blocking validation using the same final server-time value returned to Flutter. Catalog/config epochs and per-owner Cart/address epochs deliberately invalidate conservatively; an unrelated change can require refresh. Arbitrary administrator multi-domain transactions/FK deletions are not claimed deadlock-free; aborted transactions must be retried safely.

## Flutter integration and preview safety

The existing quote repository, Riverpod controller and Checkout draft remain the integration boundaries. Saved-address UUIDs are passed explicitly through the existing form/selection callbacks, including line 2; no text-based identity inference or default-address substitution supplies live quote identity. Loading, expiry, changed inputs and account changes remove payable. Resume/return revalidation is event-driven; there is no idle polling. Transport retries retain request identity; a deliberate new attempt gets a new ID. Customer errors are stable and sanitized, with bounded diagnostic status/correlation metadata only.

`MYOON_CHECKOUT_QUOTE_BACKEND` remains off by default and additionally requires `WEARNOW_NEW_DEV_AUTH_APPROVED`. Live Cart or quote-enabled Checkout disables Place Order for every state. Payment selection remains unavailable live. Offline preview only validates a local draft and shows a disclaimer; it creates no order, reservation or payment.

Unconfigured release/profile routing rejects shopping/Checkout paths. Configured guests may browse approved discovery/Cart paths but cannot enter Checkout. A configured signed-in release with local Cart behavior can reach the isolated preview branch, so preview is not universally debug-only. `kDebugMode` labels are not security controls. See the preserved audit for the exact route trace.

## Evidence boundaries and remaining approvals

The historical baseline report recorded 951 Flutter tests and 230 SQL assertions. Those figures do not prove the corrected contract and must not be mixed with the fresh counts in the contract-fixes report. The old SQL concurrency evidence was one two-session scenario with four assertions, not four independent sessions. The corrected harness expands real blocked-session scenarios and runs unchanged Cart/Address regression suites.

The [emulator report](MYOON_CHECKOUT_STAGE2_EMULATOR_ACCEPTANCE.md) documents an earlier **preview** UI journey. No corrected quote flow was installed or interactively verified on a device in this local-correction task. Proposal 010 is not deployed; hosted quotes, genuine JWT/PostgREST tests and hosted concurrency remain unverified. Hosted advisors were not run by this task.

Before any later deployment, obtain explicit owner approval and confirm merchant delivery/tax configuration, retention/purge rules, development recovery and hosted security/functional acceptance. The Address Stage 1 delayed-create-after-delete retry limitation remains a production blocker. No Orders, payments, invoices, TCS, serviceability rollout or Stage 3 implementation is authorized here. No commit or push occurred.