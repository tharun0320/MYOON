# 03c — Version Control and Environment Plan (PREPARED, NOT EXECUTED)

Nothing in this file has been run. Every step that creates a repository, copies code to an external service, pushes, or changes a Supabase project needs **explicit owner approval at that step**.

## 1. Current facts (VERIFIED 19 Nov 2026, read-only)

| Item | Finding |
|---|---|
| Git repositories under `MYOON/` | Exactly one: `customer_app/.git` (branch `main`) |
| `customer_app` remotes | `origin` → `github.com/tharun0320/MYOON-Customer-App` (personal account), `legacy-origin` → `github.com/tharun0320/wearnow-customer-app-v2` |
| `customer_app` working tree | 457 uncommitted entries (Stage 0) |
| `customer_app` object store | `git count-objects` reports temporary-object "garbage" warnings. Run read-only `git fsck` before any history import |
| Not under Git | `seller_portal/` (14 MB), `packages/` (0.3 MB), `docs/` (116 MB, mostly screenshots and design previews), root `package.json`/lockfile, `security-research/`, `.claude/launch.json` |
| Sizes | `customer_app/` 7.5 GB on disk (includes `build/`, `backups/` with 66 folders, emulator captures); root `node_modules/` 227 MB |
| Unrelated folder | `tnbc/` (not MYOON; exclude) |
| Known secret-bearing files (names only, never opened) | `customer_app/config/supabase.dev.local.json`, `customer_app/config/email_e2e.local.json`, payment sandbox `.env` files per P4B4A report |

## 2. Target (PROPOSED)

