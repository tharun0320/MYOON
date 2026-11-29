# MYOON — One persistent local PostgreSQL database

Prepared 9 November 2026. **Configuration only: no container, volume, password file, database or snapshot created. Owner approval is required before starting it.**

## Prepared setup

`infra/local-postgres/compose.yaml` defines one service:

| Item | Prepared value |
|---|---|
| Compose project / container | `myoon-local-postgres` |
| Persistent named volume | `myoon_local_postgres_data` |
| Cached image | Supabase Postgres `17.11.0.006`, pinned by its inspected SHA-256 digest |
| Data directory | `/var/lib/postgresql/data` |
| Database / local administrator | `postgres` / image-default `supabase_admin` |
| Host/network access | No published ports, `network_mode: none`, PostgreSQL TCP listening disabled; local Unix socket via Docker exec only |
| Startup behavior | Manual; no auto-restart or image pulling |
| Credentials | Owner-created private password file outside Git, mounted as a Compose secret; no password in YAML/environment values |

No Home/Search/Checkout/Flutter configuration changes or automatic migrations/seeding are included. This is a PostgreSQL instance, **not a full Supabase stack** and not yet an app connection. Windows GUI clients cannot connect by TCP with this configuration. That deliberate boundary avoids host-port conflicts and LAN access; a future localhost-only port would require a separate reviewed change.

## What was inspected

Read-only Docker inspection confirmed context `desktop-linux`, endpoint `npipe:////./pipe/dockerDesktopLinuxEngine`, 21 existing MYOON containers all stopped, and no named volumes. Existing test scripts start disposable containers without published host ports. No existing Compose setup was found in the project search. Existing test container writable layers/data were not changed.

Cached image metadata confirms digest `sha256:c141fd17ac6a76c4323e90b3aee8ff1a23d2e89e547c2b963cfadc309c079cc2`, entrypoint `docker-entrypoint.sh`, PGDATA above and default command `postgres -D /etc/postgresql`. The entrypoint was read without starting its stopped test container; it supports the password-file helper. Compose retains the image config directory and mounts only the dedicated new data volume. Nothing is shared with existing tests. Docker Compose reports v5.6.0.

