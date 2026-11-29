# MYOON Seller Portal — Stage S1B-4B-2: Seller Registration & Onboarding Design Summary

**Date:** 2026-11-13 · **Status:** Design for the fixture build, revised by the acceptance remediation (see [remediation](MYOON_SELLER_S1B4B2_REMEDIATION.md)). No SQL is changed or deployed.

Sources read:
- S0 report: §5 row 1–2, §7.2 Proposal 025, §8.1–8.3, §9.4 authentication flow and landing rules
- S1A foundation, S1B-4A store design and report, S1B-4B-1 team design, report and independent review
- Deployed migrations `20261104060738_home_catalog.sql` (`stores`, `categories.fashion_group`) and `20261109122703_checkout_quotes.sql` (`store_tax_profiles`)
- Local proposal 011 (`store_staff`)
- Contracts `roles.ts` (`SellerContextSchema`), `store-management.ts` (contact schemas) and `team.ts`

## 1. What exists, where

| Object | Stage | What onboarding takes from it |
|---|---|---|
| `public.stores` | **Deployed** (hosted dev) | `name` 1–120, `category_label` ≤ 80, `fashion_groups text[]`, `address` ≤ 240, `description` ≤ 2000, `logo_url`, `cover_image_url`, `location`, `location_verified`, `status ∈ draft/pending/approved/suspended`, `is_verified` |
| `public.categories.fashion_group` | **Deployed** | Allowed groups: `womenswear, menswear, streetwear, footwear, luxury, accessories` (`all` is a browse filter, not a store group) |
| `public.store_tax_profiles` | **Deployed** | `legal_name` 1–200, `trade_name` ≤ 200, `gstin` pattern, `gst_registered`, `seller_state_code` 2 digits, `taxpayer_type ∈ regular/composition/unregistered/sez`, `verification_status` (seller never sets it) |
| `public.store_staff` | **Local proposal 011**, on hold | The owner row that approval would create |
| `public.seller_applications` + its RPCs | **Proposed** (Proposal 025, no SQL) | Everything in this stage |
| `contact_email`, `contact_phone` | **Proposed** (Proposal 026) | Reused contact schemas from S1B-4A |
| `admin_seller_applications_decide` | **Proposed** (Proposal 030, admin panel) | Only the fixture reviewer simulates it |

No onboarding capability is deployed. Today a Supabase Auth user simply has no seller context.

## 2. Proposed RPCs (all `proposed_s0`, Proposal 025)

| RPC | Purpose |
|---|---|
| `seller_context()` | Existing proposed. Its `application` summary now comes from the application record |
| `seller_application_get()` | **New name.** The caller's latest application with feedback and history. There is no id parameter, so another applicant's application cannot be addressed |
| `seller_application_save(p_application_id, p_expected_revision, p_content, p_request_id)` | Create a draft (`p_application_id` null) or update the caller's own draft or changes-requested application. Partial content is allowed |
| `seller_application_submit(p_application_id, p_expected_revision, p_request_id)` | draft or changes_requested → submitted. The server checks completeness |
| `seller_application_withdraw(p_application_id, p_expected_revision, p_reason, p_request_id)` | draft, submitted or changes_requested → withdrawn |

Every mutation:
- carries `p_request_id`
- is keyed by caller and request id, with a fingerprint that includes the expected revision (team-stage pattern)
- returns the earlier answer for a repeat; a reused id with a different payload gets `IDEMPOTENCY_KEY_REUSED`
- returns `REVISION_MISMATCH` for a stale revision

## 3. Application workflow (separate from store status)

Application statuses (the S0 enum, already in `SellerContextSchema`): `draft → submitted → (changes_requested ⇄ submitted) → approved | rejected`, plus `withdrawn`.

- **Applicant actions:** save, submit, resubmit and withdraw.
- **Reviewer actions:** approve, reject (reason required) and request changes (summary plus per-field issues). Only the synthetic fixture reviewer can take these (`createFixtureBackend().applicationReviewer`). They are not reachable from any seller screen, so an applicant cannot approve themselves.
- **Store status is a different field.** Approval creates the store with status `pending` and makes the applicant its owner (S0 §5 row 2). The application stays `approved`, and the store goes live later through admin store approval.
- **Approval in this preview:**
  - The persona "Newly approved owner" already holds the result: application approved, store `devfx-kalam-craft-house` (status `pending`), owner membership.
  - Approving in-session marks the application approved with a labelled notice that no store is created in the preview. No real membership or Auth user is ever created.

