# Step 02B: Seller account creation (local)

Date: 28 November 2026
Scope: local development only. Hosted Supabase is unchanged, and phone sign-in is still off there. No real SMS or email was sent; every email went to the local Mailpit inbox.

## Status at a glance

| Item | Status |
|---|---|
| Phone registration (sign-up), mobile OTP, seller account record | **Working and tested locally** |
| Business email collection and verification (Edge Function → Mailpit, HMAC-protected codes) | **Working and tested locally** |
| Account completion, resume after reload, existing-seller redirect, onboarding routing | **Working and tested locally** |
| Store, membership, application or any seller privilege from registration | **None created** (tested) |
| Real email (Resend), real SMS, CAPTCHA, hosted deployment | **Not built.** Required before hosted activation (D7). |
| Screens 2–7 (business onboarding) | Not built. `/onboarding/business` still says "not connected". That is Step 03. |
| **Open finding:** local ports reachable on the Wi-Fi network | Needs your decision (section 12) |

---

## 1. Sign-up vs sign-in

| | Sign-in (`/sign-in`, Step 01B) | Sign-up (`/register`, this step) |
|---|---|---|
| Supabase call | `signInWithOtp({ phone, options: { shouldCreateUser: false } })` | `signInWithOtp({ phone, options: { shouldCreateUser: true } })` |
| Unknown number | Refused; no account is made | Supabase **creates** the Auth user |
| Known number | Signs in | Signs in to the **same** user; never a second one |

Both screens look the same to the seller: number, then a 6-digit code.

## 2. How Supabase creates an Auth user (observed)

1. The first code request for a new number inserts **one** row in `auth.users`, with the phone *unconfirmed*. Tested: exactly 1 row, and a second request inside 60 s is refused (`over_sms_send_rate_limit`) without creating another.
2. The customer app's existing trigger also creates a `profiles` row for that user (tested). It is harmless; seller data lives elsewhere.
3. The correct code confirms the phone and returns a session. Its JWT records how the session was made in an `amr` claim; for this session it is `otp` (tested).

## 3. Reusing the same identity

The phone column is unique, so **one phone number is one Auth user**. A customer who already uses MYOON with that number keeps the *same* user id when they register as a seller (tested with the synthetic customer …108).

An email-only customer account is **not** merged with a phone seller account (D6). They stay separate users.

## 4. Why the business email is not a login

Email sign-in is switched on for the whole project, because the customer app uses it. If the business email were the Auth user's email, anyone who could read that inbox could sign in as the seller: by magic link, by email code, or by resetting a password. With a shared `store@` inbox, staff could take over the owner account. If the address already belonged to a customer account, Supabase would also refuse it and reveal that fact.

So the business email is a **verified contact field** on `seller_accounts` (D1). It never touches `auth.users.email`. Tested:
- `auth.users.email` stays null;
- an email sign-in attempt for that address is refused, and no user exists with it.

## 5. What runs where

```mermaid
flowchart LR
  subgraph Browser["Seller portal (vite dev, localhost:5174)"]
    R["/register (approved design)"] --> RA["Local registration adapter<br/>src/local-supabase"]
  end
  RA -- "signInWithOtp / verifyOtp (phone)" --> K["Local gateway 127.0.0.1:54321"]
  RA -- "rpc: seller_registration_start / _complete,<br/>seller_business_email_verify, seller_context" --> K
  RA -- "functions.invoke('seller-email-code')" --> K
  K --> AUTH["Auth (GoTrue v2.198.0)"]
  K --> REST["PostgREST v16.5"]
  K --> EF["Edge Runtime v1.79.1<br/>seller-email-code"]
  EF -- "GET /auth/v1/user (who is calling?)" --> AUTH
  EF -- "service-role RPC: challenge_create /<br/>delivery_failed" --> REST
  EF -- "POST /api/v1/send" --> MP["Mailpit v1.31.3<br/>(local inbox)"]
  REST --> DB[("Postgres 17.12<br/>seller_accounts<br/>seller_private.business_email_challenges<br/>Vault: HMAC key")]
  AUTH --> DB
```

