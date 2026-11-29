# 07 — Security, Reliability and Production Readiness

The S0 report already covers MYOON's RLS principles, capability matrix, threat model and deployment prerequisites (D1 §8). This file adds what the competitor evidence and the new features (returns, invoices, finance, documents) require, and separates **legal questions** from **engineering practice**.

## 1. Engineering practices (no legal sign-off needed)

### 1.1 Access control

| Control | Rule | Evidence or inspiration |
|---|---|---|
| RBAC | Roles `owner`, `manager`, `staff` per store; capabilities checked by `store_capability()` in every engine (S0 §7.2). New capabilities: `finance.view`, `finance.bank_change` (owner only), `returns.decide`, `documents.manage` | Shopify staff-bound online tokens (S9); Amazon restricted roles (A18) |
| Least privilege | Staff cannot see finance, bank or documents. Only owners change bank details or invite managers | — |
| Seller isolation | Store id is a selector, never trusted; membership re-read on each call, not cached | Mercur (D1 §2.1) |
| PII by state | Customer phone and street address only while the order is active; afterwards city and pincode only | Amazon PII by order status (A18) |
| Admin separation | Admin actions need `aal2` and write an audit row in the same transaction (S0 §7.7) | — |

### 1.2 Authentication and sessions

| Item | Recommendation |
|---|---|
| Sign-in | Phone OTP (primary) and email OTP or magic link (fallback) through Supabase Auth |
| OTP abuse | Supabase Auth rate limits + CAPTCHA (hCaptcha or Turnstile, both supported by Supabase Auth) on the OTP request form; DLT-registered SMS templates |
| MFA | TOTP required for owners before: changing bank details, inviting or removing staff, viewing full statements. Others optional |
| Session length | Access token 1 hour (Supabase default); refresh rotation on; sign out everywhere when an owner removes staff |
| Account recovery | Owner loses phone → email OTP + support review; never by a support agent typing an OTP |
| Fraud warning | Sign-in page states MIOON never asks for OTPs or payments by phone (Myntra does this, Y1) |

### 1.3 Input, output and transport

- Validation at the trust boundary: every RPC validates types, lengths, enums and formats in SQL (`check` constraints + engine checks). The zod schemas in the portal mirror them for UX only.
- XSS: React escapes by default; ban `dangerouslySetInnerHTML` with an ESLint rule; Content-Security-Policy with no `unsafe-inline` scripts, `connect-src` limited to the Supabase project and Sentry.
- CSRF: not applicable to the bearer-token RPC calls; the Supabase session is in browser storage, not cookies. If cookies are introduced (SSR), use `SameSite=Lax` and an anti-CSRF token.
- Injection: no dynamic SQL in engines; where unavoidable, `format()` with `%I` / `%L`.
- Transport: HTTPS only, HSTS on the portal domain.

### 1.4 File uploads (product images, documents, return photos)

1. The portal asks an RPC for an upload slot; the RPC returns a path in a **private** bucket scoped to the store.
2. The browser uploads directly with a signed URL; bucket limits on size and MIME type.
3. An Edge Function verifies the bytes (magic-number sniffing, decoding images, stripping EXIF, re-encoding to WebP/JPEG), computes SHA-256, then marks the upload verified. Product images are copied to the public bucket only after verification; documents and return photos never leave private storage.
4. Signed download URLs expire in minutes.

This matches S0 §8.4 and extends it to documents and return evidence.

### 1.5 Abuse and fraud

| Risk | Control |
|---|---|
| Fake seller applications | Manual review; GSTIN and bank name match must agree; one live application per phone number |
| Bank-account takeover (redirecting payouts) | Owner + MFA to change; 72-hour payout hold after a change; notify all owners by SMS and email; new account must pass penny-drop name match |
| Order manipulation by staff | All state changes logged with actor; seller cannot mark "delivered" (rider + OTP does, proposal 019) |
| Return fraud (customer) | Photo evidence; seller inspection on receipt; admin arbitration |
| Return fraud (seller refusing valid returns) | Refusal needs a photo; refusal rate in performance metrics; admin override |
| Scraping of seller data | No public seller API; RPC rate limits on list endpoints |
| Exact stock exposure | Column-level grants to expose `in_stock` instead of `stock_quantity` to `anon` (S0 §6.3) |

### 1.6 Audit trails

| Trail | Table | Exists? |
|---|---|---|
| Order lifecycle | `order_status_events` | Yes |
| Payment lifecycle | `payment_audit_events` | Yes (local) |
| Store status | `store_status_events` | S0 |
| Admin actions | `admin_audit_log` | S0 |
| Returns | `return_events` | NEW (032) |
| Money | `seller_ledger_entries` (append-only) | NEW (034) |
| Bank and team changes | Rows in a `seller_security_events` table: actor, action, before/after (masked), IP hash, user agent | NEW |

### 1.7 Observability

| Signal | Tool | Alert when |
|---|---|---|
| Portal errors | Sentry (browser), PII scrubbing, release tags | New issue in a release; error rate > 1% of sessions |
| Edge Function errors | Sentry (Deno SDK) + Supabase function logs | Any payout or invoice job failure |
| Outbox health | SQL view: pending count, oldest pending age, failed count | Oldest pending > 5 min; any `failed` |
| Deadline sweeper | `pg_cron` job history | Job missed two runs |
| Business health | Daily rollup | Auto-cancel rate for a store > 10% in a day |
| Database | Supabase advisors (security + performance), slow query log | Any new security advisor finding |

