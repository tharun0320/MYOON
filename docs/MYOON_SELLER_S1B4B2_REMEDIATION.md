# MYOON Seller Portal — Stage S1B-4B-2 Acceptance Remediation

**Date:** 2026-11-13 · **Input:** [independent review](MYOON_SELLER_S1B4B2_INDEPENDENT_REVIEW.md) (HOLD: H1, H2, M1–M4, L1, L2), kept unchanged as audit evidence.
**Rule applied:** the source code and the deployed migrations are authoritative for existing behaviour. No SQL is changed.

## 1. Discrepancies found before coding

### 1.1 Findings: all eight reproduce against the source

| Finding | Reproduces? | Evidence in source |
|---|---|---|
| H1 new-application navigation | **Yes** | `ApplyPage.tsx` `goTo()` deletes `new` from the URL; the gate then shows the rejected or withdrawn record |
| H2 hidden GSTIN | **Yes** | `BusinessStep` unmounts the GSTIN field for `unregistered` without clearing `content.gstin`; `focusField('gstin')` finds nothing |
| M1 latest and uniqueness | **Yes** | `latestFor()` uses a strict `>` on `createdAt`; creation checks only the latest record |
| M2 address length | **Yes** | `stores.address` is `char_length(address) <= 240` (deployed `20261104060738_home_catalog.sql:57`); application fields allow 200 + 200 + 100 + state + PIN |
| M3 error summary | **Yes** | `goTo()` always clears the summary, and the step-heading focus effect competes with the field focus |
| M4 first-save conflict | **Yes** | `describeApplicationError` treats only `REVISION_MISMATCH` as a conflict |
| L1 GSTIN checksum | **Yes** | Deployed `checkout_private.validate_gstin` (`20261109122703_checkout_quotes.sql:387–416`) checks a mod-36 check digit; the contract checks only the pattern |
| L2 in-flight dedupe | **Partly** | No in-flight map, and `withdraw` skips the existing-seller check. In practice an identical or conflicting concurrent request id already resolved deterministically, because every mutation runs synchronously after the simulated latency. Hardened anyway as requested |

### 1.2 Places where the review describes something the code does not contain

| Review statement | Actual (source and SQL) |
|---|---|
| Six steps (`boutique, contact, business, pickup, operations, review`) | **Five**: `boutique, contact, business, branding, review` (`APPLICATION_STEPS`) |
| Statuses include `under_review` | `draft, submitted, changes_requested, approved, rejected, withdrawn` (matches `SellerContextSchema` and S0) |
| Fashion groups `women/men/kids`, column `stores.primary_group` | No such column. Deployed `stores.fashion_groups text[]` takes values from `categories.fashion_group`: `womenswear, menswear, streetwear, footwear, luxury, accessories` |
| Store statuses `pending/approved/rejected/suspended` | Deployed check: `draft, pending, approved, suspended` |
| Taxpayer type `ecommerce_exempt` | Deployed check: `regular, composition, unregistered, sez` |
| `stores.description <= 500` | Deployed: `<= 2000` |
| RPC `seller_application_save_draft`, catalog `status: 'proposed'` | RPCs `seller_application_get`, `_save`, `_submit`, `_withdraw`; catalog field `stage: 'proposed_s0'` |
| Error codes `ALREADY_HAS_STORE`, `IDEMPOTENCY_CONFLICT`, `INVALID_APPLICATION_TRANSITION`, `FORBIDDEN` | `EXISTING_SELLER`, `IDEMPOTENCY_KEY_REUSED`, `APPLICATION_UNDER_REVIEW` / `APPLICATION_FINALIZED`, and not-found for another applicant |
| PAN-substring and Indian-mobile normalisation checks | Not implemented. The contract checks the GSTIN pattern and state, and the phone via the S1B-4A `isValidContactPhone` |
| Withdraw reason 5–500 characters, required | Optional, up to 500 |
| Personas "Meera Nair", "Zoya Ansari", `devfx-ananya` and others | Personas are `newcomer`, `applicant-draft`, `applicant`, `applicant-changes`, `applicant-rejected`, `approved-owner`, `owner-multi`, `staff-single`, with synthetic `Fixture …` names |
| Signed-out redirect to `/login?next=` | `/sign-in` (S1A `RequireSession`) |
| Wizard key `${userId}:${dataState}:${reloadToken}`; persona switch calls `queryClient.clear()` | The key is `reloadToken`. Sign-out clears the cache; the data-state switch invalidates. Isolation holds because query keys contain the user id |
| Example GSTINs `08AABCD2345E1Z7`, `27AABCU9603R1ZM` | Seed GSTINs were `33FIXWV1234F1Z5`, `33SAFFS1234S1Z9`, `07NORTH1234N1Z3` and `33KALAM1234K1Z2` (format-valid, checksum-invalid, so L1 applies to them) |

These differences do not change any finding. They are recorded so nobody works from the wrong vocabulary.

### 1.3 Discrepancies in my own S1B-4B-2 documents

