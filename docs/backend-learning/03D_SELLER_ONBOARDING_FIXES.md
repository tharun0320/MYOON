# Step 03D: Seller Onboarding Bug Fixes (Local)

**Date:** 28 November 2026
**Scope:** LOCAL DEVELOPMENT ONLY. The six "Must Fix Now" defects from `03C_SELLER_ONBOARDING_AUDIT.md` (Option 1, approved by the owner).
**Not touched:**
- hosted Supabase (no hosted tool or command was used);
- the Admin Panel;
- new dependencies, downloads or purchases;
- Git.

**Data:** synthetic only.

---

## 1. Plain-language summary

### What was wrong?

The 03C audit found six problems in the local seller onboarding:

1. **The local database could not be rebuilt from scratch.** A test-data file added the same login identity twice, so a clean rebuild stopped with an error.
2. **A "verified" tick could survive a change.** If a seller changed their GSTIN, address or Enrolment ID after MYOON had verified it, the old "verified" mark stayed. A non-GST seller could even be verified with a blank Enrolment ID.
3. **Reviewer messages about some fields would break the seller's screen.** Messages pointing at store categories, landmark, opening hours, PAN or Enrolment ID could not be read, so the seller would see an error instead of the message.
4. **The PAN mask showed five characters** (`•••••1234F`) instead of the approved four (`••••••234F`).
5. **Switching between GST and non-GST left old data behind.** Specifically:
   - an old PAN record could stay after switching to GST;
   - an old legal business name could stay after switching to non-GST;
   - Screen 6 did not show the Enrolment ID;
   - half-saved screen details were not cleared after an error or sign-out;
   - an expired login showed a confusing error instead of "sign in again".
6. **A rejected or withdrawn seller was stuck.** Screens 2–6 showed "can no longer be changed" with an old `/apply/status` link. Screen 7 had no Withdraw or Start New Application button, and showed an out-of-date "agreement not ready" line.

### Why did it matter?

- Problem 1 means nobody, including the next developer, could set up the project cleanly.
- Problems 2 and 3 would let the future Admin Panel approve stale or unchecked data, or hide its messages from sellers.
- Problems 4 and 5 leak or keep more personal tax data than needed.
- Problem 6 breaks a rule the owner already approved (D12: rejected or withdrawn sellers may apply again).

### What changed?

All six are fixed and tested (details in section 2). **The database itself now enforces the important rules**, so a stale browser tab or two requests at once cannot get around them.

### Are we ready for Step 04A (Admin Panel planning)?

**Yes, from the onboarding side.** Every 03C "Must Fix Now" defect has passing tests. The rules the Admin Panel must follow are written down in section 5. All launch blockers stay open (section 6).

---

## 2. What changed, defect by defect

### Defect 1: clean database rebuild

| File | Change |
|---|---|
| `local-dev/seller-auth/supabase/seller/900_synthetic_seed.sql` | Each user, identity, store and membership is inserted only if it is not already there. Identities are added only for numbers 101–104, which `010_seller_accounts.sql` does not already create. |
| `seller/001`, `010`, `020` | `drop policy if exists` before every `create policy`, so the whole ordered set can run again. |

**Verified on an isolated throwaway project** (section 3.7):
- a brand-new database loads all 14 files;
- `supabase db reset` works;
- re-running the five seller files on existing data works.

### Defect 2: verification safety (enforced in the database)

New trigger `seller_applications_guard` (before every insert or update):

| When this changes… | …this goes back to "not verified" |
|---|---|
| GSTIN, GST registration type, or legal name | `gstin_verification` |
| Address line 1 or 2, landmark, city, state, or PIN | `location_verification` |
| GST registration type | `enrolment_verification` |

New trigger `applicant_tax_identity_guard`: any change to the PAN, the name on the PAN, or the Enrolment ID resets `enrolment_verification` on that seller's draft or changes-requested application.

The database **refuses**:
- marking a non-GST seller "verified" or "approved" when the Enrolment ID **that was submitted** is blank. It checks the submitted copy, not a value typed in afterwards;
- any reviewer message or field issue that contains something shaped like a PAN (which also covers the PAN inside a GSTIN).

