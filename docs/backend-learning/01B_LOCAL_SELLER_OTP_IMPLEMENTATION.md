# Step 01B: Local seller mobile OTP sign-in

Date: 28 November 2026
Scope: local development only. Nothing was changed on hosted Supabase. Phone sign-in stays **off** there, and no SMS was sent.

## Status at a glance

| Item | Status |
|---|---|
| Identity: mobile OTP sign-in (local) | **Working and tested.** 42/42 integration checks and 3/3 browser tests passed against the real local stack. |
| Authorization: seller identity, membership, role and store status (local) | **Working and tested** through `store_staff`, RLS and `seller_context()`. |
| Real SMS delivery | **Not built and not tested.** It waits for a registered business, DLT and an SMS provider (section 16). |
| Hosted Supabase | **Unchanged.** Phone sign-in is still off; checked again after this step. |
| Store pages after sign-in (orders, products, …) | Still `not_configured`. This step connects only sign-in and seller context. |

---

## 1. What we built

A returning seller can now open `/sign-in` on their own computer and sign in for real:

1. Type a mobile number.
2. Receive a code. Locally this is a **fixed test code**, because no SMS is sent.
3. Type the code.

The code is checked by a real Supabase Auth server running on the computer. Next, the database itself decides whether that person is a seller and which store they may open. Finally, the portal sends them to that store.

Nothing about the approved design changed. The sign-in card, header, hero and the three feature tiles are the same as before. The only difference is the form: before, it was permanently greyed out. In local mode it now works and has a second step for the 6-digit code. That step follows the Phase 13B "Verify your mobile number" specification.

## 2. Why local Supabase

MYOON is not a registered business yet, so it cannot complete India's DLT registration (Step 01A). Without DLT, real SMS cannot be sent. Instead of waiting, we run the **same Supabase software** on this computer, inside Docker. Supabase supports a test mode for exactly this: chosen phone numbers get a fixed code, and no SMS is ever sent.

Everything else is real:
- the Auth server;
- the sessions and tokens;
- the database rules;
- the browser screens.

When a real SMS provider is ready, only the delivery of the code changes (section 17).

## 3. What a test OTP is

A test OTP is a pair, "phone number → fixed code", written in the local configuration file `local-dev/seller-auth/supabase/config.toml`:

```toml
[auth.sms.test_otp]
919000000101 = "500101"   # owner
```

When someone asks for a code for that number, Supabase skips sending an SMS and expects `500101`. All other rules still apply. For example, the number must belong to an existing user when `shouldCreateUser` is false, and you must wait 60 seconds before asking again.

The numbers `+91 90000 001xx` are synthetic. No SMS provider is configured at all, so even a mistake could not send a real message.

## 4. Technologies used

| Tool | Version | What it does, in plain words |
|---|---|---|
| **Docker Desktop** | Engine 29.8.2 | Runs each server (database, Auth, API gateway) in its own sealed box called a container, so nothing is installed into Windows itself. |
| **Supabase CLI** | 3.2.0 (npm `supabase`, exact pin, dev dependency of `seller_portal`) | The remote control for the local stack. `supabase start` downloads the containers, wires them together, loads the SQL, and prints the local URL and keys. |
| **@supabase/supabase-js** | 2.119.2 (exact pin) | The official JavaScript library the website uses to talk to Supabase. It calls `signInWithOtp`, `verifyOtp` and `rpc('seller_context')`, and it stores and refreshes the session. |
| Local Auth server (GoTrue) | v2.198.0 (hosted runs v2.199.0) | Creates and checks codes, and issues sessions. It is the same server the hosted project runs. |
| PostgreSQL | 17.12 (`supabase/postgres:17.12.0.000`; hosted is 17.11) | The database. Row Level Security and `seller_context()` live here. |

Both npm packages come from the official `supabase` GitHub organisation (`github.com/supabase/cli`, `github.com/supabase/supabase-js`). They were pinned to versions released at least 9 days earlier, and are recorded in the root `package-lock.json`.

## 5. How a request travels