- **Edge Function.** A small piece of server code that Supabase runs for us, outside the browser. Ours is called `seller-email-code`. It confirms the caller with the Auth server and asks the database to create a code. It emails that code and never stores or logs it.
- **Mailpit.** A fake mailbox in Docker. Every email "sent" locally lands at `http://127.0.0.1:54324` instead of the internet.
- **Resend, later.** The same Edge Function gets a second delivery adapter (`mailer.ts` already has the switch). On hosted, `MAIL_PROVIDER=resend`, with the API key stored as a Supabase secret. In this step the Resend branch deliberately fails closed: no account, key or endpoint exists. The guard refuses any provider but Mailpit, and any Resend, SMTP, SendGrid or Mailgun reference.

## 6. The full flow

```mermaid
sequenceDiagram
  autonumber
  participant S as Seller
  participant P as /register + adapter
  participant A as Auth
  participant DB as Postgres
  participant F as seller-email-code
  participant M as Mailpit
  S->>P: 90000 00107 → Send code
  P->>A: signInWithOtp(shouldCreateUser: true)
  A->>DB: insert auth.users (unconfirmed) → profiles trigger
  S->>P: 6-digit phone code
  P->>A: verifyOtp → session (amr: otp)
  P->>DB: seller_context() → no membership, account null
  P->>DB: seller_registration_start() → seller_accounts(email_pending)
  S->>P: business email → Continue
  P->>F: invoke (user JWT)
  F->>A: GET /auth/v1/user ✓, amr contains otp ✓
  F->>DB: challenge_create(user, email) [service role]
  Note over DB: lock account row → limits → supersede old →<br/>CSPRNG code → HMAC(Vault key, challenge|user|email|code)
  DB-->>F: challengeId + code (once)
  F->>M: email with the code
  F-->>P: challengeId (never the code)
  S->>P: 6-digit email code
  P->>DB: seller_business_email_verify(challenge, code)
  DB-->>P: verified (or incorrect / locked / expired, counted and committed)
  P->>DB: seller_registration_complete(email) → registered
  P-->>S: /onboarding/business (Step 03)
```

## 7. How email codes are protected

| Requirement | How |
|---|---|
| Secure random | `seller_private.random_six_digit_code()`: 4 bytes from `gen_random_bytes` (a cryptographic random source), rejection sampling so there is no bias toward any digits |
| Keyed, not a bare hash | `code_mac = HMAC-SHA-256(key, "myoon-business-email-v1" ␟ challenge id ␟ user id ␟ email ␟ code)`. Tested: the stored value differs from a plain SHA-256 of the code *and* of the bound fields. |
| Challenge identity first | The challenge id is generated **before** the MAC is computed, and the MAC binds it, so a code is valid only for that challenge, user and address |
| No plaintext code stored | Only the 32-byte MAC is stored (tested by scanning the row). The code leaves the database once, to the Edge Function, for the email. |
| Secret never in the browser | The key is 32 random bytes generated *inside* the database at seed time and stored in **Supabase Vault** (encrypted at rest). It is in no file, no environment variable and no Edge Function, and only `SECURITY DEFINER` code reads it. |
| Never logged | The Edge Function logs nothing about codes. Codes and tokens are in no URL. Test output reads codes from Mailpit only to type them back. |
| 10-minute expiry | `expires_at = now() + 10 min`, checked by the server (tested with server-side time travel) |
| Max 5 wrong attempts | A counter on the challenge; the fifth wrong attempt locks it, and the right code is refused afterwards (tested) |
| Counter can't be rolled back | Verification **returns** `{result: 'incorrect'}` instead of raising an error, so the counter update commits (tested: it persisted, and 3 parallel wrong attempts all counted) |
| 60 s resend cooldown | Checked under a per-user row lock (tested: 3 parallel requests → exactly 1 created, 1 email sent) |
| 5 codes per hour | Counted under the same lock (tested) |
| Older codes invalidated | A new code supersedes the open ones (tested) |
| No reuse | A used challenge answers `invalid` (tested, including 2 parallel correct attempts → exactly 1 success) |
| Address change voids proof | A code for a different address clears the earlier verification; completing with the old address is refused (tested) |
| Delivery failure | If Mailpit/Resend fails, the challenge is voided so the code can never be used. The seller sees "could not be sent". A failed send does not start the cooldown but does count toward the hourly cap (tested by stopping Mailpit). |
| Constant-time-ish compare | Compares SHA-256 of the two MACs, so the comparison doesn't leak where they differ |

