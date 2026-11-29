# Step 03B: Seller business registration (local)

Date: 28 November 2026
Scope: **local development only.**
- Hosted Supabase is unchanged: phone sign-in is still off, and none of the new tables exist there (checked after this step).
- Only synthetic data was used. No real PAN, GST, bank or document data.
- No downloads, no purchases, no Git commits.

## Status at a glance

| Item | Status |
|---|---|
| Screens 2–7 save to a real (local) database, resume after closing the site, and submit once | **Working and tested locally** |
| GST-registered sellers and eligible sellers without GST (PAN + Enrolment ID) | **Both tested end to end in a real browser** |
| PAN encrypted (AES-256-GCM, unique nonce, separate HMAC key, versioned keys) | **Working.** Proved by decrypting the stored value in a test, and by showing it fails for another seller. |
| Duplicate submissions, other sellers' data, stale tabs, excessive requests | **Blocked and tested** |
| Versioned seller agreement must be accepted before Submit | **Working**, with a clearly marked temporary local agreement |
| Submission creates a store, membership, approval or selling | **Never** (tested by counting rows before and after) |
| Bank details, store photos, KYC documents, admin approval panel, production | **Deferred**, as you decided |
| PAN retention period | **Provisional.** Not built until legal confirms (D14). |

---

## Stage by stage, in plain words

### 1. Database tables and constraints

**What we built.**
- **One application record per seller.** Typed columns for every answer (store name, GSTIN, address and so on), plus a status: `draft → submitted → (reviewer) → approved / rejected / changes requested`, or `withdrawn`.
- **Separate small tables for:**
  - opening hours (the same shape as the live store hours, so approval can copy them);
  - an append-only history of status changes;
  - the encrypted PAN;
  - a record of every request (for duplicate clicks and rate limits);
  - private "duplicate identity" flags for the future reviewer.

**Why.** The screens had nowhere to save. Typed columns let the database refuse bad data itself, not only the website.

**What it prevents.** The database itself refuses:
- a malformed GSTIN;
- "no GST" together with a GSTIN;
- an unknown category;
- an address longer than a store can hold;
- a store linked to an application that isn't approved.

One rule implements your condition 8 at the lowest level: **a seller without GST can never be marked approved until their Enrolment ID is verified.**

**Deferred.** Photos, bank details, documents, and the approval step itself.

**Tested.** 84 integration checks (below). Every refused value was also checked to change nothing.

### 2. Who can see and change what (RLS and authorization)

**What we built.**
- "Row Level Security" on every new table: the database only ever shows a seller **their own** rows.
- No browser can insert, update or delete these tables directly. Every change goes through a small set of server functions that read the seller's identity from their sign-in, never from what the browser sends.

**Why.** Hiding a button is not security. The database must refuse on its own.

**What it prevents.**
- Seller A reading, editing, submitting or withdrawing seller B's application.
- A seller approving themselves or setting reviewer-only fields (verification, feedback, the linked store).
- Anyone not signed in with a phone code doing anything at all.

**Tested.**
- Anonymous calls were refused for all 7 functions.
- Direct table writes were refused for 6 kinds of tampering.
- Cross-user attempts on application, hours, history and PAN were all refused.

### 3. Application lifecycle