```mermaid
flowchart LR
  B[Browser: /sign-in] -->|signInWithOtp phone, shouldCreateUser false| K[Local API gateway 127.0.0.1:54321]
  K --> A[Local Auth server]
  A -->|test number: no SMS, fixed code| A
  B -->|verifyOtp phone + code| K
  A -->|session: access + refresh token| B
  B -->|rpc seller_context, with access token| K
  K --> R[PostgREST] --> D[(Postgres: store_staff, stores)]
  D -->|only this user's active memberships| B
  B -->|route| S[/s/:storeId or /select-store or "no seller access"/]
```

## 6. How the code is checked

```mermaid
sequenceDiagram
  participant U as Seller
  participant P as Seller portal
  participant A as Supabase Auth (local)
  participant DB as Postgres
  U->>P: types 90000 00101, presses Send code
  P->>P: validates ^[6-9]\d{9}$, normalises to +919000000101
  P->>A: signInWithOtp({ phone, options: { shouldCreateUser: false } })
  A-->>P: ok (unknown number: refused, but P shows the same screen)
  U->>P: types 500101, presses Verify and sign in
  P->>A: verifyOtp({ phone, token, type: 'sms' })
  A-->>P: session (JWT access token + refresh token)
  P->>DB: rpc('seller_context')  [JWT says who is asking]
  DB-->>P: { userId, memberships: [...], application: null }
  alt has an active membership
    P->>U: opens /s/local-test-store-a
  else none
    P->>A: signOut({ scope: 'local' })
    P->>U: "This mobile number does not have seller access."
  end
```

- **No account is ever created by signing in.** `shouldCreateUser: false` tells Supabase to refuse numbers that have no user.
- **Unknown numbers look identical.** For a number with no user, the portal still shows the code screen, and the code then fails with the same message as a wrong code. So nobody can use `/sign-in` to discover which numbers are registered.
- **MYOON never generates or compares codes.** Supabase does that.

## 7. Sessions: created, restored, refreshed, ended

- **Created:** `verifyOtp` returns an **access token**, a signed JWT valid for 1 hour, and a **refresh token**. supabase-js saves both in the browser's `localStorage` under `myoon-seller-local-auth`.
- **Restored:** after a reload, `getSession()` reads them back, so the seller stays signed in.
- **Refreshed:** before the access token expires, supabase-js swaps the refresh token for a new pair. Refresh tokens rotate, so an old one stops working.
- **Ended:** "Sign out" calls `signOut({ scope: 'local' })`. That revokes **this browser's** refresh token and clears storage. `local` is deliberate: the same person may be signed in to the customer app, and logging out of the seller portal must not log them out there.

## 8. Authentication versus authorization

| | Question | Answered by | Where |
|---|---|---|---|
| **Authentication** | *Who are you?* | Supabase Auth, using the OTP | Auth server |
| **Authorization** | *What may you open?* | `seller_context()` and RLS on `store_staff` | The database |

A customer who proves their phone number is **authenticated**, but has no store, so they are **not authorized**. The portal's route guards (`RequireSession`, `StoreScope`) only decide *what to draw*. They are not the security boundary. The boundary is in Postgres: a user can only ever read their own memberships, whatever the browser sends.

## 9. Why `store_staff`, and how RLS protects it

There was no table that said "this user works at this store, in this role". The hosted project has only `profiles` and `stores`. `public.store_staff` is copied unchanged from Proposal 011:

```sql
create table if not exists public.store_staff (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  store_id text not null references public.stores(id) on delete cascade,
  role text not null check (role in ('owner', 'manager', 'staff')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, store_id)
);
```

**Row Level Security (RLS)** is a rule attached to the table that Postgres checks on every query, so no app code can skip it:

```sql
alter table public.store_staff enable row level security;
alter table public.store_staff force row level security;
revoke all on table public.store_staff from public, anon, authenticated;   -- remove Supabase's default grants
grant select on table public.store_staff to authenticated;                 -- read only
create policy store_staff_read_own on public.store_staff for select
  to authenticated using (user_id = (select auth.uid()));                  -- only your own rows
```

There is no insert, update or delete grant or policy, so **nobody can give themselves a membership or change their role from the website**. Only a database administrator can, which locally means the seed file.

