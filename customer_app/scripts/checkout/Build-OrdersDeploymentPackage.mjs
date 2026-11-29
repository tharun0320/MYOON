// MYOON Orders Stage 3 — Step 7J deployment package builder (LOCAL PACKAGING ONLY).
// Deterministic: no timestamps, no environment input. Reads the approved proposal
// files byte-for-byte, refuses to build if any approved SHA-256 differs, and never
// contacts a database or network. It does not deploy anything.
import {createHash} from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

export const root = path.resolve(import.meta.dirname, '../..');
export const packageName = 'orders_stage3_v1';
export const packageDir = path.join(root, 'supabase/deployments', packageName);
const sha = (b) => createHash('sha256').update(b).digest('hex');

// Strict execution order. Later files redefine functions created by earlier ones.
export const segments = [
  ['Orders foundation', '011_orders_foundation.sql', 'c83acba2a095f2634c389d3f978c8db02675a74addeb4b7edbcb5d85c510a806'],
  ['Atomic COD order creation', '011_atomic_order_creation.sql', 'afee4aeabacb8735bfb95c0193c1f8140da3d8c61df5e890b049157b92f663df'],
  ['Order history and details', '012_order_history_and_details.sql', '8a93766e3509a07bf66d5994331624518086080ca29adb589b49a2dc4074a846'],
  ['Cancellation', '013_order_cancellation.sql', '21c696598dc7b91578461c1afe0b25432a6d6b2a04b414f8fc9008a07e94e599'],
  ['Seller fulfillment', '014_seller_fulfillment.sql', 'c28db88f886e246387956db94d3a373783b40bf16f875c4264dee53705162cf8'],
  ['Delivery dispatch', '015_dispatch_foundation.sql', '15665d035a7842bf45c274cd11ea0eb9644cc5e9828c161f3c4d077be86ba8c8'],
  ['Rider assignment', '016_rider_acceptance.sql', '232c8f99928308daf053c586c8bd2653d0ff904e9819cedff270eb8a50b52654'],
  ['Dispatch fallback and notification outbox', '017_dispatch_fallback_and_notifications.sql', '356e70801dc34b67d01d58ee458bca9dd926e5e8b0a3b25bb5d4af83ea8a324e'],
  ['Boutique handover', '018_verified_boutique_handover.sql', 'ac4f094d1e97b107d50fbd7cc16742956ca879a47fa23d2f043973d78f064f3a'],
  ['Delivery completion (COD)', '019_verified_delivery_cod.sql', '8533edc2ef69cb7a0884b33cdbd765a184f35ec415bb0d9e5f0018fdd6d902fc'],
  ['Security hardening', '020_orders_security_reliability.sql', '8ea98e571c8aa66b555133e768171bc52bc7dbd82fdf078c7c7636c6580d945a'],
].map(([title, file, sha256], i) => ({index: String(i + 1).padStart(2, '0'), title, source: `supabase/proposals/${file}`, sha256}));

export const publicTables = [
  'store_staff', 'delivery_partners', 'admin_users', 'orders', 'order_items', 'order_status_events',
  'order_payments', 'order_cancellation_requests', 'delivery_assignments', 'delivery_zones',
  'delivery_dispatch_config', 'rider_presence', 'delivery_offers', 'delivery_admin_escalations',
  'fcm_device_tokens',
];
export const publicFunctions = [
  'order_create_cod', 'orders_list', 'order_details', 'order_cancel', 'order_cancel_request',
  'order_cancellation_review', 'order_cancel_by_seller', 'order_seller_advance_status', 'order_confirm',
  'order_pack', 'order_ready_for_delivery', 'rider_update_presence', 'order_dispatch_create_wave',
  'rider_get_active_offers', 'order_claim_delivery', 'rider_withdraw_delivery', 'order_revoke_delivery',
  'dispatch_cron_tick', 'notification_outbox_process', 'rider_register_device_token',
  'rider_unregister_device_token', 'admin_list_dispatch_escalations', 'admin_resolve_dispatch_escalation',
  'rider_get_notifications', 'order_acknowledge_handover', 'rider_confirm_handover',
  'order_create_delivery_code', 'order_acknowledge_cod_tendered', 'order_complete_cod_delivery',
  'order_report_delivery_exception', 'order_get_cod_completion_result', 'notification_release_device_token',
  'notification_claim_device_token', 'admin_list_notification_failures', 'admin_retry_notification',
];
// Baseline objects the bundle depends on (created by applied migrations 001-010).
export const requiredBaseline = [
  'public.profiles', 'public.stores', 'public.products', 'public.product_offers', 'public.product_variants',
  'public.offer_variant_stock', 'public.customer_carts', 'public.cart_lines', 'public.customer_addresses',
  'public.checkout_quotes', 'public.checkout_quote_lines', 'public.hsn_rate_rules', 'public.store_tax_profiles',
];
export const requiredMigration = '20261109122703';
// Verified against the reference application (see Run-OrdersDeploymentPackageVerification.mjs).
export const expected = {newPublicTables: 15, newPrivateTables: 15, newPublicFunctions: 35, newPrivateFunctions: 58};

