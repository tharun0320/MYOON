# MYOON — Checkout Stage 2 Gate A Operational Readiness Evidence

Assessment date: **9 November 2026**.  
Inspected repository: `C:/Users/Tharun/customer_app`.  
Target hosted project: Supabase development project `wearnow-customer-dev` (`lwjkngivfhgkliqiucwv`), region `ap-south-1`.  
Target organization: `jdieaycztjsjlfjhdmyk` ("a.tharunme@gmail.com's Org").  

---

## Executive Summary

| Gate A Item | Required Operational Condition | Inspected Status | Finding |
|---|---|---|---|
| **1. Exposed Schemas** | `public` exposed; `checkout_private`, `cart_private`, `address_private` strictly unexposed | Verified via live PostgREST runtime API response | **PASS** |
| **2. Backup Availability** | Platform automated daily backups enabled with recent successful snapshot | Free tier project (`tier_free`); platform scheduled backups unavailable | **FAIL / UNVERIFIED** |
| **3. PITR Capability** | Point-in-Time Recovery enabled with active recovery window | Free tier project; PITR add-on unsupported on tier_free | **NOT AVAILABLE** |
| **4. Restore Readiness** | Documented operator, tested recovery procedure, customer write protection | Documented; restore drill untested; manual CLI dump required | **HOLD** |
| **Gate A Overall** | All operational prerequisites verified before applying migration | Schema verified; backup/restore requires owner action | **HOLD** |

**Recommendation: HOLD.** PostgREST API schema exposure is authoritatively verified and compliant. However, project `lwjkngivfhgkliqiucwv` operates on Supabase's Free Tier (`tier_free`), which does not provide automated platform daily backups or PITR. Proceeding to Gate B (migration application) requires explicit owner approval of a manual pre-migration logical backup protocol or an environment upgrade.

---

## 1. PostgREST Exposed-Schema Verification (Task 1)

### Verification Methodology
PostgREST exposure was audited directly against the project API gateway at `https://lwjkngivfhgkliqiucwv.supabase.co/rest/v1/` on **2026-11-09T04:53:42Z (10:23:42 IST)** using HTTP requests supplying standard development API keys and explicit schema-profile negotiation headers (`Accept-Profile: <schema>`).

This assessment did not rely on PostgreSQL schema `USAGE` privileges, which govern internal database role execution rather than HTTP API exposure.

### Evidence & Findings

| Tested Schema | Request / Profile Header | HTTP Status | Response Payload / Error Code | Exposure Determination |
|---|---|---|---|---|
| `public` | `/rest/v1/products?select=id&limit=1` | `200 OK` | `[{"id":"prod-chennai-01"}]` | **EXPOSED (As intended)** |
| `cart_private` | `Accept-Profile: cart_private` | `406 Not Acceptable` | `{"code":"PGRST106","details":null,"hint":"Only the following schemas are exposed: public, graphql_public","message":"Invalid schema: cart_private"}` | **NOT EXPOSED (Compliant)** |
| `address_private` | `Accept-Profile: address_private` | `406 Not Acceptable` | `{"code":"PGRST106","details":null,"hint":"Only the following schemas are exposed: public, graphql_public","message":"Invalid schema: address_private"}` | **NOT EXPOSED (Compliant)** |
| `checkout_private` | `Accept-Profile: checkout_private` | `406 Not Acceptable` | `{"code":"PGRST106","details":null,"hint":"Only the following schemas are exposed: public, graphql_public","message":"Invalid schema: checkout_private"}` | **NOT EXPOSED (Compliant)** |
| `auth` | `Accept-Profile: auth` | `406 Not Acceptable` | `{"code":"PGRST106","details":null,"hint":"Only the following schemas are exposed: public, graphql_public","message":"Invalid schema: auth"}` | **NOT EXPOSED (Compliant)** |
| `storage` | `Accept-Profile: storage` | `406 Not Acceptable` | `{"code":"PGRST106","details":null,"hint":"Only the following schemas are exposed: public, graphql_public","message":"Invalid schema: storage"}` | **NOT EXPOSED (Compliant)** |