## 10. How `seller_context()` works

```sql
create or replace function public.seller_context()
returns jsonb language plpgsql stable
security definer          -- runs with the function owner's rights, so it can read stores
set search_path = ''      -- no hijacking through look-alike tables; every name is schema-qualified
as $$
declare v_user uuid := auth.uid();   -- identity comes ONLY from the signed JWT
begin
  if v_user is null then raise exception 'authentication required' using errcode = '42501'; end if;
  return jsonb_build_object(
    'userId', v_user,
    'memberships', coalesce((select jsonb_agg(jsonb_build_object(
        'storeId', s.id, 'storeName', s.name, 'storeStatus', s.status,
        'role', ss.role, 'isActive', ss.is_active, 'joinedAt', <ISO timestamp>) order by s.name, s.id)
      from public.store_staff ss join public.stores s on s.id = ss.store_id
      where ss.user_id = v_user and ss.is_active), '[]'::jsonb),
    'application', null);   -- seller_applications (Proposal 025) is not built; the contract allows null
end $$;
revoke execute on function public.seller_context() from public, anon;
grant execute on function public.seller_context() to authenticated;
```

- It takes **no arguments**, so a caller cannot ask about anyone else.
- It returns **exactly** the fields of `SellerContextSchema` in `packages/contracts/src/domain/roles.ts`, so no contract changed.
- The browser checks the reply against that schema with zod before using it.

## 11. Store isolation

- `seller_context()` lists only stores where *you* have an active `store_staff` row.
- `StoreScope` shows "This store is not available to your account" for any other `/s/:storeId`. A store you don't belong to looks exactly like one that doesn't exist.
- Every future store operation must re-check membership and role **in SQL**. This step adds no store operations; all of them still answer `not_configured`.

## 12. Existing code reused

| Reused | How |
|---|---|
| The approved `/sign-in` card, header, hero and feature tiles | Unchanged. Only the form inside the card becomes live in local mode. |
| `OtpInput` (6 boxes over one real input) and `FieldShell` from `/register` | Moved unchanged into `OtpFields.tsx` and `otp-format.ts`, so both screens share them. `/register` behaves exactly as before; its tests pass. |
| `INDIAN_MOBILE_PATTERN`, `OTP_LENGTH` | Reused from `registration-repository.ts`. |
| `SignInRepository` port | The interface proposed in Phase 13B §5.1, implemented as specified. |
| `SessionRepository`, `SellerContextRepository` | The existing interfaces. The local adapter implements them. |
| `SellerContextSchema`, `RepositoryError` | Reused from `@myoon/contracts` **without changes**. |
| `RequireSession`, `StoreScope`, `RootRedirect`, `resolveLanding` | Unchanged. They already route by session and memberships. |
| `store_staff` | Proposal 011, unchanged. |
| `seller_context()` | Proposal 025, shaped exactly like the existing contract. |
| `createNotConfiguredRepositories()` | Still the production backend. The local adapter starts from it and replaces only `session`, `signIn` and `sellerContext`, so every other call stays `not_configured`. |

## 13. Exact files changed

There is no Git here. A verified backup of every touched pre-existing file is in `docs/recovery/step01b-pre-local-otp/` (342 files, SHA-256 manifest checked against the originals before editing).

**Changed (seller portal):**
- `package.json`: pins `@supabase/supabase-js` 2.119.2 and dev dependency `supabase` 3.2.0; adds the `dev:local`, `local:start`, `local:status`, `local:stop`, `local:guard` and `test:e2e:local` scripts.
- `package-lock.json` (root): lockfile entries for both packages.
- `src/app/config.ts` and `config.test.ts`: adds the `local-supabase` backend mode, development only. A production build always resolves to the fail-closed `supabase` mode.
- `src/app/bootstrap.ts`: loads `src/local-supabase` only when `!import.meta.env.PROD && mode === 'local-supabase'`.
- `src/app/repositories.ts`: adds `signIn: SignInRepository | null`.
- `src/app/not-configured-repositories.ts` and `src/fixtures/index.ts`: `signIn: null`, so the form stays disabled exactly as before.
- `src/vite-env.d.ts`: types for the two local variables.
- `src/features/auth/presentation/SignInPage.tsx`: renders the live form when `signIn` is not null; the old disabled form otherwise.
- `src/features/auth/presentation/RegisterPage.tsx`: imports the moved OTP helpers (no behaviour change).
- `vite.config.ts`, `eslint.config.js`, `scripts/scan-bundle.mjs`, `tsconfig.node.json`, `.env.example`: safeguards (section 14).

