# Step 02A: Seller account creation, audit and plan

Date: 28 November 2026
Status: **plan only.** No code, SQL, configuration or download was changed or started for this step. Step 01B is untouched.
Scope: connect `/register` (Screen 1: mobile number, then business email) to the **local** Supabase stack. The business and store onboarding screens (2–7) are out of scope.

---

## 0. Summary for the owner

1. **Mobile verification is ready to reuse.**
   - The local stack from Step 01B already does real phone OTP.
   - Registration differs from sign-in in one flag: it allows Supabase to *create* the Auth user (`shouldCreateUser: true`).
   - One phone number is always one Auth user, so duplicates cannot happen.
2. **Business email should NOT become a Supabase Auth email.**
   - Putting it on the Auth user would let anyone with access to that inbox sign in as the seller (magic link, email code or password reset), because email sign-in is on for the whole project for the customer app.
   - **Recommendation:** store it as a *verified contact field* on a new `seller_accounts` row, proved with a 6-digit code emailed to Mailpit locally and through Resend later.
3. **Creating an account grants nothing.**
   - Completing `/register` creates a `seller_accounts` row with status `registered`.
   - It does not create a store, an application or a membership, and it does not open any store page.
4. **New SQL, one additive contract field and a 14 MB Mailpit download need your approval** (section 10). An optional 393 MB Edge Runtime download depends on decision D2.

---

## 1. Current implementation audit

| Piece | What exists | Finding |
|---|---|---|
| `RegisterPage.tsx` | One card with four states: mobile → OTP → email → email code. Then `complete()` and on to `/onboarding/business`. | Approved design. **Line 136 redirects away as soon as any session exists**, because the page assumes no session until `complete()`. Supabase creates the session at the OTP step, so resuming needs handling (section 4.4). |
| `RegistrationRepository` (seller-portal port, not a shared contract) | `requestOtp`, `verifyOtp` → `new_account` (with a `registrationToken`) or `existing_account`, then `requestEmailCode`, `verifyEmailCode`, `complete`. Error codes are already defined. | The port fits Supabase without changing shape (section 4). |
| Fixture adapter (`src/fixtures/registration.ts`) | Simulates everything; "existing" is decided by the last two digits of the number. | Stays for fixture mode. Not reused for real logic. |
| Shared contracts | `ContactEmailSchema`, `SellerContextSchema` (`userId`, `memberships`, `application`), `RepositoryError`. | `SellerContext` has **no place for "registered, but no application yet"** (section 4.5). |
| Customer app account creation | Email + password `signUp`. Phone `signInWithOtp` with the default `shouldCreateUser` (creates users). | The same Auth server is shared. A phone registered as a customer is the **same Auth user** if that person registers as a seller. |
| `public.profiles` + `customer_profile_created` trigger | `after insert on auth.users`, so every new Auth user, seller included, gets a `profiles` row (display name). | Harmless, and tested in 01B (number …106). Unverified phone sign-ups also leave a row (section 6, abuse). |
| Step 01B local adapter | `signIn`, `session`, `sellerContext`, local-only safeguards, guard script, test numbers …101–106. | Reused as-is. The sign-in rule "no membership and no application = no seller access" **must learn about registered accounts** (section 4.5). |
| `seller_context()` + `store_staff` (local) | Memberships only; `application` is always null. | Extend it, don't duplicate it. |
| Proposal 025 | `seller_applications`, invitations, `store_capability()`, `seller_context()`. **No seller account or business-email object.** | The readiness register expects "a seller profile linked to the auth user"; that is what this step adds. |
| Readiness register §1 | Says: "Session issued only after verified possession of the phone **and** email." | **Supabase cannot do this.** It issues the session after the phone code. The plan makes that session powerless until the email is verified (decision D5). |
| Local config | `[local_smtp]` (Mailpit) **disabled**; `[edge_runtime]` **disabled**; `[auth.email]` enabled (customer app); `pg_net` and `pgcrypto` available in the database. | Mailpit needs enabling. The CLI 3.2.0 pins `supabase/mailpit:v1.31.3` (**14.3 MB** download). Edge Runtime is `supabase/edge-runtime:v1.79.1` (**393 MB**), only if chosen in D2. |

## 2. What can be reused, and what is missing

