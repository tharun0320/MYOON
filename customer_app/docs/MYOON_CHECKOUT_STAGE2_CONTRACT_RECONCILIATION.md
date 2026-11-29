# MYOON — Checkout Stage 2 Contract Reconciliation

> Historical pre-correction audit. The FAIL findings and source line numbers below describe the baseline before the owner-approved local fixes. They are intentionally preserved for comparison. Current implementation, new regression evidence and disposition are in [Checkout Stage 2 contract fixes](MYOON_CHECKOUT_STAGE2_CONTRACT_FIXES_LOCAL.md). Neither report authorizes deployment or Stage 3.


Date: 8 November 2026. Repository: `C:/Users/Tharun/customer_app`, branch `main`, HEAD `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e`.

**Overall assessment: FAIL — corrections required before Stage 3 or quote deployment.** The existing preview UI acceptance remains separate. Current emitted status strings have Flutter equivalents, and unknown statuses fail closed once parsed. However, reproduced pricing and READY-validation defects prevent approval of the complete database-to-Flutter contract.

This audit inspected the actual modified and untracked source, existing tests, saved PostgreSQL output and emulator screenshots. It changed no implementation, tests, migrations, configuration or existing reports. Proposal 010 was not deployed or executed; no hosted or device interaction, staging, commit or push occurred. The only repository deliverable is this report. Temporary audit probes ran outside the repository.

## 1. Actual status contract

Both current RPC SQL and Flutter use the JSON key `status`, not `state`. The proposal's `checkout_quotes.status` CHECK lists 16 values; function bodies actually emit 12 distinct values. Flutter contains these 16 named alternatives plus `unknown` (17 enum members). Matching every enum member is not required: table constraints, emitted RPC states, reason codes and local UI states serve different purposes.

Source: [proposal](../supabase/proposals/010_checkout_quotes.sql), lines 157–174 and 429–1241; [model](../lib/features/checkout/domain/checkout_quote_models.dart), lines 6–68; [banner](../lib/features/checkout/presentation/widgets/checkout_quote_banner.dart), lines 23–124.

| SQL status | Actually returned by current functions? | Flutter equivalent | Presentation / recovery | Existing permanent test evidence |
|---|---|---|---|---|
| `READY` | Yes | `ready` | Banner hidden; adapted pricing displayed | Parser, mocked repository and widget |
| `ADDRESS_REQUIRED` | Yes | `addressRequired` | Banner hidden; address section supplies entry/selection UI | No dedicated quote-status test |
| `CART_EMPTY` | Yes | `cartEmpty` | Cart Empty; Review Cart | No dedicated quote-status test |
| `DELIVERY_UNAVAILABLE` | Yes | `deliveryUnavailable` | Delivery Unavailable | Parser and widget; local SQL |
| `DELIVERY_POLICY_UNAVAILABLE` | Yes | `deliveryPolicyUnavailable` | Delivery Details Pending | Widget |
| `MINIMUM_ORDER_NOT_MET` | Yes | `minimumOrderNotMet` | Minimum Order Required | Widget |
| `STOCK_CHANGED` | Yes | `stockChanged` | Stock Changed; Review Cart | Parser and widget |
| `PRICE_CHANGED` | Yes | `priceChanged` | Price Changed; Review Cart | Parser and widget |
| `TAX_CONFIGURATION_INCOMPLETE` | Yes | `taxConfigurationIncomplete` | Tax Information Pending | Widget; local SQL |
| `CHARGES_CONFIGURATION_INCOMPLETE` | CHECK only | `chargesConfigurationIncomplete` | Generic Delivery Notice | Source inspection only |
| `QUOTE_EXPIRED` | Yes | `quoteExpired` | Quote Expired; Refresh Quote | Parser, mocked status RPC and widget |
| `QUOTE_INVALIDATED` | Yes | `quoteInvalidated` | Checkout Updated; Refresh Quote | Source inspection only |
| `QUOTE_UNAVAILABLE` | Yes | `quoteUnavailable` | Generic Delivery Notice | Local SQL foreign-owner response; no dedicated Dart mapping test |
| `REQUEST_CONFLICT` | CHECK only | `requestConflict` | Generic Delivery Notice | No actual conflict rejection test/branch |
| `RETRYABLE_CONFLICT` | CHECK only | `retryableConflict` | Generic Delivery Notice | No dedicated mapping test/SQL emission |
| `UNAUTHORIZED` | CHECK only | `unauthorized` | Generic Delivery Notice if received as JSON | Current unauthorized RPC path raises SQL error instead |

