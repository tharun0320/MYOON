# MYOON Seller Portal — Stage S1B-4B-2 Independent Acceptance Review
## Seller Registration & Onboarding (`/apply` & `/apply/status`)

- **Review Date:** 2026-11-13
- **Stage Audited:** S1B-4B-2 — Seller Registration & Onboarding
- **Scope:** `packages/contracts`, `seller_portal`, `docs/MYOON_SELLER_S1B4B2_ONBOARDING_DESIGN.md`, `docs/MYOON_SELLER_S1B4B2_ONBOARDING.md`, and read-only comparison against deployed Customer App SQL (`customer_app/supabase/migrations/*`)
- **Review Mode:** Independent, adversarial, READ-ONLY acceptance audit
- **Final Recommendation:** **HOLD** (2 High, 4 Medium, 2 Low findings)

---

## 1. Executive Summary & PASS/FAIL Matrix by Category

Stage S1B-4B-2 introduces a dedicated seller onboarding domain (`@myoon/contracts` schemas + proposed `seller_application_*` RPC contracts, synthetic fixture repository in `seller_portal/src/fixtures/applications.ts`, and `/apply` + `/apply/status` UI routes). All existing automated checks pass (`106/106` contract tests, `273/273` Seller Portal unit/component tests, `204/204` non-screenshot Playwright E2E and Axe WCAG 2.1 AA checks across `mobile-360`, `tablet-768`, and `desktop-1280`, 0 ESLint warnings, and `scan:bundle` clean across 49 build outputs).

However, adversarial code and state-machine inspection uncovered **two High-severity functional defects** and **four Medium-severity defects** that were not caught by the existing test suite:

1. **H1 (High — Re-application Flow Broken on Step Navigation):** When a `rejected` or `withdrawn` applicant starts a new application (`/apply?new=1`), fills Step 1 (`Your boutique`), and clicks **Next** (or any step button) before manually saving a draft, `goTo()` strips `?new=1` from the URL (`ApplyPage.tsx:186`). On re-render, `startNew` evaluates to `false` while `application.data` is still the `rejected`/`withdrawn` record, causing `ApplyPage` (`ApplyPage.tsx:103`) to immediately unmount `<ApplicationWizard>`, destroy all unsaved Step 1 inputs, and bounce the user to the locked `"Not approved / Withdrawn"` gate screen.
2. **H2 (High — Unregistered GST Validation Deadlock & Broken Focus):** In `BusinessStep` (`ApplicationStepFields.tsx:268-297`), switching `taxpayerType` to `"Not registered for GST"` (`unregistered`) hides the `[name="gstin"]` input from the DOM without clearing `content.gstin`. If the user previously typed any GSTIN (or loaded a draft with one), validation fails on Step 3 `Next` (`'Remove the GSTIN or choose a GST-registered type.'`) or `Save draft` (if malformed), displaying an error banner whose link calls `focusField('gstin')` on a non-existent DOM node with no way for the user to clear the hidden field unless they switch back to a registered taxpayer type first.

