// MYOON Orders Stage 3 — Step 7J local verification of the proposed deployment package.
// LOCAL TEST TOOLING ONLY: fresh network-none containers, tmpfs data, no hosted endpoints,
// no credentials. Existing containers, SQL files and evidence are never modified.
import {spawnSync} from 'node:child_process';
import {createHash, randomBytes} from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import {build, root, packageDir, packageName, segments, publicTables} from './Build-OrdersDeploymentPackage.mjs';

const image = 'public.ecr.aws/supabase/postgres:17.11.0.006';
const ev = path.join(root, 'artifacts/orders_deployment_package');
fs.mkdirSync(ev, {recursive: true});
const sha = (b) => createHash('sha256').update(b).digest('hex');
const delay = (ms) => new Promise((r) => setTimeout(r, ms));
const secrets = new Set();
const safe = (s) => { s = String(s); for (const x of secrets) s = s.split(x).join('[REDACTED]'); return s; };
const save = (name, data) => fs.writeFileSync(path.join(ev, name), typeof data === 'string' ? data : JSON.stringify(data, null, 2));
const checks = [];
function check(name, ok, detail = '') {
  checks.push({name, ok: !!ok, detail: String(detail).slice(0, 600)});
  save('checks.json', checks);
  console.log(`${ok ? 'PASS' : 'FAIL'} ${name}${detail && !ok ? ' :: ' + String(detail).slice(0, 300) : ''}`);
}
function docker(args, opts = {}) {
  const r = spawnSync('docker', ['--context', 'desktop-linux', ...args], {encoding: 'utf8', maxBuffer: 64 * 1024 * 1024, windowsHide: true, ...opts});
  if (r.status !== 0) throw new Error(`Local Docker operation failed (${args[0]}): ${safe(r.stderr).slice(0, 300)}`);
  return r.stdout.trim();
}
function psqlFile(c, hostFile, {user = 'postgres', single = false, stop = true, name = path.basename(hostFile)} = {}) {
  docker(['cp', hostFile, `${c}:/tmp/${name}`]);
  return spawnSync('docker', ['--context', 'desktop-linux', 'exec', c, 'psql', '-h', '/var/run/postgresql', '-U', user, '-d', 'postgres',
    ...(stop ? ['-v', 'ON_ERROR_STOP=1'] : []), ...(single ? ['-1'] : []), '-f', `/tmp/${name}`], {encoding: 'utf8', windowsHide: true, maxBuffer: 64 * 1024 * 1024});
}
function query(c, sql, user = 'supabase_admin') {
  const r = spawnSync('docker', ['--context', 'desktop-linux', 'exec', '-i', c, 'psql', '-h', '/var/run/postgresql', '-U', user, '-d', 'postgres', '-qAt', '-v', 'ON_ERROR_STOP=1'],
    {input: sql, encoding: 'utf8', windowsHide: true, maxBuffer: 64 * 1024 * 1024});
  if (r.status !== 0) throw new Error(`Local SQL failed: ${safe(r.stderr).slice(0, 500)}`);
  return r.stdout.trim();
}
const schemas = `('public','orders_private','cart_private','checkout_private','address_private')`;
const acl = (col) => `coalesce((select string_agg(a::text, ',' order by a::text) from unnest(${col}) a), '-')`;
const fingerprintSql = `set search_path = '';
with ns as (select oid from pg_namespace where nspname in ${schemas}),
rel as (select c.* from pg_class c where c.relnamespace in (select oid from ns)
        and not exists (select 1 from pg_depend d where d.classid = 'pg_class'::regclass and d.objid = c.oid and d.deptype = 'e'))
select kind || '|' || key || '|' || md5(def) from (
  select 'schema' kind, n.nspname::text key, pg_get_userbyid(n.nspowner) || ${acl('n.nspacl')} def from pg_namespace n where n.oid in (select oid from ns)
  union all select 'rel', c.oid::regclass::text, c.relkind::text || pg_get_userbyid(c.relowner) || c.relrowsecurity || c.relforcerowsecurity || ${acl('c.relacl')}
    from rel c where c.relkind in ('r', 'p', 'v', 'm', 'S')
  union all select 'col', c.oid::regclass::text || '.' || a.attname, format_type(a.atttypid, a.atttypmod) || a.attnotnull || a.attgenerated::text || a.attidentity::text
      || coalesce(pg_get_expr(d.adbin, d.adrelid), '') || ${acl('a.attacl')}
    from rel c join pg_attribute a on a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
    left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum where c.relkind in ('r', 'p', 'v', 'm')
  union all select 'con', c.oid::regclass::text || '.' || k.conname, pg_get_constraintdef(k.oid, true) from rel c join pg_constraint k on k.conrelid = c.oid
  union all select 'idx', i.indexrelid::regclass::text, pg_get_indexdef(i.indexrelid) from rel c join pg_index i on i.indrelid = c.oid
  union all select 'trg', c.oid::regclass::text || '.' || t.tgname, pg_get_triggerdef(t.oid) || t.tgenabled::text from rel c join pg_trigger t on t.tgrelid = c.oid where not t.tgisinternal
  union all select 'pol', c.oid::regclass::text || '.' || p.polname, p.polcmd::text || p.polpermissive
      || (select string_agg(coalesce(r.rolname, 'public'), ',' order by 1) from unnest(p.polroles) x left join pg_roles r on r.oid = x)
      || coalesce(pg_get_expr(p.polqual, p.polrelid), '') || '/' || coalesce(pg_get_expr(p.polwithcheck, p.polrelid), '')
    from rel c join pg_policy p on p.polrelid = c.oid
  union all select 'fn', p.oid::regprocedure::text, pg_get_userbyid(p.proowner) || p.prosecdef || p.provolatile::text || p.prokind::text || p.proleakproof
      || p.prorettype::regtype::text || l.lanname || coalesce(p.proconfig::text, '') || ${acl('p.proacl')} || md5(p.prosrc)
    from pg_proc p join pg_language l on l.oid = p.prolang where p.pronamespace in (select oid from ns)
      and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')
  union all select 'type', t.oid::regtype::text, t.typtype::text || coalesce((select string_agg(e.enumlabel, ',' order by e.enumsortorder) from pg_enum e where e.enumtypid = t.oid), '')
    from pg_type t where t.typnamespace in (select oid from ns) and t.typtype in ('e', 'd')
) x order by 1;`;
function fingerprint(c) {
  const lines = query(c, fingerprintSql).split('\n').filter((l) => l.includes('|'));
  const map = new Map(lines.map((l) => { const i = l.lastIndexOf('|'); return [l.slice(0, i), l.slice(i + 1)]; }));
  return {map, hash: sha(lines.join('\n')), count: lines.length};
}
function diff(a, b) {
  const changed = [], removed = [], added = [];
  for (const [k, v] of a.map) { if (!b.map.has(k)) removed.push(k); else if (b.map.get(k) !== v) changed.push(k); }
  for (const k of b.map.keys()) if (!a.map.has(k)) added.push(k);
  return {changed, removed, added};
}
async function startContainer(label) {
  const name = `myoon-pkg-${label}-${stamp}`;
  if (docker(['ps', '-a', '--format', '{{.Names}}']).split('\n').includes(name)) throw new Error('Container name occupied');
  const pw = randomBytes(32).toString('hex'); secrets.add(pw);
  const id = docker(['run', '-d', '--pull=never', '--name', name, '--network', 'none', '--tmpfs', '/var/lib/postgresql/data:rw,nosuid,nodev,size=2048m',
    '-e', 'POSTGRES_PASSWORD', image, 'postgres', '-D', '/etc/postgresql', '-c', 'listen_addresses=', '-c', 'unix_socket_directories=/var/run/postgresql'],
    {env: {...process.env, POSTGRES_PASSWORD: pw}});
  for (let n = 0; n < 200; n++) { if (docker(['logs', name]).includes('PostgreSQL init process complete')) break; await delay(300); if (n === 199) throw new Error('Startup timeout'); }
  await delay(1500);
  const i = JSON.parse(docker(['inspect', name]))[0];
  if (i.Id !== id || i.HostConfig.NetworkMode !== 'none' || Object.keys(i.HostConfig.PortBindings || {}).length || i.Mounts.some((m) => m.Type !== 'tmpfs')) throw new Error('Isolation failed');
  return {name, id};
}
function applyBaseline(c) {
  for (const f of fs.readdirSync(path.join(root, 'supabase/migrations')).filter((f) => f.endsWith('.sql')).sort()) {
    const r = psqlFile(c, path.join(root, 'supabase/migrations', f), {single: true});
    if (r.status !== 0) throw new Error(`Baseline migration failed: ${f}: ${safe(r.stderr).slice(0, 400)}`);
  }
}
const sqlHashes = () => Object.fromEntries(['supabase/migrations', 'supabase/proposals'].flatMap((d) => fs.readdirSync(path.join(root, d)).filter((f) => f.endsWith('.sql')).sort()
  .map((f) => [`${d}/${f}`, sha(fs.readFileSync(path.join(root, d, f)))])));