const q = (a) => a.map((x) => `'${x}'`).join(',');

const guard = `-- >>> MYOON-PREFLIGHT-GUARD (read-only checks; any failure aborts the whole transaction)
begin;
set local lock_timeout = '5s';
set local statement_timeout = '120s';
do $myoon_guard$
declare v text;
begin
  if current_setting('server_version_num')::int / 10000 <> 17 then
    raise exception 'MYOON ${packageName}: validated only on PostgreSQL 17 (found %)', current_setting('server_version');
  end if;
  if current_user <> 'postgres' then
    raise exception 'MYOON ${packageName}: must run as role postgres (found %) so new objects share the baseline owner', current_user;
  end if;
  foreach v in array array[${q(requiredBaseline)}] loop
    if to_regclass(v) is null then raise exception 'MYOON ${packageName}: baseline object % is missing', v; end if;
    if (select pg_get_userbyid(relowner) from pg_class where oid = to_regclass(v)) <> 'postgres' then
      raise exception 'MYOON ${packageName}: baseline object % is not owned by postgres', v;
    end if;
  end loop;
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    execute $x$select 1 from supabase_migrations.schema_migrations where version = '${requiredMigration}'$x$ into v;
    if v is null then raise exception 'MYOON ${packageName}: migration ${requiredMigration} (checkout_quotes) is not recorded'; end if;
  end if;
  if exists (select 1 from pg_namespace where nspname = 'orders_private') then
    raise exception 'MYOON ${packageName}: schema orders_private already exists (bundle already applied or name collision)';
  end if;
  select string_agg(n, ', ') into v from unnest(array[${q(publicTables)}]) n where to_regclass('public.' || n) is not null;
  if v is not null then raise exception 'MYOON ${packageName}: public relation name collision: %', v; end if;
  select string_agg(distinct proname, ', ') into v from pg_proc
    where pronamespace = 'public'::regnamespace and proname = any (array[${q(publicFunctions)}]);
  if v is not null then raise exception 'MYOON ${packageName}: public function name collision: %', v; end if;
  if exists (select 1 from pg_attribute where attrelid = 'public.product_offers'::regclass
             and attname = 'stock_quantity' and not attisdropped) then
    raise exception 'MYOON ${packageName}: public.product_offers.stock_quantity already exists';
  end if;
end
$myoon_guard$;
create temp table myoon_${packageName}_pre on commit drop as
  select 'fn'::text as kind, oid from pg_proc where pronamespace = 'public'::regnamespace
  union all
  select 'rel', oid from pg_class where relnamespace = 'public'::regnamespace and relkind in ('r', 'p', 'v', 'm', 'S');
-- <<< MYOON-PREFLIGHT-GUARD
`;