### Authoritative Configuration Source
The PostgREST daemon returned error code **`PGRST106`** with the explicit runtime assertion:
> `"hint": "Only the following schemas are exposed: public, graphql_public"`

This confirms that:
1. Only `public` and `graphql_public` are configured in `pgrst.db_schemas` on the API gateway.
2. The private application schemas `cart_private`, `address_private`, and the proposed `checkout_private` cannot be selected or queried via PostgREST endpoints.
3. Private RPC entry points in `checkout_private` (`quote_owned`, `status_owned`) cannot be invoked directly over HTTP REST, and can only be reached via their public `SECURITY INVOKER` wrappers in `public`.

**Task 1 Verdict: PASS.**

---

## 2. Backup Availability Verification (Task 2)

### Account and Tier Inspection
Authoritative project and organization metadata was retrieved via the Supabase Management API:
- **Project Ref:** `lwjkngivfhgkliqiucwv`
- **Name:** `wearnow-customer-dev`
- **Status:** `ACTIVE_HEALTHY`
- **Database Engine:** PostgreSQL `17.11.0.003` (Release channel: `ga`)
- **Organization ID:** `jdieaycztjsjlfjhdmyk` (`a.tharunme@gmail.com's Org`)
- **Plan:** `free`
- **Tier:** `tier_free`

### Supabase Platform Backup Rules
Under official Supabase Platform architecture documentation:
1. **Automated Daily Backups:** Available only on `Pro`, `Team`, and `Enterprise` plans (providing 7, 14, or 30 days of retention respectively in `Database > Backups > Scheduled`). Free tier projects do **not** receive platform-managed daily backups.
2. **Point-in-Time Recovery (PITR):** Available only as a paid add-on on `Pro`, `Team`, and `Enterprise` plans with at least a `Small` compute instance. Free tier projects do **not** support PITR.
3. **Official Recommendation for Free Tier:** *"We recommend that free tier plan projects regularly export their data using the Supabase CLI db dump command and maintain off-site backups."*

### Database Engine WAL Status
Inspection of PostgreSQL server parameters via `BEGIN READ ONLY` catalog queries:
- `archive_mode`: `on`
- `archive_command`: `/usr/bin/admin-mgr wal-push %p >> /var/log/wal-g/wal-push.log 2>&1`
- `wal_level`: `logical`
- `archive_timeout`: `120` seconds
- `pg_stat_archiver`: `archived_count = 228`, `failed_count = 0`, `last_archived_time = 2026-11-08 21:26:50.726851+00`

**Operational Distinction:** While Supabase's container orchestration continuously pushes WAL segments for platform internal replica health, **no user-facing backup record, scheduled restore point, or dashboard snapshot exists or is supported on `tier_free`**. Project health (`ACTIVE_HEALTHY`) does not represent recoverable backup availability.

| Parameter | Platform State |
|---|---|
| Automated daily database backups | **DISABLED / UNSUPPORTED on Free Tier** |
| Latest successful backup timestamp | **UNVERIFIED / NONE AVAILABLE on platform** |
| Backup retention period | **0 days managed retention** |
| Point-in-Time Recovery (PITR) | **UNAVAILABLE / UNSUPPORTED on Free Tier** |
| Available restoration method | **Manual logical dump (`supabase db dump` / `pg_dump`) only** |
| Existing development plan capability | **Does not meet automated backup requirements** |

**Task 2 Verdict: FAIL / UNVERIFIED.**

---

## 3. Restore and Recovery Readiness (Task 3)

### Authorized Recovery Personnel
- **Authorized Recovery Operator:** Project owner (`a.tharunme@gmail.com`).
- **Secondary Operators:** None designated.

### Supported Recovery Methods

| Recovery Method | Supported on Current Dev Tier | Operational Constraints |
|---|---|---|
| **Platform PITR Rollback** | **NO** | Requires Pro plan + Small compute add-on. |
| **Dashboard Daily Restore** | **NO** | Requires Pro/Team plan. |
| **Manual Logical Backup (`supabase db dump`)** | **YES** | Operator must manually run CLI dump prior to migration. |
| **Targeted Forward-Repair Migration** | **YES** | Preferred for post-commit containment. |
| **Compensating Script Rollback** | **YES (Guarded)** | Must drop triggers before dropping tables; cannot restore dropped data. |

