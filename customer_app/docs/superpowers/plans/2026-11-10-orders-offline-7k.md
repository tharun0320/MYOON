# Orders offline integration implementation plan

Goal: prepare typed Orders contracts and the existing Riverpod/screens for future integration, entirely offline.
Architecture: extend existing OrdersRepository through an optional paged/details/cancellation capability; preserve legacy repository injection. Reuse OrderListEntry for presentation and Stage3OrdersRepository for fixtures. No Supabase Orders adapter or network transport will be installed.
Spec: owner Step 7K attachment, 10 November 2026. Inline implementation; no additional design approval needed for the explicitly requested preparation.

Constraints: no hosted access, SQL changes, physical device operations, Place Order, payments, frozen-screen changes, packages, commits or pushes. Preserve approved visuals and existing dirty files.

- [ ] Contract tests first: exact RPC keys, integer snapshots, unknown status safety, contact masking, six-stage timeline, cancellation/receipt types.
- [ ] Implement strict feature-local codecs and typed errors/retry policy; expose no real order creation or delivery-code operations.
- [ ] Extend the current repository using a capability interface and deterministic offline scenarios; preserve existing four-fixture default and cancellation behavior.
- [ ] Extend existing providers with pagination/direct detail lookup, stale-result/account-change disposal and cancellation state; adapt existing screens only for refresh/load-more/retry wiring.
- [ ] Verify focused Orders and Checkout/Cart/navigation tests, analyzer and full suite. Inspect safe emulator availability using only emulator-targeted commands; capture explicit offline preview if feasible.
- [ ] Review task delta, source preservation, update handoff/status and report exact results and remaining hosted gates.

Review focus: unknown monetary/status payloads must fail closed; no stale contact after account changes; refresh/cancellation races must not restore old data; legacy test repositories must remain usable; no synthetic data in configured/signed-in sessions.

Implementation rulings: use existing authentication streams (no second session); a new typed contract is a boundary projection, not a parallel Orders store; cancellation RPCs have no request-UUID parameter, so no automatic mutation retry will be invented for them. Hosted deployment continues to wait for compatible PostgREST 16.x.
