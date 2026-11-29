# Local seller auth stack (Steps 01B and 02B): LOCAL ONLY

This is an isolated local Supabase stack for seller mobile OTP sign-in (01B) and seller account creation (02B).
- **SMS:** none is ever sent. Phone codes are fixed test codes.
- **Email:** every message goes to the local **Mailpit** inbox at http://127.0.0.1:54324 and never leaves the machine.

## Rules

Each rule is enforced by `scripts/guard.mjs`, which runs before every `npm run local:*` and every test script:

- **Never link this workdir to a hosted project.** The guard fails if `.temp/project-ref` exists.
- **Never run `supabase config push` or `supabase db push` here.** The seller SQL is in `supabase/seller/` as seeds, and `supabase/migrations/` must stay empty, so there is nothing to push.
- **SMS: placeholders only.** Supabase requires an enabled SMS provider for test numbers. Only Twilio with the literal `LOCAL-PLACEHOLDER-NO-SMS` values is allowed, and those cannot send.
- **Test OTP keys must be synthetic.** Only `+91 90000 001xx` numbers are allowed.
- **Email goes to Mailpit only.**
  - `MAIL_PROVIDER` must be `mailpit`, and `MAILPIT_URL` must be the local container.
  - No mail credentials or env files are allowed in `functions/`.
  - The code may not reference Resend, SendGrid or Mailgun endpoints.
  - `RESEND_API_KEY` and SMTP passwords must not be set in the shell.
- **The Edge Function keeps `verify_jwt = true`.**
- **No hosted credentials in the shell.** The guard fails if `SUPABASE_ACCESS_TOKEN`, `SUPABASE_DB_PASSWORD` or `SUPABASE_PROJECT_ID` is set.
- **The service-role key never reaches the website or the tests.** Only the local Edge Function uses it, inside Docker.

## Use

All commands run from `seller_portal/`:

| Command | What it does |
|---|---|
| `npm run local:start` | Starts Postgres, Auth, REST, gateway, Edge Runtime and Mailpit. A fresh start loads the customer migrations and `seller/*.sql` (including the Vault HMAC key, generated in the database). |
| `npm run local:status` | Shows the local URLs and keys. |
| `npm run local:stop` | Stops the stack. The data is kept. |
| `npm run dev:local` | Starts the seller portal against this stack. It needs `seller_portal/.env.local-supabase.local`. |
| `npm run test:e2e:local` | Runs the browser tests against the stack. |
| `node ../local-dev/seller-auth/tests/auth-integration.mjs` | Sign-in, RLS and RPC tests (01B). Results go to `tests/results.json`. |
| `node ../local-dev/seller-auth/tests/registration-integration.mjs` | Account-creation tests (02B). It resets …107 and …108 first. Results go to `tests/registration-results.json`. |
| `node ../local-dev/seller-auth/tests/onboarding-integration.mjs` | Business-onboarding tests (03B, extended in 03D). It resets …109–…111 first. Results go to `tests/onboarding-results.json`. |
| `node ../local-dev/seller-auth/scripts/generate-local-pan-keys.mjs` | Creates `supabase/functions/.env` with random local PAN keys (once; never overwrites; never prints them). Restart the stack afterwards. |

## Synthetic accounts

| Number | Code | Who |
|---|---|---|
| +91 90000 00101 | 500101 | Owner of Local Test Boutique A |
| +91 90000 00102 | 500102 | Manager of A |
| +91 90000 00103 | 500103 | Staff of A |
| +91 90000 00104 | 500104 | Customer, no store |
| +91 90000 00105 | 500105 | No Auth user; returning sign-in must not create one |
| +91 90000 00106 | 500106 | Created only by the customer-app compatibility test |
| +91 90000 00107 | 500107 | Brand-new seller (02B). Created by registration; reset by the test. |
| +91 90000 00108 | 500108 | Existing phone customer who registers as a seller (02B) |
| +91 90000 00109 / 00110 / 00111 | 500109 / 500110 / 500111 | Registered sellers for business onboarding (03B) |

Local onboarding accepts only synthetic identities:
- **GSTIN:** the 6th character must be Z.
- **PAN:** the 4th letter must be Z, such as `ABCZE1234F`; no real PAN has Z there.
- **GST Enrolment ID:** must start with `TEST`.

These guards are local-only and must be removed for a hosted build.

Local Test Boutique B has no members here; it exists to prove cross-store isolation.

Phone codes have a 60-second resend wait per number, so suites that reuse a number wait between runs.

## One-time upgrade scripts (Step 03D)

`supabase/upgrades/` is **not** in `sql_paths`: a fresh start never runs it. It exists only to bring a database
created before Step 03D up to date **without** a reset (keeping its data):

1. `03d_1_before.sql`: renames `pan_last5` to `pan_last4` (keeping the last four characters), adds the
   eligibility-declaration columns, and drops the old 11-argument `seller_tax_identity_put`.
2. `seller/020_seller_applications.sql` (the whole file; it is safe to re-run).
3. `03d_2_after.sql`: creates PAN snapshots for applications that were already submitted without GST.

Run each with `docker exec -i supabase_db_myoon-seller-auth-local psql -U postgres -v ON_ERROR_STOP=1 < file`.
The seller SQL files re-run safely only as the full ordered set (001, 010, 020, 900, 910). Do not re-run
001 on its own after 020, because 020 replaces `seller_context()`.