**Rotating the key.**
1. Create `seller_email_code_hmac_v2` in Vault, with 32 random bytes.
2. Change `seller_private.email_code_current_key_version()` to return 2.
3. Each challenge remembers its `key_version`, so codes issued under v1 keep working.
4. After 10 minutes (the longest a code lives), delete v1.

On hosted, the secret will be created by an administrator directly in Vault. It is never put in a migration file.

## 8. `seller_accounts` and the RPCs

```sql
public.seller_accounts (user_id pk → auth.users, status 'email_pending' | 'registered',
  business_email, business_email_verified_at, registered_at, created_at, updated_at)
-- RLS enabled and forced; browser: SELECT own row only. No insert/update/delete grant or policy.
```

| Function | Who can call it | What it does |
|---|---|---|
| `seller_registration_start()` | signed-in, phone session | Creates `email_pending` (idempotent). Refuses existing sellers. Returns the status and any pending email (for resume). |
| `seller_business_email_challenge_create(user, email)` | **service role only** (the Edge Function) | Limits, supersede, CSPRNG code, HMAC, insert |
| `seller_business_email_challenge_delivery_failed(challenge)` | **service role only** | Voids an undelivered code |
| `seller_business_email_verify(challenge, code)` | signed-in, phone session | Expiry, attempts, HMAC compare. Stores the verified email on the caller's own row. |
| `seller_registration_complete(email)` | signed-in, phone session | Requires that exact verified email. Sets `registered`. **Touches nothing else.** |
| `seller_context()` (extended) | signed-in | Adds `account: {status}`. Non-phone sessions get no standing at all. |

Every function uses `SECURITY DEFINER` with `search_path = ''`, schema-qualified names, identity from `auth.uid()` only, and EXECUTE revoked from `PUBLIC` and `anon`.

The private schema is not exposed through the API (`PGRST106`). An authenticated user calling the service-role functions gets `42501`. All of this is tested.

The `SellerContextSchema` change is **additive and optional** (`account` may be missing, null, `email_pending` or `registered`). Older responses still parse, and an unknown status is rejected (tested). Missing or null never grants anything, and even `registered` only changes *where the seller is sent*: store pages still require an active membership.

## 9. Phone-session assurance (an honest finding)

The task asked whether the server can tell that the *current session* came from the phone.

