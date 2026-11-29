# MYOON Seller Portal — Stage S1B-4B-2: Seller Registration & Onboarding Report

**Stage:** S1B-4B-2 · **Date:** 2026-11-13 · **Status:** Independent review returned HOLD (H1, H2, M1–M4, L1, L2). All eight are fixed; see [remediation](MYOON_SELLER_S1B4B2_REMEDIATION.md). Waiting for owner acceptance.
**Design summary:** [MYOON_SELLER_S1B4B2_ONBOARDING_DESIGN.md](MYOON_SELLER_S1B4B2_ONBOARDING_DESIGN.md). It separates deployed SQL, local-only SQL and proposed contracts.

Everything runs on synthetic fixtures:
- no hosted Supabase connection and no SQL changes
- no uploads, geocoding, contact verification or emails
- `customer_app`, `admin_panel` and the recovery copy are untouched
- nothing is committed or pushed, and the UI/UX redesign has not started

## 1. Deliverables

| # | Deliverable | Where |
|---|---|---|
| 1 | Onboarding design summary | `docs/MYOON_SELLER_S1B4B2_ONBOARDING_DESIGN.md` |
| 2 | Multi-step application | `seller_portal/src/features/onboarding/presentation/ApplyPage.tsx`, `ApplicationStepFields.tsx` |
| 3 | Status tracking | `ApplicationStatusPage.tsx` |
| 4 | Proposed typed contracts | `packages/contracts/src/domain/seller-application.ts`, `rpc/seller-application.ts` |
| 5 | Synthetic application repository | `seller_portal/src/fixtures/applications.ts`, `application-seed.ts` |
| 6 | Security and concurrency tests | `fixtures/applications.test.ts` (19), `onboarding.test.tsx` (16), `e2e/onboarding.spec.ts` (9 × 3) |
| 7 | Responsive screenshots | `docs/screenshots/s1b4b2/` (42) |
| 8 | Test results | Section 5 |
| 9 | Backend requirements and gaps | Section 6 |
| 10 | This report | — |

## 2. What was built

### `/apply`: a five-step application

The steps are: Your boutique → Contact and address → Business and tax → Logo and cover → Review and submit.

- **Navigation and validation:**
  - A progress indicator with clickable steps and `aria-current="step"`. On phones, steps that aren't current collapse to their numbers.
  - Back and Next. Next validates the current step and shows an error summary that takes focus; each item focuses its field.
  - Focus moves to the step heading on every step change. Pressing Enter submits the step.
- **Saving:**
  - Save draft on every step. Partial drafts are allowed, but present values must be well formed.
  - A saved-state line shows either "All changes saved" or "You have unsaved changes".
  - A draft resumes at its first incomplete step. `?step=` links are used by "Fix" links.
- **Fields:**
  - Boutique name, speciality, the fashion groups from deployed `categories.fashion_group`, and a description.
  - Contact person, email and phone, and the address. The state list uses GST state codes, so the address state and GSTIN state can be checked against each other.
  - Legal and trade name, business type, registration number, GST registration type and GSTIN. The GSTIN field is hidden for unregistered businesses.
  - Logo and cover placeholders with a preview card.
- **No false verification:** a map-location notice, and a documents notice saying nothing is uploaded. An entered GSTIN always shows "Not verified".
- **Review step:** shows every answer and what still needs attention, the reviewer's notes per field, a required declaration, and Submit (or Resubmit after changes were requested).
- **Gates:**
  - An account that already manages stores sees a notice instead of the form.
  - Submitted, approved, rejected and withdrawn applications show a summary and a link to the status page.
  - "Start a new application" appears after a rejection or withdrawal.
- **States:** loading, error with retry, and conflict, with "Load the latest saved version". Unsaved edits are kept until the seller chooses to reload.
- **Signed-in bar:** both onboarding pages show who is signed in, with Sign out. Before this, an applicant could not sign out.

### `/apply/status`

- **Status card:** uses application wording ("Under review", "Changes requested", "Application approved", "Not approved", "Withdrawn"), deliberately different from store status words. It also shows the started, submitted and decided dates, and GSTIN and map location as "Not verified".
- **Reviewer feedback:** the message, plus each correction with a "Fix …" link to the right step.
- **History:** a timeline of what you and the MYOON team did.
- **Actions:**
  - continue or make changes
  - withdraw, from a focus-trapped dialog
  - start a new application
- **Approved application:** shows the store it created. That store's own status is "Awaiting approval", shown as separate from the application, with "Open Kalam Craft House". If the approval happened inside this preview, a labelled notice says no store was created.

## 3. Workflow and security (fixture enforces the proposed server rules)

| Rule | Result |
|---|---|
| One live application per applicant | `LIVE_APPLICATION_EXISTS` |
| No application for an account that already belongs to a store | `EXISTING_SELLER` (proposed; owner decision pending) |
| A new application after approval | `ALREADY_APPROVED` |
| Editing while under review | `APPLICATION_UNDER_REVIEW` |
| Editing or withdrawing a final application | `APPLICATION_FINALIZED` |
| Incomplete submission | `APPLICATION_INCOMPLETE` (the same `applicationContentIssues` runs in browser and server) |
| Setting status, verification, reviewer or store fields | Strict schema → `READ_ONLY_FIELD` |
| Another applicant's application | Not found; no RPC takes an applicant id |
| Stale revision | `REVISION_MISMATCH`, with the conflict alert kept on screen |
| Retried request | Same answer (request ids are scoped to the caller, and the fingerprint includes the expected revision); a reused id with different content → `IDEMPOTENCY_KEY_REUSED` |
| Self-approval | Impossible. Only the fixture-only `applicationReviewer` (standing in for the admin-side `admin_seller_applications_decide`) decides, and only on submitted applications |
| Account isolation | Query key `['application', userId]`, sign-out clears the cache, and the context summary is read from the application record |