The generic banner displays `quote.reason` if supplied, otherwise “Unable to confirm delivery quote.” It does not supply the individual request-conflict/session-expiry messages attributed to it in the previous emulator report. Error codes raised by SQL/PostgREST are not automatically JSON quote statuses.

### The five highlighted names

| Name in earlier documentation | Current SQL behavior | Classification / conclusion |
|---|---|---|
| `STORE_CLOSED` | Not a status, reason code or separate opening-hours rejection in this proposal | Documentation-only claim. No missing Flutter mapping for an emitted state. Do not add a closing-hours rule without agreeing its business meaning. |
| `STORE_SUSPENDED` | A non-approved/missing store returns `DELIVERY_UNAVAILABLE` / `STORE_UNAVAILABLE` (lines 560–574). Suspended delivery policy returns `DELIVERY_UNAVAILABLE` / `DELIVERY_SUSPENDED` (710–723). | Implemented alternative mappings to `deliveryUnavailable`; separate store-suspension enum unnecessary for this contract. |
| `SELLER_NOT_REGISTERED` | Missing/unverified tax profile returns `TAX_CONFIGURATION_INCOMPLETE` / `TAX_PROFILE_UNVERIFIED`; invalid registered GSTIN uses the same status / `INVALID_SELLER_GSTIN` (805–838). `gst_registered=false` is not independently rejected as this named state. | Related failures have alternative tax-pending mapping. Do not describe seller non-registration itself as a separately implemented rejection. |
| `ADDRESS_INVALID` | Missing address uses `ADDRESS_REQUIRED`; unavailable/foreign address uses the same status / `ADDRESS_UNAVAILABLE`; invalid PIN uses the same status / `INVALID_POSTAL_CODE` (508–553). | Intentional address-required alternative supported by Flutter. |
| `SUPERSEDED` | Stored lifecycle is `superseded_at`; status RPC returns `QUOTE_INVALIDATED` / `QUOTE_SUPERSEDED` (1147–1161). | Intentional alternative: `quoteInvalidated`, with Refresh Quote. |

If any of these five strings is received literally from a future server, the current parser maps it to `unknown`, not READY. Temporary audit probes verified all five, an arbitrary future string and absent/null status, each with leftover pricing present.

### Local-only states

`unknown` is a Flutter fallback and is also constructed after a caught `CheckoutQuoteFailure`; SQL does not emit `UNKNOWN`. The controller can construct `addressRequired` locally before dispatch, although SQL also emits that state. `AsyncLoading`, `AsyncError`, disabled feature/null repository, absent quote and draft validation feedback are local provider/UI states, not SQL enum members. The quote flag is `MYOON_CHECKOUT_QUOTE_BACKEND` AND `WEARNOW_NEW_DEV_AUTH_APPROVED`; both are compile-time, disabled by default.

## 2. Unknown-status fail-closed checks

| Requirement | Result | Evidence / limit |
|---|---|---|
| Unknown status cannot become READY | PASS | `fromWire` default is `unknown`; `isReady` compares only `ready` (model 25–45, 328). |
| Unknown response cannot adapt leftover pricing into payable | PASS for the completed response | `toCheckoutQuote()` returns null for all non-READY states (330–331); seven probe cases also exercised `CheckoutPricing.forCart` and obtained null total. This does not prove loading/expiry invalidation; see findings below. |
| Unknown status cannot enable real order placement | PASS | Quote-enabled/live Checkout disables the action independently of quote status (screen 50–51, 292). Preview callback is local-only. |
| No unhandled exception for unknown string | PASS | Unknown string and missing/null status parse; generic banner renders without exception. Wrong-type status is caught by repository and converted to `CheckoutQuoteFailure`, then to local `unknown` by controller. Calling the DTO factory directly on malformed types can still throw; it is not itself a universal safe parser. |
| Understandable message | PASS for fallback | “Delivery Notice — Unable to confirm delivery quote.” A supplied reason overrides the default. |
| Safe diagnostics | CONDITIONAL PASS | No status/token logging was found in this checkout path. However, raw status and `correlation_id` are not retained, so useful forward-compatible diagnostics are missing. Repository interpolates raw exceptions into customer-facing failure text; do not treat arbitrary exception text as sanitized diagnostics. |