### Recovery Destination
- **In-Place Target:** Hosted database `db.lwjkngivfhgkliqiucwv.supabase.co:5432/postgres`.
- **Alternative Destination:** Fresh disposable development project created under organization `jdieaycztjsjlfjhdmyk`.

### Recovery Time Objective (RTO) and Recovery Point Objective (RPO)
- **RPO (Recovery Point Objective):** Dependent entirely on the timestamp of the manual pre-migration logical export. With no automated platform backups, any writes occurring after a manual dump are irrecoverable if a full database restore is executed.
- **RTO (Recovery Time Objective):** Estimated 5–15 minutes for logical export replay (`psql -f pre_migration_backup.sql`).

### Customer Data Overwrite Risk Analysis
> [!CAUTION]
> **Full Database Restores Overwrite Active Customer Data.**
> Executing a full database restore (`pg_restore` or `supabase db dump` replay) drops or truncates existing tables to replace them with snapshot state. Any customer Profile changes, new Cart items (`customer_carts`, `cart_lines`), or Customer Addresses (`customer_addresses`) created between backup time and restore time will be **permanently destroyed**.

### Protection of Existing Cart, Address, Profile, and Catalog Data
To protect customer and catalog data from destructive restore events:
1. **Never use whole-database restore as a rollback mechanism for schema migrations.**
2. **Pre-Migration Snapshot:** Before Gate B migration execution, capture a schema-scoped export:
   ```bash
   # Schema definition snapshot
   supabase db dump --project-ref lwjkngivfhgkliqiucwv --schema-only -f pre_010_schema.sql
   
   # Data-only snapshot of mutable customer/catalog tables
   supabase db dump --project-ref lwjkngivfhgkliqiucwv --data-only \
     --use-copy -f pre_010_customer_catalog_data.sql
   ```
3. **Verify Baseline State:** Compare baseline row counts immediately before application:
   - `profiles`: 2
   - `customer_carts`: 1
   - `cart_lines`: 1
   - `customer_addresses`: 0
   - `products`: 9
   - `stores`: 5

### Pre-Migration Recovery Safeguards
Before the project owner authorizes Gate B migration execution:
1. Run preflight catalog check to ensure no active transactions or lock contentions exist.
2. Confirm that application feature flags `MYOON_CHECKOUT_QUOTE_BACKEND` and `WEARNOW_NEW_DEV_AUTH_APPROVED` remain `false`.
3. Generate and verify the SHA-256 checksum of the pre-migration logical dump file.

### Post-Commit Containment and Forward-Repair Strategy
If unexpected behavior occurs after Proposal 010 has been committed to `lwjkngivfhgkliqiucwv`:
1. **Immediate Containment (Zero Downtime):**
   - Keep client app flags disabled (`MYOON_CHECKOUT_QUOTE_BACKEND=false`).
   - Revoke public execution privileges to isolate the quote RPC without modifying schema:
     ```sql
     REVOKE EXECUTE ON FUNCTION public.checkout_quote(text, uuid, uuid) FROM authenticated;
     REVOKE EXECUTE ON FUNCTION public.checkout_quote_status(uuid) FROM authenticated;
     ```
   - This immediately neutralizes quote issuance while leaving core shopping, Cart, Address, and Catalog features 100% operational.
2. **Trigger Impact Diagnosis:**
   - Proposal 010 attaches 14 revision triggers to 8 core existing tables (`customer_carts`, `cart_lines`, `customer_addresses`, `stores`, `products`, `product_offers`, `product_variants`, `offer_variant_stock`).
   - If trigger execution adds latency or causes constraint failures on existing write paths, drop only the triggers via an emergency forward-patch:
     ```sql
     DROP TRIGGER IF EXISTS checkout_revision_cart ON public.customer_carts;
     DROP TRIGGER IF EXISTS checkout_revision_lines ON public.cart_lines;
     DROP TRIGGER IF EXISTS checkout_revision_address ON public.customer_addresses;
     ```
