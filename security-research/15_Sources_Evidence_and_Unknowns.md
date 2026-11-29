# Sources, REA readiness and evidence limits

## REA readiness

As of 17 November 2026 IST, no REA callable MCP tool, executable on PATH or REA marker in the inspected user Codex config was observed. No workspace MCP config was found at the queried paths. This does not establish whether another user profile has an installation.

The official repo, setup guide, Codex plugin manifest and authored workflow instructions were inspected. The npm registry reports `rea-agents` 6.9.0, repository `morluto/rea`, CLI entries `rea` and `rea-agents` and a package integrity field. Installed Node is 24.22.0, below the package's 24.x minimum 24.22.1. Registry metadata establishes the published identity and declared requirements. Package bytes and transitive code were not audited. [Official repository](https://github.com/morluto/rea) · [npm metadata](https://registry.npmjs.org/rea-agents/latest)

The documented Codex route uses the `rea-agents` setup flow for a selected client, previews MCP registration and matching workflow instruction writes, and stages config backups. A Codex restart is required to see new tools. The request requires approval for environment changes. No setup or runtime upgrade was performed, so post-install tool availability remains unverified. The authored REA skill also directs ordinary source-repository architecture analysis to source inspection. The only proposed scope for artifact inspection would be static analysis of MYOON-owned builds. [Official setup guide](https://github.com/morluto/rea/blob/main/docs/getting-started/installation.md) · [Official workflow instructions](https://github.com/morluto/rea/blob/main/.agents/skills/reverse-engineer-anything/SKILL.md)

| Artifact | Documented static scope |
| --- | --- |
| JavaScript/browser/Electron | Bundled modules, imports, routes, source-map and release-exposure inventory. Browser work can use supplied captures or an authorized session. |
| Android | APK manifests/resources, signing and packaged-code metadata. Some workflows need a compatible JDK/JADX or ADB. |
| Flutter | Snapshot and engine fingerprints, APK/native library metadata. Dart source review remains the primary evidence for business logic and policies. |
| Native, Apple and other artifacts | Binary format, library, archive and application packaging inspection depend on artifact/backend and host compatibility. |

## Evidence register

| ID | Evidence and date | Scope and confidence |
| --- | --- | --- |
| E01 | Workspace walk and Git inspection, 17 Nov. Flutter customer source, seller/npm workspace, shared contracts, empty rider/admin/infrastructure dirs. | VERIFIED for local snapshot. Root lacks Git metadata. Dirty nested customer tree limits provenance. |
| E02 | Migrations, proposals, Stage 3 bundle and manifest, 17 Nov. Nine baseline migrations and 60 SQL test files. Both bundle SQL hashes matched manifest. | VERIFIED for local file inventory and digests. Hosted parity and final grant state UNKNOWN. |
| E03 | Seller bundle scan of 60 text files against 20 rules, exit 0, 17 Nov. No maps observed. | VERIFIED against existing `dist/` only. Source revision and deployed identity UNKNOWN. |
| E04 | Filename-only pattern sweep of selected Dart, SQL, examples, seller source and dist, 17 Nov. | No filename matches for tested secret prefixes/JWT/private-key patterns. Coverage is limited. No production secret or history attestation. Local mock defaults are documented by location. |
| E05 | Installed SDK source and Dart lockfile, 17 Nov. | VERIFIED for default persistence, platform storage selection and version. Device protection and actual deployed config UNKNOWN. |
| E06 | OSV batch lookup, 17 Nov. Queried 271 npm registry entries and 128 pub.dev entries by public name/version. Two npm versions matched. | VERIFIED database results for 399 query responses. SDK, non-public packages, OS libraries and container images excluded. Reachability and unpublished issues UNKNOWN. [OSV query semantics](https://google.github.io/osv.dev/post-v1-querybatch/) |
| E07 | Local project handoffs and seller S1B-3 prior report. [Customer handoff](../customer_app/docs/AI_HANDOFF.md) · [Seller acceptance](../MYOON_SELLER_S1B3_INDEPENDENT_REVIEW.md) | Historical claims. No fresh hosted, device, payment or SQL execution in this audit. |
| E08 | [Competitor source matrix](01_Competitor_Security_Research.md), 17 Nov. | Per-claim evidence and scope. Restricted/direct-fetch gaps documented. |
| E09 | [Supabase changelog](https://supabase.com/changelog.md), 17 Nov. | Platform capabilities were checked against current docs. Flutter SDK v3 and CLI v3 notices do not establish the version or configuration of MYOON deployment. |

## Control sources and unresolved items

- Web/API baseline. [OWASP ASVS](https://asvs.owasp.org/) · [OWASP API Security Top 10, 2023](https://owasp.org/API-Security/editions/2023/en/0x11-t10/)
- Mobile baseline. [OWASP MASVS](https://mas.owasp.org/MASVS/) · [Android App Signing](https://developer.android.com/studio/publish/app-signing) · [Apple Keychain](https://developer.apple.com/documentation/security/keychain-services)
- Platform controls. [Supabase product security](https://supabase.com/docs/guides/security/product-security) · [MFA](https://supabase.com/docs/guides/auth/auth-mfa) · [Backups](https://supabase.com/docs/guides/platform/backups) · [Cashfree webhooks](https://www.cashfree.com/docs/payments/online/webhooks/signature-verification)
- Unknown hosted state includes applied SQL checksums, exposed schemas, effective grants, storage rules, Auth settings, risk controls, edge function inventory, rate and payload limits, gateway merchant configuration, CI/branch rules, database network restrictions, backup drills and production on-call coverage.
- Unknown competitor details are marked in the [research matrix](01_Competitor_Security_Research.md), including OTP and recovery internals, device hardening, undocumented API and workflow enforcement, and infrastructure configuration.

Assessment method is static review, local artifact/file and registry checks, and public research. Product source, runtime configuration, databases and deployments were left outside the report changes.
