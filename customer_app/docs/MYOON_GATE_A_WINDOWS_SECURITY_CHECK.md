# MYOON — Gate A Windows Security Preparation and Verification Report

- **Date:** 9 November 2026
- **Repository:** `C:\Users\Tharun\customer_app`
- **Private Recovery Directory:** `C:\Users\Tharun\MYOON-Private-Recovery`
- **Scope:** Local Windows security preparation, BitLocker status, directory ACLs, 7-Zip capabilities, environment isolation, and Gate A readiness assessment.
- **Restrictions Enforced:** Local verification only. No Supabase connections, no database dumps, no customer/Auth data export, no real passwords/recovery keys logged, no system security modifications, no Git staging/commits/resets.

---

## 1. BitLocker Status

| Property | Value / Status | Verification Method |
|---|---|---|
| **Target Drive** | `C:` | Read-only inspection |
| **BitLocker Protection Status** | **ON** | Manual owner verification & Windows Event Log |
| **Percentage Encrypted** | **100%** | Manual owner verification |
| **Conversion Status** | **Used Space Only Encrypted** | Manual owner verification |
| **Encryption Algorithm** | **XTS-AES 128** | Event ID 768 (`Microsoft-Windows-BitLocker/BitLocker Management`) |
| **Encryption Type** | **Software-based Encryption** | Event ID 796 |
| **Device Encryption** | **Initialized Automatically** | Event ID 4146 |
| **TPM / Boot Binding** | **TPM Sealed / Measured [PCR 7, 11]** | Event IDs 890, 892, 793 |

### Technical Verification Detail
- Direct non-elevated WMI / API queries (`manage-bde -status`, `Get-BitLockerVolume C:`, and CIM queries against namespace `root\CIMV2\Security\MicrosoftVolumeEncryption`) return `Access Denied` / HRESULT `0x80041003` (`PermissionDenied`). This behavior is by Windows security design: standard user sessions cannot query the BitLocker WMI provider to prevent unauthorized disclosure of volume encryption metadata or key protectors.
- Read-only historical and lifecycle verification was corroborated via the Windows Event Log `Microsoft-Windows-BitLocker/BitLocker Management`:
  - **Event 768 (18-10-2026 11:08:34):** *"BitLocker encryption was started for volume C: using XTS-AES 128 algorithm."*
  - **Event 796 (18-10-2026 11:08:34):** *"BitLocker Drive Encryption is using software-based encryption to protect volume C:."*
  - **Event 4146 (18-10-2026 11:12:09):** *"Device Encryption initialized automatically for volume C:."*
  - **Event 780 (18-10-2026 11:08:34):** Identification GUID recorded as `{cdc80856-71a0-4589-af30-efe4f43233a6}`.
- C: volume encryption is active and operational.

---

## 2. Recovery-Key Custody Status (Without Revealing Key)

- **Status:** **UNVERIFIED**

### Findings & Evidence
1. **Protector History in Event Logs:**
   - On 17-10-2026 23:20:34, Event ID 775 recorded key protector creation GUID `{82cce4fc-83d9-46e7-9701-1e682d1b6b1c}`.
   - On 17-10-2026 23:20:34, Event ID 897 was logged: *"BitLocker Drive Encryption recovery information for volume C: was backed up successfully to your Microsoft account. Protector GUID: {31b4a59c-30c7-421a-ab05-7463e945eb96}."*
2. **Subsequent Volume Re-initialization:**
   - On 18-10-2026 11:08:34, BitLocker volume encryption re-initialized under automatic Device Encryption (Events 768, 780, 4146).
   - No subsequent Event 897 (successful Microsoft account backup) appears in the event log after 18-10-2026.
3. **Independent Custody Limitation:**
   - Automated tools cannot inspect the owner's personal Microsoft Account (`https://account.microsoft.com/devices/recoverykey`).
   - The existence of a recovery protector on disk does not guarantee that the current matching 48-digit recovery password is saved in a secure, accessible location.
   - Consequently, recovery-key custody cannot be independently confirmed by an automated agent and must be formally designated **UNVERIFIED**.

### Safe Instructions for Owner (Zero Secret Exposure)
> [!IMPORTANT]
> **Owner Action Required:** Follow these steps manually in private. Never paste, export, or print the 48-digit recovery password into terminal logs, Git, or chat.
1. Open an elevated PowerShell terminal and run:
   ```powershell
   manage-bde -protectors -get C:
   ```