Minimal diagnostic correction: retain a bounded/validated wire-status code and server correlation ID, report only these plus contract version and an allowlisted transport code, and use stable customer-facing messages. Do not log full responses, address fields, contact numbers, access tokens, arbitrary exception strings or full request bodies.

## 3. Contract findings requiring correction

### F1 — P1: Included delivery tax is added twice in Flutter

SQL lines 957–983 calculate delivery tax as included when `tax_model='inclusive'`, then set payable to subtotal plus delivery fee. Flutter `ServerQuotePricing.taxPaise` (model line 201) always adds `deliveryTaxPaise` to added goods tax. `toCheckoutQuote()` passes that result as an additive tax, and `CheckoutPricing.forCart` (checkout_models.dart, lines 165–169) reconstructs the total rather than validating/displaying the server total.

This was reproduced with the existing saved local PostgreSQL response, `artifacts/checkout_quotes_backend/race1.out`, replayed through the real Dart parser/adapter:

| Amount | Paise |
|---|---:|
| Server subtotal | 250000 |
| Delivery fee, including delivery tax | 10000 |
| Informational delivery tax included in that fee | 1525 |
| Server `pricing.total_payable_paise` | 260000 |
| Flutter reconstructed payable | 261525 |

The overstatement is 1525 paise. This is stored local PostgreSQL evidence replayed offline, not a fresh database request or hosted test. A separate synthetic probe exercised `CheckoutPricing.forCart` directly and reproduced the same 1525-paise difference. Existing permanent widget/unit READY fixtures use zero delivery tax, so they miss this boundary.

Proposed minimum: distinguish included versus added delivery tax, validate exact reconciliation to the authoritative server payable, and reject inconsistent/missing totals. Preserve informational tax separately. Add inclusive and exclusive delivery-tax contract tests using an actual local SQL response shape. No tax-rate or business-rule changes are proposed by this audit.

### F2 — P1: READY is accepted without lifecycle or completeness validation

`isReady` only checks status. The adapter requires only READY and non-null pricing. IDs, supported contract version, authoritative total, expiry, request/address binding and complete mandatory monetary fields are not acceptance prerequisites. Numeric fields use `num.toInt()` and missing charge fields default to zero.

Temporary probes confirmed both failures through the existing pricing adapter:

- A READY payload expired in 2000 still produces a payable.
- A `contract_version=999` READY payload with no quote ID, no expiry, no server payable and only a matching subtotal defaults other charges to zero and produces a payable.

The existing emulator report's claim that typed validation requires a server-issued UUID and unexpired timestamp is not supported by the source. SQL non-READY currently omits `pricing`, which is compatible with Dart; the problem is accepting malformed or stale READY.

Proposed minimum: validate supported version, complete safe integer monetary fields, quote/request/store/address identity, valid server timestamps/expiry and total equation before adapting READY. Never manufacture missing fees/taxes as zero. Add negative parser/adapter tests for each condition.

### F3 — P1: Lifecycle/status revalidation is incomplete across both layers

The repository implements `checkout_quote_status`, but no runtime checkout caller invokes `revalidateQuote`; only its test calls it. The controller has no expiry timer or app-resume revalidation, and `refreshQuote()` calls `build()` to issue a newly generated request UUID rather than managing a retained quote/request. It reads `AsyncValue.value` in presentation/adapter providers, with no explicit rejection of previous data retained during dependency reload. It therefore does not establish immediate stale-total removal during revalidation.