Persistence behavior is based on [Docker's named-volume documentation](https://docs.docker.com/reference/compose-file/volumes/). Network/healthcheck/secret configuration follows the [Compose service specification](https://docs.docker.com/reference/compose-file/services/). Runtime startup, actual health, password initialization, persistence across restart and service compatibility remain **UNTESTED** until approved execution.

## Before first start — after explicit approval only

1. Keep Docker Desktop on the verified local Linux engine. Check context/endpoint below; also stop if DOCKER_HOST/DOCKER_CONTEXT or other tooling overrides select an unexpected daemon. Never use a remote Docker daemon for this data.
2. Confirm the proposed container/volume names remain unused. If either already exists, stop and identify it rather than replacing/adopting it. The YAML is not a collision-detection wrapper.
3. Privately create `C:\Users\Tharun\MYOON-Private-Recovery\postgres-local.password` containing a strong, local-only password. Use an editor/private method outside chat and Git; do not put the password into a shell argument or transcript. Verify restricted owner/SYSTEM NTFS access. No file or credential is created by this preparation. Docker Compose secrets are read-only file mounts, **not an encrypted secret manager**.
4. Confirm Docker Desktop's data-disk location is on protected storage with sufficient space. A Windows private-folder ACL does not govern a named volume inside Docker's Linux VM. Docker administrators can access it. The owner's BitLocker claim for the PC does not independently prove the current Docker disk location is covered.
5. The credential initializes a fresh volume. Editing that file later does not automatically change an existing database password. Do not repurpose hosted credentials or assume deleting/recreating a container resets its persistent database.

## Simple commands

Run from `C:\Users\Tharun\customer_app` in PowerShell. The following setup variables do not start anything:

```powershell
$compose = 'infra/local-postgres/compose.yaml'
docker context show
docker context inspect desktop-linux --format '{{.Endpoints.docker.Host}}'
docker --context desktop-linux ps -a --filter name=myoon-local-postgres
docker --context desktop-linux volume ls --filter name=myoon_local_postgres_data
docker --context desktop-linux compose -f $compose config --quiet
```

Only after owner approval and the prerequisites above, **start**:

```powershell
docker --context desktop-linux compose -f $compose up -d --wait
```

This first start creates the new container/volume and initializes the image's default database. It does not apply MYOON migration files. Stop if startup fails; do not solve it by deleting any volume or rerunning initialization against an existing database.

**Check** and open a local SQL console:

```powershell
docker --context desktop-linux compose -f $compose ps
docker --context desktop-linux inspect myoon-local-postgres --format '{{.HostConfig.NetworkMode}} {{json .HostConfig.PortBindings}} {{json .Mounts}}'
docker --context desktop-linux compose -f $compose exec db psql -h /var/run/postgresql -U supabase_admin -d postgres -c "SELECT version(), current_database();"
docker --context desktop-linux compose -f $compose exec db psql -h /var/run/postgresql -U supabase_admin -d postgres
```

Check that network is `none`, no host ports are published, PGDATA uses exactly the named volume, and health becomes healthy. `pg_isready` tests server availability, not successful schema/security/data acceptance. Socket authentication follows the image's local configuration; do not weaken it if authentication fails. Use private prompt/credential handling if required.

**Stop** and restart later:

```powershell
docker --context desktop-linux compose -f $compose stop
docker --context desktop-linux compose -f $compose start --wait
```

Stopping retains the volume. Keep these names/YAML stable. Do not use `docker prune`, `docker volume rm`, `docker compose down -v`, destructive resets or commands targeting existing test containers. No removal command is needed for routine use.

## A separate recoverable snapshot

A persistent volume is working storage, **not a backup**. Never copy its live database files and call that a consistent snapshot. After separately approved data handling, use PostgreSQL logical dumps, with a quiet window if schema/roles are saved separately. Example commands below are future instructions, not executed here:

```powershell
$stamp = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffffffZ')
$private = Join-Path 'C:\Users\Tharun\MYOON-Private-Recovery' ('local-pg-' + $stamp)
if (Test-Path -LiteralPath $private) { throw 'Refuse to overwrite' }
# Before writing: create this directory with restricted owner/SYSTEM ACLs.
# Do not proceed until its encryption, permissions and free space are verified.
New-Item -ItemType Directory -Path $private | Out-Null
docker --context desktop-linux compose -f $compose exec -T db pg_dump -h /var/run/postgresql -U supabase_admin -d postgres -Fc -f "/tmp/myoon-$stamp.dump"
if ($LASTEXITCODE -ne 0) { throw 'Dump failed' }
docker --context desktop-linux cp "myoon-local-postgres:/tmp/myoon-$stamp.dump" (Join-Path $private 'database.dump')
if ($LASTEXITCODE -ne 0) { throw 'Snapshot copy failed' }
docker --context desktop-linux compose -f $compose exec -T db pg_dumpall -h /var/run/postgresql -U supabase_admin --roles-only --no-role-passwords -f "/tmp/myoon-$stamp.roles.sql"
if ($LASTEXITCODE -ne 0) { throw 'Role reference failed' }
docker --context desktop-linux cp "myoon-local-postgres:/tmp/myoon-$stamp.roles.sql" (Join-Path $private 'roles.reference.sql')
if ($LASTEXITCODE -ne 0) { throw 'Role reference copy failed' }
Get-FileHash -LiteralPath (Join-Path $private 'database.dump') -Algorithm SHA256
Get-FileHash -LiteralPath (Join-Path $private 'roles.reference.sql') -Algorithm SHA256
```

Do not execute the example until directory ACLs are actually set; the comment is a prerequisite, not automated enforcement. Record dates/sizes/hashes/tool versions, inspect warnings privately, encrypt with the owner-approved archive-password process, and test recovery in a different disposable local target. The current [backup smoke test](MYOON_LOCAL_BACKUP_SMOKE_TEST.md) did **not** establish a successful encryption round trip; resolve that before sensitive snapshots. Temporary dumps remain sensitive both in `/tmp` and the private destination; their exact cleanup needs explicit review, not broad deletion. A container recreation can remove `/tmp` files, so verify the PC copy promptly.

Use native file output plus `docker cp` to avoid shell encoding damage to binary dumps. Roles are a reference, not a script to blindly replay over existing reserved roles. A dump covers one database, not other databases or external Storage bytes. PC-only copies cannot protect against total device/disk loss. Successful archive checks do not prove restore capability; measure an actual separately approved isolated recovery.

## Import an authorized Supabase development snapshot later

No hosted export/import authorization is included now. First verify source project/ref and explicit permission to handle Auth/customer/Storage records, encrypted snapshot/decryption integrity and compatible roles/extensions. Keep existing test containers and this persistent database intact; rehearse first in a separate new local target. Import into this persistent target only after separately approving its exact database and contents; never silently overwrite an initialized or populated database.

PostgreSQL 17.11 compatibility helps but does not make this a full platform clone. The cached image is build .006; hosted metadata previously reported .003. Verify exact Auth/Storage schema versions, owner roles, grants/default grants, RLS, function search paths, triggers, PostGIS/other extensions, sequences and FK dependencies. No migrations are run by this setup. Managed objects already present may collide with a raw schema restore; stop rather than dropping them or ignoring errors. Migration-history restoration is metadata recovery, not permission to replay 001–010 or repair history.

An Auth-user dump alone does not recreate GoTrue services, signing/encryption keys, OAuth/SMTP, sessions or valid JWT behavior. Storage metadata does not contain object bytes or create a Storage API. This container includes neither API service. Review Auth-profile trigger ordering to avoid duplicate profiles; trigger-suppressed replay requires explicit FK/orphan/integrity checks afterward. Supplying a plaintext archive to a daemon on another machine would violate this local-only plan; verify the daemon before any import.

Required future acceptance: healthy instance, exact volume mapping, write/stop/start/read persistence using authorized harmless test data, then separately approved schema/data/security recovery validation. No production, Orders, payments or Stage 3 work is implied. Gate A stays HOLD pending actual approved backup and recovery evidence.

## Preparation outcome

Exact new files: `infra/local-postgres/compose.yaml` and this guide. `docker compose config --quiet` passed, exit 0; this validates configuration only and does not prove startup or secret-file availability. Documentation validation passed: 20 skills/mirrors, 40 frontmatters and 540 local links. All 1,724 pre-existing nonignored files have unchanged hashes (aggregate `91A2F78B9F01D9D5F7F9AEABD647C6ED2752698BD36DDA812A65352A6E5CA8F7`); status entries changed only from 562 to 564 for these two files; index remains empty. All 21 existing containers remain present/stopped and the named-volume list remains empty. No container/volume/secret was created or started. **Owner approval is required before the first `up` command.**