**What we built.** Functions to get, save, submit and withdraw an application, plus the current agreement. Each change:
1. locks the seller's records;
2. checks the **revision number** (a counter that goes up with every save, so an old browser tab can't overwrite newer answers);
3. checks the **request ID**, so a double-click or a network retry has exactly one effect;
4. checks the **rate limit** of 60 changes per 10 minutes.

**Your verified details are reused.** The business email verified in Step 02B and the login phone are filled in by the server. Sellers are never asked again, and a typed-in email is ignored (tested).

**Progress is saved for later.** Every screen saves to the database, so closing the website and coming back restores everything (tested by reloading in the browser).

**Submitting:**
- re-checks every rule on the server;
- requires the current agreement version;
- snapshots the verified email and phone;
- records the agreement version and its fingerprint.

It creates **nothing else**: no store, membership or approval (tested by counting the store tables before and after).

**Screen order handled.** Screens 3 and 4 used to save their extras (categories, landmark, hours) separately from the main answers. These now travel inside the **same single save**, so one screen is one database write, protected by one revision check, with no false "changed in another tab" messages.

**Duplicate identities.** The same GSTIN, or the same PAN, on another seller's application is **flagged privately for the future reviewer** and never blocks or reveals anything to the seller (condition 9, tested).

### 4. PAN encryption

**What we built.** A small server function (`seller-tax-identity`) that receives the PAN, locks it, and only then passes it to the database. Think of a safe deposit box: the database stores the locked box, never the PAN, and the key lives somewhere else.
- **AES-256-GCM**, a standard strong encryption method that also detects tampering.
- A **fresh random 12-byte nonce** (a "use once" number) for every encryption. Tested: saving the same PAN twice produced different stored values.
- The encrypted value is **tied to its seller**. Tested: decrypting it as another seller fails.
- A **separate key** makes an HMAC (a keyed fingerprint) so duplicates can be spotted without ever unlocking a PAN. Tested: it is not a plain hash, and the two keys differ.
- **Key versions** are stored with every record, so keys can be rotated.
- PAN changes follow the same ownership, lock, revision, duplicate-click and rate rules as everything else, and are frozen once the application is under review (tested).
- **The PAN is never in plain text anywhere we control.**
  - Not in database rows (tested by searching the row).
  - Not in the function's reply (only `•••••1234F`).
  - Not in browser storage (tested at the end of the browser journey).
  - Not in logs (the function logs nothing about it).

**Where the keys are.** In `local-dev/seller-auth/supabase/functions/.env`:
- generated randomly by `scripts/generate-local-pan-keys.mjs`, never printed, and never in the website;
- the guard refuses the file if it contains anything other than PAN key entries;
- `.gitignore` excludes it.

On hosted, these become Supabase Edge Function secrets, set by an administrator.

**Rotating a key.**
1. Add `PAN_ENC_KEY_V2` and `PAN_HMAC_KEY_V2`.
2. Set `PAN_KEY_CURRENT=2`.
3. Restart.

New saves use v2, and old records still say v1. A later re-encryption job can move them over (not built).

**Local synthetic-only guard.**
- A real PAN's 4th letter is its holder type, and is never `Z`. Locally, only PANs like `ABCZE1234F` are accepted.
- Local GSTINs must have `Z` as their 6th character, and Enrolment IDs must start with `TEST`.

These guards must be removed for hosted.

### 5. Shared contract v2

**What we built.** Additive fields in `packages/contracts`, so older data and fixtures still work (tested):
- `storeCategories`, `landmark` and `weeklyHours` on the application;
- `enrolmentVerification`, `contactVerified` and `agreementVersion` on the record;
- `applicationSubmitIssuesV2`, the seven-screen submit rules (no GST registration type, fashion groups, description, or typed contact details required);
- the agreement shape, and a `p_agreement_version` on submit.

The 16 store categories moved into the contract so the website and database check the same list.

### 6. Connecting the screens (design preserved)

A local "adapter" implements the existing interfaces each screen already used. Visible changes are only where you asked:

| Screen | Change |
|---|---|
| 2–4 | None visible. They now really save, and reload what was saved. |
| 3 photos | None. Outside the fixture preview the existing "Photo uploads are not available yet" text was already there. |
| 5 Bank | Inputs disabled and greyed. The line now reads "Bank details will be collected after your business is approved. Nothing is saved on this screen." The button reads **Continue**. |
| 6 Review | Shows the verified phone and email, `•••••1234F`, and "Collected after your business is approved" for bank. Shows the versioned agreement (a "Temporary test agreement" warning for the local text) and a separate **"I have read and accept the seller agreement (version …)"** box. **Submit enables only when** everything is complete, the details are confirmed, and that version is accepted. With no agreement published, it stays disabled exactly as approved. |
| 7 Status | None visible. After sign-in, sellers with an application now land here. Fixture mode keeps the old `/apply/status` route until you retire it (D15). |

### 7. Security, concurrency and end-to-end tests: what actually ran

| Suite | Result |
|---|---|
| **Onboarding integration** (`tests/onboarding-integration.mjs`, real local database, real phone sessions) | **84 / 84 passed** (run twice, including from a dirty state) |
| Step 01B sign-in integration | **42 / 42 passed** |
| Step 02B registration integration | **73 / 73 passed** |
| **Onboarding browser tests** (`e2e-local/local-onboarding.spec.ts`, Edge, real stack, axe on every screen): non-GST with PAN, and GST-registered | **2 / 2 passed** |
| 01B sign-in and 02B registration browser tests | **3 / 3** and **3 / 3 passed** |
| Seller-portal unit tests (includes 4 new) | **645 / 645** |
| Contract tests (includes 9 new) | **140 / 140** |
| Typecheck, lint, production build, bundle scan | All clean. **0** traces in the release bundle of the local adapter, PAN function, key names or agreement. |
| Existing fixture browser regression (3 screen sizes) | **484 passed, 2 skipped (already skipped before this step), 0 failed**. Fixture onboarding is unchanged. |

**What the 84 checks cover:**

- **Access**
  - Anonymous access to 7 functions and the PAN function is refused.
  - A seller cannot call the service-only PAN writer.
  - The private schema is hidden.
  - A customer without a seller account is refused.
- **Saving**
  - Draft creation, with history.
  - Verified contact details are reused, and a typed email is ignored.
  - A duplicate request has one effect; a reused request ID with different content is refused.
  - A second live application is refused.
  - Smuggled status, store and reviewer fields, and wrong types, are refused.
  - Bad GSTINs (check digit, non-synthetic, contradicting "no GST") are refused.
  - Unknown categories, overlapping hours and overnight overlaps are refused.
  - Refused saves change nothing.
  - Stale revisions are refused.
  - **Three tabs saving at once: exactly one wins.**
  - Hours are replaced, not appended.
- **Submitting**
  - An incomplete application is refused, with a list of what is missing.
  - A wrong agreement version is refused.
  - **Two submits at once: exactly one wins.**
  - A submitted application gets its snapshot and history.
  - **No store, membership, hours or tax profile is created.**
  - A submitted application is locked against edits and re-submission.
  - Reviewer fields stay untouched.
  - 6 kinds of direct table tampering are refused.
- **PAN path**
  - Submitting without PAN is refused.
  - Non-synthetic PANs and Enrolment IDs are refused, and nothing is stored.
  - Only the mask is returned.
  - The row holds no plaintext.
  - The stored sizes are correct.
  - **It decrypts with the key, and fails for another seller.**
  - The HMAC uses a separate key.
  - A repeated request has one effect.
  - A stale revision is refused.
  - Each save uses a fresh nonce.
  - The name can change while the PAN is kept.
  - Another seller cannot read it.
  - It is frozen while under review.
- **Isolation and flags**
  - Cross-user isolation everywhere.
  - Duplicate GSTIN and PAN are flagged, not blocked, and invisible to sellers.
  - Withdrawing keeps history and allows a new draft.
- **Approval rules** (database owner, test-only)
  - D9: no approval without a verified Enrolment ID.
  - A store can only be linked to an approved application.
  - An approved seller cannot open a second application.
  - History cannot be edited, even by the database owner.
- **Rate limit and hardening**
  - 61 changes in 10 minutes are refused; the limit resets.
  - All functions are `SECURITY DEFINER` with an empty `search_path`.
  - RLS is enabled and forced on all 6 new tables.

**Two real problems were found and fixed during testing:**
1. **History could not be cascade-deleted.** The "history is append-only" rule also blocked the database's own clean-up when an application is deleted. That would have broken account deletion and the future retention clean-up. Direct changes are still refused; only the cascade is allowed (both tested).
2. **Screen 4 would have started with every day closed.** For a seller with an application but no hours saved, Screen 4 would have shown every day closed instead of the approved "all open, enter times" start. Fixed in the adapter.

## Screenshots (real browser, local stack)

| | |
|---|---|
| ![Business, no GST](img/03b/01-business-no-gst.png) Screen 2, no GST: PAN details | ![Business, GST](img/03b/05-business-gst.png) Screen 2, GST-registered |
| ![Bank deferred](img/03b/02-bank-after-approval.png) Screen 5: bank collected after approval | ![Review](img/03b/03-review-agreement.png) Screen 6: verified contact, masked PAN, temporary agreement accepted |
| ![Status](img/03b/04-status-under-review.png) Screen 7: under review | |

## Exact files changed

There is no Git here. A verified backup is in `docs/recovery/step03b-pre-business-registration/` (396 files, SHA-256 manifest checked before editing).

**Local database and functions (`local-dev/seller-auth/`):**
- **New** `supabase/seller/020_seller_applications.sql`: tables, RLS, functions, agreement, `seller_context()` update. Applied to the running local database with `psql`, no reset.
- **New** `supabase/seller/910_onboarding_test_sellers.sql`: synthetic sellers …109–…111.
- **New** `supabase/functions/seller-tax-identity/index.ts` and `supabase/functions/_shared/caller.ts`. The shared caller check is now used by both functions.
- Changed `supabase/functions/seller-email-code/index.ts`: uses the shared caller check; behaviour unchanged, and 02B 73/73 still pass.
- Changed `supabase/config.toml`: the new function with `verify_jwt = true`, and test numbers …109–…111.
- Changed `scripts/guard.mjs`: allows only `functions/.env` holding only PAN keys, and requires `verify_jwt` for both functions.
- **New:** `scripts/generate-local-pan-keys.mjs`, `.gitignore`, `supabase/functions/.env` (generated; never printed).
- **New** `tests/onboarding-integration.mjs`.
- README updated.

**Shared contract:**
- `packages/contracts/src/domain/seller-application.ts` and `src/rpc/seller-application.ts` (v2, additive);
- **new** `test/seller-application-v2.test.ts`.

**Seller portal:**
- **New** `src/local-supabase/onboarding.ts`: the local adapter. Wired in through `src/local-supabase/index.ts`.
- **New** `src/features/onboarding/domain/agreement-repository.ts`. Changed `application-repository.ts` (agreement version on submit), `bank-details-repository.ts` (the `collection` flag) and `store-profile-repository.ts` (categories now come from the contract).
- `src/app/repositories.ts`, `not-configured-repositories.ts`, `src/fixtures/index.ts`: the agreements port. Fixture and release builds have no agreement, so Submit stays disabled there.
- `src/features/onboarding/presentation/ReviewPage.tsx`, `BankPayoutsPage.tsx`, `review.ts`, `application-labels.ts`, `getting-started.ts`, `src/app/RootRedirect.tsx`.
- `src/shared/styles/review.css` (agreement box) and `bank-payouts.css` (greyed deferred fields only).
- `scripts/scan-bundle.mjs`: new markers.
- **New** `src/features/onboarding/presentation/onboarding-local.test.tsx` and `e2e-local/local-onboarding.spec.ts`.
- `e2e-local/local-register.spec.ts`: one expectation updated, because Screen 2 is now connected.

## Remaining problems and open items (nothing here is production-ready)

1. **Admin review is not built.** Approval, changes requested and rejection were only simulated by the database owner in tests. Approval must later create the store and owner membership in one transaction (Proposal 030).
2. **The seller agreement and fees.** Only the temporary local text exists. Legal must provide the real versioned agreement (OD-10).
3. **PAN retention (D14) is provisional.** No automatic deletion yet; waiting for legal. The cascade delete it will need now works.
4. **Bank details, photos and KYC documents** are deferred (D6, D7, D10).
5. **Key rotation** re-encryption of old records is not built (old records keep working on their key version).
6. **The local synthetic-only guards** (Z in PAN/GSTIN, `TEST` Enrolment IDs) must be removed before hosted.
7. **All authentication launch blockers from 02C §8 remain open:**
   - real SMS;
   - Resend;
   - raw API enumeration;
   - CAPTCHA;
   - phone-versus-email session assurance;
   - recovery and identity changes;
   - unconfirmed-account cleanup;
   - hosted verification.
8. **Two CA and legal checks are still pending:** the GST and PAN rules (D16), and MYOON's own GST TCS and e-commerce TDS duties.
9. **The old `/apply` wizard** still exists in fixture mode until you retire it (D15).

## How to explain this to someone

> "After signing up, a seller fills in MYOON's onboarding screens: business and tax, store, location and hours. Each screen is saved to our database as they go, so they can stop and continue later. Sellers without GST give their PAN, which is locked with strong encryption before it is stored, and only the last few characters are ever shown back. Before submitting, they must accept a specific version of the seller agreement. Submitting sends the application for MYOON's review. It does not open a store or let anyone sell; only an approval by MYOON can do that. The database itself enforces who can see and change what, so one seller can never see another's details. All of this was built and tested on a private copy of the system with made-up test data."