The SQL status helper (1092–1202) checks expiry, supersession, saved-line availability and saved-line price. It does not compare the current cart line set/quantities, address content, current policy/tax versions or monotonic source revisions. No revision triggers exist in this proposal. Adding status enum members cannot supply these missing transitions. For example, editing an address PIN without deleting its UUID is not compared before returning the persisted quote payload.

Proposed minimum: complete server dependency invalidation for the approved Stage 2 contract, including A→B→A detection; wire controller expiry and status refresh, clear prior payable while loading/invalidating, and add generation/identity guards for overlapping explicit refreshes. Verify actual controller behavior rather than replacing the controller with a fake in every status widget test. These are local changes requiring owner approval and a fresh SQL/Flutter regression run, not authorization to deploy.

### F4 — P1: Request-conflict behavior is documented but not implemented

SQL `quote_owned` lines 482–505 returns a retained quote by `(user_id, request_id)` after checking expiry. It does not compare requested store/address or dependency fingerprint, nor check supersession on this replay path. `REQUEST_CONFLICT` has a CHECK/enum entry but no emitting SQL branch. A retry can therefore return an earlier store/address snapshot for changed inputs or return a superseded READY payload. Flutter does not validate returned address/request identity, and its controller does not retain the request ID for transport retries.

Proposed minimum: reject reuse with changed canonical request binding, revalidate a retained quote rather than blindly returning its stored READY payload, preserve same-key transport retry semantics without extending TTL, and test changed-input and superseded replays. The current stored fingerprint is concatenated cart-line data (SQL 631), not the SHA-256 request/dependency mechanism described in the implementation report.

### F5 — P1: Saved-address identity is inferred ambiguously

Controller lines 70–79 matches address text and otherwise uses `addressBook.defaultId`. `_sameAddress` at 109–116 omits line 2. `CheckoutDraft` stores an address value, not its saved UUID. Two saved addresses differing only in line 2 can select the first match, and a draft not matching a saved address can silently bind the default. This weakens the customer/address binding expected of READY.

Proposed minimum: retain the explicitly selected saved-address UUID and resolve it against the current account's book. Require deliberate selection when missing, and validate that the returned quote binds that UUID. Preserve existing form/layout and authentication behavior.

### F6 — P2: Evidence, diagnostics and documentation overstate coverage

The permanent quote tests do not enumerate every status or verify unknown strings, malformed READY, real controller expiry/account transitions, same-key conflict or SQL-to-Dart nonzero inclusive delivery tax. Section 9 of the local implementation report mixes documented names with actual statuses. Its fingerprint/invalidation claims exceed current source behavior. The acceptance report's generic-banner text and claim of UUID/expiry validation also exceed implementation evidence. These reports should be corrected after approval; they were left unchanged in this audit.

## 4. What was actually verified, and where

| Evidence category | Established behavior | Limits |
|---|---|---|
| Previous interactive Pixel 8 journey | Existing screenshot archive/report records Home → Product Details → Cart → Home Delivery Checkout; address validation/save; preview payment selection; preview-only feedback; Back/empty cart/continue shopping | This audit inspected saved images, not a running emulator. Screenshot 06 explicitly says Preview checkout; 09 has pending fees/taxes. No server READY, coverage rejection, tax-pending, expiry or actual quote refresh was demonstrated interactively by these screenshots. |
| Existing Dart unit/repository tests | 9 quote tests: default-off gate; READY parsing; unavailable/stock/price/expired payloads; mock quote RPC; account changed before dispatch; mock status RPC | No real Supabase/PostgREST request. Account change during a request and real quote-controller lifecycle are not covered by these nine tests. |
| Existing quote widget tests | 9 tests: fake READY, delivery unavailable, minimum order, stock/price Review Cart, expiry refresh callback, tax/policy warnings, no pickup | Controller is replaced by `_FakeQuoteController`. READY test's delivery tax is zero. Fake expired state does not demonstrate actual server-clock expiry or refresh RPC orchestration. |
| Previous local PostgreSQL evidence | Saved logs: 112 behavior assertions + 112 recovery replay + 2 rollback + 4 concurrency assertions = 230 executed assertions | Reviewed existing logs/harness, not rerun here. Concurrency harness launches two sessions for one quote/quote serialization scenario, not four independent sessions or a full cart/address/policy race matrix. SQL role/JWT-claim simulation is not genuine hosted JWT evidence. |
| Current audit probes | Unknown-status safety; generic banner; malformed-status repository handling; four tests reproducing pricing/READY defects, including stored PostgreSQL JSON replay | Temporary local tests only; successful defect reproduction is evidence of a defect, not successful acceptance. |
| Hosted quote API | Not tested | Proposal 010 remains undeployed per task context. No live quote request was attempted. No claim of hosted auth/RLS/quote acceptance is made. |
| Current release routing audit | Actual router dispatch and both redirect functions inspected; existing release/profile guard and guest-access tests rerun | No new release APK built/launched. Helper tests exercise non-debug routing arguments; they are not interactive release-device evidence. |

