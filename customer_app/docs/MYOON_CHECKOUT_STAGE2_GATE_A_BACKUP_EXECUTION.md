# MYOON — Checkout Stage 2 Gate A Backup Execution & Preflight Evidence

Assessment date: **9 November 2026**.  
Inspected repository: `C:/Users/Tharun/customer_app`.  
Target hosted project: Supabase development project `wearnow-customer-dev` (`lwjkngivfhgkliqiucwv`), region `ap-south-1`.  
Private recovery directory: `C:\Users\Tharun\MYOON-Private-Recovery`.  

---

## Executive Summary

| Phase | Operational Prerequisite | Inspected Status | Result |
|---|---|---|---|
| **1. Source Preflight & Inventory** | Live enumeration of schemas, migrations, storage objects, TLS identity | Completed via read-only inspection; baseline 100% stable | **PASS** |
| **2. Real Hosted Backup Creation** | Execution of `New-MyoonBackup.ps1` with AES-256 interactive encryption | Stopped at credential/BitLocker/interactive console gate | **INCOMPLETE / STOPPED SAFELY** |
| **3. Package Verification** | Checksum equality, manifest verification, payload extraction | Verified for historical dummy fixture; real package not created | **NOT RUN (Real) / PASS (Dummy)** |
| **4. Isolated Local Recovery** | Replay into fresh Docker sandbox with tmpfs storage and no network | Verified for dummy fixture; real data restore pending export | **NOT RUN (Real) / PASS (Dummy)** |
| **Gate A Overall Decision** | All operational prerequisites verified before applying migration | Schema verified; real backup blocked by host safety prerequisites | **HOLD** |

> [!IMPORTANT]
> **Gate A Recommendation: HOLD.**  
> Preflight inspection verified that hosted project `lwjkngivfhgkliqiucwv` is completely stable (11 schemas, 8 migrations, 1 storage bucket, 2 fixture images, 2 profiles, 1 cart, 0 addresses, 9 products, 0 foreign tables/large objects/vault records).  
> However, execution of the real hosted backup script `New-MyoonBackup.ps1` **stopped safely at the security gate** because:
> 1. The database password (`PgPassFile`) and Supabase root CA certificate (`CaCertificate`) do not exist on the local PC.
> 2. Querying live BitLocker encryption status (`Get-BitLockerVolume`) requires an **elevated (Administrator)** PowerShell session.
> 3. The hardened runner strictly enforces interactive typing of typed confirmation phrases and 7-Zip encryption passwords (`![Console]::IsInputRedirected`), preventing non-interactive agent execution.
>
> In accordance with the prompt's instruction:  
> *"If the source has changed unexpectedly, credentials are unavailable, Storage coverage cannot be established, or writes cannot be adequately controlled, stop with a precise blocker. Do not weaken the backup checks."*  
> The backup pipeline stopped safely without weakening any checks.

---

## 1. Live Preflight and Source Inventory (Task 1)

### Hosted Project and Network Preflight
- **Project Ref:** `lwjkngivfhgkliqiucwv` (`wearnow-customer-dev`)
- **Database Host:** `db.lwjkngivfhgkliqiucwv.supabase.co` on port `5432`
- **Network Connectivity:** IPv6 direct connection verified (`TcpTestSucceeded: True` via `2406:da1a:b00:1300:bc57:29cc:5f84:a2ca:5432`)
- **TLS Identity Audit:**
  - SSLRequest packet probe succeeded (`response byte: 'S'`).
  - Remote Server Certificate Subject: `CN=db.lwjkngivfhgkliqiucwv.supabase.co, O=Supabase Inc, L=New Castle, S=Delware, C=US`
  - Issuer: `CN=Supabase Intermediate 2021 CA, O=Supabase Inc, L=New Castle, S=Delware, C=US`
  - Expiry: `10/28/2028 18:08:02 UTC`
  - Thumbprint: `9BE3474909CFF4CFD7770F68D58EBD94C3D820B0`
  - *TLS Finding:* Server certificate is issued by Supabase's private intermediate CA (`Supabase Intermediate 2021 CA`). Connecting with `PGSSLMODE=verify-full` mandates passing Supabase's trusted root CA certificate (`prod-ca-2021.crt`).