2. Note the **ID (GUID)** of the "Numerical Password" protector (e.g. `{82cce4fc-...}`). Do NOT copy or transmit the 48-digit password itself.
3. Log in to [Microsoft Account Recovery Keys](https://account.microsoft.com/devices/recoverykey) from a secure web browser.
4. Locate the device name (`DESKTOP-OKQR7KU`) and compare the displayed **Key ID** with the active Protector GUID from step 2.
5. If matched: Ensure the key is documented in an encrypted, owner-controlled password manager (e.g., 1Password, Bitwarden, KeePass) or a physical offline safe.
6. If NOT matched or absent: Use Windows Settings (`Settings > Privacy & security > Device encryption` or `Control Panel > BitLocker Drive Encryption > Back up your recovery key`) to immediately save a current copy to your Microsoft Account and/or an encrypted offline USB drive.

---

## 3. Folder Permission Assessment

- **Target Folder:** `C:\Users\Tharun\MYOON-Private-Recovery`
- **Existence:** Verified (`CreationTimeUtc: 2026-11-09 05:41:36 UTC`)
- **Inheritance Status:** **DISABLED** (`AreAccessRulesProtected: True`, zero inherited flags `(I)`)
- **Observed Access Control Entries (ACLs):**

| Identity Reference | Access Type | File System Rights | Inheritance Propagation |
|---|---|---|---|
| `NT AUTHORITY\SYSTEM` | Allow | Full Control (`(F)`) | Container & Object Inherit (`(OI)(CI)`) |
| `BUILTIN\Administrators` | Allow | Full Control (`(F)`) | Container & Object Inherit (`(OI)(CI)`) |
| `DESKTOP-OKQR7KU\Tharun` | Allow | Full Control (`(F)`) | Container & Object Inherit (`(OI)(CI)`) |

- **Broad / Public Access:** **None.** No access entries for `Everyone`, `Users`, `Authenticated Users`, `INTERACTIVE`, or other local/remote accounts.
- **Inheritance Enforcement:** Child files and subdirectories created within `MYOON-Private-Recovery` will automatically inherit Full Control restricted solely to SYSTEM, Administrators, and Tharun.
- **Assessment:** **PASS**.

---

## 4. Folder Owner and Path Safety

- **Folder Owner:** `DESKTOP-OKQR7KU\Tharun` (verified via `Get-Acl`)
- **Reparse Point / Link Check:**
  - `Attributes`: `Directory`
  - `ReparsePoint`: `False` (checked via `[IO.FileAttributes]::ReparsePoint`)
  - `LinkType`: `None`
  - `Target`: Empty (`{}`)
  - **Result:** Standard NTFS directory; NOT a junction, symbolic link, or mount point.
- **Path Location:** `C:\Users\Tharun\MYOON-Private-Recovery`
  - Positioned directly under `$env:USERPROFILE`.
  - Completely outside `C:\Users\Tharun\customer_app` and any Git working trees.
  - No accidental inclusion in Git status or commits.
- **Assessment:** **PASS**.

---

## 5. 7-Zip Verification Results

| Check | Result | Evidence |
|---|---|---|
| **Installation Status** | Installed | `C:\Program Files\7-Zip\7z.exe` present |
| **Installed Version** | **26.04 (x64)** | Build date: 2026-10-05, Igor Pavlov |
| **7z Format Support** | Verified | Format ID `7z`, full archive creation/extraction |
| **Encryption Algorithms** | **AES-256 Verified** | Codec `7zAES` (ID: `6F10701`), `AES256CBC` (ID: `6F00181`) |
| **Header / Filename Encryption** | Supported (`-mhe=on`) | Obfuscates directory structure and file names in 7z format |
| **Interactive Password Entry** | Supported (`-p`) | Plain `-p` prompts without CLI echoing; avoids command-line/process exposure |
| **Integrity Testing** | Supported (`t`) | `7z t -p <archive>` verifies compression blocks and CRC/SHA |

### Proposed Harmless Dummy Archive Test
To verify the interactive compression and decryption flow without risk to customer data, the following harmless test is proposed:
1. Create a transient directory: `C:\Users\Tharun\MYOON-Private-Recovery\dummy_test`
2. Write a non-sensitive canary file: `test.txt` (content: `DUMMY_VERIFICATION_ONLY`)
3. Archive with header encryption: `7z a -t7z -mhe=on -p dummy.7z test.txt`
4. Test archive integrity: `7z t -p dummy.7z`
5. Clean up transient test files completely.
> [!NOTE]
> **Owner Approval Required:** In accordance with task constraints, no test files were created during this turn. Approval is requested from the owner before executing this test.
- **Assessment:** **PASS** (tooling ready; operational test pending owner authorization).

---

## 6. Available Disk Space

- **Drive:** `C:` (NTFS)
- **Total Capacity:** 510,945,914,880 bytes (475.85 GB)
- **Used Space:** 340,370,137,088 bytes (316.99 GB)
- **Free Available Space:** **170,575,282,176 bytes (~158.86 GB)**
- **Backup Directory Contents:** Currently empty (0 files, 0 subdirectories, 0 bytes).
- **Sufficiency Evaluation:**
  - The development database currently holds 2 Auth users, 2 profiles, 1 customer cart, 1 cart line, 9 products, and 2 Storage objects.
  - The uncompressed dump size is estimated at <50 MB; compressed 7z AES-256 archive <15 MB.
  - Available space (158.86 GB) provides >3,000x capacity headroom, easily accommodating schema dumps, data dumps, rehearsal extraction directories, and temporary Docker container storage.
- **Assessment:** **PASS**.

---

## 7. Cloud-Sync Exposure Findings

| Potential Risk Factor | Status | Details |
|---|---|---|
| **Active Sync Process** | OneDrive Running | `C:\Program Files\Microsoft OneDrive\OneDrive.exe` (PID 34924) |
| **OneDrive Sync Root** | `C:\Users\Tharun\OneDrive` | Private backup path is outside this tree |
| **Known Folder Redirection** | Documents Redirected | `Personal` maps to `C:\Users\Tharun\OneDrive\Documents`; `Desktop` is local `C:\Users\Tharun\Desktop` |
| **Private Path Positioning** | Safe Isolation | `C:\Users\Tharun\MYOON-Private-Recovery` is at the user profile root, completely outside OneDrive, Documents, and Desktop |
| **Reparse Point Linkage** | None | No symlinks/junctions between OneDrive and the private recovery directory |
| **Third-Party Sync Agents** | None Active | Dropbox, Google Drive, iCloud, Mega, Box, Syncthing, and Nextcloud are NOT running |
| **Windows File History** | Stopped | `fhsvc` (File History Service) is `Stopped` / `Manual` |
| **Volume Shadow Copy** | Stopped | `VSS` is `Stopped` / `Manual` |

- **Assessment:** **PASS** — Zero cloud-sync exposure for `C:\Users\Tharun\MYOON-Private-Recovery`.

---

## 8. Backup Environment & Temporary Directory Coverage

- **Temporary Directories:**
  - `TEMP`: `C:\Users\Tharun\AppData\Local\Temp`
  - `TMP`: `C:\Users\Tharun\AppData\Local\Temp`
- **Temp Volume Encryption:** Resides on `C:`, protected by BitLocker XTS-AES 128.
- **Temp Directory Permissions:** Restricted to `NT AUTHORITY\SYSTEM`, `BUILTIN\Administrators`, and `DESKTOP-OKQR7KU\Tharun` (`FullControl`).
- **Disk Encryption Coverage Across Volumes:**
  - Volume `C:` (475.85 GB, Fixed NTFS): BitLocker protected.
  - Recovery Volume (935 MB, Fixed NTFS): System recovery partition without drive letter.
  - No unencrypted secondary data partitions or external storage devices are mounted.

---

## 9. Outstanding Security Requirements

Before any live backup export or restore rehearsal may be initiated:
1. **BitLocker Custody Confirmation:** Owner must independently verify that the current BitLocker recovery key matching volume C: is safely held in their Microsoft Account or private password manager.
2. **Off-Site Custody Arrangement:** An encrypted off-site custody destination (e.g. encrypted external media, dedicated secure cloud cold-storage) must be designated and approved.
3. **Sensitive Export Authorization:** Explicit owner authorization naming sensitive tables (Auth credential hashes, customer cart rows, and Storage object payloads) is required before executing `pg_dump` or Supabase CLI export commands.
4. **Harmless Dummy Test Execution:** Owner approval to run the 7-Zip AES-256 interactive dummy encryption and test cycle.
5. **Operator Password Handling:** Confirmation that database passwords will be entered solely via hidden native prompts (`-W`), never passed via CLI flags, environment variables, or scripts.

---

## 10. Exact Files Changed

- **Files Created:**
  - `docs/MYOON_GATE_A_WINDOWS_SECURITY_CHECK.md` (this report)
- **Repository Impact:**
  - Zero tracked files modified.
  - Zero files staged or committed to Git.
  - All existing 12 modified files and untracked artifacts in `C:\Users\Tharun\customer_app` remain strictly preserved and untouched.

---

## 11. Security Verdict & Assessment

| Assessment Dimension | Verdict | Rationale |
|---|---|---|
| **Local Windows Security Preparation** | **CONDITIONAL PASS** | Volume encryption, folder ACLs, inheritance blocking, 7-Zip AES-256 tooling, cloud-sync isolation, and disk capacity all satisfy requirements. **Condition:** Owner must confirm independent BitLocker recovery key custody and approve dummy test. |
| **Overall Gate A Backup Sign-Off** | **HOLD** | Preparation is complete; however, manual export, 7z package creation, off-site transfer, local restore drill, and schema/data integrity reconciliation remain unexecuted pending owner authorization. |

---
*Report compiled autonomously by Antigravity under strict read-only security protocol.*