**Reused unchanged:**
- the approved `/register` UI, `OtpInput` and `FieldShell`;
- the `RegistrationRepository` port and its error codes;
- the 01B local adapter's client, phone normalisation, masking and error mapping;
- the guard script and build and bundle safeguards;
- `ContactEmailSchema`;
- `store_staff` and `seller_context()`;
- Supabase phone OTP;
- the `profiles` trigger.

**Missing:**

| Missing | Why it is needed |
|---|---|
| `public.seller_accounts` | Records that this Auth user started or finished seller registration, plus the verified business email. Needed to resume and to tell an existing seller from a customer. |
| Business-email challenge store (`seller_private.business_email_challenges`) | Holds hashed one-time codes, expiry, attempts and cooldown. |
| A code mailer | Something server-side must generate the code and send it. Two options are in D2. |
| RPCs | `seller_registration_start()`, `seller_business_email_verify(challenge, code)`, `seller_registration_complete()`. |
| `seller_context()` extension | Report the account status so the portal can route a registered seller, or one interrupted mid-registration. |
| Local registration adapter | Implements `RegistrationRepository` in `src/local-supabase`. |
| Resume handling in `/register` and the landing rule | A signed-in user with `email_pending` goes back to the email step, not to `/apply`. |

## 3. Key concepts, explained simply

- **Sign-in vs sign-up.**
  - *Sign-in* proves you own an existing account. Step 01B used `shouldCreateUser: false`, so no account is ever made.
  - *Sign-up* creates the account if there isn't one. Registration uses `shouldCreateUser: true`.
  - Both screens look the same to the user: number, then code.
- **How Supabase creates a user.**
  - On the first code request for a new number, Supabase inserts a row in `auth.users` with the phone **unconfirmed**.
  - When the correct code comes back, it sets `phone_confirmed_at` and returns a session.
  - The phone column is unique, so a second request for the same number reuses that row.
- **How a profile is created.** The customer app's trigger copies every new `auth.users` row into `public.profiles` (display name only). Seller data does **not** go there; it goes into `seller_accounts`.
- **How mobile verification works.** Exactly as in 01B: Supabase generates, stores (hashed) and checks the code; locally the fixed test codes stand in for SMS.
- **How Mailpit works.** Mailpit is a fake mailbox that runs in Docker. Mail "sent" to any address lands in Mailpit's web page (`http://127.0.0.1:54324`) instead of the internet, so you can read the code without a real email ever leaving the machine. Later, hosted email goes through **Resend**, a real email delivery service, with the same code path and a different destination.
- **How business email is verified (recommended).**
  1. The signed-in, phone-verified user types an email.
  2. The server makes a random 6-digit code and stores only its hash.
  3. The server emails the code.
  4. The user types it back.
  5. The database compares hashes, checks expiry and attempts, then marks that address verified **on that same user's** `seller_accounts` row.
  At no point does a second Auth user exist.
- **How the same identity is kept.** Everything is keyed by `auth.uid()`, the user id inside the session token that phone verification produced. The email is an attribute of that user, never a separate login.
- **How the new user moves on.**
  - `complete` sets `seller_accounts.status = 'registered'`.
  - The portal opens `/onboarding/business` (Screen 2).
  - Those screens and the application they build are the next step (Proposal 025), and still answer "not connected" until then.

## 4. Proposed account-creation flow

### 4.1 Architecture

```mermaid
flowchart LR
  subgraph Browser [Seller portal, dev only]
    R[/register UI/] --> RA[Local registration adapter]
  end
  RA -->|signInWithOtp shouldCreateUser:true / verifyOtp| AUTH[Local Supabase Auth]
  RA -->|rpc seller_registration_start / _complete / email_verify / seller_context| PG[(Local Postgres)]
  RA -->|request email code - D2| MAILER[Code mailer: Edge Function or pg_net]
  MAILER -->|hash only| PG
  MAILER -->|code in email| MP[Mailpit 127.0.0.1:54324]
  AUTH --> PG
  subgraph PG_detail [Postgres]
    U[auth.users] --- P[profiles trigger]
    U --- SA[seller_accounts]
    SA --- CH[seller_private.business_email_challenges]
    U --- SS[store_staff - untouched]
  end
```

### 4.2 Sequence: new number, happy path