- **GitHub organization** owned by the company (not a personal account), e.g. `myoon-tech` (name is an owner decision, OD-02). At least two owners with hardware-key or TOTP 2FA required org-wide.
- **One private monorepo** `myoon` ([ADR-011](ARCHITECTURE_DECISIONS.md#adr-011)):

```
myoon/
  apps/customer_app/        (history preserved)
  apps/seller_portal/
  apps/admin_panel/         (later)
  apps/rider_app/           (later)
  packages/contracts/
  supabase/                 (single migrations folder: config.toml, migrations/, tests/, seed/ dev-only)
  docs/                     (architecture-research, decisions; large screenshots via Git LFS or kept out)
  .github/workflows/
```

  Why a monorepo: the contracts package and the SQL migrations change together with both apps, and one PR can show all of it.

- The existing personal repos are archived read-only after the import, not deleted.

## 3. Step-by-step plan

| # | Step | Command / action (for review, not run) | Gate |
|---|---|---|---|
| 1 | **Full backup** of `C:\Users\Tharun\MYOON` to an external drive or second disk, excluding nothing; record a SHA-256 manifest (the Stage 0B relocation already used this method) | `robocopy C:\Users\Tharun\MYOON <backup> /MIR /XJ` then a hash manifest | Owner confirms the backup opens |
| 2 | Inspect `customer_app` Git health | `git -C customer_app fsck --full`, `git status`, `git stash list` (read-only) | Clean or repaired |
| 3 | Decide the fate of the 457 uncommitted entries: commit in reviewed groups on a branch, or leave out | Owner + agent review | Owner approval |
| 4 | **Secret scan** of the whole tree **before** the first commit, plus the full history of `customer_app` | gitleaks (or trufflehog) in a container/portable binary run locally; no upload. Install needs approval | Zero findings, or findings removed and keys **rotated** |
| 5 | Write `.gitignore` (§4) and `.gitattributes` (LFS for images if kept) | — | Review |
| 6 | Create the new monorepo **locally**; import `customer_app` with history (`git subtree add --prefix=apps/customer_app <local path> main`, or `git filter-repo --to-subdirectory-filter` on a clone); add other folders as a first commit | Local only | Owner review of `git log` + tree |
| 7 | Re-run all verifications locally: Flutter analyze/tests, `npm run verify:seller`, SQL tests | — | Green |
| 8 | Create the GitHub org + private repo; push | **External; explicit approval** | Owner says "push" |
| 9 | Branch protection on `main`: PR required, 1 approval (2 for `supabase/migrations/**` via CODEOWNERS), required status checks, no force-push, no deletion, signed commits optional, secret scanning + push protection on | GitHub settings | Owner |
| 10 | Archive old personal repos | GitHub | Owner |

## 4. `.gitignore` essentials

```
# secrets
**/config/*.local.json
**/.env
**/.env.*
!**/.env.example
**/supabase/.temp/
# build output
**/build/
**/dist/
**/dist-fixtures/
**/.dart_tool/
**/node_modules/
**/test-results/
**/playwright-report/
# local data
**/backups/
**/*.log
**/artifacts/**/*.apk
# platform
*.keystore
*.jks
key.properties
GoogleService-Info.plist   # review: may be needed per environment via CI secrets instead
google-services.json       # same
```

Reviewed per app in step 5. Never commit signing keys, keystore passwords, or provider secrets.

## 5. Access

| Group | Repo permission | Notes |
|---|---|---|
| Owners (2) | Admin | Org owners |
| Core developers | Write | No admin |
| Agents (Codex/CI bots) | Write via fine-grained token or GitHub App limited to this repo | Cannot change branch protection |
| Reviewers / contractors | Triage or Read | Time-boxed |

## 6. Environments

| Env | Supabase project | Data | Who can deploy | Keys |
|---|---|---|---|---|
| **dev** | existing `wearnow-customer-dev` (Free) or a new `myoon-dev` | Synthetic only | Developers | New-style `sb_publishable_`/`sb_secret_` (legacy keys deprecated end-2026, S1-45) |
| **staging** | new project (Pro org) | Synthetic + anonymised fixtures; payment provider **sandbox** | CI on merge to `main` | Separate keys; provider test credentials |
| **prod** | new project (Pro org), Mumbai region (ap-south-1) | Real | CI on a release tag, manual approval | Separate keys; live provider credentials only here |

- Each app gets an environment config (Flutter `--dart-define` files, Vite `.env.<mode>`) holding **only** URL + publishable key per environment.
- Edge Function secrets are set per project.
- No environment shares keys with another.

## 7. CI/CD (GitHub Actions, PROPOSED)

| Workflow | Trigger | Steps |
|---|---|---|
| `ci.yml` | PR | Path-filtered jobs: Flutter analyze + test; seller portal typecheck/lint/test/build + bundle scan; contracts tests; **SQL**: start Postgres 17 service, apply all migrations from zero, run SQL tests, run a catalogue test that fails if `anon`/`PUBLIC` can execute private functions; gitleaks; dependency audit |
| `db-staging.yml` | merge to `main` touching `supabase/` | `supabase db push` to staging with the staging access token; then smoke tests |
| `db-prod.yml` | release tag | Requires GitHub Environment "production" approval by an owner; checks PITR is enabled; dumps schema before push; `supabase db push`; smoke tests |
| `web-deploy.yml` | merge / tag | Build SPAs per environment, deploy to static host |
| `mobile.yml` | tag | Build signed AAB with secrets from the environment (fixes MY-001), upload to the internal testing track |

## 8. Migration approval gates

1. A migration PR carries: purpose, expand/contract stage, lock analysis, rollback or forward-fix plan, and test evidence.
2. CODEOWNERS requires an owner review for `supabase/migrations/**`.
3. CI applies from zero and on a copy of staging.
4. Staging soak before prod.
5. Prod requires manual environment approval.
6. Irreversible data migrations (ledger, invoices) need a written sign-off.

## 9. Rollback and recovery

| Failure | Response |
|---|---|
| Bad app deploy | Redeploy previous artifact (static host keeps versions; mobile: halt staged rollout) |
| Bad additive migration | Forward-fix migration; no down-migrations on prod |
| Destructive mistake | PITR restore **to a new project** first (S1-49), verify, then switch or copy data back |
| Storage loss | Nightly bucket copy (Storage is not in DB backups, S1-49) |
| Leaked secret | Rotate in provider + Supabase, redeploy functions, audit logs, record the incident |
| Lost GitHub access | Two org owners with recovery codes stored offline |