const postcheck = `-- >>> MYOON-POSTCHECK (read-only invariants; any failure rolls back the whole deployment)
do $myoon_post$
declare v text; n int; m int;
begin
  select count(*) into n from pg_proc p where p.pronamespace = 'public'::regnamespace
    and not exists (select 1 from pg_temp.myoon_${packageName}_pre x where x.kind = 'fn' and x.oid = p.oid);
  select count(*) into m from pg_proc where pronamespace = 'orders_private'::regnamespace;
  if n <> ${expected.newPublicFunctions} or m <> ${expected.newPrivateFunctions} then
    raise exception 'MYOON ${packageName}: unexpected function counts public=% private=%', n, m;
  end if;
  select count(*) into n from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p')
    and not exists (select 1 from pg_temp.myoon_${packageName}_pre x where x.kind = 'rel' and x.oid = c.oid);
  select count(*) into m from pg_class where relnamespace = 'orders_private'::regnamespace and relkind in ('r', 'p');
  if n <> ${expected.newPublicTables} or m <> ${expected.newPrivateTables} then
    raise exception 'MYOON ${packageName}: unexpected table counts public=% private=%', n, m;
  end if;
  if (select count(*) from pg_temp.myoon_${packageName}_pre x where x.kind = 'fn' and not exists (select 1 from pg_proc p where p.oid = x.oid)) > 0
     or (select count(*) from pg_temp.myoon_${packageName}_pre x where x.kind = 'rel' and not exists (select 1 from pg_class c where c.oid = x.oid)) > 0 then
    raise exception 'MYOON ${packageName}: a pre-existing public object was dropped or replaced';
  end if;
  select string_agg(c.oid::regclass::text, ', ') into v from pg_class c
    where c.relkind in ('r', 'p') and not c.relrowsecurity
      and (c.relnamespace = 'orders_private'::regnamespace
           or (c.relnamespace = 'public'::regnamespace and c.relname = any (array[${q(publicTables)}])));
  if v is not null then raise exception 'MYOON ${packageName}: RLS not enabled on %', v; end if;
  select string_agg(c.oid::regclass::text, ', ') into v from pg_class c
    where c.relkind in ('r', 'p', 'v', 'm', 'S')
      and (c.relnamespace = 'orders_private'::regnamespace
           or (c.relnamespace = 'public'::regnamespace
               and not exists (select 1 from pg_temp.myoon_${packageName}_pre x where x.kind = 'rel' and x.oid = c.oid)))
      and (has_table_privilege('anon', c.oid, 'select') or (c.relkind <> 'S' and (
           has_table_privilege('anon', c.oid, 'insert') or has_table_privilege('anon', c.oid, 'update')
           or has_table_privilege('anon', c.oid, 'delete') or has_table_privilege('anon', c.oid, 'truncate'))));
  if v is not null then raise exception 'MYOON ${packageName}: anon holds privileges on %', v; end if;
  select string_agg(p.oid::regprocedure::text, ', ') into v from pg_proc p
    where (p.pronamespace = 'orders_private'::regnamespace
           or (p.pronamespace = 'public'::regnamespace
               and not exists (select 1 from pg_temp.myoon_${packageName}_pre x where x.kind = 'fn' and x.oid = p.oid)))
      and ((p.pronamespace = 'public'::regnamespace and has_function_privilege('anon', p.oid, 'execute'))
           or (p.prosecdef and not exists (select 1 from unnest(coalesce(p.proconfig, '{}')) cfg where cfg like 'search_path=%')));
  if v is not null then raise exception 'MYOON ${packageName}: anon-executable API function or unpinned SECURITY DEFINER function: %', v; end if;
  if has_schema_privilege('anon', 'orders_private', 'usage') then
    raise exception 'MYOON ${packageName}: anon can use schema orders_private';
  end if;
  execute 'select count(*) from orders_private.cod_permissions' into n;
  if n <> 0 then raise exception 'MYOON ${packageName}: COD permissions must start empty (found % rows)', n; end if;
  if to_regclass('cron.job') is not null then
    execute $x$select count(*) from cron.job where command ~* '(orders_private|dispatch_cron_tick|notification_outbox_process)'$x$ into n;
    if n <> 0 then raise exception 'MYOON ${packageName}: % Orders cron job(s) are scheduled', n; end if;
  end if;
end
$myoon_post$;
commit;
-- <<< MYOON-POSTCHECK
`;