Browser-tested behaviour:
- Two concurrent saves on one revision → exactly one wins.
- Identical concurrent saves → one record.
- Submitting twice → one history entry.
- A newcomer's draft never appears after signing in as another applicant.

## 4. Personas (synthetic)

- **Existing personas:**
  - New account (no application)
  - Applicant awaiting review (submitted)
  - Owner of several stores (existing seller)
  - Counter staff (unrelated account)
- **New personas:**
  - Applicant with a saved draft
  - Applicant asked for changes (two field corrections)
  - Applicant not approved (reason given)
  - Newly approved boutique owner: application approved, owner of the new pending store "Kalam Craft House" (`devfx-kalam-craft-house`), added to the store and team seeds so Store Management and Team Management work for it

All emails use `.invalid`, phone numbers are `+1000…` placeholders, and GSTINs are format-valid synthetic values.

## 5. Verification

| Check | Result |
|---|---|
| `npm run verify:seller` | Exit 0 |
| Contracts typecheck + tests | **106/106** (+14 application tests) |
| Portal typecheck, ESLint (0 warnings), Vitest | **273/273** (+19 fixture rules, +16 screens) |
| Vite production fixture build | Main chunk 250.13 kB (77.71 kB gzip). The apply chunk is 18.76 kB and the status chunk 7.07 kB. Fixtures load lazily (111.65 kB). |
| Bundle scan | 49 files, 0 findings |
| Playwright, all previous stages plus onboarding, at 360/768/1280 | **204/204** (68 tests × 3) |
| Axe WCAG 2.1 A/AA | Included above. The new audit covers every wizard step, the error summary, corrections, the withdraw dialog, and the changes-requested and rejected states. |
| Screenshot specs | S1B-4B-2: 42 files. S1A: 34 regenerated (sign-in persona list and application pages changed). |
| `npm audit` | Unchanged: 10 moderate (ESLint toolchain), 0 high or critical. No dependency changes. |

**Defects found and fixed during the stage:**
- **Phone overflow:** the progress bar caused 6–22 px of horizontal overflow at 360 px. Visually hidden step titles escaped the scroll container; positioning the steps and letting the current step wrap fixed it.
- **Lost edits:** a background re-read after a conflict would have reset the form. The wizard now remounts only when the seller chooses "Load the latest saved version".

**Earlier-stage tests updated on purpose:**
- `app.test.tsx`: the sign-in persona count went from 4 to 8, and the "Under review" text now appears in both the badge and the history.
- `navigation.spec.ts`: the same "Under review" change.

## 6. Backend requirements and remaining gaps

1. **Write Proposal 025's application part:**
   - the `seller_applications` table (unique live application per applicant, select own only)
   - `seller_application_get`, `_save`, `_submit` and `_withdraw` with the rules in section 3, including request ids and compare-and-set
   - `seller_context()` returning the latest application
2. **Admin decision RPC:** `admin_seller_applications_decide` (Proposal 030). Approval should create the `stores` row with status `pending`, the owner `store_staff` row and an unverified `store_tax_profiles` row in one transaction (S0 §5 row 2), with a mandatory reason for reject and request-changes.
3. **Columns not in deployed SQL:**
   - application-only fields: business type, registration number, contact person
   - contact email and phone, which are Proposal 026 columns not yet on `stores`
   - logo and cover, which wait for the media pipeline (Proposal 028)
4. **Owner decisions needed:**
   - whether existing sellers may apply for a second store (currently refused)
   - whether a new application is allowed after approval (currently refused)
   - whether a launch-area rule applies (only used as rejection text)
5. **Verification:** GSTIN, document and map-location verification are admin-side and not designed. Nothing the applicant enters is ever marked verified.
6. **Preview limits:**
   - application data lives in tab memory and resets on reload
   - an approval made inside the preview does not create a store or membership; only the pre-seeded "Newly approved boutique owner" shows that state
7. **Not yet done:** no manual screen-reader pass.

## 7. After the acceptance remediation

The independent review ([MYOON_SELLER_S1B4B2_INDEPENDENT_REVIEW.md](MYOON_SELLER_S1B4B2_INDEPENDENT_REVIEW.md), kept as audit evidence) found eight defects. All are fixed and covered by tests.

| Suite | Section 5 above | After remediation |
|---|---|---|
| Contracts | 106 | **111** |
| Portal (Vitest) | 273 | **292** |
| Playwright, non-screenshot | 204 | **219** (73 × 3, 0 flaky) |

The fixes, the exact changed files and the test reconciliation are in [MYOON_SELLER_S1B4B2_REMEDIATION.md](MYOON_SELLER_S1B4B2_REMEDIATION.md).

**STOP after S1B-4B-2 remediation. Waiting for owner acceptance before the redesign phase or the Admin Dashboard.**