```mermaid
sequenceDiagram
  participant S as New seller
  participant P as /register
  participant A as Supabase Auth
  participant DB as Postgres
  participant M as Mailer → Mailpit
  S->>P: mobile 90000 00107
  P->>A: signInWithOtp({phone, options:{shouldCreateUser:true}})
  A->>DB: insert auth.users (phone unconfirmed) → profiles row
  A-->>P: ok (identical for new and existing numbers)
  S->>P: code
  P->>A: verifyOtp → session (user id U)
  P->>DB: seller_context() → no memberships, account: null
  P->>DB: seller_registration_start() → seller_accounts(U, email_pending)
  P-->>S: email step (outcome new_account)
  S->>P: owner@boutique.in
  P->>M: request code (JWT = U)
  M->>DB: new challenge (hash, 10 min, supersedes older)
  M-->>S: email with 6-digit code (Mailpit)
  S->>P: code
  P->>DB: seller_business_email_verify(challenge, code) → verified on U's row
  P->>DB: seller_registration_complete() → status registered (no store, no membership, no application)
  P-->>S: /onboarding/business
```

### 4.3 Every case

| Case | What happens | Outcome returned by `verifyOtp` |
|---|---|---|
| **New number** | Auth user created (unconfirmed) on request, confirmed on correct code. `seller_registration_start()` creates `email_pending`. | `new_account` → email step |
| **Existing customer** (same phone, e.g. customer-app phone user) | No new Auth user: Supabase finds the row by phone. Proving the code proves it is the same person, so the **same identity** continues and gets a `seller_accounts` row. Nothing is merged; it was already one user. | `new_account` → email step |
| **Customer who signed up by email only** (no phone on that user) | A **new, separate** phone Auth user is created. The two are **not** linked or merged automatically (decision D6). | `new_account` |
| **Existing seller** (`registered`, or has any membership or application) | Signed in to that account. Nothing is created. | `existing_account` → landing rule |
| **Incorrect OTP** | Same as 01B: one generic "not correct or has expired" message, digits cleared, no session. | error `OTP_INCORRECT` |
| **Interrupted after the phone step** (tab closed, reload) | The session persists. On return, the landing rule sees `account.status = email_pending` and sends the user to `/register`, which resumes at the **email** step. Re-entering the phone is not needed. | resumes |
| **Interrupted after an email code was sent** | The challenge stays valid for 10 minutes. On resume the user can request a new code (the old one is then superseded). | resumes |
| **Interrupted before the phone code** | An unconfirmed Auth user exists but has no session and no seller row. Starting again works after the 60 s resend wait. | — |
| **Duplicate attempts** (two tabs, double click) | `seller_registration_start()` and `_complete()` are idempotent. A newer email challenge supersedes the older one. The existing `inFlight` guard blocks double submits. | same |
| **Session lost mid-registration** | RPCs return `42501`, which the adapter maps to `REGISTRATION_EXPIRED`, so the UI restarts from the mobile step (existing behaviour). | — |
| **Registered seller, no store yet, uses `/sign-in`** | 01B's sign-in rule is updated: a `registered` or `email_pending` account counts as a seller account, so the user is signed in and routed (resume or onboarding). | `signed_in` |

### 4.4 Resuming in `/register` (frontend, no redesign)

Today `/register` redirects any signed-in user to `/`. The plan:
- `RootRedirect`'s landing rule routes `account.status === 'email_pending'` to `/register`.
- `/register` itself, when a session exists and the account is `email_pending`, opens directly at the email step instead of redirecting.
- Every other signed-in user still goes to `/`, exactly as now.

The markup and copy are unchanged.

### 4.5 Seller context and sign-in compatibility

`SellerContext` today has `memberships` and `application` only. A user who finished registration but has not applied yet has neither, so today they would look like a customer (01B: "no seller access").

**Proposed additive contract field (needs approval):**

```ts
account: z.object({ status: z.enum(['email_pending', 'registered']) }).nullable()
```

This field is `null` for customers.

Routing then becomes:

| State | Where the seller goes |
|---|---|
| Membership | Store (unchanged) |
| Application | Application status (unchanged) |
| `registered` | `/onboarding/business` |
| `email_pending` | `/register` (resume) |
| `null` | Sign-in: "no seller access" (unchanged) |

The alternative without a contract change is a second seller-portal-only RPC and query. It adds a round trip and a second source of truth, so it is not recommended.