Because these are database rules, a stale page or two requests at once cannot get around them. The future Admin RPC must still check the revision and lock the row (section 5).

### Defect 3: shared contract (`packages/contracts`)

- **New `APPLICATION_FEEDBACK_FIELDS` and `ApplicationFeedbackFieldSchema`.** These cover every application field plus `storeCategories`, `landmark`, `weeklyHours`, `pan` and `enrolmentId`. Reviewer field issues use them.
- **New `maskPanLike()`.** Reviewer messages are masked when they are read (`[hidden]`), as a second safeguard after the database rule.
- **Seller portal:**
  - `FEEDBACK_FIELD_LABELS` adds the labels "PAN" and "GST Enrolment ID";
  - `fixLinkFor` sends `pan` and `enrolmentId` to Screen 2;
  - the old `/apply` pages use the same labels.

### Defect 4: PAN mask is now four characters (`••••••234F`)

The change was made everywhere:
- **SQL:** column `pan_last4` with the check `^[0-9]{3}[A-Z]$`;
- **Edge Function** `seller-tax-identity`: sends `pan.slice(6)`;
- **SQL mask:** `'••••••' || pan_last4`;
- **frontend:** the `maskPan` helper;
- **tests:** every unit, integration and browser test.

The encryption is unchanged: AES-256-GCM, a fresh nonce, data bound to the seller, and a separate HMAC key.

The running local database was upgraded without a reset by the one-time scripts in `local-dev/seller-auth/supabase/upgrades/`. The README explains them.

### Defect 5: GST and non-GST switching

**Server side, in the same database transaction:**
- Saving an application as GST-registered deletes the seller's working PAN record.
- Submitting as GST deletes it too.
- Saving as non-GST clears the legal business name, even if a stale one is sent.

**History is kept:**
- New private table `seller_private.application_tax_snapshots`. It has RLS forced and no access for any API role.
- On every non-GST submission it keeps exactly what that submission relied on: the encrypted PAN, its HMAC, the last four characters, the Enrolment ID and the declaration.
- So deleting the working copy never loses what a decided application used.
- Duplicate-PAN checks compare against these snapshots, and only for applications that are still non-GST.

**Eligibility declaration** (provisional local wording `LOCAL-NONGST-0`, pending CA and legal review):
- Screen 2 shows a checkbox on the non-GST path.
- It is stored with its version and time.
- The database refuses a non-GST submission without the current version.

**Screens and app behaviour:**
- **Screen 6:** a "GST Enrolment ID" row.
- **Screen 2 frontend:** choosing "No" also clears the legal name.
- **Half-saved details** (`src/local-supabase/onboarding.ts`):
  - they are always dropped after a save, whether it worked or failed;
  - they are dropped on sign-out and when a different account signs in;
  - a token refresh for the same person keeps them.
- **Expired login:** `PGRST303` (expired login) now means "Sign in again", like `42501` and `PGRST301`. This applies to onboarding, the seller context and registration.

### Defect 6: status and reapplication

- Screens 2–6 treat a **rejected or withdrawn** application as history and start a fresh draft (`useEditableApplication`). The local adapter does not pre-fill Screens 3 and 4 from it either.
- **Submitted and approved** applications stay locked.
- The locked card now links to **`/onboarding/status`**.

Screen 7 (`/onboarding/status`):
- **Withdraw application** (draft, submitted, or changes requested) opens the existing confirmation dialog, with "Keep application" and "Withdraw application" buttons;
- **Start a new application** (rejected or withdrawn) goes to Screen 2;
- "Submission isn't available yet…" shows only while no seller agreement is published.

**History:** old applications and every status change stay in the database (tested).

**Approved sellers** still cannot open a second application (`ALREADY_APPROVED`, tested).

### Extra 03C items done in passing

- Duplicate flags are **recalculated on every resubmission**, so corrected data does not keep an old flag.
- `hours_issues` is marked `STABLE`. An index was added on `seller_application_events(application_id)`.
- The bundle scan now catches every local test code (`\b5001\d\d\b`) and the local-only versions `LOCAL-DRAFT-0` and `LOCAL-NONGST-0`.