### 1.8 Feature flags

A `platform_private.feature_flags (key, enabled, store_allowlist text[])` table read by engines and exposed to the portal through `seller_context()`. Used to roll out deadlines, returns and payouts store-by-store. No third-party flag service until there is a reason.

### 1.9 Environments, CI/CD

| Environment | Supabase project | Portal | Data |
|---|---|---|---|
| Local | `supabase start` (Docker) | `npm run dev:fixtures` or `dev` against local | Seed files |
| Development | `wearnow-customer-dev` (exists) | Preview deploys | Synthetic only |
| Staging | New project, same region as production | `staging.` subdomain | Synthetic + anonymised copies; never real customer PII |
| Production | New project | Main domain | Real |

CI pipeline (GitHub Actions, once the repository is under version control — **today it is not**, per project memory):

1. `npm run verify` in `seller_portal` (type check, lint, unit tests, build, bundle scan) — already defined (D4).
2. Playwright e2e against the fixture build at 360/768/1280 — already defined.
3. Database: start local Supabase, apply all migrations, run pgTAP tests, run Supabase advisors.
4. On merge to `main`: deploy migrations to staging, deploy portal to staging, run smoke e2e.
5. Production deploy is a manual approval step.

**Prerequisite:** put the project under git before any of this. Without version control there is no CI, no code review and no rollback. This is the single largest infrastructure gap found.

### 1.10 Performance and load testing

| Test | Tool | Pass criterion |
|---|---|---|
| Order list RPC at 10,000 orders per store | pgbench script or k6 against PostgREST | p95 < 300 ms |
| Concurrent stock edits (CAS) | pgTAP + two sessions | Exactly one succeeds; other gets `STALE_VALUE` |
| Concurrent invoice numbering | 50 parallel "ready" transitions on one store | Numbers contiguous, no duplicates |
| Deadline sweeper with 5,000 overdue orders | Synthetic data | Completes in one run under 10 s |
| Portal bundle | Vite build report | Initial JS < 250 KB gzip |

### 1.11 Disaster recovery

| Scenario | Target | How |
|---|---|---|
| Bad migration | Restore within 1 hour | PITR (paid plan) to just before the migration |
| Region outage | Accept downtime; restore to another region within 24 h | Daily logical dump copied off-platform |
| Deleted storage objects | Restore invoices and documents within 24 h | Weekly bucket copy (file 06 §7) |
| Leaked service key | Rotate within 1 hour | Runbook: rotate in Supabase, update Edge secrets, redeploy |

## 2. Legal and compliance (needs professional validation)

These items are listed so they are not forgotten. **None of them is verified in this research** (G11, G12). They need a chartered accountant (tax), a lawyer (contracts, privacy) and the payment provider (money flows) before code is written.

| Topic | Question to resolve | Affects |
|---|---|---|
| GST TCS (section 52, CGST Act) | Must MIOON, as an e-commerce operator, collect TCS on sellers' net taxable supplies? At what rate today? Monthly GSTR-8 filing? | Ledger entry types, statements (034) |
| Income-tax TDS (section 194-O) | Rate and threshold for deduction on payments to sellers; certificates | Ledger, statements |
| Non-GST sellers | Can a boutique without GSTIN sell through an e-commerce operator for intra-state supplies (Meesho accepts an Enrolment ID / UIN, M1)? Conditions? | Onboarding rules |
| Invoice issuer and format | Is the customer invoice issued in the seller's name? Mandatory fields, numbering rules, e-invoicing (IRN) thresholds | 033 |
| Place of supply for hyperlocal sales | Intra-state CGST+SGST in nearly all MIOON orders; confirm edge cases | Tax engine (exists) |
| Record retention | How long invoices, ledgers and order records must be kept | File 06 §6 |
| Legal Metrology (Packaged Commodities) | MRP display and "price ≤ MRP" rule for apparel | Catalog validation |
| Consumer Protection (E-Commerce) Rules | Seller details shown to customers, grievance officer, return/refund policy display, no fake reviews | Store page, policies |
| DPDP Act 2023 and rules | Consent, purpose limitation, retention, breach notification, data processor contracts with sellers | Privacy policy, PII rules, retention jobs |
| Payment aggregator rules (RBI) | Can MIOON hold and split funds, or must the gateway's split-settlement product be used? Escrow/nodal handling | Payout design (034) |
| Seller agreement | Commission, penalties, return liability, indemnities, termination, data use | 035 content |
| Consumer return windows | Minimum return obligations, if any, for fashion | Return policy |

## 3. Security requirements by phase

| Phase | Must be in place before release |
|---|---|
| 1 Onboarding | OTP rate limits + CAPTCHA; private document bucket; bank details masked; MFA for owners; audit of bank changes |
| 2 Catalog | Upload verification function; moderation gate on customer visibility; RLS tests for product ownership |
| 3 Orders | PII-by-state read models; staff `SELECT` on `orders` revoked (S0 §7.6); deadline sweeper monitored |
| 4 Financials | CA sign-off on TCS/TDS/invoices; ledger append-only tests; payout hold after bank change; PITR enabled |
| 5 Operations | Admin `aal2`; support notes never shown to sellers; notification content PII-free |
| 6 Advanced | If a public API ships: OAuth with scopes, HMAC-signed webhooks, per-client rate limits, security review |