**New (seller portal):**
- `src/features/auth/domain/sign-in-repository.ts`: the sign-in port.
- `src/features/auth/presentation/SignInOtpForm.tsx`: the live mobile step and code step.
- `src/features/auth/presentation/OtpFields.tsx` and `otp-format.ts`: the moved shared pieces.
- `src/local-supabase/index.ts`: the local adapter.
- Tests: `local-supabase.test.ts`, `signin-otp.test.tsx`, `e2e-local/local-signin.spec.ts`, `playwright.local.config.ts`.
- `.env.local-supabase.local`: the local URL and the local *publishable* key. It is git-ignored by the existing `.env.*.local` rule.

**New (isolated local workspace `local-dev/seller-auth/`):**
- `supabase/config.toml`
- `supabase/seller/001_store_staff_and_seller_context.sql`
- `supabase/seller/900_synthetic_seed.sql`
- `scripts/guard.mjs`
- `tests/auth-integration.mjs` and `tests/results.json`
- `README.md`

**Not changed:**
- `packages/contracts` (no shared contract change);
- everything in `customer_app/`, including its migrations, which the local stack only *reads*;
- hosted Supabase.

## 14. Code examples (actual)

**Requesting a code without ever creating an account** (`src/local-supabase/index.ts`):

```ts
const phone = toE164India(mobile);                 // "9000000101" -> "+919000000101"
const { error } = await client.auth.signInWithOtp({ phone, options: { shouldCreateUser: false } });
// Observed locally: 422 `otp_disabled` for a number with no user. Answer exactly as for a
// registered one, so the screen cannot reveal which numbers have accounts.
if (error && !(isAuthApiError(error) && error.code === 'otp_disabled')) throw authError(error);
```

**Verifying, then letting the server decide access:**

```ts
const { error } = await client.auth.verifyOtp({ phone, token: code, type: 'sms' });
if (error) throw authError(error);                 // wrong, expired and unknown all look the same
const context = await fetchContext(client);        // rpc('seller_context') + zod SellerContextSchema
if (!context.memberships.some((m) => m.isActive) && context.application === null) {
  await client.auth.signOut({ scope: 'local' });
  return { outcome: 'no_seller_account' };
}
return { outcome: 'signed_in' };
```

**Only local endpoints, checked before the client is created:**

```ts
if (parsed.protocol !== 'http:' || !LOCAL_HOSTS.has(parsed.hostname)) {
  throw new RepositoryError('not_configured', 'Local Supabase mode only talks to http://127.0.0.1 or http://localhost.');
}
```

## 15. Security protections

**Code handling**
- **No custom OTP code.** Supabase generates, stores (hashed) and checks codes.
- **No account creation on sign-in.** `shouldCreateUser: false`; tested (user count unchanged, the unknown number has no user).
- **No account enumeration on screen.** Unknown numbers get the same code screen and the same failure message.
- **Codes and tokens are never logged.** The adapter keeps the phone number only in memory, keyed by a random challenge id. Error messages are generic and never echo Auth's raw text.

**Who gets in**
- **Authentication is not authorization.** After a correct code, `seller_context()` decides access. A verified customer is signed out again and told they have no seller access.
- **Identity comes only from `auth.uid()`.** `seller_context()` takes no arguments; a call with a user id is rejected (`PGRST202`).
- **RLS on `store_staff`, enabled and forced.**
  - Default grants are revoked.
  - Clients have read-only access to their own rows.
  - No write path exists: self-grant, self-promotion and deletion were all refused with `42501`.
- **`seller_context()`:**
  - `SECURITY DEFINER` with `search_path = ''` and schema-qualified names;
  - EXECUTE is revoked from `PUBLIC` and `anon` and granted to `authenticated` only (anonymous calls refused with `42501`);
  - returns only the contract's fields.
