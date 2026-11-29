# Security verification and test strategy

Source inspections, SHA-256 comparisons and the seller bundle scan were run during this audit. Public advisory lookup was run for lockfile dependencies. The dynamic checks below are **planned**. Historical result counts in handoffs are prior reports and are not results from this audit. Test assertions describe defensive behavior and data invariants. They do not include exploit procedures.

Use an isolated database with synthetic customers, addresses, stores, membership roles, payment attempts and riders. Use provider mocks and independent test signing material. Record code/build digest, DB baseline and migration digests, environment identity, test selection, redacted output and result counts. Snapshots compare relevant rows and events before and after each case. Keep acceptance traffic low and scoped, and prohibit real payment/callback credentials from the harness.

| Test | Expected invariant | Existing coverage starting point |
| --- | --- | --- |
| AUTH-01 Challenge lifecycle | Valid challenge completes only its intended purpose, expires, consumes once, rate-limits repeat requests and produces neutral recovery responses. | Flutter auth repository and provider tests, hosted policies to attest. |
| AUTH-02 Callback / recovery | Only approved app origin and matching OAuth flow completes; recovery requires verified context and clears session according to policy. | Existing Dart auth tests and redirect specs. |
| AUTH-03 Session storage / logout | Refresh material resides in platform secure storage, account switch discards prior cache and local storage is removed at logout. Revoked sessions cannot renew. | Flutter auth state/restart tests, add safe storage-adapter contract. |
| AUTH-04 Step-up | Baseline identity lacks financial/admin assurance; active enrolled actor gains only intended action after recent MFA; expired assurance and revoked membership are denied. | Future seller/admin acceptance. |
| DB-01 Customer ownership | Anon receives published data only. Each customer sees own profile, cart, address, quote and eligible order. Foreign-resource projections are empty/opaque and writes leave state unchanged. | `profiles_local_only.sql`, `cart_local_only.sql`, `customer_addresses_local_only.sql`, `checkout_quotes_local_only.sql`. |
| DB-02 Metadata | Only explicit schemas exist in Data API exposures. Role ACLs, routine grants, default privileges, view security and scheduler identity match declared allowlist. | Migration and Stage 3 manifest; add read-only metadata assertion gate. |
| DB-03 Private projections | Raw personal columns absent from merchant views, rider fields limited by active assignment, case-bound support data masked, and no raw row leakage via alternate read surfaces. | `order_history_local_only.sql`, `customer_order_details_local_only.sql`, `orders_postgrest_compat_local_only.sql` and rewritten ACL checks. |
| CAT-01 Catalog publication | Unpublished stock/offers remain private; public columns and page bounds match documented projection. Duplicate review vote adds at most one. | `product_details_local_only.sql`, `review_helpful_votes_local_only.sql`, search suites. |
| BUY-01 Cart and price authority | Server money result matches canonical price, tax and quantity. Quote/coupon/dependency revisions invalidate as required. Browser/Dart preview state has no financial authority. | `cart_local_only.sql`, `checkout_quotes_local_only.sql`. |
| BUY-02 Inventory and order idempotency | At most one reservation/order for duplicate logical request, quantity remains nonnegative, and concurrent checkouts converge on available stock. | `orders_atomic_local_only.sql` and `orders_atomic_concurrency_local_only.ps1`. |
| BUY-03 Cancellation and returns | Status, role, slots and timing gate transitions. Terminal orders preserve immutable snapshots. Restocking and financial reversals occur once. | `order_cancellation_local_only.sql`, `seller_fulfillment_local_only.sql`. |
| SELL-01 Tenant and capability | Seller reads/writes only authorized stores and actions. Staff privilege and membership revocation are immediately effective. Seller cannot create a paid customer order. Support and finance require scoped capabilities. | Seller fixture role tests and `seller_fulfillment_local_only.sql`; repeat on final DB contract before rollout. |
| SELL-02 Merchant session and docs | Site headers, same-origin mutation, private caching, one-time invite and file controls satisfy policy. Cross-tenant file access and unsigned private reads fail. | Seller `e2e/team.spec.ts`, future auth/storage acceptance. |
| SELL-03 Beneficiary and payout | A change needs verified beneficiary, fresh MFA, independent approval and enforced hold. Ledger and reports tie to reconciled provider refs. | New finance command and settlement acceptance. |
| RID-01 Assignment and location | Only current verified assigned rider sees precise delivery, and revoked/expired/displaced assignment loses it. Non-assigned location offers stay coarse. | Rider and dispatch local SQL suites. |
| RID-02 Handover, COD and proof | Two-actor handover and own active proof required, one receipt per delivery and no duplicate COD receipt or terminal mutation. | `handover_security_local_only.sql`, `delivery_completion_security_local_only.sql`. |
| RID-03 Notifications and jobs | Reassignment and sign-out retire affected device delivery. Payloads omit private fields. Only worker can execute maintenance; retries persist and recover without duplicate side effects. | `dispatch_fallback_local_only.sql`, `orders_hardening_local_only.sql`. |
| PAY-01 Payment ownership and amount | Own attempt only, quote-derived trusted amount, correct provider references and failure if application/provider state disagrees. | `online_payments_local_only.sql`, local Cashfree contract tests. |
| PAY-02 Dedupe and refund ledger | Verified events converge on one final effect; mismatched/stale state queues review. No refund total exceeds captured amount. Reconciliation tolerates delayed receipt and retries. | `online_payments_p4b1_security_concurrency_local_only.sql`, mock gateway contract tests. |
| PAY-03 Entrypoint safety | Only authorized workload starts production, body limits apply before buffering, errors are opaque and bearer requests use approved origin. No harness secrets or superuser subprocess path in deployment. | Static release assertions and future server contract suite. |
| MOB-01 Artifact and platform policy | Signed artifact uses approved identity, owned links, narrow permissions and no unintended cleartext/debug interfaces; sensitive app logs are redacted. | Android/iOS release inspection and existing Flutter smoke tests. |
| CI-01 Supply chain and restore | Verified source/artifact mapping, pinned dependencies, redacted scans, bounded job credentials, locked environments, and scheduled backup restore acceptance. | Bundle scan, OSV lookup and manifest hashes; add protected CI policy and restore drill. |

Existing paths under [Supabase tests](../customer_app/supabase/tests) include disposable SQL fixtures and scripts. Inspect scripts and target/credential guards before execution. This audit did not invoke them. Use ASVS for session, validation, security configuration and logging review, MASVS for mobile storage/auth/network/platform checks and the API Top 10 for object/function authorization, resource usage, sensitive flows and inventory.

## Executable static package integrity check

Run in PowerShell from the MYOON root. It reads the proposed bundle and compares bytes to the recorded manifest. A passing result establishes artifact integrity against the local manifest. Approval and deployment are separate evidence.

```powershell
$bundleRoot = 'customer_app/supabase/deployments/orders_stage3_v1'
$manifest = Get-Content -Raw -LiteralPath "$bundleRoot/manifest.json" | ConvertFrom-Json
foreach ($entry in @($manifest.bundle, $manifest.emergencyRollback)) {
    $file = Join-Path $bundleRoot $entry.file
    $actual = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
    if ($actual -ne $entry.sha256) { throw "Digest mismatch for $($entry.file)" }
    if ((Get-Item -LiteralPath $file).Length -ne $entry.bytes) { throw "Size mismatch for $($entry.file)" }
    Write-Output "Verified $($entry.file)"
}
```