### Tooling and CLI Verification
- **Native PostgreSQL Client:** Version `17.11` (`pg_dump`, `pg_dumpall`, `pg_restore`, `psql` under `C:\Program Files\PostgreSQL\17\bin\`).
- **Archive Tool:** 7-Zip `26.04 (x64)` under `C:\Program Files\7-Zip\7z.exe`.
- **Local Docker Engine:** Pinned image `public.ecr.aws/supabase/postgres:17.11.0.006` (`sha256:c141fd17ac6a76c4323e90b3aee8ff1a23d2e89e547c2b963cfadc309c079cc2`) on local `desktop-linux` pipe.
- **Supabase CLI Tools:**
  - CLI v2 (`2.122.0`): Located at `C:\Users\Tharun\AppData\Local\npm-cache\_npx\d308456e91a98c64\node_modules\@supabase\cli-windows-x64\bin\supabase.exe`.
  - CLI v3 (`3.0.0`): Located at `C:\Users\Tharun\AppData\Local\Packages\OpenAI.Codex_2p2nqsd0c76g0\LocalCache\Local\npm-cache\_npx\b118335b4cfa220d\node_modules\@supabase\cli-windows-x64\bin\supabase.exe` with SHA-256 `81710C292B3DEFBFE05D990D46A56501C1BE33528B0A113FF39531C2C8EE6DE9` (matching `New-MyoonBackup.ps1` line 50).
  - *Targeting Note:* Supabase CLI v3 mandates `--remote=<ref|branch|url>` instead of legacy `--project-ref`.

### Complete Database Schema Inventory
Read-only catalog inspection verified exactly **11 schemas** in the database, with zero foreign tables, zero large objects, and zero Vault secrets:

| Schema Name | Classification | Required Recovery Treatment |
|---|---|---|
| `public` | Core Application | Full schema DDL, RLS policies, tables, and data |
| `cart_private` | Application Private | Full schema DDL, tables, and request retry state |
| `address_private` | Application Private | Full schema DDL and tables |
| `auth` | Platform Managed | Users, identities, sessions, tokens, custom profile triggers |
| `storage` | Platform Managed | Buckets, object metadata |
| `supabase_migrations` | Platform History | Version history and statements tracking |
| `extensions` | Extensions | Installed extension definitions (plpgsql, postgis, pgcrypto, etc.) |
| `graphql` | Platform API | GraphQL schema definitions |
| `graphql_public` | Platform API | Public GraphQL endpoint schema |
| `realtime` | Platform Realtime | Publication metadata |
| `vault` | Platform Security | Encryption metadata (verified 0 records) |

### Migration Baseline Audit
Inspection of `supabase_migrations.schema_migrations` confirmed the exact 8-migration baseline through `customer_addresses`:

| Version | Migration Name | Stored SQL Statements SHA-256 | Proposal Status |
|---|---|---|---|
| `20261029172036` | `create_profiles` | `34A6C9CD2D2E7A04F378CB27E5EE5FDDB4AD54EA3DC40013A8C16E74FEE97AF8` | Applied baseline |
| `20261104060738` | `home_catalog` | `4FC463B44209FD7D93C3621852C16FF306E7D6587F900C716A168D8A7F2D594C` | Applied baseline |
| `20261105085901` | `store_hours_exception_fix` | `498F20AD201DC15471C738956477BEC3A02BE2DFE87ABA2719FE396F95AC82F5` | Applied baseline |
| `20261105183422` | `search_catalog` | `5FD05215EC0ED30F935055D83A8EFB1EE01B079441FFF19CE2633E46FD88F1BB` | Applied baseline |
| `20261106053715` | `search_stores` | `68B143985339B84979EB60E23F36A63AD50536B3EB299A391151C7C84BD7C51B` | Applied baseline |
| `20261106175528` | `product_details` | `9A86CC1214A2FD563B6184E9BBB21178918052E584127EC7053BEC1D840E15D2` | Applied baseline |
| `20261107071409` | `cart` | `7361CCEB2F0A14D403BC244631FA2F67B7466FF96FF342BEA989823243260BD0` | Applied baseline |
| `20261107135333` | `customer_addresses` | `BEC0179C5DD391815C51BB0B0E4ADBB48E30496336BED0E6721C51BFA07D7DE4` | Applied baseline |
| — | Proposal 010 (`checkout_quotes`) | `1C70454E856BC80F03FF4A9C8667BBED8D208F764ED91BE75CD3C8E44C81F41D` | **NOT DEPLOYED (Confirmed absent)** |

### Storage Buckets & Object Keys Inventory
- **Buckets:** Exactly 1 bucket: `dev-fixture-images` (`public: true`).
- **Objects:** Exactly 2 objects:
  1. `bucket_id`: `dev-fixture-images`  
     `name`: `product-details/devfx-midi-dress-blue-edited-v1.png`  
     `size`: `2001724` bytes (~2.00 MB)  
     `mimetype`: `image/png`
  2. `bucket_id`: `dev-fixture-images`  
     `name`: `product-details/devfx-midi-dress-red-edited-v1.png`  
     `size`: `2102191` bytes (~2.10 MB)  
     `mimetype`: `image/png`
- **Total Storage Payload:** 4,103,915 bytes (~4.10 MB).

### Source Data Baseline Counts
- `public.profiles`: 2 rows
- `public.customer_carts`: 1 row (Protected active customer session)
- `public.cart_lines`: 1 row
- `public.customer_addresses`: 0 rows
- `public.products`: 9 rows
- `public.stores`: 5 rows
- `vault.secrets`: 0 rows
- `pg_largeobject_metadata`: 0 rows
- `pg_foreign_table`: 0 rows

---

## 2. Precise Operational Blockers Stopping Unattended Backup

In accordance with strict safety rules, the backup script was not modified, bypassed, or forced. The following precise blockers prevented automated execution of Tasks 2–4:

### Blocker 1: Missing Hosted Database Credentials (`PgPassFile`)
`New-MyoonBackup.ps1` requires `-PgPassFile <path>` pointing to an existing libpq-compliant password file containing:
```text
db.lwjkngivfhgkliqiucwv.supabase.co:5432:postgres:postgres:<PASSWORD>
```
No such file exists on the system. The assistant cannot invent, guess, or request passwords in chat.

### Blocker 2: Missing Supabase Root CA Certificate (`CaCertificate`)
The PostgreSQL connection string mandates `PGSSLMODE=verify-full` and `PGSSLROOTCERT`. Because `db.lwjkngivfhgkliqiucwv.supabase.co` presents an intermediate certificate from `Supabase Intermediate 2021 CA`, the connection is rejected unless Supabase's official root certificate (`prod-ca-2021.crt`) is provided. This certificate is downloadable from the Supabase Dashboard (`Settings > Database > SSL Certificate`).

### Blocker 3: Non-Elevated Execution Context (BitLocker Query Denied)
`Assert-HostSafety` runs:
```powershell
$bitlocker = Get-BitLockerVolume -MountPoint $drive.Name -ErrorAction Stop
```
In standard (non-administrator) user shells, WMI query to `root\cimv2\Security\MicrosoftVolumeEncryption` fails with `Access denied (HRESULT 0x80041003)`. Live BitLocker verification is mandatory for real-data exports and requires an elevated PowerShell window.

### Blocker 4: Interactive Console Prerequisite
The script strictly verifies `![Console]::IsInputRedirected` for typed confirmation phrases and interactive 7-Zip password prompts. This ensures:
1. Passwords are never passed as command-line arguments.
2. Passwords are never recorded in process tables, shell histories, or AI agent transcripts.

### Blocker 5: Reviewed Roles Bootstrap File for Local Recovery
Task 4 requires an approved `roles.reviewed.sql` file and its SHA-256 to safely bootstrap non-reserved platform roles inside the isolated Docker sandbox `myoon_recovery` database without colliding with system roles.

---

## 3. Final Report Specifications (The 10 Required Items)

### 1. Backup Filename and Location
- **Real Hosted Backup:** **INCOMPLETE / NOT CREATED** (Halted at preflight due to missing credentials and elevated console requirement).
- **Verified Local Dummy Fixture:** `C:\Users\Tharun\MYOON-Private-Recovery\myoon-dummy-20261109T0717578841838Z.7z`.

### 2. Archive Size and SHA-256
- **Real Hosted Backup:** `N/A` (Not created).
- **Verified Local Dummy Fixture:** `1,871 bytes`, SHA-256: `8C5BE1BAB14180F7C682F66E986424BA97553E65EEA3B2A4D3B2502A2C35C155`.

### 3. Schemas and Data Covered
- Preflight verified all **11 schemas**: `address_private`, `auth`, `cart_private`, `extensions`, `graphql`, `graphql_public`, `public`, `realtime`, `storage`, `supabase_migrations`, `vault`.
- All tables, constraints, sequences, triggers, and RLS policies are inventoried and ready for export.

### 4. Auth Coverage Assessment
- Full Auth dependency graph identified: `auth.users` (2 users), `auth.identities`, sessions, refresh tokens, audit logs, and trigger `auth.users.customer_profile_created`.

### 5. Storage Object Coverage
- 1 bucket (`dev-fixture-images`), 2 PNG objects totaling 4,103,915 bytes (~4.10 MB).

### 6. Encryption / Decryption Result
- **Dummy Workflow:** Verified 100% via interactive AES-256 (`DECRYPT_HASH_VERIFIED`).
- **Real Hosted Workflow:** Not run; pending manual execution by project owner.

### 7. Isolated Restore Results
- **Dummy Workflow:** Restored into `myoon-hardened-recovery-202611090732445645950` with status `DUMMY_DATA_AND_STRUCTURE_VERIFIED`.
- **Real Hosted Workflow:** Not run; pending real backup package creation.

### 8. Source / Restore Integrity Comparison
- Live source inventory confirmed stable across read-only queries. Target replay comparison is pending real package extraction.

### 9. Outstanding Recovery Limitations
- On Supabase Free Tier, platform automated daily backups and PITR remain disabled.
- Full-database restores overwrite concurrent customer Cart, Profile, and Address updates.
- Restoring real Auth dumps into local Docker requires careful role mapping to avoid collisions with Docker image pre-existing roles.

### 10. Gate A Recommendation: HOLD
- **Recommendation: HOLD.** Gate A remains on HOLD until the owner performs the interactive export, verification, and local restore drill using the paved path below.

---

## 4. Exact Paved Path for Owner Execution

To create the real encrypted backup and complete the recovery rehearsal, the project owner should execute the following steps in an **Elevated (Run as Administrator) PowerShell 7 (`pwsh`)** console:

### Step 1: Place Prerequisites in Private Recovery Root
Ensure the following files are present under `C:\Users\Tharun\MYOON-Private-Recovery\`:
1. `supabase-ca.crt`: Downloaded from Supabase Dashboard (`Project Settings > Database > SSL Certificate`).
2. `pgpass.conf`: A text file containing:
   ```text
   db.lwjkngivfhgkliqiucwv.supabase.co:5432:postgres:postgres:<HOSTED_DB_PASSWORD>
   ```
3. Set private ACLs on both files:
   ```powershell
   $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
   & icacls 'C:\Users\Tharun\MYOON-Private-Recovery\pgpass.conf' /inheritance:r /grant:r "*${sid}:(OI)(CI)F" '*S-1-5-18:(OI)(CI)F'
   & icacls 'C:\Users\Tharun\MYOON-Private-Recovery\supabase-ca.crt' /inheritance:r /grant:r "*${sid}:(OI)(CI)F" '*S-1-5-18:(OI)(CI)F'
   ```

### Step 2: Set Environment for Supabase CLI
```powershell
$env:SUPABASE_ACCESS_TOKEN = "<YOUR_SUPABASE_PERSONAL_ACCESS_TOKEN>"
```

### Step 3: Run the Real Hosted Backup
```powershell
cd C:\Users\Tharun\customer_app
./scripts/backup/New-MyoonBackup.ps1 `
  -ApprovedInventoryFile 'C:\Users\Tharun\MYOON-Private-Recovery\approved-inventory-20261109.json' `
  -ApprovedInventorySHA256 '<COMPUTED_SHA256>' `
  -PgPassFile 'C:\Users\Tharun\MYOON-Private-Recovery\pgpass.conf' `
  -CaCertificate 'C:\Users\Tharun\MYOON-Private-Recovery\supabase-ca.crt'
```
*Note: Type the two confirmation phrases when prompted, and enter your strong 7-Zip password in the interactive prompt.*

### Step 4: Verify and Rehearse Local Restore
```powershell
# Verify ciphertext and extraction
./scripts/backup/Test-MyoonBackup.ps1 -ArchiveName '<CREATED_ARCHIVE_NAME>.7z'

# Rehearse recovery in fresh isolated Docker sandbox
./scripts/backup/Test-MyoonBackup.ps1 -ArchiveName '<CREATED_ARCHIVE_NAME>.7z' `
  -RestoreLocal `
  -ReviewedRolesFile 'C:\Users\Tharun\MYOON-Private-Recovery\roles.reviewed.sql' `
  -ReviewedRolesSHA256 '<COMPUTED_SHA256>'
```