**What Supabase gives:** the JWT `amr` claim. A password session says `password` (tested). But **phone OTP and email OTP both say `otp`** (tested: an email-OTP session's `amr` is `otp`). No authoritative "this session came from the phone" signal exists.

**What we enforce (minimum secure rule, fail closed):** `seller_private.has_phone_session()` requires all of:
- the session's `amr` contains `otp`;
- the user's phone is confirmed;
- the user has **no email** and no identity other than `phone`.

For such a user an `otp` session can only have come from the phone. Every registration RPC, the Edge Function and `seller_context()` use this rule.

Tested results:

| Session | Result |
|---|---|
| Password session of a seller | No standing, RPCs refused, Edge Function `403` |
| Seller who added and confirmed an email, then signed in by email OTP | No standing |

**Limitation:** a seller who adds an email to their *login* account also loses seller access from their phone session, because it fails closed (tested). The seller portal never offers adding a login email, so this needs a deliberate action. A real correction needs Supabase to distinguish phone and email OTP. Until then the safest options are to keep this rule, or later to forbid email or password on seller Auth users through an admin process. **No new authentication architecture was introduced.**

## 10. Resuming after a reload

- **The session survives a reload.**
  - The landing rule sends `account.status = email_pending` to `/register`.
  - `/register` calls `registration.resume()` and opens at the email step.
  - It shows the caller's verified number ("+91 90000 00107 verified") and pre-fills the address a still-valid code was sent to.
- **The email was already proved:** `/register` opens at "verified" and only asks to finish.
- **Nothing to resume:** the normal landing rule applies.
- **Nothing is discarded silently.** A signed-in customer with no seller account is never given one just by opening `/register`.

## 11. Store privileges stay closed

Tested after completing registration:
- zero memberships, no application;
- no `store_staff` row was created (total row count unchanged);
- the user reads no `store_staff` rows;
- `/s/local-test-store-a` shows "not available to your account".

No RPC in this step writes stores, memberships, applications, products, inventory, orders or payments. **Account creation is not seller approval.**

## 12. Open finding: local ports are reachable on the Wi-Fi network

Docker Desktop publishes the stack's ports on **all network interfaces**, including the API gateway (54321) and, from this step, Mailpit (54324), whose inbox shows the codes. Three things make them likely reachable from other devices on the same Wi-Fi:
- this computer's Wi-Fi is set to **Public**;
- Windows Firewall has an inbound **allow** rule for Docker Desktop on the Public profile;
- the Supabase CLI has no bind-address setting.

This was already true for the gateway since Step 01B; I missed it then.

Fixing it changes a Windows security setting, so it needs your approval. One option:

```powershell
New-NetFirewallRule -DisplayName "MYOON local Supabase - block LAN" -Direction Inbound -Action Block -Protocol TCP -LocalPort 54320-54329 -RemoteAddress Any -Profile Any
```

A block rule overrides Docker's allow rule; `localhost` access is not affected. The alternative is to switch the Wi-Fi profile to Private, but that changes other sharing behaviour.

## 13. Exact files changed

There is no Git here. A verified backup is in `docs/recovery/step02b-pre-account-creation/` (392 files, SHA-256 manifest checked before editing).

**Local workspace (`local-dev/seller-auth/`)**
- `supabase/config.toml`:
  - Mailpit enabled;
  - Edge Runtime enabled, with `MAIL_PROVIDER = "mailpit"` and the local `MAILPIT_URL`;
  - `[functions.seller-email-code] verify_jwt = true`;
  - test numbers …107 and …108.
- **New** `supabase/seller/010_seller_accounts.sql`: tables, Vault key, functions, the `seller_context()` extension, and the synthetic …108 customer. It was applied to the running local DB with `psql` (no reset).
- **New** `supabase/functions/seller-email-code/index.ts` and `mailer.ts`.
- `scripts/guard.mjs`: also enforces Mailpit-only email, no mail credentials, no env files in `functions/`, `verify_jwt`, and no `RESEND_API_KEY`/SMTP in the shell (each refusal tested).
- `tests/auth-integration.mjs`: one expectation updated for the approved `account` field.
- **New** `tests/registration-integration.mjs` (results in `tests/registration-results.json`).

**Shared contract (approved D4):**
- `packages/contracts/src/domain/roles.ts`: optional `account`.
- `test/seller-application.test.ts`: 3 compatibility tests.

**Seller portal:**
- `src/features/auth/domain/registration-repository.ts`: `resume()`, `RegistrationResume`, 3 error codes.
- `src/local-supabase/index.ts`: local registration adapter, `hasSellerStanding()`, updated sign-in rule.
- `src/features/auth/presentation/RegisterPage.tsx`: resume, and messages for lock, limit and delivery failure. Same design.
- `src/features/stores/context-queries.ts` (+ test) and `src/app/RootRedirect.tsx`: landing for `email_pending` and `registered`.
- `src/app/not-configured-repositories.ts`, `src/fixtures/registration.ts`: `resume` returns null; fixtures are unchanged otherwise.
- `scripts/scan-bundle.mjs`: new markers (Edge Function name, registration RPC names).
- **New:**
  - `src/features/auth/presentation/register-resume.test.tsx`;
  - `e2e-local/local-register.spec.ts`;
  - screenshots in `docs/backend-learning/img/02b/`.

**Not changed:** hosted Supabase, `customer_app/` (its migrations are only read), the Step 01B tables and their test accounts …101–106.

**Downloads:**

| Image | Download (compressed) | On disk |
|---|---|---|
| `public.ecr.aws/supabase/mailpit:v1.31.3` | 14.3 MB | 50.7 MB |
| `public.ecr.aws/supabase/edge-runtime:v1.79.1` | 393.1 MB | 1.14 GB |

The Edge Function imports nothing from the internet.

## 14. Code examples (actual)

**The Edge Function never hands the code to the browser** (`functions/seller-email-code/index.ts`):

```ts
const created = await serviceRpc('seller_business_email_challenge_create', { p_user: user.id, p_email: body.email });
...
const delivered = await mailer.send({ to: email, subject: 'Your MYOON business email code', text: `${code} is your MYOON ...` });
if (!delivered) {
  await serviceRpc('seller_business_email_challenge_delivery_failed', { p_challenge: challengeId });
  return reply(200, { result: 'delivery_failed' });
}
return reply(200, { result: 'created', challengeId, expiresInSeconds, resendAfterSeconds });
```

**A wrong code is counted and committed, never raised** (`010_seller_accounts.sql`):

```sql
update seller_private.business_email_challenges set attempts = attempts + 1 where id = v_challenge.id;
return jsonb_build_object('result', case when v_challenge.attempts + 1 >= 5 then 'locked' else 'incorrect' end, ...);
```

**Completion grants nothing:**

```sql
update public.seller_accounts set status = 'registered', registered_at = now(), updated_at = now()
where user_id = v_user;   -- the only write; no store, membership or application
```

## 15. Test results (actual runs)

| Suite | Result |
|---|---|
| **Registration integration** (`registration-integration.mjs`, real local stack) | **73 / 73 passed**, plus 3 recorded observations |
| Step 01B integration (`auth-integration.mjs`) | **42 / 42 passed** (rerun after the SQL change) |
| Registration browser tests (`e2e-local/local-register.spec.ts`, Edge, real stack, axe on all 4 states) | **3 / 3 passed** |
| Step 01B browser tests (`e2e-local/local-signin.spec.ts`) | **3 / 3 passed** |
| Seller-portal unit tests | **641 / 641** (59 files) |
| Contract tests | **131 / 131** |
| Typecheck, lint, production build, bundle scan (25 rules) | All clean. The release bundle has no Supabase, Mailpit or registration-RPC traces. |
| Existing fixture browser regression (3 viewports) | **484 passed, 2 skipped (pre-existing), 0 failed**. Fixture sign-in and registration are unchanged. |

**What the 73 checks cover:**
- sign-up creates exactly one user;
- one identical *screen* answer for new and existing numbers;
- cooldown;
- a wrong phone code creates nothing;
- `amr`;
- idempotent start;
- all RPC permissions (authenticated, anonymous, service-only, private schema);
- browser writes to `seller_accounts` refused;
- code issued, mailed, not stored, keyed, 10-minute expiry;
- cooldown, hourly cap;
- persisted and concurrent attempt counting, lock;
- concurrent requests and verifications;
- supersede, no reuse;
- address change;
- cross-user isolation (the right code from another user is refused, and the challenge is untouched);
- expiry;
- delivery failure (Mailpit stopped);
- completion idempotent;
- no store privileges;
- email not a login;
- existing customer keeps their user id;
- session restoration;
- existing seller unchanged;
- password and email-OTP sessions get no seller standing.

**Recorded observations (not counted as passes):**
- **Raw API difference.** Supabase's raw response to the code request differs for an existing number (`"messageId":"test-otp"`) and a brand-new one. The *screen* is identical, but someone calling the API directly could tell. This is the same class as 01B's `otp_disabled`. CAPTCHA and rate limits (D7) are the mitigation.
- **Email change.** Adding a login email to a phone user is possible through Supabase's own API, confirmed by a link mailed to Mailpit. Our rule then makes the user fail closed (section 9).

## 16. Limitations still open

1. The local ports are reachable on the Wi-Fi network (section 12). **Needs your decision.**
2. There is no authoritative phone-versus-email session signal in Supabase (section 9). We fail closed.
3. Raw API responses can reveal whether a number is registered. CAPTCHA (D7) and rate limits are required before hosted.
4. Real email deliverability and Resend are not built. Real SMS and DLT are as in 01A.
5. Unconfirmed Auth users can be created by anyone who requests a code. A cleanup job and CAPTCHA are needed before hosted.
6. Fixed test phone codes are reusable and never expire locally, as in 01B.
7. Screens 2–7 and the seller application are Step 03 onwards.

## How to explain this to someone

> "A new seller opens MYOON's seller site, enters their mobile number and the code we text them. Supabase, our login service, creates exactly one account for that number, or reuses it if they already shop with us. They then give us a business email. We prove they own it with a separate 6-digit code. That code is generated and checked inside our database, protected with a secret key, and it expires after ten minutes or five wrong tries. That email is only a contact address, never a second way to log in. Finishing sign-up just records 'this seller has an account'. It does not open a store or give any access; that only happens after onboarding and approval. Everything was built and tested on a private copy of the system, with a fake mailbox instead of real email."