---

## 3. How it was tested (actual results, 28 November 2026)

| # | Check | Result |
|---|---|---|
| 3.1 | Onboarding integration (`onboarding-integration.mjs`, real local stack) | **112/112 passed** (was 84; 28 new 03D checks) |
| 3.2 | Sign-in integration (`auth-integration.mjs`) | **42/42 passed** (before and after the stack restart) |
| 3.3 | Registration integration (`registration-integration.mjs`) | **73/73 passed** |
| 3.4 | Contracts (`vitest`) | **144/144 passed** (4 new) |
| 3.5 | `npm run verify:seller`: typecheck, lint, 652/652 portal unit tests (7 new), release build, bundle scan | **Passed** |
| 3.6 | Local browser journeys (Edge, accessibility checks on each screen) | **9/9 passed**: sign-in 3, register 3, onboarding 3 (non-GST, GST, and the new rejected → reapply → withdraw → start again journey) |
| 3.7 | Clean database initialization (isolated throwaway project) | **Passed.** Fresh start loaded all 14 SQL files; `db reset` passed; re-running the five seller files on existing data passed. Each time: 8 users, 8 identities, 3 memberships, 3 seller accounts. |
| 3.8 | Fixture-mode browser regression (`npm run test:e2e`) | **484 passed, 2 skipped** (the same intentional skips in `e2e/payments.spec.ts`) |
| 3.9 | `supabase db advisors` (local) | **0 errors, 0 warnings.** Information-level notes only (see below). |
| 3.10 | `supabase db lint` (local) | **No issues in seller code.** Findings only in PostGIS extension functions and an existing customer function (`checkout_private.validate_gstin`, unused variable). |

### New regression checks

**Integration (database level):**
- reviewer feedback on landmark and Enrolment ID reaches the seller;
- PAN-shaped reviewer messages are refused;
- an address change resets location verification, and a GSTIN or legal-name change resets GSTIN verification;
- a switch to non-GST clears the legal name on the server;
- the declaration is required, a wrong version is refused, and the version and time are recorded;
- duplicate flags are set on submission and recalculated on resubmission;
- the D9 blank-Enrolment-ID verification and approval is refused;
- an Enrolment ID typed after submission cannot be verified until it is resubmitted;
- an Enrolment ID change resets its verification;
- a refused switch to GST changes nothing;
- two simultaneous switches: exactly one wins;
- a switch removes the working PAN in the same change;
- the snapshot is kept;
- retrying a switch with the same request ID returns the same answer;
- no stored mask is longer than four characters;
- a rejected seller reapplies with history kept;
- an approved seller cannot reapply;
- RLS is forced on all seven tables.

**Unit:**
- `PGRST303` and the other session codes;
- half-saved details dropped after a failed save, on sign-out and on account switch, but kept on token refresh;
- the declaration is sent;
- feedback fields, `maskPanLike` and masking at read time;
- the legal name is cleared on "No";
- the declaration is validated;
- fix links for pan and enrolmentId;
- the Enrolment ID row on Screen 6;
- the rejected Screen 2 starts fresh;
- Withdraw needs confirmation, and Keep cancels.

### Advisor notes (information only, unchanged in kind from 03C)

- **13 "RLS enabled, no policy" notes.** These are private tables that deny all access on purpose. There is one more than 03C because of the new snapshot table.
- **14 unindexed foreign keys.** Four are on seller tables, carried over from 03B: `agreement_version`, `resulting_store_id`, `reviewer_user_id`, and `application_review_flags.other_application_id`. They are tracked for before launch.
- **15 unused indexes**, all on the customer side.

### Failures during the run, explained

- **The sign-in browser test failed twice before passing.** Each time it started within 60 seconds of another suite signing in as the same test number (`…101`). The server then correctly answered "A code was sent a moment ago". This is the known phone-code cooldown, not a defect. After a 60-second gap it passed 3/3.
- **Two integration checks failed on the first run because the test expectations were wrong, not the code.**
  - The first assumed a reviewer could verify an Enrolment ID typed in after submission. The database correctly refuses this, so the test now resubmits first and asserts the refusal.
  - The second expected an old snapshot value; the snapshot correctly held the resubmitted one.
