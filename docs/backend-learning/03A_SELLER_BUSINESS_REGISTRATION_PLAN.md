# Step 03A: Seller business registration and onboarding, backend plan

Date: 28 November 2026
Status: **audit and plan only.** No code, SQL, configuration or download changed for this step.
Scope: the backend for the approved onboarding Screens 2–7, run locally against the stack from Steps 01B and 02B.

Prior step recorded: **Step 02C.** On 28 Nov 2026 the owner opened the local service from a phone on the same Wi-Fi, and it did not load. That is one spot check, not comprehensive network-isolation testing (02C doc updated). All authentication launch blockers from 02C §8 stay open.

---

## 0. Summary for the owner

1. **Most of the design already exists in code.**
   - The shared contract `seller-application.ts` (Proposal 025) already defines the application:
     - its six statuses;
     - a revision number that stops two saves overwriting each other;
     - duplicate-click protection;
     - reviewer feedback and history;
     - the RPC names.
   - The seller portal already has a repository "port" (an interface the backend must implement) for every screen.
   - Nothing on the server exists yet.
2. **The approved seven-screen flow and the contract's submit rules disagree.** The contract was written for the older `/apply` wizard. It requires:
   - a GST *registration type*;
   - fashion groups;
   - a 30-character description;
   - a typed contact email and phone.

   Screens 2–5 do not collect several of those, and they use a newer 16-category list. **A "submit rules v2" for the seven screens needs your approval** (D3).
3. **GST is not mandatory for every seller.**
   - Since 1 Oct 2023, small sellers of **goods**, selling **within one state**, can sell through a marketplace without GST registration if they have a **PAN** and a **GST Enrolment ID** (Notification 34/2023-Central Tax).
   - MYOON is a Chennai marketplace for goods, so this path matters.
   - **PAN is effectively needed for every seller.** Indian e-commerce TDS (old §194-O, now §393(1) of the Income-tax Act 2025) is 0.1% with a PAN and 5% without.
4. **Minimum sensitive data (recommended):**
   - **Bank details are not stored at this stage.** ADR-010 says account numbers belong with the future payout provider, which is not chosen yet (OD-05).
   - **No KYC document uploads.**
   - **No store images yet** (they would need a new Storage download).
   - **PAN only for non-GST sellers.** For a GST seller the PAN is already inside the GSTIN.
5. **Submitting creates no store, owner membership or privilege.** Only a future admin decision (Proposal 030, not in scope) can do that.
6. **About 5–6 working days** with the recommended decisions. No new downloads.

---

## 1. Current frontend audit (what the screens collect)

The seven-screen onboarding was approved between 16 and 19 Nov 2026. Screen 1 is `/register`, done in Step 02B. The older five-step `/apply` wizard still exists in fixture mode as "the working submission".

| Screen | Route | Fields on screen | Saved through (port) | Today |
|---|---|---|---|---|
| 2 Business & tax | `/onboarding/business` | "Is your business GST-registered?" yes/no. **Yes:** GSTIN, legal business name. **No:** name as per PAN, PAN, GST Enrolment ID (optional on screen). | `SellerApplicationRepository.save` (gstin, legalName, taxpayerType) + `TaxIdentityRepository` (PAN, write-only, masked read) | fixture / not_configured |
| 3 Store setup | `/onboarding/store` | Store name, owner's full name, business type, ≥1 category (16 broad categories), logo and storefront photo (optional) | application save (storeName, contactName, businessType) + `StoreProfileRepository` (categories, images) | fixture / not_configured |
| 4 Location & hours | `/onboarding/location` | Address line 1/2, landmark, PIN, city, state (GST state list), weekly opening hours (overnight allowed, overlap-checked) | application save (address) + `StoreLocationRepository` (landmark, hours) | fixture / not_configured |
| 5 Bank & payouts | `/onboarding/bank` | Account holder name, account number (+ confirm), IFSC | `BankDetailsRepository` (write-only, masked read) | fixture / not_configured |
| 6 Review | `/onboarding/review` | Read-only summary of all groups, with GSTIN, PAN and account masked. **Submit is deliberately disabled** until the seller agreement and fees exist. | reads all ports | review only |
| 7 Status | `/onboarding/status` | Application status, completed steps, reviewer "fix" links, store-ready actions | `SellerApplicationRepository.get` | fixture / not_configured |
| legacy | `/apply`, `/apply/status` | All contract fields, incl. description, contact email/phone, trade name, registration number, taxpayer type, branding tones | application save/submit/withdraw | fixture only |