export function build() {
  const parts = [];
  const header = [
    `-- MYOON Orders Stage 3 deployment bundle ${packageName}`,
    '-- STATUS: PROPOSED. NOT APPROVED FOR HOSTED DEPLOYMENT. Requires separate owner approval.',
    '-- Target (when approved): existing development project wearnow-customer-dev only.',
    '-- Contents: approved proposals 011-020, byte-for-byte, in strict order, inside ONE transaction.',
    '-- Each segment header records the source SHA-256; "LOCAL ONLY" notes inside segments are the',
    '-- original proposal comments and are preserved unchanged.',
    '-- It creates no COD permission, schedules no cron job, sends no notification and enables no app flag.',
    '-- Generated by scripts/checkout/Build-OrdersDeploymentPackage.mjs; do not edit by hand.',
    '',
    '',
  ].join('\n');
  parts.push(Buffer.from(header + guard, 'utf8'));
  const manifestSegments = [];
  let offset = parts.reduce((n, b) => n + b.length, 0);
  for (const s of segments) {
    const bytes = fs.readFileSync(path.join(root, s.source));
    if (sha(bytes) !== s.sha256) throw new Error(`Approved hash mismatch for ${s.source}`);
    if (bytes[0] === 0xef && bytes[1] === 0xbb && bytes[2] === 0xbf) throw new Error(`BOM in ${s.source}`);
    const begin = Buffer.from(`-- >>> MYOON-SEGMENT-BEGIN ${s.index} ${s.title} | ${s.source} | sha256=${s.sha256} | bytes=${bytes.length}\n`, 'utf8');
    const end = Buffer.from(`\n-- <<< MYOON-SEGMENT-END ${s.index}\n`, 'utf8');
    manifestSegments.push({...s, bytes: bytes.length, offset: offset + begin.length});
    parts.push(begin, bytes, end);
    offset += begin.length + bytes.length + end.length;
  }
  parts.push(Buffer.from(postcheck, 'utf8'));
  const bundle = Buffer.concat(parts);

  const rollback = Buffer.from(`-- MYOON Orders Stage 3 EMERGENCY ROLLBACK for ${packageName}
-- STATUS: PROPOSED. NOT APPROVED FOR HOSTED USE. Destructive by design; separate owner approval required.
-- Purpose: undo a just-committed, UNUSED deployment. It refuses to run once any order, payment,
-- assignment, receipt, notification or device-token row exists. It cannot reverse real-world events
-- (cash collected, parcels handed over); those need operational handling, not SQL.
-- Generated by scripts/checkout/Build-OrdersDeploymentPackage.mjs; do not edit by hand.
begin;
set local lock_timeout = '5s';
do $myoon_rb$
declare r record; n bigint; v text;
begin
  if current_user <> 'postgres' then raise exception 'MYOON rollback: must run as postgres'; end if;
  if not exists (select 1 from pg_namespace where nspname = 'orders_private') then
    raise exception 'MYOON rollback: ${packageName} is not deployed';
  end if;
  for r in select c.oid::regclass::text as t from pg_class c where c.relkind in ('r', 'p')
      and (c.relnamespace = 'orders_private'::regnamespace
           or (c.relnamespace = 'public'::regnamespace and c.relname = any (array[${q(publicTables.filter((t) => t !== 'delivery_dispatch_config'))}]))) loop
    execute format('select count(*) from %s', r.t) into n;
    if n <> 0 then raise exception 'MYOON rollback refused: % holds % row(s); Orders data must never be dropped', r.t, n; end if;
  end loop;
  select count(*) into n from public.delivery_dispatch_config where id <> 'default';
  if n <> 0 then raise exception 'MYOON rollback refused: delivery_dispatch_config has non-seed rows'; end if;
  select count(*) into n from public.product_offers where stock_quantity is not null;
  if n <> 0 then raise exception 'MYOON rollback refused: product_offers.stock_quantity holds % value(s)', n; end if;
  for r in select p.oid::regprocedure::text as f from pg_proc p
      where p.pronamespace = 'public'::regnamespace and p.proname = any (array[${q(publicFunctions)}]) loop
    execute format('drop function %s', r.f);
  end loop;
  drop schema orders_private cascade;
  drop table ${publicTables.slice().reverse().map((t) => 'public.' + t).join(', ')};
  alter table public.product_offers drop column stock_quantity;
end
$myoon_rb$;
commit;
`, 'utf8');

  const manifest = {
    package: packageName,
    status: 'PROPOSED — NOT APPROVED FOR HOSTED DEPLOYMENT',
    target: 'wearnow-customer-dev (existing development project) — only after separate owner approval',
    bundle: {file: `${packageName}.sql`, bytes: bundle.length, sha256: sha(bundle)},
    emergencyRollback: {file: `${packageName}_emergency_rollback.sql`, bytes: rollback.length, sha256: sha(rollback)},
    requires: {postgresMajor: 17, role: 'postgres', migration: requiredMigration, baselineObjects: requiredBaseline},
    creates: {schema: 'orders_private', publicTables, publicFunctions, expected, altersBaseline: ['public.product_offers ADD COLUMN stock_quantity integer NULL (additive)']},
    segments: manifestSegments,
  };
  return {bundle, rollback, manifest};
}

if (import.meta.url === `file://${process.argv[1].replace(/\\/g, '/')}` || process.argv[1]?.endsWith('Build-OrdersDeploymentPackage.mjs')) {
  const {bundle, rollback, manifest} = build();
  if (process.argv.includes('--check')) {
    const same = (f, b) => fs.existsSync(path.join(packageDir, f)) && fs.readFileSync(path.join(packageDir, f)).equals(b);
    const ok = same(manifest.bundle.file, bundle) && same(manifest.emergencyRollback.file, rollback);
    console.log(ok ? `REPRODUCIBLE ${manifest.bundle.sha256}` : 'MISMATCH: package on disk differs from a fresh build');
    process.exit(ok ? 0 : 1);
  }
  fs.mkdirSync(packageDir, {recursive: true});
  fs.writeFileSync(path.join(packageDir, manifest.bundle.file), bundle);
  fs.writeFileSync(path.join(packageDir, manifest.emergencyRollback.file), rollback);
  const manifestBytes = Buffer.from(JSON.stringify(manifest, null, 2) + '\n', 'utf8');
  fs.writeFileSync(path.join(packageDir, 'manifest.json'), manifestBytes);
  fs.writeFileSync(path.join(packageDir, 'SHA256SUMS'),
    [[manifest.bundle.sha256, manifest.bundle.file], [manifest.emergencyRollback.sha256, manifest.emergencyRollback.file], [sha(manifestBytes), 'manifest.json']]
      .map(([h, f]) => `${h}  ${f}\n`).join(''));
  console.log(`Built ${manifest.bundle.file}: ${bundle.length} bytes, sha256 ${manifest.bundle.sha256}`);
}