- The design summary said content "may be partial but every value present must be well formed". That stays true, but well-formed now also includes the GSTIN check digit and the 240-character address. The design summary has been updated.
- The design summary listed "unknown keys refused" and "one live application". Uniqueness was enforced only against the latest record (M1). The fix scans every record of the applicant.

## 2. Fixes

| Finding | Fix | Where |
|---|---|---|
| **H1** New application after a rejection or withdrawal | Step navigation no longer removes `new=1`, so the wizard stays in new-application mode on every step and unsaved answers survive Next, Back and the step buttons. The wizard accepts only an editable record (`draft` or `changes_requested`); a rejected or withdrawn record can never receive edits. The first save creates a new draft (`applicationId: null`). Once the draft exists, the page continues on it without remounting. | `ApplyPage.tsx` (`goTo`, wizard `application` guard) |
| **H2** GST registration switch | Choosing "Not registered for GST" clears `gstin` in the same change, keeping legal name, business type and registration number. The GSTIN field is shown whenever it holds a value, so an error always has a visible field and its summary link focuses it. Server-side, a GSTIN with `unregistered` is refused in drafts as well as on submit. | `ApplicationStepFields.tsx` (`BusinessStep`), `seller-application.ts` |
| **M1** Latest application and uniqueness | Records carry an insertion sequence. The current application is the live one (there is at most one); otherwise the newest by `createdAt` with the sequence as tie-breaker. Creating a draft scans every record of the applicant: any live record → `LIVE_APPLICATION_EXISTS`, any approved → `ALREADY_APPROVED`. Rejected and withdrawn records are kept unchanged. | `fixtures/applications.ts` (`latestFor`, `save`) |
| **M2** Store address length | `formatStoreAddress()` builds the one string approval writes to `public.stores.address` ("line 1, line 2, city, State PIN"). `STORE_ADDRESS_MAX = 240` comes from the deployed check. Drafts and submissions over the limit get a field-level issue on Area or landmark (when filled) or the street line, and the contact step shows a live "Full store address: N of 240 characters". No SQL changed. | `seller-application.ts`, `ApplicationStepFields.tsx` (`AddressLength`) |
| **M3** Error summary and focus | An error link goes to its step without clearing the summary, so the field keeps its inline error and `aria-invalid`. A single step-change effect focuses either the requested field or the heading, never both. An error clears only when an edit makes the same rule stop reporting it. The summary takes focus once per failed attempt, not on every keystroke. | `ApplyPage.tsx` (`openIssue`, `pendingFocus`, `update`, `summaryAttempt`) |
| **M4** First-save conflict | `LIVE_APPLICATION_EXISTS` is a recoverable conflict, the same as `REVISION_MISMATCH`. It shows "Load the latest saved version" and keeps the seller's unsaved answers on screen until they choose to load. After loading, the wizard continues on the other view's draft with its revision, and the next save succeeds. | `application-labels.ts` |
| **L1** GSTIN check digit | `gstinCheckCharacter()` and `isFormatValidGstin()` reproduce the deployed `checkout_private.validate_gstin` exactly (verified against the published sample `27AAPFU0939F1ZV`). A checksum-invalid GSTIN is refused in drafts and submissions with its own message. "Not verified" still applies to every applicant GSTIN, because format-valid is not verified. Synthetic seed GSTINs now carry correct check digits. | `seller-application.ts`, `application-seed.ts`, `store-seed.ts` (Kalam Craft House only) |
| **L2** Concurrent mutations | One runner, `mutate()`, keys every mutation by caller, operation and request id. The check happens before the simulated wait: an identical in-flight request shares the same promise, and a different payload under the same key is refused at once with `IDEMPOTENCY_KEY_REUSED`. Fingerprints cover the whole payload and the expected revision. The session must still be the same caller when the call runs. `withdraw` now applies the existing-seller check like save and submit. | `fixtures/applications.ts` |

## 3. Exact changed files

**Contracts**
- `packages/contracts/src/domain/seller-application.ts`: checksum, address helper and limit; draft-mode GSTIN rules
- `packages/contracts/test/seller-application.test.ts`: 5 new tests, checksum-valid vectors

**Seller portal**
- `seller_portal/src/fixtures/applications.ts`: M1 and L2
- `seller_portal/src/fixtures/application-seed.ts`: checksum-valid GSTINs
- `seller_portal/src/fixtures/store-seed.ts`: the Kalam Craft House GSTIN only
- `seller_portal/src/fixtures/applications.test.ts`: 9 new tests; two withdraw expectations updated for the new existing-seller check
- `seller_portal/src/features/onboarding/presentation/ApplyPage.tsx`: H1 and M3
- `seller_portal/src/features/onboarding/presentation/ApplicationStepFields.tsx`: H2, M2 readout
- `seller_portal/src/features/onboarding/presentation/application-labels.ts`: M4
- `seller_portal/src/features/onboarding/presentation/onboarding.test.tsx`: 10 new tests, checksum-valid vector
- `seller_portal/e2e/onboarding.spec.ts`: 4 new tests, checksum-valid vector
- `seller_portal/e2e/a11y.spec.ts`: 1 new audit

