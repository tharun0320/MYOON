# MYOON Gate C — local READY testing isolation plan

9 November 2026. **PLAN PREPARED; EXECUTION AWAITS OWNER APPROVAL.**

**Execution update:** owner approved this local-only plan; verification completed
with **866 final assertion executions passed, 0 failed** (including 299 recovery
rerun assertions). See [local acceptance](MYOON_CHECKOUT_STAGE2_GATE_C_LOCAL_ACCEPTANCE.md).
The planning text below is retained as the approved scope. No hosted or genuine
Google-authenticated acceptance is authorized by the local result.

This supersedes the earlier assumption that no account is designated. It does
not authorize hosted fixture writes or claim genuine authenticated acceptance.

## Designated account and preservation

The owner designates the existing Google-authenticated account ending
`9e58a2d5`, label **MYOON-GATE-C-TESTER**. Read-only inspection confirmed exactly
one matching Auth user, one Google identity, one Profile, **one Cart and one
Cart line**, and zero addresses. Migration `20261109122703` is present once.
No full user UUID, email, credentials or session information is recorded here.

The label is documentation only: do not update Auth metadata or the Profile to
store it. Do not clear the existing Cart, repurpose its line, merge fixtures into
it, sign out the owner, copy the identity into Docker, or create another Google
account. The previous hidden seed deliberately rejects accounts containing Cart
state; **do not remove that guard to accommodate this account**.

## Why shared development cannot host this test as currently constrained

The existing development database is `wearnow-customer-dev`,
`lwjkngivfhgkliqiucwv`. Current discovery RLS exposes approved stores and active
products. Demo labels do not hide them. A READY quote requires an approved store
and eligible offer. Therefore neither a demo label nor a quiet window provides
strict isolation. Keep the current database, approved stores, Auth configuration
and all RLS policies unchanged. No hosted quote issue/status calls are planned.

## Recommended first phase: isolated database-only READY verification

After approval, use **one new disposable local PostgreSQL container**, separate
from every existing test/recovery container and the persistent database.

| Setting | Proposed value / boundary |
|---|---|
| Docker engine | Explicit `desktop-linux`, endpoint `npipe:////./pipe/dockerDesktopLinuxEngine`; reject overrides/remote engines |
| Container | A new unused `myoon-gate-c-local-<UTC timestamp>` name; never reuse or replace existing names |
| Image | Cached `public.ecr.aws/supabase/postgres:17.11.0.006`; verify pinned image ID before starting |
| Verified image ID | `sha256:c141fd17ac6a76c4323e90b3aee8ff1a23d2e89e547c2b963cfadc309c079cc2` |
| Network | `none`; no published ports, external connectivity, remote database URL or hosted credentials |
| Storage | Dedicated ephemeral PGDATA (verify mount), no existing volume or host source mount; copy reviewed SQL only |
| Access | Local Unix socket via explicit `docker exec`; no emulator/API/Google-auth access to this container |
| Identity | Fictional local actors A/B with clearly synthetic UUIDs, distinct from every real account; no copied Auth rows or tokens |
| Schema | Reviewed versioned 001–006, 008, 009, 010 only, with an explicit filename/hash allowlist; exclude 007 and any future migration |
| Data | Synthetic catalog/configuration/addresses/Carts only; no hosted dump, customer records, merchant products, images or Storage downloads |
| Lifetime | Retain the new container for review; no automatic removal, prune, existing-volume deletion or reset |

The image's packaged platform baseline must first be inspected locally; do not
assume it provides a complete Supabase service stack. Any required local-only
Auth FK rows/`auth.uid()` test scaffolding must be reviewed and clearly marked as
role simulation, never a forged Google identity or a copied real account. Refuse
to proceed if bootstrap would require real credentials or copying hosted data.

Use the real reviewed table/function/policy definitions. Do not loosen RLS,
change SECURITY DEFINER boundaries or alter the quote algorithm to obtain READY.
Any synthetic role claims are set transaction-locally for fictional actors only;
they are **not genuine JWT/PostgREST evidence** and do not impersonate the owner.

## Fixture and READY calculation proposal

Prepare a new **local-only** manifest after approval. Do not run the previous
shared-dev endpoint-pinned seed or change its guard to point at Docker.

- One clearly named synthetic approved store, one active demo product, one active
  INR offer with confirmed offer-level availability and no configurable variants.
- Local actor A: one synthetic address, one store-scoped Cart and one line,
  quantity 1. Local actor B: only isolated synthetic identity/Profile scaffolding
  needed for ownership-denial checks. Neither actor uses the real user's UUID.
- Product/offer price 150000 paise; delivery policy fee 10000, minimum 50000,
  threshold 300000, TTL 60 seconds; one explicit PIN 600018/state 33 mapping.
- Synthetic tax profile/rule/classification: inclusive goods 500 bps and inclusive
  delivery 1800 bps. Use an unused 8-digit arithmetic-test HSN namespace, no real
  statutory notification claims, exemption or merchant-verification claim.