| Task # | Audit Category | Verdict | Summary of Findings |
| :--- | :--- | :---: | :--- |
| **Task 1** | Contract and Database Alignment | **FAIL (Medium / Low)** | Store ID (`text`), fashion groups (`women`/`men`/`kids`), taxpayer types, state code (`01`–`38`), and separate application vs. store status vocabularies align with deployed SQL. However, combined address fields (`addressLine1` 200 + `addressLine2` 200 + `city` 100 + state + `postalCode` 6) can exceed `public.stores.address CHECK (char_length(address) <= 240)` (**M2**), and `GSTIN_PATTERN` omits the 15th-character Luhn mod-36 check digit enforced by `checkout_private.validate_gstin` (**L1**). |
| **Task 2** | Application State Machine | **FAIL (High / Medium)** | Server-side transitions (`draft -> submitted -> under_review -> changes_requested / approved / rejected`, `withdrawn`) and immutability of submitted/terminal records are enforced in `applications.ts`. However, starting a new application after `rejected`/`withdrawn` (`/apply?new=1`) breaks on clicking `Next` (**H1**), and `latestFor()` / `save(applicationId: null)` fail when a new draft is created within the same timestamp as a withdrawn/rejected record (**M1**). |
| **Task 3** | Multi-Step Wizard & Field Validation | **FAIL (High / Medium)** | Step validation, draft partial saves, submit full validation, Indian phone normalization, email, PIN (`^[1-9][0-9]{5}$`), PAN, and GSTIN state-prefix matching work as designed, **except**: selecting `unregistered` hides `gstin` without clearing it, trapping the user (**H2**), and clicking a cross-step error summary link from `Review and submit` calls `goTo()`, which clears `summary` (`setSummary([])`) and removes inline field errors on the destination step (**M3**). |
| **Task 4** | Authorization and Isolation | **PASS** | Unauthenticated users are redirected to `/login?next=...` and refused at repository level (`UNAUTHENTICATED`). Existing store owners (`devfx-ananya`, `devfx-vikram`), managers (`devfx-priya`), and staff (`devfx-karthik`) are blocked from `/apply` and `/apply/status` and refused by `save`/`submit` with `ALREADY_HAS_STORE` (minor gap on `withdraw` noted in **L2**). Applicant accounts (`devfx-newcomer`, `devfx-applicant-*`) cannot access `/s/:storeId/*` or `/select-store`. |
| **Task 5** | Approval-to-Store Handoff | **PASS** | Approved applicant `devfx-applicant-approved` (Zoya Ansari) receives atomic store `devfx-kalam-craft-house` (`status: 'pending'`, `isActive: false`, `productCount: 0`), active `owner` membership in `team-seed.ts`, and `pending_approval` profile in `store-seed.ts`. Can access `/s/devfx-kalam-craft-house` across Dashboard, Products (draft creation allowed; listing/publishing blocked while store is `pending`), Inventory, Orders, Store, and Team. |
| **Task 6** | Concurrency, Idempotency & Revision Safety | **FAIL (Medium / Low)** | Request-ID + JSON payload fingerprinting prevents duplicate drafts/submissions and rejects reused `requestId`s with different payloads (`IDEMPOTENCY_CONFLICT`). Stale `expectedRevision` raises `REVISION_MISMATCH` and preserves unsaved edits. However, when a first-time save (`applicationId: null`) collides with a draft created in another tab (`LIVE_APPLICATION_EXISTS`), `describeApplicationError` sets `conflict: false`, hiding the `"Load the latest saved version"` recovery action (**M4**). Also, `applications.ts` lacks pre-`await` in-flight mutation deduplication (**L2**). |
| **Task 7** | Cache & Persona Switching | **PASS** | `switchPersona` and `setDataState` in `FixtureBanner.tsx` call `queryClient.clear()`, and `ApplyPage` keys `<ApplicationWizard>` by `${session.data.userId}:${dataState}:${reloadToken}`. Switching between `devfx-newcomer`, `devfx-applicant-draft`, `devfx-applicant-changes`, `devfx-applicant-submitted`, `devfx-applicant-approved`, and `devfx-ananya` never leaks draft inputs, review notes, or store context across accounts. |
| **Task 8** | Accessibility, Responsive Layout & Design Compliance | **PASS (with M3/H2 caveats)** | Zero Axe WCAG 2.1 AA violations across all 6 wizard steps, error summary, status states, and withdraw confirmation modal at `360×800`, `768×1024`, and `1280×800`. Withdraw dialog uses `useDialogFocus` (`role="dialog"`, `aria-modal="true"`, Escape close, focus restoration). Visual styling reuses existing Seller Portal tokens and components without introducing a redesign. |
| **Task 9** | Automated Verification Suite | **PASS** | `npm run verify:seller` passed (`106/106` contract tests, `273/273` portal Vitest tests, 0 TypeScript/ESLint issues, `scan:bundle` clean on 49 files). Non-screenshot Playwright E2E + Axe suite passed `204/204` (`68` tests × `3` viewports). Existing screenshots were not touched. |
| **Task 10** | Review Deliverable & Production Readiness Audit | **COMPLETE** | SQL vs. fixture gaps, production blockers, and open business policy decisions are documented in Sections 5 and 6 below. |

---

## 2. Detailed Findings (High, Medium, Low)

### High Severity Findings

#### H1 — Starting a new application after `rejected` or `withdrawn` (`/apply?new=1`) ejects the applicant from the wizard and destroys unsaved Step 1 inputs when clicking `Next` or a step button