**Rules the screens already apply (reused as-is):**
- GSTIN pattern + check digit (`isFormatValidGstin`, the same algorithm as the deployed `checkout_private.validate_gstin`).
- GSTIN state code must match the store's state.
- PAN pattern `^[A-Z]{5}[0-9]{4}[A-Z]$`.
- Enrolment ID `^[A-Z0-9]{1,20}$`.
- PIN `^[1-9][0-9]{5}$`.
- The combined store address must be ≤ 240 characters.
- Weekly hours with overlap and overnight checks (`validateWeeklyHours`).
- Account number `^[0-9]{9,18}$`; IFSC `^[A-Z]{4}0[A-Z0-9]{6}$`.
- Lengths: legal name 200, store name 120, owner name 100, landmark 100, city 100.

## 2. Existing backend pieces to reuse

| Piece | Where | Reuse |
|---|---|---|
| `seller_accounts` (registered + **verified business email**) | local seed 010 (02B) | Applicant must be `registered`. **The verified email becomes the application contact email**; it is not asked again. |
| Verified login phone | `auth.users.phone` | Becomes the contact phone; it is not asked again. |
| `seller_private.has_phone_session()` | 02B | Every application RPC requires a phone session (fails closed). |
| `seller_context()` | 01B/02B | Already has `application` (status, proposed store name, updatedAt). It starts returning real data, with no contract change. |
| `store_staff`, `stores`, `store_hours`, `store_tax_profiles` | 01B seed / customer migrations | **Not written by this step.** Their shapes define what approval will copy later (store name 1–120, address ≤ 240, hours rows, legal name 1–200, GSTIN pattern, taxpayer types). |
| `checkout_private.validate_gstin` | customer migration 2026-11-09 | Reused for server-side GSTIN validation, so there is one source of truth. |
| `ApplicationContentSchema`, `SellerApplicationSchema`, RPC contract | `packages/contracts` | Reused; small additive extension (D3). |
| HMAC + Vault pattern, Edge Function pattern, guard, bundle scan | 02B | Reused for PAN (D5) and duplicate detection. |

## 3. What is missing

1. All server objects:
   - `seller_applications` and its child rows;
   - history;
   - idempotency records;
   - the RPCs `seller_application_get/_save/_submit/_withdraw`;
   - PAN protection.
2. **Submit rules matching the seven screens** (contract v2, D3).
3. **The seller agreement text and version** (OD-10, legal). Screen 6's Submit stays disabled until a version exists (D8).
4. Official category taxonomy (D4), store image storage (D6), payout provider and bank tokenisation (D7), a KYC or verification provider (OD-07, manual review at launch).
5. Admin review (Proposal 030 / Admin Panel). Out of scope, so decisions can only be simulated in local tests.

## 4. What Indian rules require (verified, with sources)