## 4. Server rules the fixture enforces (backend requirements)

- **One live application** (draft, submitted or changes_requested) per applicant: `LIVE_APPLICATION_EXISTS`. After a rejection or withdrawal, a new draft may be started. After approval, a new one may not (`ALREADY_APPROVED`).
- **Existing sellers:** an account with active store memberships cannot open an application (`EXISTING_SELLER`). This is a proposed rule pending an owner decision about applying for a second store.
- **Edits:** allowed only in `draft` and `changes_requested`. `submitted` → `APPLICATION_UNDER_REVIEW`. `approved`, `rejected` and `withdrawn` → `APPLICATION_FINALIZED`.
- **Submission completeness:**
  - Required: name, category, at least one fashion group, description (30+ characters), contact name, email and phone, address line, city, state and PIN, legal name, business type, taxpayer type, and the declaration.
  - A GSTIN is required unless the taxpayer type is `unregistered`. Its state code must match the address state.
  - A draft may be partial but every value present must be well formed.
- **Strict input:** the save input is a strict schema. `status`, verification flags, `resultingStoreId`, reviewer fields or any unknown key are refused (`invalid`), so an applicant cannot set verification or approval.
- **Verification is never claimed:**
  - `gstinVerification` is always `unverified` and `locationVerification` is always `not_verified` for applicants.
  - The UI says that MYOON checks the GSTIN, documents and map location after review.
  - There are no uploads, no geocoding and no contact verification. The logo and cover are placeholder tones only.
- **Isolation:** reads and writes resolve the caller from the session. Other accounts get not-found. Query keys are `['application', userId]`, and sign-out clears the cache.

## 4a. Rules added by the acceptance remediation

- **Store address:** `formatStoreAddress()` ("line 1, line 2, city, State PIN") must fit the deployed `stores.address <= 240`. This is checked in drafts and submissions on the field to shorten (M2).
- **GSTIN:**
  - It must pass the deployed `checkout_private.validate_gstin` check digit (L1).
  - It must be empty when the taxpayer type is `unregistered`, in drafts too (H2).
  - Format-valid is never "verified".
- **Current application:** the live record, else the newest by `createdAt` with insertion order as tie-breaker. Creating a draft scans all of the applicant's records (M1).
- **Request ids:** scoped by caller, operation and request id. Duplicates are shared while in flight; a different payload under the same key is refused at once. `withdraw` applies the existing-seller check too (L2).
- **Navigation and errors:**
  - New-application intent (`new=1`) survives every step (H1).
  - Error links keep the field's error and focus it (M3).
  - `LIVE_APPLICATION_EXISTS` offers "Load the latest saved version" (M4).

## 5. Screens

- **`/apply`** is a five-step wizard: Boutique → Contact & address → Business & tax → Branding → Review.
  - Progress indicator (`aria-current="step"`), Back and Next, and Save draft on every step.
  - Next validates the current step and shows an error summary that takes focus.
  - Review shows every step with Edit links and the completeness issues. Submit requires the declaration.
  - A draft resumes at the first incomplete step. `?step=` deep links are supported for "Fix" links.
  - Loading, error and retry states, plus a conflict alert with "Load the latest saved version".
  - Existing sellers see a notice instead of the form. Locked and finalized applications redirect to the status page.
- **`/apply/status`** shows:
  - a status card with application wording kept separate from store status words
  - reviewer feedback with "Fix this" links to the right step
  - the history timeline
  - withdraw, with a confirmation dialog
  - a "Start a new application" path after rejection or withdrawal
  - "Open your store" when the approved application has a store membership
  - a fixture-simulation notice
- **Landing (S0 §9.4):** unchanged. No store and no application → `/apply`. Any application → `/apply/status`. One store → the store. Several → the store picker.

## 6. Personas

| Persona | Application | Stores |
|---|---|---|
| New account (existing) | none | none |
| Applicant with a saved draft (new) | draft, partly filled | none |
| Applicant awaiting review (existing) | submitted | none |
| Applicant asked for changes (new) | changes_requested with field issues | none |
| Applicant not approved (new) | rejected with reason | none |
| Newly approved owner (new) | approved → `devfx-kalam-craft-house` | owner of that pending store |
| Owner of several stores / Counter staff (existing) | none | existing memberships; act as "existing seller" and "unrelated account" |