- **Store isolation:** each user sees only their own active memberships, and other stores' URLs show "not available".
- **Lifecycle:** store status (`approved`, `suspended`, …) is returned so the UI can show it. Inactive memberships are not returned.

**Keeping local and hosted apart**
- **The local mode cannot reach production.**
  1. `readBackendMode` never returns `local-supabase` in a production build.
  2. `vite.config.ts` refuses to build with that mode, `VITE_MYOON_SUPABASE_URL` or `VITE_MYOON_SUPABASE_PUBLISHABLE_KEY` set (tested three ways).
  3. The adapter is behind `!import.meta.env.PROD`, so it is dropped from `dist/`.
  4. `scan-bundle.mjs` fails on the local endpoint, the adapter's markers, the demo JWT issuer, the synthetic numbers or codes, or any Supabase chunk.
  5. ESLint allows `@supabase/supabase-js` only inside `src/local-supabase/`, and only `bootstrap.ts` may import that folder.
- **The local adapter talks only to local endpoints.** It refuses any URL that is not `http://127.0.0.1`, `localhost` or `[::1]`.
- **The local stack cannot touch hosted.**
  - `guard.mjs` runs before every `local:*` command and refuses a linked workdir, files in `supabase/migrations`, Supabase access credentials in the shell, the hosted project ref, test codes outside `+91 90000 001xx`, and any SMS provider other than the documented non-functional placeholders. Each refusal was tested.
  - The seller SQL is a *seed*, not a migration, so `db push` has nothing to send.
- **No service-role key** in the website or the tests. Database assertions in the tests use `docker exec psql` locally.
- **Logout is local-scope**, so the customer app's sessions for the same person survive (tested).

**Why an SMS provider is "enabled" locally.** Supabase's official guide requires an enabled SMS provider before test numbers work, and says placeholder credentials are fine. `config.toml` therefore enables Twilio with the literal values `LOCAL-PLACEHOLDER-NO-SMS`. Supabase never uses them for test numbers, and Twilio would reject them for anything else, so no SMS can be sent. The guard refuses any other values.

## 16. Test results (actual runs, 28 November 2026)

**Integration: 42 of 42 passed.** The suite (`local-dev/seller-auth/tests/auth-integration.mjs`) runs against the real local Auth server and database; the raw output is in `tests/results.json`.

| Area | Result |
|---|---|
| Registered seller, valid OTP | Session created |
| Wrong OTP | Refused (`403 otp_expired`), no session; the right code still works afterwards |
| Unknown number | Request refused by the server (`422 otp_disabled`); verify gives no session; **no user created**; total users unchanged |
| Resend within 60 s | Refused (`429 over_sms_send_rate_limit`) |
| Owner, Manager, Staff | Each gets exactly one membership, the right role, store A only |
| Customer | Signed in, zero memberships, so no seller access |
| Cross-store isolation | Nobody sees store B; `store_staff` returns only the caller's own row |
| Membership tampering | Self-grant, self-promote and delete all refused (`42501`); database rows unchanged |
| Direct and anonymous RPC | User-id argument rejected (`PGRST202`); anonymous RPC and table read refused (`42501`) |
| Function and table hardening | `SECURITY DEFINER`, `search_path=""`, no `anon`/`PUBLIC` EXECUTE; RLS enabled and forced |
| Session refresh and restoration | New access token on refresh; session restored from storage in a new client and usable |
| Logout | Storage cleared; old refresh token rejected (`refresh_token_not_found`); other sessions of the same person unaffected |
| Customer-app compatibility | Email sign-up and password sign-in work; customer phone OTP sign-up (default `shouldCreateUser`) works and creates the `profiles` row; that new customer has no seller access |

**Browser (Playwright on Edge, real local stack): 3 of 3 passed.** The run is `npm run test:e2e:local`.
- Owner flow: wrong code refused → right code lands on `/s/local-test-store-a` → reload keeps the session → `/s/local-test-store-b` shows "not available" → Sign out → protected page asks to sign in.
- Customer flow: shows "does not have seller access" and stores no session.
- Unknown number: the same code screen as a registered number, then the code is refused and no session is stored.
- axe (WCAG 2.1 AA): no violations on the mobile step or the code step.