**Docs**
- this file
- `MYOON_SELLER_S1B4B2_ONBOARDING_DESIGN.md`
- `MYOON_SELLER_S1B4B2_ONBOARDING.md`
- `docs/screenshots/s1b4b2/` (42 regenerated)

**Not changed:** SQL, `customer_app`, `admin_panel`, the recovery copy, and the other stages' store-seed GSTINs (outside onboarding; see section 6).

## 4. New regression tests

| Layer | Tests | Covers |
|---|---|---|
| Contracts | 5 | Check-digit vectors (valid, invalid, case), checksum message in draft and submit, draft contradiction, `formatStoreAddress`, 240-character limit (over, and exactly at) |
| Fixture repository | 9 | Fixed-clock withdraw then new draft (current = new draft; a third draft refused; withdrawn record unchanged); concurrent first drafts (exactly one); identical concurrent saves share one result while a conflicting payload is refused; concurrent submit and withdraw write one history entry each; reviewer approval during an applicant withdrawal (one outcome); operation-scoped request ids; session change mid-flight; server refusal of H2, L1 and M2 payloads; "not registered" keeps other tax answers |
| Components | 10 | H1 full reapplication without saving and with a first save; H1 after a withdrawal; H2 clear-on-switch and saved payload; H2 visible leftover GSTIN with a focused error link; L1 message; M2 readout and field error; M3 cross-step link (focus, `aria-invalid`, inline error, clears on fix); M3 one focus per attempt; M4 first-save conflict → load → save |
| Browser, × 3 widths | 4 + 1 audit | H1 full reapplication to submission; H2 and L1; M2 at 360 px with no overflow; M3 keyboard-only from the summary to the field; axe audits of the error-link destination, the address-length error and the check-digit error |

M4 is tested at repository and component level. Two real browser tabs do not share fixture memory (each page load has its own in-memory backend), so a true two-tab browser test is not possible in fixture mode.

## 5. Test-count reconciliation

| Suite | Before remediation | After | Change |
|---|---|---|---|
| Contracts | 106 | **111** | +5 |
| Portal (Vitest) | 273 | **292** | +19 (9 fixture + 10 component) |
| Playwright, non-screenshot | 204 (68 × 3) | **219 (73 × 3)** | +15 (onboarding +4, a11y +1, × 3) |

**Per spec, after:**

| Spec | Tests × 3 |
|---|---|
| a11y | 11 → 33 |
| inventory-review-fixes | 9 → 27 |
| inventory | 7 → 21 |
| navigation | 7 → 21 |
| onboarding | 13 → 39 |
| orders | 10 → 30 |
| products | 6 → 18 |
| store | 7 → 21 |
| team | 3 → 9 |

The review's table split navigation and store as 9 and 5. The specs actually hold 7 and 7, and the totals agree (68). No test was removed or skipped. Two expectations changed on purpose: withdraw by an account with a store now returns `EXISTING_SELLER` (the L2 requirement).

## 6. Verification

| Check | Result |
|---|---|
| `npm run verify:seller` | Exit 0 |
| Contracts typecheck + tests | 111/111 |
| Portal typecheck, ESLint `--max-warnings 0`, Vitest | Clean, clean, 292/292 |
| Vite production fixture build | Main chunk 250.13 kB (77.70 kB gzip); apply chunk 19.46 kB |
| Bundle scan | 49 files, 0 findings |
| Playwright (all previous stages and onboarding, axe WCAG 2.1 AA, 360/768/1280) | **219/219**, 0 flaky, 0 failed |
| Onboarding screenshots | 6 spec runs, 42 files regenerated in `docs/screenshots/s1b4b2/` |

## 7. Remaining SQL and backend blockers (unchanged by this remediation)

1. Proposal 025's application part is not written: the `seller_applications` table with a partial unique index on live statuses, the four `seller_application_*` RPCs with the rules above, and `seller_context()` returning the latest application.
2. The admin decision `admin_seller_applications_decide` (Proposal 030) is not written. It must create the store (`status = 'pending'`) with `address = formatStoreAddress(...)` (at most 240), the owner `store_staff` row and an unverified tax profile in one transaction.
3. The server must reuse the deployed `checkout_private.validate_gstin` for applications, so browser and server stay in parity.
4. The other stages' synthetic store-seed GSTINs (`33AABCI1234F1Z5`, `33AAACK9876P1Z2`, `33AABCS5544R1Z8`, `33AABCM3322D1Z4`) are format-valid but fail the deployed check digit. They are display-only fixtures outside onboarding and were left untouched; correcting them is a small follow-up if Store Management should mirror checkout's validation.
5. Owner decisions still open: a second store for existing sellers, reapplication cooldowns, KYC documents, payout details and commission terms.

## 8. Recommendation

**APPROVE**, subject to owner review. All eight findings are fixed, each has permanent regression tests at the right layers, and every suite passes, with 219/219 browser runs and no flakes. The original HOLD review is preserved unchanged as audit evidence.