## 5. Business email: three options

| | A. Auth email (`updateUser({ email })`, confirm with Supabase's email-change code) | **B. Verified contact field on `seller_accounts` (recommended)** | C. Auth email, then block email sign-in with a Custom Access Token hook |
|---|---|---|---|
| Who verifies | Supabase | Our SQL (hashed code, expiry, attempts) | Supabase |
| Becomes a login | **Yes.** Email sign-in is on project-wide, so the inbox can get a magic link or code, or *reset a password* and then log in. That is a second key to the seller account. | **No.** It is not an Auth identity. | Not if the hook is correct; a bug re-opens it |
| Shared inbox (e.g. `store@…` read by staff) | Staff could take over the owner account | Harmless | Same risk as A if the hook fails |
| Same email already used by a customer account | **Fails** ("already registered"). That blocks the seller and reveals that a customer exists. | Allowed: separate namespace, no enumeration | Fails like A |
| Custom code to write | None | A small, reviewed one-time-code module | An Auth hook (security-critical) |
| Fits "phone is the seller login" (Phase 13B) | No | **Yes** | Partly |

**Recommendation: B.**
- **Security implication:** this is MYOON code generating a one-time code. Steps 01A/01B forbade custom *authentication* OTPs. This code authenticates nobody; it only proves inbox ownership for a contact field, and Supabase offers no built-in way to do that without making it a login. It still needs your explicit approval (D1).
- **Safeguards:**
  - the code comes from a cryptographic random source (rejection sampling, no bias);
  - only SHA-256(challenge id ‖ code) is stored;
  - the code lives 10 minutes and allows 5 attempts;
  - a new code is allowed only after 60 s, with at most 5 per hour per user;
  - a newer code supersedes older ones;
  - the comparison happens inside a `SECURITY DEFINER` function keyed by `auth.uid()`;
  - codes are never logged or returned to the browser.

## 6. Security analysis

| Threat | Control |
|---|---|
| **Account duplication** | `auth.users.phone` is unique, so one phone is one user. `seller_accounts.user_id` is the primary key, so one seller row per user. RPCs are idempotent. |
| **Phone ownership** | Supabase OTP (unchanged from 01B). No seller row exists before the phone code is proved. |
| **Email ownership** | The code reaches only the inbox. It is bound to the user and the exact address; changing the address voids the proof (the current UI already does this). |
| **Account takeover** | The email is never a login (option B). Sign-in stays phone-only. Logout stays local-scope. A customer's identity can only be continued by whoever proves that phone. |
| **Unauthorized privilege** | No RPC in this step writes `store_staff`, `stores` or applications. `seller_accounts` has **no client write grant or policy**: only the RPCs change it, and they set only status and email. Tests will prove that a registered user still has zero memberships and `store_staff` is unchanged. |
| **Registration abuse** | `shouldCreateUser: true` means anyone can make Supabase create an *unconfirmed* user for any number without knowing the code. That costs an SMS when hosted and leaves a `profiles` row; the customer app already has this exposure. Controls: Supabase per-number cooldown (60 s) and hourly SMS cap, Twilio India-only geo permissions (01A), CAPTCHA on the code request before hosted launch (D7), and later an admin cleanup of unconfirmed users older than 24 h. |
| **OTP rate limits** | Phone: Supabase `max_frequency` 60 s, `sms_sent`/hour, `token_verifications` 30 per 5 min per IP. Email: our 60 s / 5 per hour / 5 attempts. |
| **Account enumeration** | The code request answers identically for new and existing numbers (`shouldCreateUser: true` never refuses). The email step reveals nothing about other accounts in option B. |
| **Existing customer protection** | No customer row is changed except gaining a `seller_accounts` row after *they* prove their phone. Customer email and password logins are untouched. Logout is local-scope. |
| **Interrupted recovery** | State is server-side (`email_pending`) and keyed by `auth.uid()`, so it can't be resumed by anyone without that session. |
| **Session before email is proved** | Unavoidable with Supabase (D5). Such a session has `account.status = email_pending` and is refused by every seller operation, because those require membership and capability, which never come from registration. |
| **01B boundaries** | Kept: local-only endpoints, guard, build refusal, bundle scan, no service-role key in the browser, test OTPs only, hosted untouched. The mailer's service key (option D2-a) lives only in the local Edge Function environment, never in Vite variables. |

## 7. Required local configuration (after approval)

| Change | Detail | Download |
|---|---|---|
| Enable Mailpit | `[local_smtp] enabled = true` (UI on `127.0.0.1:54324`, not reachable from outside the machine) | `supabase/mailpit:v1.31.3`, **14.3 MB** |
| Mailer, D2-a (recommended) | `[edge_runtime] enabled = true`. Function `supabase/functions/seller-email-code` sends through Mailpit's HTTP API locally and Resend later (same function, `MAIL_PROVIDER` setting). The code never touches the database in plain text. | `supabase/edge-runtime:v1.79.1`, **393 MB** |
| Mailer, D2-b (lighter) | `pg_net` (already in the image) posts to Mailpit's HTTP API from inside a `SECURITY DEFINER` function. Plain-text code sits briefly in `net.http_request_queue` until sent. | none |
| Test numbers | Add synthetic `919000000107` (new seller) and `919000000108` (customer → seller) to `[auth.sms.test_otp]`. 101–106 stay as they are, so the 01B tests stay valid. | none |
| Guard | Extend `guard.mjs`: Mailpit must stay local; the Edge Function env must name `MAIL_PROVIDER=mailpit` only; still no Resend key locally. | none |
| Unchanged | `[auth.email]` stays on, because the customer app needs it and option B does not use it. | — |

## 8. Required SQL (local seed `seller/010_seller_accounts.sql`, needs approval)

```sql
create table public.seller_accounts (
  user_id uuid primary key references auth.users(id) on delete cascade,
  status text not null default 'email_pending' check (status in ('email_pending', 'registered')),
  business_email text check (business_email = lower(btrim(business_email)) and char_length(business_email) <= 254),
  business_email_verified_at timestamptz,
  registered_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (status <> 'registered' or (business_email is not null and business_email_verified_at is not null and registered_at is not null))
);
-- RLS on and forced; revoke all from public/anon/authenticated; grant select to authenticated;
-- policy: select own row (user_id = auth.uid()). No insert/update/delete policy.

create table seller_private.business_email_challenges (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  email text not null,
  code_hash bytea not null,                  -- sha256(id || code)
  expires_at timestamptz not null,           -- now() + 10 min
  attempts smallint not null default 0,      -- max 5
  consumed_at timestamptz, superseded_at timestamptz,
  created_at timestamptz not null default now()
);  -- no client grants at all
```

Functions. All are `SECURITY DEFINER`, use `set search_path = ''`, read identity from `auth.uid()` only, and have EXECUTE revoked from `public` and `anon`:

| Function | Callable by | Does |
|---|---|---|
| `public.seller_registration_start()` | authenticated | Inserts `email_pending` if no row exists (idempotent). Refuses if the phone is not confirmed. |
| `seller_private.business_email_challenge_create(p_user, p_email, p_code_hash)` | **service_role only** (D2-a) / internal (D2-b) | Enforces the 60 s cooldown and 5 per hour, supersedes older challenges, inserts the new one, returns its id. |
| `public.seller_business_email_verify(p_challenge uuid, p_code text)` | authenticated | Checks the owner is `auth.uid()`, not expired, not consumed, attempts below 5. Compares hashes, marks it consumed, sets `business_email` and `business_email_verified_at`. Generic failure codes. |
| `public.seller_registration_complete()` | authenticated | Requires a verified email. Sets `registered` and `registered_at` (idempotent). **No other table is touched.** |
| `public.seller_context()` (changed) | authenticated | Adds `account: {status}` or null. |

## 9. Required contract change (needs approval)

- `packages/contracts/src/domain/roles.ts`: add the nullable `account` field to `SellerContextSchema` (section 4.5). It is additive, and existing fixtures will return `account: null`, or `registered` for the "newcomer" persona.
- **No change** to `RegistrationRepository`. It is a seller-portal port; the adapter maps `registrationToken` to the session it already holds.
- Seller-portal-only changes:
  - `resolveLanding` gains the two new routes;
  - the 01B sign-in rule changes from "membership or application" to "membership, application or account".

## 10. Owner decisions

| # | Decision | Recommendation |
|---|---|---|
| **D1** | Business email as a verified contact field (option B) rather than an Auth email. This approves the small server-side email-code module described in section 5. | **Approve B** |
| **D2** | Code mailer: (a) Edge Function, 393 MB download, code never stored in plain text, same path as Resend later; or (b) `pg_net`, no download, code briefly in the database queue. | **(a)** if the download is acceptable; (b) is acceptable for local-only use |
| **D3** | Download and enable Mailpit (14.3 MB). | Approve |
| **D4** | Add the nullable `account` field to `SellerContextSchema` (shared contract). | Approve |
| **D5** | Accept that Supabase issues a session after the phone code, before the email is proved. That session has no seller power. This amends readiness register §1. | Accept |
| **D6** | An email-only customer account and a new phone seller account stay **separate users** (no automatic linking). | Accept; linking is a later, explicit feature |
| **D7** | CAPTCHA (Cloudflare Turnstile) on the code request is required before any **hosted** launch of registration; not needed locally. | Accept for hosted |
| **D8** | Business email need **not** be unique across sellers, since it is a contact, not an identity. | Not unique |
| **D9** | Two new synthetic test numbers (…107, …108). | Approve |

## 11. Test plan (to run after implementation, all local)

**Database and RPC (extends `auth-integration.mjs`)**
1. A new number creates exactly one Auth user and one `profiles` row. Requesting again does not create a second.
2. The code request answers identically for a new number and an existing one.
3. Wrong OTP: no session, no `seller_accounts` row.
4. Correct OTP, new number: `start` creates `email_pending`; calling it twice still gives one row.
5. Existing customer (…108) → same user id before and after; gets `email_pending`; customer email and phone sign-in still work.
6. Existing seller (owner …101) → `existing_account`; no `seller_accounts` row created; memberships unchanged.
7. Email code:
   - arrives in Mailpit (read through the Mailpit API);
   - a wrong code is refused;
   - 5 wrong attempts lock the challenge;
   - an expired challenge is refused;
   - a superseded challenge is refused;
   - a request inside 60 s is refused;
   - a 6th request in an hour is refused.
8. A challenge belonging to another user cannot be verified (RPC with someone else's challenge id → refused).
9. `complete` before the email is verified is refused. After verification it gives `registered`; it is idempotent.
10. After `complete`: **zero** memberships, no store, no application. `store_staff` row count unchanged. Protected RPCs still refused.
11. A client cannot write `seller_accounts` (insert/update/delete → `42501`); anon cannot call any new RPC; `SECURITY DEFINER` + `search_path=''` + ACLs checked.
12. Business email is **not** a login: `auth.users.email` stays null; `signInWithOtp({email})` for that address creates nothing and opens no session (with `shouldCreateUser:false` it is refused).
13. Session restoration mid-registration: a new client with the stored session → `seller_context().account.status = email_pending`.
14. 01B regression: all 42 checks still pass, and the …104 customer still gets "no seller access" at sign-in.

**Browser (extends `e2e-local`)**
- New seller full path, reading the email code from Mailpit, lands on `/onboarding/business`.
- Reload during the email step → resumes at the email step.
- Existing owner on `/register` → lands in their store.
- Wrong phone code and wrong email code messages.
- axe on all four states.

**Unchanged suites:** unit tests, typecheck, lint, production build, bundle scan (new rules: Mailpit port and Edge Function URL), and the fixture Playwright regression.

**Not testable locally:** real SMS, real email deliverability (SPF, DKIM, spam) and Resend limits, CAPTCHA, and true single-use or expiring *phone* codes (fixed test codes, as in 01B).

## 12. Estimated effort

| Work | Estimate |
|---|---|
| SQL (table, challenges, 4 RPCs, `seller_context` change) + DB tests | 1 day |
| Mailer (D2-a Edge Function + Mailpit) incl. local guard updates | 0.5–1 day (0.5 for D2-b) |
| Contract field + fixtures + landing rule + sign-in rule | 0.5 day |
| Local registration adapter + `/register` resume | 1 day |
| Browser tests, regression runs, learning doc with screenshots | 1 day |
| **Total** | **about 4–4.5 working days** |

## 13. What will not happen in Step 02B (implementation)

- No hosted change.
- No real SMS or email.
- No Resend account.
- No business, store, tax, bank or application backend (Screens 2–7).
- No store, membership or approval created by registration.
- No change to sign-in behaviour for customers.
- No Git commit.