const containers = () => docker(['ps', '-a', '--no-trunc', '--format', '{{.ID}}\t{{.Names}}\t{{.State}}']).split('\n').filter(Boolean).sort();

const stamp = new Date().toISOString().replace(/\D/g, '').slice(0, 14);
try {
  if (Object.keys(process.env).some((k) => /^(DOCKER|COMPOSE)_/.test(k))) throw new Error('Unexpected Docker overrides');
  if (docker(['context', 'inspect', 'desktop-linux', '--format', '{{.Endpoints.docker.Host}}']) !== 'npipe:////./pipe/dockerDesktopLinuxEngine') throw new Error('Docker is not the approved local engine');
  const hashesBefore = sqlHashes(); const containersBefore = containers();
  save('preservation_before.json', {sqlHashes: hashesBefore, containers: containersBefore});

  // 1. Reproducibility and checksums.
  const one = build(), two = build();
  check('build is deterministic (two in-memory builds identical)', one.bundle.equals(two.bundle) && one.rollback.equals(two.rollback));
  const disk = fs.readFileSync(path.join(packageDir, `${packageName}.sql`));
  check('package on disk equals a fresh build', disk.equals(one.bundle), sha(disk));
  check('manifest SHA-256 matches bundle', JSON.parse(fs.readFileSync(path.join(packageDir, 'manifest.json'), 'utf8')).bundle.sha256 === sha(disk));
  check('every segment is byte-identical to its approved proposal', one.manifest.segments.every((s) => sha(disk.subarray(s.offset, s.offset + s.bytes)) === s.sha256 && sha(fs.readFileSync(path.join(root, s.source))) === s.sha256));
  const bundleFile = path.join(packageDir, `${packageName}.sql`);
  const rollbackFile = path.join(packageDir, `${packageName}_emergency_rollback.sql`);

  // 2. Container A: package path.
  const A = await startContainer('a');
  save('container_a.json', {...A, image, network: 'none', publishedPorts: 0});
  applyBaseline(A.name);
  const env = JSON.parse(query(A.name, `select jsonb_build_object('version', version(), 'postgres_is_superuser', (select rolsuper from pg_roles where rolname='postgres'),
    'extensions', (select jsonb_object_agg(extname, extversion) from pg_extension),
    'public_default_acl', (select jsonb_agg(pg_get_userbyid(defaclrole) || ':' || defaclobjtype::text || ':' || defaclacl::text order by 1) from pg_default_acl where defaclnamespace = 'public'::regnamespace),
    'role_timeouts', (select jsonb_agg(r.rolname || ':' || s.setconfig::text) from pg_db_role_setting s join pg_roles r on r.oid = s.setrole where r.rolname in ('anon','authenticated','authenticator')))`));
  save('local_environment.json', env);
  const F0 = fingerprint(A.name);

  // 2a. Failure injected just before the post-check, run by a client that does NOT stop on errors.
  const injected = path.join(ev, 'negative_injected_failure.sql');
  fs.writeFileSync(injected, Buffer.from(disk.toString('latin1').replace('-- >>> MYOON-POSTCHECK', 'select 1/0 as myoon_injected_failure;\n-- >>> MYOON-POSTCHECK'), 'latin1'));
  let r = psqlFile(A.name, injected, {stop: false});
  save('negative_injected_failure.log', safe(r.stdout.slice(-3000) + '\n' + r.stderr.slice(-6000)));
  check('injected mid-deployment failure leaves database identical to baseline', /division by zero/.test(r.stderr) && fingerprint(A.name).hash === F0.hash);
  // 2b. Name collision.
  query(A.name, 'create table public.orders (id int);', 'postgres');
  r = psqlFile(A.name, bundleFile);
  check('name collision is refused by the guard', r.status !== 0 && /public relation name collision: orders/.test(r.stderr), r.stderr.slice(-300));
  query(A.name, 'drop table public.orders;', 'postgres');
  check('database identical to baseline after refused collision', fingerprint(A.name).hash === F0.hash);
  // 2c. Wrong role.
  r = psqlFile(A.name, bundleFile, {user: 'supabase_admin'});
  check('wrong deploying role is refused', r.status !== 0 && /must run as role postgres/.test(r.stderr) && fingerprint(A.name).hash === F0.hash, r.stderr.slice(-300));
  // 2d. Rollback script on an undeployed database.
  r = psqlFile(A.name, rollbackFile);
  check('emergency rollback refuses when package is not deployed', r.status !== 0 && /is not deployed/.test(r.stderr) && fingerprint(A.name).hash === F0.hash);

  // 2e. Real application.
  const t0 = Date.now();
  r = psqlFile(A.name, bundleFile);
  save('apply_package.log', safe(r.stdout + '\n' + r.stderr));
  check('package applies cleanly on fresh baseline', r.status === 0, r.stderr.slice(-600));
  if (r.status !== 0) throw new Error('Package did not apply');
  const applyMs = Date.now() - t0;
  const F1 = fingerprint(A.name);
  const d01 = diff(F0, F1);
  const addedOnBaseline = d01.added.filter((k) => { const rel = k.split('|')[1].split('.').slice(0, 2).join('.'); return [...F0.map.keys()].includes(`rel|${rel}`); });
  save('baseline_preservation.json', {baselineObjects: F0.count, afterObjects: F1.count, changed: d01.changed, removed: d01.removed, addedCount: d01.added.length, addedOnBaselineRelations: addedOnBaseline, applyMs});
  check('no baseline object changed or removed (Checkout, Cart, Address, Profiles, Catalog)', d01.changed.length === 0 && d01.removed.length === 0, JSON.stringify(d01.changed.concat(d01.removed)).slice(0, 500));
  check('only additive attachment to baseline relations is product_offers.stock_quantity', addedOnBaseline.every((k) => /public\.product_offers\.(stock_quantity|product_offers_stock_quantity_check)$/.test(k)), JSON.stringify(addedOnBaseline));

  // 2f. Safety audit.
  const audit = JSON.parse(query(A.name, `set search_path = '';
    with rel as (select c.oid, c.oid::regclass::text n, c.relkind, c.relrowsecurity, (select count(*) from pg_policy p where p.polrelid = c.oid) pol
                 from pg_class c where c.relkind in ('r','p','v','m','S') and c.relnamespace in ('public'::regnamespace, 'orders_private'::regnamespace)),
    fn as (select p.oid, p.oid::regprocedure::text n, p.prosecdef, exists (select 1 from unnest(coalesce(p.proconfig,'{}')) c where c like 'search_path=%') pinned,
                  p.proacl is null or exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0 and a.privilege_type = 'EXECUTE') pub
           from pg_proc p where p.pronamespace in ('public'::regnamespace, 'orders_private'::regnamespace)
             and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e'))
    select jsonb_build_object(
      'rel', (select jsonb_agg(jsonb_build_object('n', n, 'kind', relkind, 'rls', relrowsecurity, 'pol', pol,
          'anon', (select coalesce(string_agg(x, ','), '') from unnest(array['select','insert','update','delete','truncate','references','trigger']) x where relkind <> 'S' and has_table_privilege('anon', oid, x)),
          'anon_seq', relkind = 'S' and (has_sequence_privilege('anon', oid, 'usage') or has_sequence_privilege('anon', oid, 'select')),
          'anon_col', relkind <> 'S' and has_any_column_privilege('anon', oid, 'select,insert,update'),
          'auth', (select coalesce(string_agg(x, ','), '') from unnest(array['select','insert','update','delete','truncate']) x where relkind <> 'S' and has_table_privilege('authenticated', oid, x)))) from rel),
      'fn', (select jsonb_agg(jsonb_build_object('n', n, 'secdef', prosecdef, 'pinned', pinned, 'public', pub,
          'anon', has_function_privilege('anon', oid, 'execute'), 'auth', has_function_privilege('authenticated', oid, 'execute'),
          'service', has_function_privilege('service_role', oid, 'execute'))) from fn),
      'schema', jsonb_build_object('anon_usage', has_schema_privilege('anon', 'orders_private', 'usage'), 'auth_usage', has_schema_privilege('authenticated', 'orders_private', 'usage'),
          'auth_create', has_schema_privilege('authenticated', 'orders_private', 'create'), 'public_usage', exists (select 1 from pg_namespace n, aclexplode(n.nspacl) a where n.nspname = 'orders_private' and a.grantee = 0)),
      'cod_permissions_rows', (select count(*) from orders_private.cod_permissions),
      'cron_schema', to_regnamespace('cron') is not null, 'pg_net', exists (select 1 from pg_extension where extname = 'pg_net'),
      'publication_tables', (select coalesce(jsonb_agg(schemaname || '.' || tablename), '[]') from pg_publication_tables where schemaname in ('public','orders_private')),
      'authenticator_db_schemas', (select setconfig::text from pg_db_role_setting s join pg_roles r on r.oid = s.setrole where r.rolname = 'authenticator'))`));
  const isNew = (kind, n) => !F0.map.has(`${kind}|${n}`);
  const newRel = audit.rel.filter((x) => isNew('rel', x.n)); const newFn = audit.fn.filter((x) => isNew('fn', x.n));
  const newTables = newRel.filter((x) => x.kind === 'r' || x.kind === 'p');
  const rowCounts = JSON.parse(query(A.name, `select jsonb_object_agg(t, n) from (${newTables.map((t) => `select '${t.n}' t, (select count(*) from ${t.n}) n`).join(' union all ')}) x`));
  const summary = {
    newRelations: newRel.length, newTables: newTables.length, newFunctions: newFn.length,
    newPublicFunctions: newFn.filter((f) => f.n.startsWith('public.')).length, newPrivateFunctions: newFn.filter((f) => f.n.startsWith('orders_private.')).length,
    tablesWithoutRls: newTables.filter((t) => !t.rls).map((t) => t.n),
    rlsNoPolicy: newTables.filter((t) => t.pol === 0).map((t) => t.n),
    anonRelationPrivileges: newRel.filter((t) => t.anon || t.anon_seq || t.anon_col).map((t) => `${t.n}:${t.anon}`),
    anonFunctions: newFn.filter((f) => f.anon).map((f) => f.n), publicFunctions: newFn.filter((f) => f.public).map((f) => f.n),
    unpinnedSecurityDefiner: newFn.filter((f) => f.secdef && !f.pinned).map((f) => f.n),
    authenticatedWritableTables: newTables.filter((t) => /insert|update|delete|truncate/.test(t.auth)).map((t) => `${t.n}:${t.auth}`),
    authenticatedReadableTables: newTables.filter((t) => /select/.test(t.auth)).map((t) => t.n),
    authenticatedPublicRpcs: newFn.filter((f) => f.auth && f.n.startsWith('public.')).map((f) => f.n),
    publicRpcsNotAuthenticated: newFn.filter((f) => !f.auth && f.n.startsWith('public.')).map((f) => f.n),
    authenticatedPrivateFunctions: newFn.filter((f) => f.auth && f.n.startsWith('orders_private.')).map((f) => f.n),
    schema: audit.schema, codPermissionRows: audit.cod_permissions_rows, cronSchemaPresent: audit.cron_schema, pgNetInstalled: audit.pg_net,
    realtimePublicationTables: audit.publication_tables, seededRows: Object.fromEntries(Object.entries(rowCounts).filter(([, n]) => n > 0)),
  };
  save('safety_audit.json', {summary, detail: audit});
  check('30 new tables, all with RLS enabled', newTables.length === 30 && summary.tablesWithoutRls.length === 0, JSON.stringify(summary.tablesWithoutRls));
  const apiAnon = summary.anonFunctions.filter((n) => n.startsWith('public.')), apiPublic = summary.publicFunctions.filter((n) => n.startsWith('public.'));
  summary.privateFunctionsWithDefaultPublicExecute = summary.publicFunctions.filter((n) => n.startsWith('orders_private.'));
  save('safety_audit.json', {summary, detail: audit});
  check('anon has no privilege on any new relation or sequence and no usage on orders_private', !summary.anonRelationPrivileges.length && !audit.schema.anon_usage, JSON.stringify(summary.anonRelationPrivileges).slice(0, 400));
  check('no new public (API) function is executable by anon or PUBLIC', apiAnon.length === 0 && apiPublic.length === 0, JSON.stringify(apiAnon.concat(apiPublic)).slice(0, 400));
  console.log(`OBSERVATION ${summary.privateFunctionsWithDefaultPublicExecute.length} orders_private functions keep default PUBLIC EXECUTE (not reachable by anon; see safety_audit.json)`);
  check('every new SECURITY DEFINER function pins search_path', summary.unpinnedSecurityDefiner.length === 0, JSON.stringify(summary.unpinnedSecurityDefiner));
  check('authenticated has no direct write privilege on any new table', summary.authenticatedWritableTables.length === 0, JSON.stringify(summary.authenticatedWritableTables));
  check('authenticated cannot create in orders_private; PUBLIC has no usage', !audit.schema.auth_create && !audit.schema.public_usage);
  check('COD permissions empty (order creation disabled for every store)', summary.codPermissionRows === 0);
  check('only seeded row is the default dispatch config', JSON.stringify(summary.seededRows) === JSON.stringify({'public.delivery_dispatch_config': 1}), JSON.stringify(summary.seededRows));
  check('no cron schema/job and no pg_net created by the package', !summary.cronSchemaPresent && !summary.pgNetInstalled);
  check('no new table added to a realtime publication', summary.realtimePublicationTables.filter((t) => isNew('rel', t)).length === 0);

  // 2g. Re-application refused; rollback of unused deployment; repeatable re-application.
  r = psqlFile(A.name, bundleFile);
  check('second application is refused and changes nothing', r.status !== 0 && /already exists/.test(r.stderr) && fingerprint(A.name).hash === F1.hash, r.stderr.slice(-300));
  query(A.name, `insert into orders_private.cod_permissions(store_id, enabled) select id, false from public.stores limit 0;`, 'supabase_admin');
  r = psqlFile(A.name, rollbackFile);
  save('emergency_rollback.log', safe(r.stdout + '\n' + r.stderr));
  const F2 = fingerprint(A.name);
  check('emergency rollback of an unused deployment restores the exact baseline', r.status === 0 && F2.hash === F0.hash, JSON.stringify(diff(F0, F2)).slice(0, 500) + r.stderr.slice(-300));
  r = psqlFile(A.name, bundleFile);
  const F3 = fingerprint(A.name);
  check('re-application after rollback reproduces the identical schema', r.status === 0 && F3.hash === F1.hash);

  // 3. Container B: proposals applied one by one (the previously validated path).
  const B = await startContainer('b');
  save('container_b.json', {...B, image, network: 'none', publishedPorts: 0});
  applyBaseline(B.name);
  const G0 = fingerprint(B.name);
  check('independent baseline is identical', G0.hash === F0.hash);
  for (const s of segments) { r = psqlFile(B.name, path.join(root, s.source), {single: true}); if (r.status !== 0) throw new Error(`Proposal failed: ${s.source}`); }
  const G1 = fingerprint(B.name);
  check('package schema equals individually applied proposals 011-020', G1.hash === F1.hash, JSON.stringify(diff(G1, F1)).slice(0, 500));
  // Rollback must refuse once Orders data exists (synthetic local row, container B only).
  r = psqlFile(B.name, bundleFile);
  check('package refuses a database that already has the proposals', r.status !== 0 && fingerprint(B.name).hash === G1.hash);
  save('fingerprints.json', {baseline: F0.hash, afterPackage: F1.hash, afterRollback: F2.hash, afterReapply: F3.hash, individualBaseline: G0.hash, individualProposals: G1.hash, objects: {baseline: F0.count, after: F1.count}});

  // 4. Full regression suite on the packaged schema (container A), historical order.
  const totals = [];
  const reg = path.join(ev, 'regressions'); fs.mkdirSync(reg, {recursive: true});
  function run(file, label) {
    const source = path.isAbsolute(file) ? file : path.join(root, file);
    const rr = psqlFile(A.name, source);
    const output = safe(rr.stdout + '\n' + rr.stderr); fs.writeFileSync(path.join(reg, `${label}.log`), output);
    const passed = (output.match(/NOTICE:\s+PASS:/g) || []).length; const failed = (output.match(/NOTICE:\s+FAIL:/g) || []).length;
    totals.push({suite: label, passed, failed, exitCode: rr.status}); save('regression_totals.json', totals);
    console.log(`${rr.status === 0 && !failed ? 'PASS' : 'FAIL'} regression ${label}: ${passed}`);
    return rr.status === 0;
  }
  for (const n of ['order_cancellation', 'order_history', 'orders_foundation', 'cart', 'customer_addresses', 'checkout_quotes']) run(`supabase/tests/${n}_local_only.sql`, n);
  run('supabase/tests/orders_atomic_fixtures_local_only.sql', 'fixture_atomic');
  for (const n of ['orders_atomic', 'orders_atomic_edge', 'orders_atomic_tax']) run(`supabase/tests/${n}_local_only.sql`, n);
  // Same reviewed Step 7F/7G compatibility adapter for four historical suites (020 contract); sources unchanged.
  for (const n of ['dispatch_foundation', 'seller_fulfillment', 'dispatch_fallback', 'handover_security']) {
    let s = fs.readFileSync(path.join(root, `supabase/tests/${n}_local_only.sql`), 'utf8');
    if (['dispatch_foundation', 'seller_fulfillment'].includes(n)) s = s.replaceAll('40001', '55000');
    if (n === 'dispatch_fallback') s = s.replaceAll("v_outbox_rec.payload->>'destination_city' = 'Chennai'", "not (v_outbox_rec.payload ? 'destination_city')").replaceAll("v_outbox_rec.payload->>'destination_postal_code' = '600017'", "not (v_outbox_rec.payload ? 'destination_postal_code')");
    if (n === 'handover_security') s = s.replaceAll("pg_temp.rejects('select public.rider_get_notifications(20)','42501')", "(public.rider_get_notifications(20) ? 'notifications')").replaceAll("pg_temp.rejects('select public.rider_register_device_token(''synthetic-7d-token'',''android'')','42501')", "(public.rider_register_device_token('synthetic-7d-token','android')->>'status'='REGISTERED')");
    fs.writeFileSync(path.join(reg, `${n}_local_only.sql`), s);
  }
  run(path.join(reg, 'dispatch_foundation_local_only.sql'), 'dispatch_foundation'); run(path.join(reg, 'seller_fulfillment_local_only.sql'), 'seller_fulfillment');
  run('supabase/tests/rider_acceptance_fixtures_local_only.sql', 'fixture_rider');
  for (const n of ['rider_acceptance', 'rider_acceptance_edge', 'handover', 'handover_contract', 'handover_scheduler_guard', 'delivery_completion', 'delivery_completion_edge', 'delivery_completion_security', 'delivery_completion_contract', 'orders_hardening', 'orders_hardening_edge']) run(`supabase/tests/${n}_local_only.sql`, n);
  run(path.join(reg, 'handover_security_local_only.sql'), 'handover_security');
  docker(['cp', path.join(root, 'supabase/tests/dispatch_fallback_fixtures_local_only.sql'), `${A.name}:/tmp/dispatch_fallback_fixtures_local_only.sql`]);
  docker(['cp', path.join(reg, 'dispatch_fallback_local_only.sql'), `${A.name}:/tmp/dispatch_fallback_local_only.sql`]);
  const wrapper = path.join(reg, 'fallback_wrapper.sql'); fs.writeFileSync(wrapper, '\\set ON_ERROR_STOP on\nbegin;\n\\i /tmp/dispatch_fallback_local_only.sql\nrollback;\n');
  run(wrapper, 'dispatch_fallback');
  const suites = totals.filter((t) => !t.suite.startsWith('fixture_'));
  const assertions = suites.reduce((n, t) => n + t.passed, 0);
  check(`full regression: ${suites.length} suites, ${assertions} assertions, 0 failures`, totals.every((t) => t.exitCode === 0 && t.failed === 0) && suites.length === 24 && assertions === 1105, JSON.stringify(totals.filter((t) => t.exitCode !== 0 || t.failed)));
  // Rollback must refuse once Orders rows exist (regression fixtures left synthetic rows in container A).
  const before = fingerprint(A.name).hash;
  r = psqlFile(A.name, rollbackFile);
  check('emergency rollback refuses once Orders data exists', r.status !== 0 && /rollback refused/.test(r.stderr) && fingerprint(A.name).hash === before, r.stderr.slice(-300));
  check('no open transactions left in either container', query(A.name, `select count(*) from pg_stat_activity where state like 'idle in transaction%' or (state = 'active' and pid <> pg_backend_pid() and backend_type = 'client backend')`) === '0'
    && query(B.name, `select count(*) from pg_stat_activity where state like 'idle in transaction%'`) === '0');

  // 5. Preservation.
  const hashesAfter = sqlHashes(); const containersAfter = containers();
  const missing = containersBefore.filter((c) => !containersAfter.includes(c));
  save('preservation_after.json', {sqlHashes: hashesAfter, containers: containersAfter, priorContainersChanged: missing});
  check('31 migration/proposal SHA-256 hashes unchanged', JSON.stringify(hashesBefore) === JSON.stringify(hashesAfter) && Object.keys(hashesAfter).length === 31);
  check(`${containersBefore.length} prior containers preserved (same id and state)`, missing.length === 0, JSON.stringify(missing));
  const failed = checks.filter((c) => !c.ok);
  save('summary.json', {package: packageName, bundleSha256: sha(disk), rollbackSha256: sha(fs.readFileSync(rollbackFile)), image, containers: [A.name, B.name], applyMs, regression: {suites: suites.length, assertions}, checks: checks.length, failed: failed.length, safety: summary});
  console.log(`\n${failed.length ? 'FAILED' : 'ALL PASSED'}: ${checks.length - failed.length}/${checks.length} checks; containers retained: ${A.name}, ${B.name}`);
  process.exitCode = failed.length ? 1 : 0;
} catch (e) {
  save('failure.txt', safe(e.stack || e.message)); console.log('STOPPED: ' + safe(e.message)); process.exitCode = 1;
}