3. **Forward Repair over Teardown:**
   - Correct defects by drafting and reviewing a focused forward migration rather than attempting destructive table drops.
   - Dropping `checkout_quotes` tables while triggers remain attached will break Cart and Address updates.
   - A full rollback script must only be executed under an explicit, pre-reviewed procedure.

### Tested Restore Capability Status
- **Documented recovery procedure:** Established in this report.
- **Verified backup availability:** **UNVERIFIED / ABSENT on platform.**
- **Actual tested restore capability:** **UNTESTED.** No restore drill has been executed or authorized on this hosted instance.

**Task 3 Verdict: HOLD.**

---

## 4. State Protection and Confidentiality (Task 4)

### Inspection Guardrails
1. **Strict Read-Only Operations:** All database inspection statements were wrapped in explicit `BEGIN READ ONLY; ... COMMIT;` transactions.
2. **Zero VOLATILE RPC Execution:** No quote or status RPCs were invoked.
3. **Zero Mutation:** No table data, schema objects, RLS policies, role configurations, or project settings were altered.
4. **Data Redaction:** No customer identities, telephone numbers, address details, database passwords, or JWT secrets were extracted or recorded.
5. **Transient Test Scripts:** Scratch probe scripts containing API credentials were wiped immediately following execution.

### Verification of Current Hosted Aggregate Baseline
A read-only catalog query on 2026-11-09 confirmed that existing hosted customer and catalog data remained unchanged throughout this inspection:

| Table | Baseline Count | Inspected Count | Mutation Delta |
|---|---|---|---|
| `public.profiles` | 2 | 2 | 0 |
| `public.customer_carts` | 1 | 1 | 0 |
| `public.cart_lines` | 1 | 1 | 0 |
| `public.customer_addresses` | 0 | 0 | 0 |
| `public.products` | 9 | 9 | 0 |
| `public.stores` | 5 | 5 | 0 |
| `public.checkout_quotes` | Does not exist | Does not exist | 0 |
| `checkout_private` schema | Does not exist | Does not exist | 0 |

**Task 4 Verdict: PASS.**

---

## 5. Unverified Items & Owner Actions Required

The following operational items cannot be verified programmatically or do not exist in the current project configuration:

| Unverified Item | Reason | Action Required by Project Owner |
|---|---|---|
| **Platform Automated Backup** | Supabase Free Tier does not provide platform-managed daily backups. | Owner must decide: (A) Perform manual CLI logical dump before Gate B; or (B) Upgrade organization `jdieaycztjsjlfjhdmyk` to Pro Tier ($25/mo) to enable daily backups. |
| **Point-in-Time Recovery (PITR)** | Unsupported on Free Tier. | If PITR is required for development acceptance, owner must enable Pro plan + Compute add-on + PITR add-on ($100/mo). If not required, owner must explicitly accept manual logical dump RPO. |
| **Pre-Migration Snapshot File** | No current logical dump exists on disk or in repository. | Owner/operator must run `supabase db dump` and record SHA-256 hash before Gate B. |
| **Tested Restore Drill** | No restore test has been authorized or executed. | Owner must review and approve the documented Containment and Forward-Repair Strategy in lieu of a destructive hosted restore drill. |

---

## 6. Operational Recovery Limitations

1. **Absence of Sub-Minute PITR:** In the event of catastrophic data corruption, recovery cannot target an arbitrary second; recovery is bounded by the timestamp of the last manual export.
2. **Inactive Project Auto-Pausing:** Supabase Free Tier projects pause after 7 days of inactivity. While `wearnow-customer-dev` is active and healthy, an auto-paused project requires manual unpausing via dashboard or API.
3. **Trigger Invalidation Blast Radius:** The 14 revision triggers installed by 010 couple catalog and customer table mutations to `checkout_private.bump_dependency()`. An unhandled failure in this function impacts all store, product, cart, and address writes. Containment procedures must prioritize trigger deactivation if write errors occur.

---

## 7. Evidence References