- **Severity:** High (Blocks normal multi-step completion of a re-application unless the user happens to click `Save draft` on Step 1 before clicking `Next`)
- **Locations:**
  - [ApplyPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/ApplyPage.tsx#L102-L123)
  - [ApplyPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/ApplyPage.tsx#L183-L189)
- **Root Cause:**
  1. In `ApplyPage` ([ApplyPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/ApplyPage.tsx#L102-L103)), the guard that decides whether to show the wizard or the locked terminal-status notice is:
     ```ts
     const startNew = params.get('new') === '1' && current !== null && (current.status === 'rejected' || current.status === 'withdrawn');
     if (current !== null && !isEditableApplication(current.status) && !startNew) {
       return ( /* "See application status / Start a new application" notice */ );
     }
     ```
  2. When a `rejected` or `withdrawn` applicant visits `/apply?new=1`, `startNew` is `true`, so `<ApplicationWizard startNew={startNew} ... />` mounts with an empty `saved` draft (`id: null`, `status: 'draft'`).
  3. On Step 1 (`Your boutique`), clicking **Next** runs `handleNext()` ([ApplyPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/ApplyPage.tsx#L254-L263)), which validates Step 1 locally in memory (without calling `saveMutation`) and calls `goTo('contact')`.
  4. `goTo(next)` ([ApplyPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/ApplyPage.tsx#L183-L189)) executes:
     ```ts
     const nextParams = new URLSearchParams(params);
     nextParams.set('step', next);
     nextParams.delete('new');
     setParams(nextParams);
     ```
  5. Deleting `'new'` from `searchParams` while `application.data` (`current`) is still the server's `rejected` or `withdrawn` record causes `startNew` to become `false` on the very next render (`URL: /apply?step=contact`). `ApplyPage` immediately hits `if (current !== null && !isEditableApplication(current.status) && !startNew)`, unmounts `<ApplicationWizard>`, loses everything the applicant typed in Step 1, and renders the `"Not approved / Withdrawn — See application status"` gate screen.
  6. Note why existing tests missed this: `onboarding.test.tsx` ([onboarding.test.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/onboarding.test.tsx#L211-L217)) clicked `Save draft` on Step 1 before navigating steps, and `e2e/onboarding.spec.ts` ([onboarding.spec.ts](file:///C:/Users/Tharun/MYOON/seller_portal/e2e/onboarding.spec.ts#L96-L99)) stopped as soon as Step 1 rendered at `/apply?new=1`.
- **Reproduction Steps:**
  1. Sign in as `devfx-applicant-rejected` (`Vikram Sethi (Rejected)`) or withdraw an application as `devfx-applicant-submitted`.
  2. On `/apply/status`, click **Start a new application** (navigates to `/apply?new=1`).
  3. Fill valid Step 1 fields (`Boutique or brand name`, `What you sell`, `Women`, `Surat`).
  4. Click **Next** (or click step `2. Contact` in the step bar).
  5. **Observed:** The wizard disappears, unsaved Step 1 data is lost, and the page displays `"Not approved — This application cannot be edited here"` with buttons to `See application status` or `Start a new application`.
  6. **Expected:** The wizard remains in new-application mode across all steps (`boutique -> contact -> business -> pickup -> operations -> review`) until a new draft is saved or submitted to the backend.

---

#### H2 — Selecting `"Not registered for GST"` hides the `GSTIN` input without clearing `content.gstin`, creating an unresolvable validation error and broken error-summary focus

- **Severity:** High (Traps the applicant in a validation failure on Step 3 / Review / Save Draft with no visible input field to fix it)
- **Locations:**
  - [ApplicationStepFields.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/ApplicationStepFields.tsx#L268-L297)
  - [seller-application.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/domain/seller-application.ts#L228)
  - [seller-application.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/domain/seller-application.ts#L261)
  - [ApplyPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/ApplyPage.tsx#L519-L523)
- **Root Cause:**
  1. In `BusinessStep` ([ApplicationStepFields.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/ApplicationStepFields.tsx#L273)), selecting a taxpayer radio option calls `onChange({ taxpayerType: option.value })` without clearing `gstin` when `option.value === 'unregistered'`.
  2. Line 282 conditionally unmounts the GSTIN `<TextField>` whenever `content.taxpayerType === 'unregistered'`:
     ```tsx
     {content.taxpayerType !== 'unregistered' && (
       <TextField label="GSTIN" name="gstin" ... />
     )}
     ```
  3. Meanwhile, `applicationContentIssues` in `@myoon/contracts` enforces two rules on `content.gstin`:
     - On both `'draft'` and `'submit'` ([seller-application.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/domain/seller-application.ts#L228)): if `content.gstin && !GSTIN_PATTERN.test(content.gstin)`, it adds `'Enter a 15-character GSTIN (for example 27AABCU9603R1ZM).'`.
     - On `'submit'` (which is also used by `stepIssues(content, 'business')` when clicking **Next** on Step 3, [seller-application.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/domain/seller-application.ts#L261)): if `content.taxpayerType === 'unregistered' && content.gstin`, it adds `'Remove the GSTIN or choose a GST-registered type.'`.
  4. Consequently, if a seller types any value into `GSTIN` (or edits an existing draft such as `devfx-applicant-draft` that already has `gstin: '08AABCD2345E1Z7'`) and switches `GST registration` to **Not registered for GST**:
     - Clicking **Next** on Step 3 (or **Submit application** on Step 6, or **Save draft** if the GSTIN was partial) fails validation with a `GSTIN` error in `.error-summary`.
     - The `GSTIN` input field is not rendered in the DOM, so no inline field error is visible and the user cannot delete the text.
     - Clicking the error summary button calls `focusField('gstin')` (`document.querySelector('[name="gstin"]')?.focus()`), which silently fails because `[name="gstin"]` is absent from the DOM.
- **Reproduction Steps:**
  1. Sign in as `devfx-applicant-draft` (`Meera Nair (Draft application)`), which has `taxpayerType: 'regular'` and `gstin: '08AABCD2345E1Z7'`.
  2. Navigate to Step 3 (`Business and tax`).
  3. Select **Not registered for GST**. Observe the `GSTIN` field disappears.
  4. Click **Next**.
  5. **Observed:** Error summary appears: `"GSTIN: Remove the GSTIN or choose a GST-registered type."` Clicking the error link does nothing, and there is no `GSTIN` field on screen to clear.
  6. **Expected:** Either selecting `Not registered for GST` clears `gstin: ''` (or `save`/`submit` normalizes `gstin` to `''` when `taxpayerType === 'unregistered'`), or the `GSTIN` input remains visible/clearable whenever `content.gstin` is non-empty.

---

### Medium Severity Findings

#### M1 — `latestFor(userId)` timestamp tie-breaker and `save({ applicationId: null })` return stale `withdrawn`/`rejected` applications and permit duplicate live drafts under identical timestamps

- **Severity:** Medium (Repository state-machine & uniqueness invariant defect under deterministic clocks or rapid sequential operations)
- **Locations:**
  - [applications.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/fixtures/applications.ts#L122-L129)
  - [applications.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/fixtures/applications.ts#L223-L229)
- **Root Cause:**
  1. `latestFor(userId)` ([applications.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/fixtures/applications.ts#L122-L129)) selects the latest application using strict string comparison `record.value.createdAt > latest.value.createdAt` while iterating `records.values()` in insertion order:
     ```ts
     if (!latest || record.value.createdAt > latest.value.createdAt) {
       latest = record;
     }
     ```
  2. When a test or caller uses an injected clock (`createFixtureBackend({ now: () => fixedIso })`) or withdraws a draft and creates a new draft within the same millisecond, the old `withdrawn`/`rejected` record and the newly created `draft` record have identical `createdAt` (or even if `updatedAt` advanced, `latestFor` only compares `createdAt`). Because `>` is strict, `latestFor` keeps the **first** (old `withdrawn`/`rejected`) record instead of the newly inserted `draft`.
  3. Furthermore, `save({ applicationId: null })` ([applications.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/fixtures/applications.ts#L223-L229)) checks only `const latest = latestFor(persona.userId)` to enforce `LIVE_APPLICATION_EXISTS` and `ALREADY_HAS_STORE`:
     - If `latestFor` returns the older `withdrawn` record due to a `createdAt` tie, `isLiveApplication(latest.value.status)` is `false`, allowing the user to create multiple concurrent live `draft` records in `records`!
     - Subsequent calls to `repository.get()` and `contextSummary()` also return the old `withdrawn` record instead of the active `draft`.
- **Reproduction Steps:**
  1. Instantiate `createFixtureBackend({ now: () => new Date('2026-11-12T10:00:00.000Z') })` as `devfx-newcomer`.
  2. Create a draft (`createdAt = T`), withdraw it at `T`, and call `save({ applicationId: null })` at `T` (which creates a second record with `createdAt = T`).
  3. Call `applications.get()`.
  4. **Observed:** `applications.get()` returns the first (`withdrawn`) application instead of the second (`draft`) application, and calling `save({ applicationId: null })` a third time creates yet another live draft instead of throwing `LIVE_APPLICATION_EXISTS`.
  5. **Expected:** `save({ applicationId: null })` must scan all records belonging to `persona.userId` for any live or approved application (mirroring a PostgreSQL partial unique index `WHERE status IN ('draft','submitted','under_review','changes_requested')`), and `latestFor` should prefer live applications and break timestamp ties using insertion order (`>=`).

---

#### M2 — Combined pickup address fields can exceed deployed `public.stores.address CHECK (char_length(address) <= 240)`

- **Severity:** Medium (Contract-to-SQL schema mismatch that will cause atomic store provisioning on approval to fail with a check constraint violation)
- **Locations:**
  - [seller-application.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/domain/seller-application.ts#L8-L9)
  - [seller-application.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/domain/seller-application.ts#L140-L144)
  - [20261104060738_home_catalog.sql](file:///C:/Users/Tharun/MYOON/customer_app/supabase/migrations/20261104060738_home_catalog.sql#L57)
- **Root Cause:**
  1. Deployed `public.stores` ([20261104060738_home_catalog.sql](file:///C:/Users/Tharun/MYOON/customer_app/supabase/migrations/20261104060738_home_catalog.sql#L57)) defines a single `address text not null check (char_length(address) <= 240)` column.
  2. While `seller-application.ts` documents at line 8–9 that field limits follow deployed `public.stores` (`name <= 120`, `description <= 500`, `address <= 240`, `city <= 100`), `ApplicationContentSchema` allows:
     - `addressLine1`: up to `200` chars
     - `addressLine2`: up to `200` chars
     - `city`: up to `100` chars
     - `postalCode`: `6` chars
  3. Neither `ApplicationContentSchema` nor `applicationContentIssues` validates that the formatted store address (or `addressLine1` + `addressLine2` + `city` + `stateCode` + `postalCode`) fits within 240 characters.
- **Reproduction Steps:**
  1. Enter a 180-character `addressLine1` and a 100-character `addressLine2` on Step 4 (`Pickup address`).
  2. `ApplicationContentSchema` and `applicationContentIssues(content, 'submit')` both pass without error.
  3. When an admin approves the application and `admin_review_seller_application` formats the store address into `public.stores.address`, the `INSERT INTO public.stores` fails against `stores_address_check` (`char_length(address) <= 240`).

---

#### M3 — Clicking a cross-step error link in `.error-summary` clears the error state (`setSummary([])`) and races step-heading focus against field focus

- **Severity:** Medium (Validation UX & accessibility defect when navigating from `Review and submit` or cross-step draft errors to an earlier step)
- **Locations:**
  - [ApplyPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/ApplyPage.tsx#L171-L177)
  - [ApplyPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/ApplyPage.tsx#L183-L189)
  - [ApplyPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/ApplyPage.tsx#L343-L348)
- **Root Cause:**
  1. In `ApplicationWizard`, when the seller is on Step 6 (`Review and submit`) and clicks **Submit application** with missing/invalid fields on earlier steps (or clicks **Save draft** when another step has a format error), `summary` is populated with `ApplicationFieldIssue[]` whose `issue.step` points to the offending step (`'boutique'`, `'contact'`, etc.).
  2. Clicking an error link in `.error-summary` ([ApplyPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/ApplyPage.tsx#L343-L348)) executes:
     ```ts
     onClick={() => {
       if (issue.step !== step) {
         goTo(issue.step);
       }
       setTimeout(() => focusField(issue.field), 0);
     }}
     ```
  3. However, `goTo(issue.step)` ([ApplyPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/ApplyPage.tsx#L184)) unconditionally calls `setSummary([])`!
  4. Because `const errors = useMemo(() => toErrors(summary), [summary])` derives inline field error messages and `aria-invalid="true"` from `summary`, clearing `summary` inside `goTo(issue.step)` wipes out both the error summary banner and all inline field error messages on the destination step as soon as the user jumps to it.
- **Reproduction Steps:**
  1. Sign in as `devfx-newcomer`, open `/apply?step=review`, and click **Submit application**.
  2. The error summary lists 13 issues across steps 1–5.
  3. Click the first error link (`"Boutique or brand name: Enter your boutique or brand name (at least 2 characters)."`).
  4. **Observed:** The wizard navigates to Step 1 (`Your boutique`), but the error summary disappears and the `Boutique or brand name` input has no inline error message and `aria-invalid="false"`.
  5. **Expected:** Navigating via an error-summary link should preserve `summary` (or re-scope it to the target step's issues) so the target input remains marked invalid with its inline error explanation visible.

---

#### M4 — First-save conflict (`LIVE_APPLICATION_EXISTS`) in `ApplyPage` does not enable the `"Load the latest saved version"` recovery button

- **Severity:** Medium (Multi-tab conflict recovery defect when two tabs start from `/apply` before the first draft is saved)
- **Locations:**
  - [application-labels.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/application-labels.ts#L100-L108)
  - [ApplyPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/ApplyPage.tsx#L143-L148)
  - [ApplyPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/ApplyPage.tsx#L317-L327)
- **Root Cause:**
  1. When `devfx-newcomer` (or a re-applying seller) opens `/apply` in Tab A and Tab B before any draft is saved (`saved.id === null`), and saves a draft in Tab A, the repository creates an application record (`revision: 1`).
  2. When Tab B subsequently clicks **Save draft**, Tab B sends `applicationId: null, expectedRevision: null`. The repository throws `conflictError('LIVE_APPLICATION_EXISTS', 'An active seller application already exists for this account.')`.
  3. To protect unsaved edits in Tab B, `ApplyPage` intentionally does not remount `<ApplicationWizard>` on background query updates unless `reloadToken` increments (when the user clicks **Load the latest saved version**).
  4. However, `describeApplicationError` ([application-labels.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/application-labels.ts#L102-L103)) only sets `conflict: true` for `error.code === 'REVISION_MISMATCH'`, returning `conflict: false` for `LIVE_APPLICATION_EXISTS`.
  5. Because `conflict` is `false`, the **Load the latest saved version** button ([ApplyPage.tsx](file:///C:/Users/Tharun/MYOON/seller_portal/src/features/onboarding/presentation/ApplyPage.tsx#L320)) is never rendered, leaving Tab B stuck with `saved.id === null` and unable to save or reload without a full browser page refresh.
- **Reproduction Steps:**
  1. Sign in as `devfx-newcomer` on `/apply`.
  2. Create a draft via a second session/tab (`backend.applications.save({ applicationId: null, expectedRevision: null, ... })`).
  3. In the first tab, type a boutique name and click **Save draft**.
  4. **Observed:** The danger alert displays `"An active seller application already exists for this account."` without the **Load the latest saved version** recovery button, and clicking **Save draft** again keeps failing with `LIVE_APPLICATION_EXISTS`.
  5. **Expected:** `describeApplicationError` should treat `LIVE_APPLICATION_EXISTS` as a recoverable conflict (or `ApplyPage` should offer **Load the latest saved version**) so the user can load the newly created draft on demand.

---

### Low Severity Findings

#### L1 — `GSTIN_PATTERN` validates format and state prefix (`01`–`38`), but omits the 15th-character Luhn mod-36 check digit enforced by deployed `checkout_private.validate_gstin`

- **Severity:** Low (SQL parity gap between client/contract GSTIN validation and deployed checkout tax validation)
- **Locations:**
  - [seller-application.ts](file:///C:/Users/Tharun/MYOON/packages/contracts/src/domain/seller-application.ts#L59)
  - [20261109122703_checkout_quotes.sql](file:///C:/Users/Tharun/MYOON/customer_app/supabase/migrations/20261109122703_checkout_quotes.sql#L387-L416)
- **Root Cause:**
  - Deployed `checkout_private.validate_gstin(p_gstin text)` in `20261109122703_checkout_quotes.sql` checks both regex format and the 15th character mod-36 check digit. If a store's GSTIN fails `validate_gstin`, `checkout_private.assert_store_tax_ready` raises `TAX_CONFIGURATION_INCOMPLETE` during customer checkout.
  - `@myoon/contracts` validates `GSTIN_PATTERN = /^(0[1-9]|[12][0-9]|3[0-8])[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$/` plus state-code matching (`gstin.slice(0, 2) === stateCode`) and PAN substring matching (`gstin.slice(2, 12) === pan`), which is strong structural validation, but does not verify the mod-36 check digit. (Note: existing synthetic fixture GSTINs such as `08AABCD2345E1Z7` in `application-seed.ts` and `store-seed.ts` are format-valid placeholders rather than check-digit-computed strings.)

---

#### L2 — `applications.ts` lacks pre-`await` in-flight mutation deduplication (`inFlightMutations`) and `withdraw` omits `refuseExistingSeller(persona)`

- **Severity:** Low (Defense-in-depth hardening in fixture repository)
- **Locations:**
  - [applications.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/fixtures/applications.ts#L168-L181)
  - [applications.ts](file:///C:/Users/Tharun/MYOON/seller_portal/src/fixtures/applications.ts#L292-L315)
- **Root Cause:**
  1. Unlike `team.ts` (which tracks `inFlightMutations` before `await access.simulate()`), `applications.ts` checks `mutationLog.get(key)` before `await access.simulate()` and records `mutationLog.set(key, ...)` only after `await access.simulate()` resolves. While single-threaded JS execution after `await` still prevents duplicate state transitions via revision checks, two concurrent calls with the same `requestId` and different payloads launched while `simulate()` is pending will fail with `REVISION_MISMATCH` instead of deterministic `IDEMPOTENCY_CONFLICT`.
  2. `save` (line 218) and `submit` (line 271) call `refuseExistingSeller(persona)`, whereas `withdraw` (line 292) does not.

---

## 3. Audit Results Across Tasks 1–8

### Task 1 — Contract and Database Alignment
- **Store columns (`public.stores` in `20261104060738_home_catalog.sql`):**
  - `id`: `text primary key` — matched by `StoreIdSchema` (`packages/contracts/src/domain/ids.ts:14`) and `approvedStoreId: StoreIdSchema.nullable()` (`seller-application.ts:198`).
  - `name`: `1..120` chars — matched by `storeName` (`max(120)` in draft, `min(2).max(120)` on submit).
  - `description`: `<= 500` chars — matched by `description: z.string().trim().max(500)`.
  - `city`: `<= 100` chars — matched by `city` (`max(100)`, required on submit).
  - `address`: `<= 240` chars — **mismatch (M2)** because `addressLine1 (200) + addressLine2 (200) + city (100) + state + postalCode (6)` is not capped at 240 chars.
  - `primary_group`: `check (primary_group in ('women', 'men', 'kids'))` — matched by `FashionGroupSchema = z.enum(['women', 'men', 'kids'])` (`seller-application.ts:19`).
  - `status`: `check (status in ('pending', 'approved', 'rejected', 'suspended'))` — kept distinct from `SellerApplicationStatusSchema = z.enum(['draft', 'submitted', 'under_review', 'changes_requested', 'approved', 'rejected', 'withdrawn'])`.
- **Tax profile columns (`20261109122703_checkout_quotes.sql`):**
  - `taxpayer_type`: `'regular' | 'composition' | 'unregistered' | 'ecommerce_exempt'` — matched by `SellerTaxpayerTypeSchema` (`seller-application.ts:27-32`).
  - `state_code`: `'01'`..`'38'` — matched by `INDIAN_STATES_AND_UTS` and `IndianStateCodeSchema` (`seller-application.ts:34-57`).
  - `gstin`: 15-char format + state prefix + PAN substring checked (`seller-application.ts:59, 228, 250-264`); mod-36 check digit noted in **L1**.
- **Proposed RPC Catalog (`packages/contracts/src/rpc/catalog.ts:81-87`):**
  - `seller_application_get`, `seller_application_save_draft`, `seller_application_submit`, and `seller_application_withdraw` are all accurately marked `status: 'proposed'` (not falsely claimed as deployed or local SQL).

### Task 2 — Application State Machine
- Verified all 6 seeded personas in `application-seed.ts`:
  - `devfx-newcomer` (`Aarav Kulkarni`): `null` application -> lands on `/apply`.
  - `devfx-applicant-draft` (`Meera Nair`): `draft` (rev 2) -> lands on `/apply` with saved fields populated.
  - `devfx-applicant-submitted` (`Rohan Deshmukh`): `submitted` (rev 3) -> lands on `/apply/status`; `/apply` is locked and links to `/apply/status`.
  - `devfx-applicant-changes` (`Kavya Menon`): `changes_requested` (rev 4) with global review note + 2 field notes (`gstin` on `business`, `addressLine1` on `pickup`) -> lands on `/apply/status` with `Update and resubmit` CTA; `/apply` shows field notes on the relevant steps and allows editing + resubmission (`revision: 5`, `status: 'submitted'`, `reviewIssues: []`).
  - `devfx-applicant-rejected` (`Vikram Sethi`): `rejected` (rev 3) -> lands on `/apply/status` with rejection reason; can start a new application via `/apply?new=1` (**subject to H1 when clicking `Next` without saving a draft first**).
  - `devfx-applicant-approved` (`Zoya Ansari`): `approved` (rev 5, `approvedStoreId: 'devfx-kalam-craft-house'`) -> lands directly on `/s/devfx-kalam-craft-house` (and `/apply/status` renders the approved store card with `Open boutique dashboard`).
- Withdrawal is restricted to `draft`, `submitted`, and `changes_requested` (`canWithdrawApplication` in `seller-application.ts:212-215`), requires a 5–500 char reason, and increments `revision`. Under-review, approved, rejected, and already-withdrawn records reject `withdraw` with `INVALID_APPLICATION_TRANSITION`.

### Task 3 — Multi-Step Wizard and Field Validation
- Verified 6 steps (`boutique`, `contact`, `business`, `pickup`, `operations`, `review`).
- Step-level `Next` validates only the current step; `Save draft` validates format constraints while permitting blank incomplete fields; `Submit application` validates all 5 content steps and blocks submission until every issue is resolved.
- Phone numbers normalize `+91` / `91` prefixes and spaces/hyphens into 10-digit Indian mobile numbers (`^[6-9][0-9]{9}$`).
- **Defects found:** **H2** (hidden non-empty `gstin` when switching to `unregistered`) and **M3** (cross-step error summary navigation clears `summary`).

### Task 4 — Authorization and Isolation
- Signed-out visitors to `/apply` and `/apply/status` are redirected to `/login?next=...` (`ApplicantLayout.tsx:16-19`).
- Existing store members (`devfx-ananya`, `devfx-vikram`, `devfx-priya`, `devfx-karthik`) have `hasStoreAccess(context) === true`:
  - Visiting `/apply` or `/apply/status` renders `"This account already has store access"` (`ApplyPage.tsx:78-94`, `ApplicationStatusPage.tsx:72-89`) with a link to `/`.
  - Direct repository calls `applications.save()` and `applications.submit()` throw `ALREADY_HAS_STORE` (`applications.ts:154-160`).
- Applicant accounts have `stores: []` in `sellerContext` and cannot access `/s/:storeId/*` (`StoreGuard` renders permission denied / not found) or `/select-store` (`SelectStorePage` redirects applicants to `/apply` or `/apply/status`).
- Cross-account isolation: `applications.get()` only looks up `latestFor(persona.userId)`, and `save`/`submit`/`withdraw` verify `existing.userId !== persona.userId` (`FORBIDDEN`, `'You can only access your own seller application.'`).

### Task 5 — Approval-to-Store Handoff
- `devfx-applicant-approved` (`Zoya Ansari`, `00000000-0000-4000-8000-000000000015`) is wired consistently across:
  - `fixtures/data.ts`: `stores: [{ storeId: 'devfx-kalam-craft-house', storeName: 'Kalam Craft House', role: 'owner', status: 'pending', isActive: false, productCount: 0 }]`
  - `fixtures/store-seed.ts`: `devfx-kalam-craft-house` seeded with `status: 'pending_approval'`, `isVerified: false`, `taxConfig.status: 'pending'`
  - `fixtures/team-seed.ts`: Zoya seeded as active `owner` (`mem-kalam-owner`)
- Verified that `devfx-kalam-craft-house` loads Dashboard, Products, Inventory, Orders, Store Profile/Hours, and Team Management without errors, displays the `"Pending approval"` banner, allows creating draft products, and blocks listing/publishing products while the store is `pending`.

---

## 4. Missing Test Scenarios to Add During Remediation

To prevent regressions once H1–H2, M1–M4, and L1–L2 are fixed, add the following permanent tests:

1. **Re-application multi-step navigation without prior draft save (H1):**
   - Sign in as `devfx-applicant-rejected` (or withdraw a submitted application), click **Start a new application** (`/apply?new=1`), fill Step 1 (`Your boutique`), and click **Next** (without clicking `Save draft` first). Verify the wizard advances to Step 2 (`Contact`), retains Step 1 values when clicking **Back**, and can proceed through Steps 2–6 to save or submit.
2. **Switching from GST-registered to `Not registered for GST` with an existing GSTIN (H2):**
   - Load `devfx-applicant-draft` (or type a valid/partial GSTIN on Step 3), select **Not registered for GST**, and click **Next** and **Save draft**. Verify no `GSTIN` validation error is raised and the saved payload has `taxpayerType: 'unregistered'` and `gstin: ''`.
3. **Deterministic-clock withdraw + immediate new draft creation & uniqueness check (M1):**
   - Using `createFixtureBackend({ now: () => fixedDate })`, withdraw an active draft and immediately call `applications.save({ applicationId: null, ... })`. Verify `applications.get()` returns the new `draft` (not the `withdrawn` record) and that a second `save({ applicationId: null })` call is rejected with `LIVE_APPLICATION_EXISTS`.
4. **Combined pickup address length cap against `public.stores.address <= 240` (M2):**
   - Test in `packages/contracts/test/seller-application.test.ts` that an application whose combined formatted address exceeds 240 characters is rejected with a clear field issue on `addressLine1` / `addressLine2`.
5. **Cross-step error summary jump preserves target field error state (M3):**
   - On `/apply?step=review` as `devfx-newcomer`, click **Submit application**, then click an error summary link for Step 1 (`Boutique or brand name`). Verify Step 1 renders with the inline field error message visible and `aria-invalid="true"` on the focused input.
6. **Multi-tab first-save conflict (`LIVE_APPLICATION_EXISTS`) recovery button (M4):**
   - Open `/apply` as `devfx-newcomer`, create a draft in the backend while the form is open, click **Save draft** in the UI, and verify the conflict banner renders **Load the latest saved version** and recovers cleanly when clicked.

---

## 5. SQL vs. Fixture & Contract Gaps

| Area | Deployed Customer App SQL | Stage S1B-4B-2 Contract / Fixture | Gap Classification |
| :--- | :--- | :--- | :--- |
| **`public.seller_applications` table** | Not present in `customer_app/supabase/migrations/*` | Defined in `@myoon/contracts` (`SellerApplicationSchema`) and simulated in `seller_portal/src/fixtures/applications.ts` | **Expected Stage Boundary:** S1B-4B-2 is a frontend + contract stage; Proposal 026 SQL migration is not yet authored or deployed. |
| **Seller onboarding RPCs (`seller_application_*`)** | Not present in deployed migrations or `customer_app/supabase/proposals/*` | Cataloged as `status: 'proposed'` in `packages/contracts/src/rpc/catalog.ts:81-87` | **Expected Stage Boundary:** Correctly labeled `proposed` in catalog and UI banners (`ApplicationFixtureNote.tsx`). |
| **`public.stores.address` length constraint** | `address text not null check (char_length(address) <= 240)` (`20261104060738_home_catalog.sql:57`) | Structured `addressLine1` (200), `addressLine2` (200), `city` (100), `stateCode` (2), `postalCode` (6) with no 240-char combined limit | **Contract Defect (M2):** Must cap combined address length or widen `public.stores.address` in the onboarding SQL migration before live store provisioning. |
| **GSTIN check-digit validation** | `checkout_private.validate_gstin(p_gstin)` verifies 15th-char Luhn mod-36 check digit (`20261109122703_checkout_quotes.sql:387-416`) | `GSTIN_PATTERN` checks 15-char regex, state code (`01`–`38`), and embedded PAN (`seller-application.ts:59, 255`) | **Minor Parity Gap (L1):** Add check-digit validation (or document synthetic fixture exception) before connecting to live Supabase. |
| **`seller_portal_context` applicant summary** | Not deployed | Extended with `application: SellerApplicationContextSummarySchema.nullable()` (`packages/contracts/src/rpc/seller-context.ts`) | **Expected Stage Boundary:** Proposal 024/026 must include the applicant's latest application summary in `seller_portal_context()`. |

---

## 6. Production Blockers vs. Open Business Policy Questions

### Production Blockers (Beyond S1B-4B-2 Frontend Remediation)
1. **Proposal 026 SQL Migration (`public.seller_applications` & `seller_application_*` RPCs):**
   - Requires `SECURITY DEFINER` RPCs with pinned `search_path = pg_catalog, public`, `auth.uid()` ownership enforcement, partial unique index preventing multiple live applications per `applicant_user_id`, idempotency ledger check (`request_id` + payload hash), and atomic approval transaction (`admin_review_seller_application`) that creates the `public.stores` row (`status = 'pending'`), inserts the `owner` membership in `public.store_staff`, and writes audit entries.
2. **Admin Panel Onboarding Review Queue (Stage S2):**
   - Moving applications from `submitted -> under_review -> changes_requested | approved | rejected` requires the Admin Panel moderation queue and `admin_review_seller_application` RPC.

### Open Business Policy Questions (Correctly Deferred, Not Invented in Frontend)
1. **KYC / Tax Document File Uploads:** Whether GST certificate, PAN card, or cancelled-cheque file uploads are required during initial seller application or during post-approval payout verification (`pending -> approved` store activation).
2. **Bank Account & Settlement Payout Onboarding:** How and when seller bank/UPI settlement details are collected and verified before enabling store payouts.
3. **Commission & Commercial Terms Acceptance:** Whether sellers accept a standard platform commission rate during onboarding or per-store commercial terms during admin store activation.
4. **Cooldown / Limit After Rejection:** Whether a rejected applicant can re-apply immediately (as currently modeled via `/apply?new=1`) or is subject to a cooldown period or maximum attempt count.

---

## 7. Verification Suite Summary & Test Count Reconciliation

### 7.1 Workspace Verification (`npm run verify:seller`)
- `@myoon/contracts`:
  - `tsc --noEmit`: **PASS (0 errors)**
  - `vitest run`: **10 test files, 106/106 tests passed** (92 prior + 14 in `test/seller-application.test.ts`)
- `@myoon/seller-portal`:
  - `tsc -b --noEmit`: **PASS (0 errors)**
  - `eslint . --max-warnings 0`: **PASS (0 errors, 0 warnings)**
  - `vitest run`: **20 test files, 273/273 tests passed** (235 prior + 19 in `src/fixtures/applications.test.ts` + 16 in `src/features/onboarding/presentation/onboarding.test.tsx` + 3 in `src/app/app.test.tsx`)
  - `vite build`: **PASS** (`ApplyPage` chunk: `18.76 kB` / `5.82 kB` gzip; `ApplicationStatusPage` chunk: `7.07 kB` / `2.43 kB` gzip)
  - `npm run scan:bundle`: **PASS (49 files scanned against 8 rules; 0 secrets/keys/URLs/PII found)**

### 7.2 Playwright E2E & Accessibility Reconciliation (Non-Screenshot Suite)

| Spec File | Tests per Viewport | Viewports (`mobile-360`, `tablet-768`, `desktop-1280`) | Total Runs | S1B-4B-1 Baseline | S1B-4B-2 Delta | Status |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| `e2e/a11y.spec.ts` | 10 | 3 | 30 | 27 | +3 | **30/30 PASS** |
| `e2e/inventory-review-fixes.spec.ts` | 9 | 3 | 27 | 27 | 0 | **27/27 PASS** |
| `e2e/inventory.spec.ts` | 7 | 3 | 21 | 21 | 0 | **21/21 PASS** |
| `e2e/navigation.spec.ts` | 9 | 3 | 27 | 27 | 0 | **27/27 PASS** |
| `e2e/onboarding.spec.ts` | 9 | 3 | 27 | 0 | +27 | **27/27 PASS** |
| `e2e/orders.spec.ts` | 10 | 3 | 30 | 30 | 0 | **30/30 PASS** |
| `e2e/products.spec.ts` | 6 | 3 | 18 | 18 | 0 | **18/18 PASS** |
| `e2e/store.spec.ts` | 5 | 3 | 15 | 15 | 0 | **15/15 PASS** |
| `e2e/team.spec.ts` | 3 | 3 | 9 | 9 | 0 | **9/9 PASS** |
| **Total (Non-Screenshot)** | **68** | **3** | **204** | **174** | **+30** | **204/204 PASS** |

---

## 8. Final Recommendation

**HOLD** Stage S1B-4B-2 acceptance until **H1**, **H2**, and **M1–M4** (plus **L1–L2** hardening and the 6 regression tests in Section 4) are remediated and re-verified.