- **One lint error** (an unnecessary type assertion in a new test) was fixed.
- **Three existing unit tests encoded the old behaviour** and were updated on purpose:
  - the `/apply/status` link;
  - "rejected offers no new application";
  - the agreement line, which is now loaded asynchronously.

---

## 4. Screenshots (local stack, synthetic data)

All in `docs/backend-learning/img/03d/`:
- `01-business-no-gst.png`: Screen 2, non-GST, with the new eligibility declaration.
- `03-review-agreement.png`: Screen 6, PAN masked `••••••234F`, GST Enrolment ID row.
- `04-status-under-review.png`: Screen 7 under review, with the Withdraw button and no stale agreement line.
- `05-business-gst.png`: Screen 2, GST path.
- `06-status-rejected-start-new.png`: Screen 7 rejected, with the reviewer message and Start a new application.
- `07-withdraw-confirm.png`: the Withdraw confirmation dialog. In this full-page capture the dark backdrop covers only the visible window height; that is a screenshot effect, not the real screen.
- `08-status-withdrawn.png`: Screen 7 after withdrawing, with Start a new application.
- `02-bank-after-approval.png`: Screen 5, unchanged.

---

## 5. Rules carried into Step 04A (Admin Panel planning)

1. **Private contact details never become public.** `seller_applications.contact_phone` is the seller's login OTP number, and `contact_email` is the verified business email. Admin approval must **never** copy either onto `public.stores` or into any customer-facing support field. `anon` can read approved store rows. Customer-care details must be collected separately, with the seller's explicit consent.
2. **The Admin RPC must check the revision and lock the row.** Any reviewer verify or decide call must send the revision the reviewer saw, and lock the row (`for update`). Otherwise a reviewer could approve data the seller changed after the page loaded. The database triggers reset the flags, but the decision itself must also be guarded.
3. **Verify only what was submitted.** Enrolment verification is checked against the snapshot. Reviewers should be shown the snapshot values.
4. **Reviewer text is PAN-free.** The database refuses it. The admin UI should say why a message was refused.

## 6. Tracked requirements and open blockers (nothing here is marked resolved)

- **Multi-version HMAC duplicate detection.** Duplicate-PAN matching uses one HMAC key version only (a `shortcut:` comment in `020`). It must match across rotated keys before any key rotation or real admin decisions. Also needed: cross-checking a GSTIN's embedded PAN against non-GST PANs.
- **Audit-history hardening:**
  - `forbid_event_change()` should also check that the parent application is gone, and block `TRUNCATE`;
  - revoke `DELETE` and `TRUNCATE` from `service_role`;
  - stop the `ON DELETE CASCADE` from destroying decided applications;
  - legal-approved PAN retention (D14), which now also applies to snapshots.
- **Non-GST declaration wording** (`LOCAL-NONGST-0`) is provisional. CA confirmation (D16) and legal review (OD-10) are still required.
- **Other tracked items:**
  - the four seller foreign-key indexes;
  - retiring `/apply` (D15);
  - removing the local synthetic-only guards (Z and TEST) for hosted.
- **Still open:**
  - all eight authentication launch blockers (`02C_LOCAL_NETWORK_SECURITY.md` §8);
  - the real seller agreement and fees (OD-10);
  - bank details (D7), store photos (D6) and KYC (D10);
  - production deployment.

## 7. Backups and rollback

- **Before any change:** `docs/recovery/step03d-pre-onboarding-fixes/`. It holds 403 files with a SHA-256 manifest (0 mismatches when verified) and `local-db-data-pre03d.sql` (a data-only dump).
- **Before the rebuild check:** `local-db-data-post03d-before-rebuild-check.sql`.
- **The rebuild check never touched the main database volume.** The main stack was stopped (data kept), the throwaway project and its volume were removed afterwards, and the main stack restarted with its data intact (16 users, 5 applications, history kept).