| Document / Tool Source | Evidence Retrieved | Key Parameter / Value |
|---|---|---|
| Supabase Management API `get_project` | Project identity & DB engine | Ref: `lwjkngivfhgkliqiucwv`, Version: `17.11.0.003`, Status: `ACTIVE_HEALTHY` |
| Supabase Management API `get_organization` | Organization tier and plan | Org ID: `jdieaycztjsjlfjhdmyk`, Plan: `free`, Tier: `tier_free` |
| PostgREST HTTP Runtime Audit | Exposed schema verification | `PGRST106`: Only `public, graphql_public` exposed; `cart_private`, `address_private`, `checkout_private` rejected |
| PostgreSQL `pg_settings` & `pg_stat_archiver` | Engine WAL archiving | `archive_mode = on`, 228 segments archived, 0 failures |
| PostgreSQL `pg_db_role_setting` & `pg_roles` | Role timeouts & search paths | `anon` (3s timeout), `authenticated` (8s timeout), `authenticator` (safeupdate) |
| Read-Only Aggregate Row Counts | Data integrity audit | Profiles: 2, Carts: 1, Cart Lines: 1, Addresses: 0, Products: 9, Stores: 5 |
| Supabase Official Documentation | Platform backup specifications | Free Tier: No automated backups/PITR; manual CLI dumps recommended |

---

## 8. Git Status and Working Tree Preservation

| Status Item | Initial Inspection | Final Inspection | Preservation Verdict |
|---|---|---|---|
| **Branch / HEAD** | `main` / `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e` | `main` / `a9e6e319c5f3f76ef7863424d4c1a39d6eb3430e` | Unchanged |
| **Tracked Modifications** | 12 files | 12 files | Preserved |
| **Untracked Files** | 538 files | 539 files | +1 new report file only |
| **Staged Changes** | 0 files | 0 files | Clean / Unstaged |
| **Proposal 010 SHA-256** | `1C70454E856BC80F03FF4A9C8667BBED8D208F764ED91BE75CD3C8E44C81F41D` | `1C70454E856BC80F03FF4A9C8667BBED8D208F764ED91BE75CD3C8E44C81F41D` | Byte-Identical |

The twelve pre-existing tracked modifications remain completely untouched:
- `docs/AI_HANDOFF.md`
- `docs/MYOON_ADDRESS_PHONE_ACCEPTANCE.md`
- `docs/ai/FEATURE_STATUS.md`
- `docs/ai/HANDOFF.md`
- `docs/screenshots/current_screen.png`
- `integration_test/myoon_address_phone_acceptance_test.dart`
- `lib/core/utils/distance_formatter.dart`
- `lib/features/checkout/domain/checkout_models.dart`
- `lib/features/checkout/presentation/providers/checkout_draft_provider.dart`
- `lib/features/checkout/presentation/screens/checkout_screen.dart`
- `lib/features/checkout/presentation/widgets/checkout_address_section.dart`
- `test/core/utils/distance_formatter_test.dart`

---

## 9. Gate A Recommendation & Next Steps

### Gate A Recommendation: HOLD

#### Rationale
1. **Exposed Schemas Verified (PASS):** PostgREST definitively enforces schema isolation; private schemas are unreachable via the API.
2. **Platform Backups Unavailable (FAIL):** The project operates on Supabase's Free Tier (`tier_free`), where automated daily backups and PITR are platform-disabled.
3. **Restore Drill Untested (HOLD):** In the absence of a pre-migration snapshot and tested restore drill, a migration failure cannot be safely rolled back via whole-database restoration without risking existing customer data loss.

### Clear Paved Path to Proceed
To lift the Gate A HOLD and enable Gate B (migration application), the project owner must:
1. **Choose Backup Strategy:**
   - **Option 1 (Recommended for Dev):** Accept the manual logical backup workflow. The operator executes `supabase db dump` to create a local pre-migration snapshot file before Gate B.
   - **Option 2:** Upgrade the development organization to Supabase Pro to unlock platform automated daily backups.
2. **Approve Containment Strategy:** Explicitly approve the post-commit containment plan (revoking RPC execution privileges rather than rolling back customer tables).
3. **Maintain Gate B & C Restrictions:** No migration application or fixture seeding until Gate A is formally signed off.