- Any technically verified flags needed to exercise the algorithm are explicitly
  local test exceptions. A checksum-valid GSTIN-shaped fixture is not proof of
  registration. No tax/legal or real customer-pricing claim is made.
- Expected READY payable **160000 paise**. Included goods tax 7143 (3572 + 3571),
  included delivery tax 1525 (763 + 762); informational tax 8668, not added again.

Record exact local fixture IDs, generated quote IDs, request IDs and revision
state before tests. No real stock reservation, order, payment or Place Order.

## Proposed verification sequence

1. Before creation, record all existing container IDs/states and named volumes;
   verify the engine, image, unused container name and no override variables.
2. Start only the new approved container. Verify network `none`, zero ports,
   isolated PGDATA, no existing-volume mounts and working local Unix socket.
3. Apply the exact approved local schema manifest with failure-stop/atomicity
   checks. Never use a general push against hosted Supabase. Inspect migration
   seed contents; approve or exclude synthetic seed rows explicitly. Stop on
   dependency errors rather than patching hosted schema or weakening policies.
4. Insert only the approved local fixture set. Assert READY and exact paise/tax
   reconciliation through the deployed-equivalent public quote function.
5. Test rejected coverage, unconfigured/missing fee, explicit zero fee, minimum,
   threshold, missing tax, price/availability changes, replay/conflict,
   supersession and actual expiry. Use fresh request UUIDs after input changes.
6. Verify local actor A/B ownership and anonymous-role denial through the real
   database policies/wrappers. Label these **local role simulations**.
7. Verify Cart/address/policy invalidation and two genuinely overlapping local
   database sessions with blocking/commit evidence. Do not describe local overlap
   as hosted concurrency acceptance. Add variants or multi-store fixtures only
   under an expanded exact local manifest.
8. Compare the original container/volume inventory and persistent-database
   harmless baseline without changing them. Capture aggregate test results and
   synthetic-only logs. Keep the new container for review; cleanup needs approval.

## Genuine Google session and remaining Gate C evidence

The designated hosted account is authorized by the owner, but a Google identity
record does not prove that an available app session is authenticated. No session
was extracted or used here.

**Do not send a hosted Supabase JWT to the isolated PostgreSQL container.** The
container has no Auth service/PostgREST verifier, and another Supabase project
has different signing/issuer configuration. Copying the hosted user's UUID into
local Auth tables would not establish a genuine session.

For future genuine authenticated evidence:

1. After separate approval of a read-only app check, the owner privately opens
   MYOON and uses its normal Google Sign-In only if necessary. Existing data and
   login are preserved; no automatic sign-out, account switch, phone interaction
   or build installation is authorized by this plan.
2. The existing authenticated SDK can verify the designated session and perform
   approved read-only owner-scoped Cart/address reads. No passwords, OTPs or
   tokens are requested, exported into a script, logged or pasted into chat.
3. That read-only check does **not** demonstrate authenticated READY checkout.
   Genuine READY requires a separately approved isolated full Supabase stack or
   isolated hosted project with supported Auth + API and an approved normal
   sign-in arrangement. Local SQL alone cannot supply it. Any new OAuth client
   or redirect configuration would require explicit separate approval and must
   not alter the current development Auth configuration.
4. No new Google account is proposed. If the existing Google identity can later
   sign into an approved isolated Auth project, that may create a separate
   project-scoped Auth user/Profile; disclose and approve that before sign-in.
   Do not call it the original hosted Supabase user or reuse its customer data.
5. Cross-user genuine JWT testing still needs an explicitly authorized second
   identity/session. Fictional local B provides only database-level evidence.

## Existing tooling assessment

Read-only inspection confirms the local Docker engine and cached image are
available; the persistent local database is healthy. Existing containers were
not started, stopped or changed. One unrelated recovery container reports
unhealthy; it is not part of the proposed setup and was left untouched.

The existing `checkout_quotes_run_local_only.ps1` contains useful SQL fixtures
and overlap tests, but is **not safe to execute unchanged for this plan**: it
starts a default-network container rather than explicitly using `none`, uses
broader migration discovery, and automatically stops/removes its new container
in `finally`. Prepare a narrowly scoped local runner after approval instead of
silently changing or invoking that script. The earlier request-contract
generator is preparation only, not an authenticated test harness.

## Manual actions / approval required

**Now:** review and approve this local-only plan, the proposed new container and
synthetic fixture/test writes. Confirm it is acceptable that first-phase READY
evidence is local database verification and **not** genuine Google JWT testing.
No credentials or sign-in are needed for that phase. Docker Desktop is currently
available; if it is stopped later, the owner needs only to start its Linux engine.

**Later:** approve the separate genuine-session plan before privately signing in
through the normal UI, installing any test app, changing any isolated Auth setup
or invoking a live quote. No live checkout mutations, current hosted fixtures,
RLS/Auth changes or existing-Cart edits are authorized by the account designation.

**Status:** account designation confirmed; local infrastructure prerequisites
observed read-only; local fixture/runner execution and full Gate C acceptance
remain **ON HOLD pending isolation-plan approval**. No environment was created,
no fixture inserted, no live checkout RPC invoked and no application changed.