**Unit, static checks, build and bundle:**
- Unit tests (Vitest): **633 of 633 passed**, 58 files. This includes the new adapter tests and the sign-in form tests.
- Typecheck clean, lint clean (0 warnings).
- Production build succeeds; the bundle scan passes with 25 rules.
- The release bundle contains no Supabase SDK code.

**Regression:** the existing fixture Playwright suite (3 viewports) has **484 passed, 2 skipped, 0 failed**. The 2 skipped tests were already skipped before this step. The `/register` and fixture `/sign-in` behaviour is unchanged.

**Not testable with fixed local codes.** These were observed and recorded, not counted as passes:

| Behaviour | What the local mechanism does | What real SMS will do |
|---|---|---|
| Replay of a used code | Fixed test codes are **reusable** (Supabase documents this) | A real code is single-use |
| Expiry | Not observed at 65 s; the CLI sets the SMS OTP lifetime to 6000 s and test numbers don't expire | Hosted target: 300 s (Step 01A) |
| Delivery, DLT template, sender ID | Nothing is sent | Must be tested with a real provider |
| Hourly SMS cap | Test numbers don't count | The hosted cap applies |
| CAPTCHA and SMS-pumping protection | Not configured | Recommended before launch |
| Google sign-in | Not testable locally (needs Google OAuth credentials) | Hosted Google login was not touched; still on |

**Known limitation: enumeration at the API level.** The *screen* never reveals whether a number is registered. Someone calling Supabase's API directly can still tell from the `otp_disabled` reply. This is how `shouldCreateUser: false` works in Supabase. Before launch, reduce it with CAPTCHA and rate limits.

## Screenshots

These are real browser screenshots from the Playwright run against the local stack, desktop 1280 × 860:

| | |
|---|---|
| ![Mobile step](img/01b/01-sign-in-mobile.png) Mobile step | ![Code step](img/01b/02-sign-in-otp.png) Code step: masked number, "No SMS was sent", resend countdown |
| ![Wrong code](img/01b/03-sign-in-wrong-code.png) Wrong code: one generic message | ![Owner store](img/01b/04-owner-store.png) Owner lands in Local Test Boutique A (store data itself still not connected) |
| ![Other store](img/01b/05-other-store-refused.png) Store B: not available to this account | ![Signed out](img/01b/05b-signed-out.png) After sign-out |
| ![Customer](img/01b/06-customer-no-seller-access.png) Customer: no seller access | |

## 17. What is still needed for real SMS, and how we switch

Still needed (Step 01A §7):
1. Register MYOON as a business.
2. Register on DLT: entity, 6-letter header, and the OTP template.
3. Set up an SMS provider account (Twilio, or a DLT-ready alternative) and decide on the purchase.
4. Enter the credentials in the hosted dashboard. Set expiry to 300 s and the template, and turn on phone sign-in, but only after your approval.
5. Run a real delivery test.

How we switch: the website code does not change shape.
- A hosted adapter is the same `SignInRepository`, `SessionRepository` and `SellerContextRepository` with a hosted URL and key.
- The development-only guard in `bootstrap.ts` is replaced by a reviewed production configuration.
- `store_staff` and `seller_context()` move from local seeds into proper reviewed migrations, after the ADR-005 decision (OD-08).
- The `[auth.sms.test_otp]` map and the placeholder provider **never** go to hosted.

## How to explain this to someone

> "MYOON's seller login uses mobile number + one-time code through Supabase Auth, the same managed login service the customer app uses. Sellers never get a password. While MYOON completes business and telecom (DLT) registration, we built and tested the whole login against a private copy of Supabase on a developer machine, using Supabase's official test-number feature instead of real text messages. The code checking, sessions and logout are Supabase's own. Who may see which store is decided inside the database by security rules, not by the website. Automated tests prove that strangers, customers and staff of other stores are kept out. Switching on real SMS later is a configuration step, not a rewrite."