| Rule | What it means for MYOON's form |
|---|---|
| **GST registration is not always mandatory.** Notification 34/2023-Central Tax (effective 1 Oct 2023) exempts sellers of **goods** through an e-commerce operator from compulsory registration if they are below the threshold, make **no inter-state supply**, sell in **one State/UT only**, **have a PAN**, and declare PAN, business address and state on the GST portal to get an **Enrolment ID**. No supply through the operator is allowed before the Enrolment ID is granted. | Keep the yes/no question. "No" requires PAN and name as per PAN. The Enrolment ID must exist **before the seller goes live** (D9). MYOON must later stop such sellers' orders crossing state lines; that is a checkout rule, noted for later. |
| **Services are not covered** by that exemption. | MYOON sells goods, so this is fine. If services are ever added, revisit. |
| **Consumer Protection (E-Commerce) Rules 2020, Rule 6.** Sellers give the marketplace their legal name, principal geographic address (HQ and branches), email, customer-care contacts, and **GSTIN and PAN where applicable**. | Legal name, address, verified email and phone are all covered. GSTIN or PAN, as applicable. |
| **E-commerce TDS** (Income-tax Act 1961 §194-O; from 1 Apr 2026, **§393(1)** of the Income-tax Act 2025). The operator deducts **0.1%** of gross sales; **5%** if the seller has not given a PAN; small individual sellers ≤ ₹5 lakh/year with PAN or Aadhaar are exempt. | PAN is needed for every seller eventually. For GST sellers it is characters 3–12 of the GSTIN. |
| **GST TCS (CGST §52).** MYOON as operator collects TCS from registered sellers and files GSTR-8. | MYOON's own compliance, not a form field. For your CA. |

Confidence: the §194-O rate and the Act 2025 change come from the Income Tax Department's own site. The 34/2023 conditions and Rule 6 come from multiple consistent secondary sources (law firms and tax publishers), not the Gazette text itself. **A chartered accountant should confirm before launch.**

## 5. Field by field

Key: **M** = mandatory at submit · **C** = conditional · **O** = optional · **D** = deferred (not collected now) · **A** = automatic (taken from verified data, not typed)

| Field | Screen | Rule | Stored in | Validation | Sensitivity |
|---|---|---|---|---|---|
| GST-registered? | 2 | **M** | `seller_applications.gst_registered` (boolean) | yes or no | low |
| GSTIN | 2 | **C** (if yes) | `seller_applications.gstin` | pattern + check digit (`validate_gstin`); state code = store state | public business ID (it appears on invoices) |
| Legal business name | 2 | **C** (if yes); for "no", the name as per PAN is the legal name | `legal_name` | 1–200 | low |
| GST taxpayer type (regular / composition / SEZ) | — | **not asked** (approved screen). **The reviewer records it** from the GST portal. | `taxpayer_type` (reviewer-set; `unregistered` when "no") | enum | low |
| Name as per PAN | 2 | **C** (if no) | `seller_private.application_tax_identity` | 1–200 | personal |
| PAN | 2 | **C** (if no) | the same private table: **encrypted** (D5) + mask + keyed hash | `^[A-Z]{5}[0-9]{4}[A-Z]$` | **sensitive personal** |
| GST Enrolment ID | 2 | **C** (if no): optional at submit, **required before approval** (D9) | private table | `^[A-Z0-9]{1,20}$` | low |
| Store name | 3 | **M** | `store_name` | 1–120 (fits `stores.name`) | public |
| Owner's full name (contact person) | 3 | **M** | `contact_name` | 1–100 | personal |
| Business type | 3 | **M** | `business_type` | sole proprietorship / partnership / LLP / private limited / other | low |
| Categories | 3 | **M** (≥1) | `store_categories text[]` | from the approved list (D4), no duplicates | public |
| Logo / storefront photo | 3 | **D** (D6) | — | (JPG/PNG/WebP ≤ 5 MB when built) | public |
| Address line 1, line 2, landmark, city, state, PIN | 4 | line 1, city, state, PIN **M**; line 2 and landmark **O** | address columns | lengths, PIN, GST state list, full address ≤ 240 | business address (shown to customers later) |
| Weekly hours | 4 | **M** (≥1 open day with times) (D3) | `seller_application_hours` rows | same shape and rules as `store_hours` | public |
| Contact email | — | **A** (the verified business email from 02B) | read from `seller_accounts` at submit, snapshot on the application | verified | personal |
| Contact phone | — | **A** (the verified login phone) | snapshot at submit | verified | personal |
| Bank account holder, number, IFSC | 5 | **D** (D7). Collected after approval with the payout provider. | — | — | **highly sensitive** |
| Business documents (GST certificate, PAN card image, licences) | — | **D** (D10). Manual check on the GST portal at launch. | — | — | sensitive |
| Trade name, registration number (Udyam / CIN / LLPIN), description, fashion groups, branding tones | `/apply` only | **O**, kept for `/apply` compatibility; not required by v2 | existing contract fields | existing rules | low |
| Seller agreement + declaration | 6 | **M** | `agreement_version`, `agreement_sha256`, `declaration_accepted_at` | the version must be the current published one | legal record |

