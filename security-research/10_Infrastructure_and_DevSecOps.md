# Infrastructure, supply chain and incident response

## Observed local evidence

- The workspace root has no Git metadata. `customer_app` is a nested Git working tree at `a9e6e31` with 457 status entries at initial inventory. Treat conclusions as working-tree observations, including uncommitted code. No standalone VCS metadata was observed at the seller root.
- Seller npm lock v3 has 276 package entries including workspace and link entries. Flutter's pub lock has 136 package records. Customer dependencies include Supabase Flutter 2.18.3, Cashfree Flutter SDK 2.6.0+54, and SharedPreferences 2.5.6. Seller dependencies include React 19.3.1, React Router 8.5.1, Vite 8.3.8 and TanStack Query 5.107.1. Both staging and production require frozen install/builds from reviewed source.
- [Local compose](../customer_app/infra/local-postgres/compose.yaml) and local verification scripts are present. Docker CLI was available. The Docker daemon, container contents, deployment credentials, cloud controls, branch protections, deployed headers and hosted backups were outside this evidence. No checked-in first-party CI workflow was located in the scanned paths.
- The existing seller `dist/` passed its checked-in [bundle scanner](../seller_portal/scripts/scan-bundle.mjs) with 60 text files and 20 rules. No source maps in that output. This is a check of a pre-existing build whose source SHA is unknown. The scanner prints matched text on failure, so gate logs should emit only filename and rule. The audit also used a filename-only pattern sweep over selected app/source/bundle paths. Neither scan establishes secret absence from Git history, native artifacts or runtime config.
- Checked-in examples contain configuration names. Runtime production credentials and Git history were not examined. The payment harness includes a hardcoded local test signing fallback [MY-006](11_Vulnerability_Findings.md). Keep it in an isolated test entry point. Container-image, SBOM and source-history scans remain pending.
- The public OSV lookup returned two npm matches across 399 queried lockfile entries. Both are dev dependencies: minimatch 10.2.6 and picomatch 4.0.7. Treat these as release-tooling risks until dependency reachability is established. Review the separate confidence and upgrade notes in [MY-012](11_Vulnerability_Findings.md). [OSV batch API](https://google.github.io/osv.dev/post-v1-querybatch/)

## Production implementation

| Layer | Required controls and evidence |
| --- | --- |
| Public edge | TLS, HSTS where applicable, DDoS protection and WAF with endpoint-specific rate and payload budgets. Add provider webhook timeouts and path restrictions. Verify whether native Data API endpoints are independently reachable and enforce authority there. |
| Private access | MFA for Supabase and repository administrators, scoped personal/deployment credentials, separate dev/staging/prod projects and protected hosting origins. Restrict DB, provider and ops access to named roles. Prefer short-lived deployment identity where supported. |
| Secrets | Store database/provider/scheduler credentials in managed secret store. Separate per environment and workload; never put private keys into Vite env or Flutter defines. Document rotation and emergency revocation, test old-key expiry and ensure production startup rejects test defaults. |
| CI and provenance | Protect release branches and environment deployments. Read-only default job token, approvals for release and migrations, pinned actions and runtime versions, no production secrets on untrusted PRs, lockfile verification and SBOM/archive. Sign release binaries and capture exact digests and approval. |
| Automated checks | Start with secret scanning (Gitleaks), dependency advisories (OSV-Scanner), SQL/catalog checks and targeted rules (Semgrep). Add Trivy only where deployment images exist. Check official distribution and pinned digest before installation. Keep scanners and reports confined to authorized sources and private results. |
| Backups | Choose RPO/RTO by order and ledger needs. Enable managed backups/PITR when available, protect restore privileges, and cover Storage separately. Run restore drills with isolated data, then reconcile in-flight payment and inventory before resuming writes. |
| Logging | Use stable request/event IDs and hashed or surrogate principals where justified. Redact tokens and private attributes. Alert on OTP spikes, cross-tenant denials, privileged access changes, payment drift, retry/backlog, webhook failures and unusual refund volume. Audit access and retention of logs. |
| Release response | Establish severity, ownership, on-call contact and test incident roles. Contain by disabling affected operations or credentials, save redacted evidence, reconcile payment/payout state, rotate affected secrets, restore and verify before reopening. Record incident timeline and findings. |

## Response decision examples

- **Suspected seller isolation failure:** Suspend affected endpoint and grants, preserve request/audit identifiers, review exposed fields and time range, invalidate affected sessions and require regression evidence before restoring access.
- **Payment ledger mismatch:** Hold affected payouts and ambiguous refunds. Compare gateway records with attempts, orders and adjustments. Require finance sign-off for reversible correcting entries.
- **Credential or signing exposure:** Revoke scoped credential, rotate downstream dependencies, check artifact or release provenance and invalidate affected sessions where appropriate.

[Supabase production checklist](https://supabase.com/docs/guides/deployment/going-into-prod) · [Database backups](https://supabase.com/docs/guides/platform/backups)