The previous report's 951-test full-suite/analyzer results remain historical. This audit did not repeat that full suite or analyzer because implementation was unchanged. It also did not verify legal GST classifications/rates; synthetic arithmetic and data-contract behavior are distinct from tax-law approval.

## 5. Preview and release safety

The real router, not visual debug labels, controls entry:

1. In an unconfigured build, `appRouterProvider` delegates to `navigationPreviewRedirect` (routes.dart 64–67). In release/profile, this redirects `/checkout` and `/checkout/...` to Login. Default unconfigured release therefore cannot reach guest preview Checkout through these routes.
2. In configured auth mode, the router uses `authenticatedRouteRedirect` (routes.dart 69–74). With the Cart guest-browsing gate enabled, guests can access discovery and Cart, but Checkout is excluded from the guest allowlist and redirects to Login. Recovery routing remains enforced.
3. A genuinely signed-in configured release can reach Checkout. If live Cart and quote gates are both off, `CartRepository.load` uses guest/local cart behavior (`usingGuest=true`), so with a valid local cart that signed-in release can render the preview Checkout branch. Thus preview behavior is not universally debug-only. The debug indicator disappears, but payment subtitles still say Preview and the bottom action still says no order/payment will be placed.
4. In live-cart or quote-enabled mode, `FilledButton.onPressed` is null for every quote status, even READY/unknown. Payment selection is replaced by an availability-unconfirmed note (`checkout_sections.dart` 675–679).
5. In preview mode, `CheckoutDraftController.review` only validates the local draft and sets feedback. It contains no service submission. Quote repository methods only call quote/status RPCs. No order-placement or payment-processing implementation is reachable from this Checkout action, and Proposal 010 introduces no such RPC. Existing sample order screens are not called by this callback.

**Preview operation isolation: PASS for the inspected paths.** The clickable preview Place Order label is a local inspection action, not a real disabled button in that branch. Hiding a `kDebugMode` indicator is neither the entry guard nor the safety boundary. Before Stage 3, future real submission must be a separate explicit server-authorized path; no present client guard is proof of security for future Orders/payments.

## 6. UI design consistency

Inspected saved screenshots `06_checkout_initial.png` and `09_checkout_scrolled_summary.png` in [emulator archive](screenshots/myoon_checkout_stage2_emulator), plus [AppColors](../lib/core/theme/app_colors.dart) and the Checkout widgets. The visible purple CTA, turquoise action icons, chocolate headings, icy background and pearl surfaces are consistent with the current token system on visual inspection. This is not a pixel-perfect/golden claim. No UI modification is proposed from that inspection.

The emulator report section 3.3 instead lists obsolete values:

| Reported old styling | Current approved source token |
|---|---|
| Deep Violet `#2A254B` primary | `primary`: Blueberry Purple `#433B88` |
| Mint/Teal `#00BFA5` action accent | `secondary`: Turquoise `#00A8A8` |
| Dark text `#222222` | `textPrimary`: Chocolate `#462A20` |
| Background `#F6F5F8` | `background`: Icy Glaze `#E9EDF8` |
| Coral/error `#EB6D65` | `error`: semantic crimson `#B42340` |