## 6. Proposed database architecture

All of it is **local seeds** in `local-dev/seller-auth/supabase/seller/020_seller_applications.sql` (none of it goes into the customer app's migrations).

```mermaid
erDiagram
  auth_users ||--|| seller_accounts : "has (02B)"
  seller_accounts ||--o{ seller_applications : "applies"
  seller_applications ||--o{ seller_application_hours : "opening hours"
  seller_applications ||--o| application_tax_identity : "PAN (non-GST only, private)"
  seller_applications ||--o{ seller_application_events : "history (append-only)"
  seller_applications ||--o{ application_requests : "idempotency (private)"
  seller_applications |o--o| stores : "resulting_store_id (set ONLY by future admin approval)"
```

### 6.1 `public.seller_applications`: one row per application

| Column | Meaning (plain words) | Constraint |
|---|---|---|
| `id uuid` | The application's ID | primary key |
| `applicant_user_id uuid` | Who applied (from the session, never typed) | FK → `seller_accounts.user_id`; the account must be `registered` |
| `status text` | Where the application is | `draft / submitted / changes_requested / approved / rejected / withdrawn` |
| `revision integer` | Goes up by 1 on every change; a save must quote the current number, otherwise a stale tab is refused | ≥ 1 |
| `gst_registered boolean` | The Screen 2 answer | null until answered |
| `gstin text` | GST number | pattern + check digit; must be null when `gst_registered = false` |
| `legal_name`, `trade_name` | Names | 1–200 |
| `taxpayer_type text` | Regular / composition / SEZ / unregistered; **the reviewer sets it** for GST sellers | enum or null |
| `business_type text` | Constitution | enum |
| `registration_number text` | Optional Udyam/CIN/LLPIN | contract pattern |
| `store_name`, `contact_name`, `store_categories text[]`, `description` | Store profile | lengths; categories from the approved list |
| `address_line1/2`, `landmark`, `city`, `state_code char(2)`, `postal_code` | Location | lengths; PIN pattern; state in GST list; full address ≤ 240 |
| `contact_email`, `contact_phone` | **Snapshots taken at submit** from verified data | null in a draft |
| `agreement_version`, `agreement_sha256`, `declaration_accepted_at` | Which agreement text was accepted, and when | all set together, at submit |
| `gstin_verification`, `location_verification` | **Reviewer-only** flags | `unverified/verified/rejected`, `not_verified/verified` |
| `feedback_message`, `feedback_field_issues jsonb`, `reviewer_user_id`, `decided_at` | **Reviewer-only** decision | the browser can never write them |
| `resulting_store_id text` | The store created on approval | FK → `stores.id`; **null unless an admin approves** |
| `created_at`, `updated_at`, `submitted_at`, `withdrawn_at` | Timestamps | — |

- **One live application per person:** a partial unique index on `applicant_user_id` where the status is `draft`, `submitted` or `changes_requested`.
- **The browser cannot write this table.** RLS: SELECT own rows only. No INSERT, UPDATE or DELETE grant; every change goes through `SECURITY DEFINER` RPCs.

### 6.2 `public.seller_application_hours`

`(application_id, iso_weekday 1–7, opens_at, closes_at)` is the same shape as `store_hours`, so approval can copy it 1:1. The primary key is `(application_id, iso_weekday, opens_at)`. A save replaces all rows for the application. Overlaps are checked by the same rule as `validateWeeklyHours`. The browser can read only its own rows, and can write nothing.

### 6.3 `seller_private.application_tax_identity` (non-GST sellers only; D5)

| Column | Meaning |
|---|---|
| `application_id` | FK, primary key |
| `name_as_per_pan` | As typed |
| `pan_ciphertext bytea`, `pan_key_version` | PAN encrypted with **AES-256-GCM** by an Edge Function using a key in Edge secrets (ADR-010). The database never sees the PAN in plain text. |
| `pan_last4 char(4)` | For the mask `•••••1234F` |
| `pan_hmac bytea` | Keyed hash. It can spot the same PAN on two applications **without decrypting** (D11), and is never returned. |
| `enrolment_id` | GST Enrolment ID |
| `updated_at` | — |

The private schema has no client grants and is not exposed through the API. Reads return the mask only.

### 6.4 `public.seller_application_events` (history)

`(id, application_id, from_status, to_status, actor 'applicant'|'myoon_reviewer'|'system', actor_user_id, note, created_at)`. It is **append-only**: a trigger refuses UPDATE and DELETE. The applicant reads their own events; this becomes the contract's `history`.

### 6.5 `seller_private.application_requests` (duplicate-click protection)

`(applicant_user_id, request_id, fingerprint, response jsonb, created_at)`, unique `(applicant_user_id, request_id)`.
- Re-sending the same request returns the same answer instead of acting twice.
- The same ID with different content is refused with `IDEMPOTENCY_KEY_REUSED`.
- This is what the contract already specifies.

## 7. Application lifecycle

```mermaid
stateDiagram-v2
  [*] --> draft: first save (Screen 2)
  draft --> draft: save a screen (revision +1)
  draft --> submitted: submit (all v2 rules pass, agreement accepted)
  draft --> withdrawn: withdraw
  submitted --> changes_requested: reviewer (future admin)
  submitted --> approved: reviewer (future admin, creates store + owner membership in ONE transaction)
  submitted --> rejected: reviewer (future admin)
  submitted --> withdrawn: withdraw
  changes_requested --> submitted: fix + resubmit
  changes_requested --> withdrawn: withdraw
  approved --> [*]
  rejected --> [*]
  withdrawn --> [*]
```

**Editable** only in `draft` and `changes_requested`. **Final:** `approved`, `rejected`, `withdrawn`. After a final status a person may start a new draft, except after approval (D12).

```mermaid
sequenceDiagram
  autonumber
  participant S as Registered seller (phone session)
  participant P as Screens 2-7
  participant DB as Postgres RPCs
  participant F as seller-tax-identity (Edge Function)
  S->>P: Screen 2 "No GST": name as per PAN, PAN, Enrolment ID
  P->>DB: seller_application_save(null, null, content, requestId) → draft r1
  P->>F: PAN (JWT) → AES-GCM encrypt, HMAC
  F->>DB: service-role upsert application_tax_identity (ciphertext, last4, hmac)
  S->>P: Screens 3 and 4
  P->>DB: save(id, r1, content, requestId) → r2; save hours → r3
  Note over P,DB: a stale tab with r1 → REVISION_MISMATCH (nothing overwritten)
  S->>P: Screen 6: review, accept agreement vX
  P->>DB: seller_application_submit(id, r3, requestId)
  DB->>DB: lock row → v2 rules → snapshot verified email/phone → status submitted → event row
  DB-->>P: submitted (no store, no membership)
  P-->>S: Screen 7: "Submitted, under review"
```

## 8. RPCs and APIs

Every RPC is `SECURITY DEFINER` with `search_path = ''`, takes the caller from `auth.uid()`, requires a phone session, revokes EXECUTE from `PUBLIC` and `anon`, and returns business outcomes as data (not exceptions) where a counter or event must persist.

| Function | Caller | Does |
|---|---|---|
| `seller_application_get()` | applicant | The caller's latest application as `SellerApplication` (contract), with hours, history and PAN **mask** |
| `seller_application_save(p_application_id, p_expected_revision, p_content, p_request_id)` | applicant | Creates a draft (null id) or updates their own live editable one. Strict content: unknown keys and reviewer fields are refused. Draft-mode checks only. |
| `seller_application_hours_save(p_application_id, p_expected_revision, p_hours, p_request_id)` | applicant | Replaces the hours (or folded into `save` via the v2 content, D3) |
| `seller_application_submit(p_application_id, p_expected_revision, p_agreement_version, p_request_id)` | applicant | v2 submit rules, agreement check, contact snapshots, status → `submitted`, event. **Creates nothing else.** |
| `seller_application_withdraw(p_application_id, p_expected_revision, p_reason, p_request_id)` | applicant | → `withdrawn`, with an event |
| `seller-tax-identity` (Edge Function) + `seller_application_tax_identity_put(...)` (service role only) | applicant via function | Encrypt and store the PAN; return the mask |
| `seller_application_tax_identity_clear(p_application_id)` | applicant | Removes the PAN when they switch to "GST-registered" |
| `seller_context()` | applicant | Unchanged shape. `application` now comes from the table. |
| `admin_seller_applications_decide(...)` | **future admin only** (Proposal 030) | **Not built.** Local tests simulate decisions with direct SQL as the database owner, clearly marked. |

**Frontend (no redesign):**
- A local adapter implements the existing five ports.
- Screen 6's Submit becomes enabled **only** when an agreement version exists (D8); otherwise it stays disabled exactly as approved.
- `BankDetailsRepository` stays `not_configured` (D7), so Screen 5 keeps its honest "not connected" state, or gets a "collected after approval" note (D7).

## 9. Validation rules

- **Draft (every save):** only values that are present must be well formed. That covers GSTIN pattern and check digit, PAN and Enrolment ID formats, PIN, lengths, address ≤ 240, known categories, hours shape and overlaps. A GSTIN together with "not registered" is refused.
- **Submit v2 (seven screens):**
  - the GST answer is given;
  - **yes:** valid GSTIN + legal name, and the GSTIN state equals the store state;
  - **no:** name as per PAN + PAN saved;
  - store name, owner name, business type, ≥1 category;
  - address line 1, city, state, PIN;
  - ≥1 open day with valid times;
  - the agreement version accepted;
  - the account is `registered` with a verified email.

  The rule lives **in SQL**, mirrored by a contract helper `applicationSubmitIssuesV2` so the screens show the same messages.
- **Server-side always:** the browser's checks are for comfort only. Every rule above is re-checked in SQL.

## 10. Security requirements

| Threat | Protection |
|---|---|
| Reading or changing someone else's application | No RPC takes a user ID; an application ID that is not yours answers "not found". RLS: select own rows. |
| Changing status or reviewer fields | Content is a strict object; status, verification, feedback and `resulting_store_id` have no client write path. Only the future admin RPC may set them. |
| Store creation or privileges | No applicant RPC writes `stores`, `store_staff`, `store_hours` or `store_tax_profiles` (tested by row counts). Approval (future) does it in one transaction. |
| PAN exposure | Encrypted outside the database key domain (ADR-010); mask-only reads; keyed hash for duplicates; never logged; synthetic PANs only locally (the guard and tests use a reserved synthetic pattern) |
| GSTIN | Public business identifier; stored plainly but shown masked on Screen 6; checksum validated |
| Bank details | **Not stored at all** in this step (D7) |
| Documents | **None collected** (D10). When added: a private Storage bucket, applicant-only write, reviewer read, size and type checks, signed short-lived URLs. |
| Duplicate applications | One live application per applicant (unique index); idempotent request IDs; the same GSTIN or PAN on another live application is **flagged to the reviewer, not blocked** (D11; a business may have several stores) |
| Concurrent requests | Row lock + revision compare-and-set; idempotency table; one transaction per RPC |
| Non-phone sessions | `has_phone_session()` on every RPC, so password or email sessions get nothing |
| Abuse | One live application; save and submit rate limits (D13, e.g. 60 saves per 10 min); CAPTCHA before hosted (02B D7) |
| Retention | Rejected or withdrawn applications: PAN ciphertext deleted after N days (D14) |
| Local only | Same guard, build refusal and bundle scan; new scan markers for the new RPC and function names |

## 11. Test plan (local, after approval)

**Database and RPC:**
1. Unregistered (no seller account) or non-phone session: every RPC refused.
2. Draft creation; second draft refused (`LIVE_APPLICATION_EXISTS`).
3. Save with a stale revision → `REVISION_MISMATCH`, nothing changed.
4. The same request ID twice → one effect. The same ID with a different payload → `IDEMPOTENCY_KEY_REUSED`.
5. Strict content: sending `status`, `resulting_store_id` or verification flags is refused.
6. GSTIN: bad pattern, bad check digit, state mismatch at submit, GSTIN together with "unregistered".
7. PAN:
   - the Edge Function encrypts, and the DB row holds no plaintext;
   - the mask is correct;
   - the keyed hash is stable for the same PAN and differs from an unkeyed hash;
   - `clear` removes it;
   - another user cannot read or replace it.
8. Hours: overlaps and overnight; replace-all semantics.
9. Submit:
   - every v2 rule fails individually;
   - with no agreement version → refused;
   - success → `submitted`, contact snapshots, an event row;
   - a second submit refused;
   - editing a submitted application refused.
10. After submit: **store_staff, stores, store_hours and store_tax_profiles row counts unchanged**; `seller_context()` shows `application.status = submitted` and still zero memberships.
11. Withdraw from each allowed state; refused from final states.
12. Simulated reviewer decisions (owner-only SQL, marked as test-only): `changes_requested` → editable again → resubmit; `rejected` and `withdrawn` are final.
13. Cross-user: another user's application ID → not found everywhere.
14. Anonymous: every RPC → `42501`. Private schema not exposed.
15. Concurrency: parallel saves with the same revision → exactly one wins; parallel submits → exactly one.
16. Events are append-only (UPDATE/DELETE refused).
17. Regression: the 01B (42) and 02B (73) suites.

**Browser:**
- Screens 2→3→4→6→7 end-to-end against the local stack: GST path and non-GST path.
- Reload resumes each screen.
- Stale-tab conflict message.
- Submit enabled only with an agreement version.
- Status screen.
- No store access afterwards.
- axe on every screen.

**Unchanged:** unit tests, typecheck, lint, production build, bundle scan, fixture Playwright regression.

## 12. Estimated effort (recommended decisions)

| Work | Days |
|---|---|
| SQL: tables, RLS, 6 RPCs, v2 submit rules, events, idempotency + DB tests | 2 |
| PAN Edge Function (AES-GCM + HMAC) + guard and secret handling | 0.5–1 |
| Contract v2 (additive fields + `applicationSubmitIssuesV2`) + tests | 0.5 |
| Local adapters for the 4 used ports + Screen 6 submit enablement + Screen 7 | 1.5 |
| Browser tests, regression, doc with screenshots | 1 |
| **Total** | **about 5.5–6** |

Each deferred item adds time when you approve it:

| Deferred item | Extra |
|---|---|
| Images | about 1.5 days, plus a download of the storage image (CLI 3.2.0 pins `storage-api:v1.96.0`, not cached) |
| Bank tokenisation | after a payout provider is chosen |
| Documents | about 2 days |
| Admin Panel | separate |

## 13. Decisions requiring your approval

| # | Decision | Recommendation |
|---|---|---|
| **D1** | Build the application backend per Proposal 025 as local seeds (tables in §6). | Approve |
| **D2** | Store fields as **typed columns** (strong checks, easy copy to `stores` at approval) rather than one JSON blob. | Typed columns |
| **D3** | **Contract v2** (additive): add `storeCategories`, `landmark`, `weeklyHours` to the application content; add `applicationSubmitIssuesV2` for the seven screens (drops required taxpayer type, fashion groups, description and typed contact email/phone; uses the verified ones). Keep v1 for `/apply`. | Approve |
| **D4** | Use the 16 broad categories already on Screen 3 as the official list for now. | Approve (revisit before launch) |
| **D5** | PAN for non-GST sellers: encrypted by an Edge Function with AES-256-GCM (ADR-010), key in local Edge secrets (generated, git-ignored, never in the browser), plus mask and keyed hash. Alternative: store **only** the mask + keyed hash now, and collect the full PAN later at payout/KYC. | Encrypt (needed for TDS reporting later); synthetic PANs only locally |
| **D6** | Defer the store logo and storefront photo (no Storage service yet; would need a new image download). | Defer |
| **D7** | **Do not store bank details** until a payout provider is chosen (ADR-010, OD-05). Screen 5 stays "not connected", or shows "added after approval". | Defer storage; keep the screen as is |
| **D8** | Enable Screen 6 Submit **only** with an agreement version. Locally use a clearly synthetic "LOCAL-DRAFT-0" text; the real text comes from legal (OD-10) before hosted. | Approve |
| **D9** | Non-GST sellers: Enrolment ID optional at submit, **required before approval** (reviewer checklist). | Approve |
| **D10** | No KYC document uploads at this stage; the reviewer checks GSTIN or Enrolment on the GST portal manually (OD-07). | Approve |
| **D11** | Same GSTIN or PAN on another live application: **flag to the reviewer, don't block**. | Flag |
| **D12** | After `rejected` or `withdrawn` a new draft is allowed; after `approved`, no second application (a future "add another store" flow). Existing store members cannot apply (`EXISTING_SELLER`). | Approve |
| **D13** | Save and submit rate limits (e.g. 60 saves / 10 min / user). | Approve |
| **D14** | Retention: delete PAN ciphertext 90 days after rejection or withdrawal (legal to confirm). | Approve, pending legal |
| **D15** | Keep `/apply` (the legacy wizard) fixture-only, or retire it once the seven screens work end-to-end. | Retire after Step 03B passes |
| **D16** | Ask a chartered accountant to confirm §4 (34/2023 conditions, §393(1) PAN rule, MYOON's TCS duties) before hosted launch. | Approve |

## Sources

- [Income Tax Department: Section 194-O text (0.1% from 1-10-2024)](https://www.incometaxindia.gov.in/w/section-194-o-5)
- [Income Tax Department: Income-tax Act 2025 in force from 1 April 2026 (press release)](https://www.incometaxindia.gov.in/documents/d/guest/press-release-income-tax-act-2025-comes-into-force-from-01-april-2026-pdf)
- [TDSMAN: e-commerce TDS under §393(1) (194-O)](https://blog.tdsman.com/2026/11/tds-on-e-commerce-transactions-section-3931-194o/)
- [ClearTax: Section 194-O, PAN and 5% rate](https://cleartax.in/s/section-194o)
- [TaxGuru: GST on online businesses, registration exemption](https://taxguru.in/goods-and-service-tax/gst-online-businesses-india-registration-tcs-section-95-oidar.html)
- [Batuk Consultancy: Notification 34/2023 conditions](https://batukconsultancy.com/simplified-overview-of-gst-notification-no-34-2023-exemptions-for-e-commerce-suppliers/)
- [Fintax: Exemption from GST registration for supplies through e-commerce operators](https://fintaxblog.com/exemption-from-gst-registration-for-supplies-thru-ecom-operators/)
- [Trilegal: Consumer Protection (E-Commerce) Rules 2020 (text)](https://trilegal.com/wp-content/uploads/2021/11/Consumer-Protection-E-Commerce-Rules-2020.pdf)
- [Khaitan & Co: E-Commerce Rules 2020 summary](https://khaitanco.com/sites/default/files/2020-08/Stricter%20Regulations%20on%20E-Commerce%20%E2%80%93%20The%20Consumer%20Protection%20(E-Commerce)%20Rules,%202020.pdf)