Other current tokens include `surface #F8F8FC`, `border #DDE3EF`, `slate #788397`, `lavender #B7B9E6` and `ratingStar #F5B301`. Green store-open status is an intentional semantic token, not an incorrectly colored turquoise action icon. Update the written palette claims, not the approved UI.

## 7. Checks executed in this audit

Command at repository root:

```powershell
flutter test --no-pub --reporter expanded test/features/checkout/checkout_quote_backend_test.dart test/features/checkout/checkout_quote_ui_test.dart test/features/cart/cart_guest_access_test.dart test/app/bottom_navigation_test.dart
```

Result: **31 passed, 0 failed**: 9 quote backend/model tests, 9 quote widgets, 2 guest-route tests and 11 navigation tests.

Additional command:

```powershell
flutter test --no-pub --reporter expanded C:/Users/Tharun/AppData/Local/Temp/myoon_checkout_contract_reconciliation_test.dart
```

Latest result: **13 passed, 0 failed**: 9 fallback/error-handling safety checks and 4 checks confirming the observed defects. An earlier 12-case probe run is superseded by this 13-case run and is not added to these counts. The temporary test file does not modify or extend the repository's permanent test coverage.

Documentation validation: `scripts/ai/Test-AiSystem.ps1` **PASS** — 20 skills and mirrored hashes matched; required docs, 40 frontmatters and 538 local links passed. This shared-doc/skill validator does not validate financial correctness, automatically validate this root-level report, or substitute for quote tests.

Preservation check: SHA-256 hashes of 30 inspected Checkout implementation/test, routing, proposal 007/010 and versioned migration files matched their pre-audit values. Git staging remained empty. Proposal 010's inspected SHA-256 is `3D8F719703F2F4D1256D81327503040674849063492DE150456B0A6F675EDB6F`; this identifies local source only, not deployed SQL. All pre-existing changes remain uncommitted and preserved.

## 8. Proposed correction file scope — approval required

No changes below were made by this audit.

| Files | Proposed focused correction |
|---|---|
| `lib/features/checkout/domain/checkout_quote_models.dart` | Strict READY parsing/validation, safe unknown diagnostic metadata, included/additional tax distinction, expiry and identity checks |
| `lib/features/checkout/data/supabase_checkout_quote_repository.dart` | Stable sanitized failure messages; enforce returned request/store/address binding; preserve quote/status contract |
| `lib/features/checkout/presentation/providers/checkout_quote_provider.dart` | Retained request identity, expiry/resume/status revalidation, stale-response guards and unavailable/loading behavior |
| `lib/features/checkout/presentation/providers/checkout_draft_provider.dart` | Explicit saved-address UUID and no adaptation of previous/loading/invalid quote |
| `lib/features/checkout/presentation/widgets/checkout_address_section.dart` | Pass saved address identity through existing selection callbacks without design changes |
| `lib/features/checkout/domain/checkout_models.dart` | Validate authoritative server-total reconciliation as needed, preserving legacy preview semantics |
| `supabase/proposals/010_checkout_quotes.sql` | Local-only request-conflict/replay and complete dependency invalidation correction; no deployment or versioned migration |
| `supabase/tests/checkout_quotes_local_only.sql` | Conflict, supersession, dependency/ABA and lifecycle regression assertions |
| `supabase/tests/checkout_quotes_run_local_only.ps1` | Extend genuinely overlapping local dependency races and accurately label concurrency evidence |
| `test/features/checkout/checkout_quote_backend_test.dart`, `test/features/checkout/checkout_quote_ui_test.dart` | Permanent wire-status/fallback, SQL-payload pricing, malformed READY and real-controller lifecycle/identity/retry regressions |
| `docs/MYOON_CHECKOUT_STAGE2_LOCAL_IMPLEMENTATION.md`, `docs/MYOON_CHECKOUT_STAGE2_EMULATOR_ACCEPTANCE.md` | Reconcile actual statuses/reasons, security/lifecycle claims, evidence and palette wording |

No automatic enum expansion, UI redesign, backend deployment or Stage 3 work is recommended. Current runtime status mapping itself passes; the full authoritative pricing/lifecycle contract fails. Owner approval is required before making the scoped corrections and rerunning the affected local suites.
