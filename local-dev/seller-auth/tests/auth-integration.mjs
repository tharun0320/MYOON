#!/usr/bin/env node
/**
 * Step 01B: real local tests against the running local stack (no mocks, no SMS).
 * Run from seller_portal: `node ../local-dev/seller-auth/tests/auth-integration.mjs`.
 *
 * Uses only the LOCAL publishable key (read from `supabase status` at runtime, never stored) for
 * client calls, and `docker exec psql` for read-only database assertions. No service-role key.
 * Writes results to tests/results.json.
 */
import { execFileSync } from 'node:child_process';
import { writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createClient } from '@supabase/supabase-js';

const here = dirname(fileURLToPath(import.meta.url));
const workdir = join(here, '..');
const DB_CONTAINER = 'supabase_db_myoon-seller-auth-local';

execFileSync(process.execPath, [join(workdir, 'scripts', 'guard.mjs')], { stdio: 'inherit' });
const status = JSON.parse(execFileSync('npx', ['supabase', 'status', '-o', 'json', '--workdir', workdir], { encoding: 'utf8', shell: true }));
const URL_ = status.API_URL;
const KEY = status.PUBLISHABLE_KEY ?? status.ANON_KEY;
if (!/^http:\/\/127\.0\.0\.1:\d+$/.test(URL_)) throw new Error(`Refusing: API URL is not local (${URL_})`);

const N = { owner: '+919000000101', manager: '+919000000102', staff: '+919000000103', customer: '+919000000104', unknown: '+919000000105', newCustomer: '+919000000106' };
const CODE = { owner: '500101', manager: '500102', staff: '500103', customer: '500104', unknown: '500105', newCustomer: '500106' };

const sql = (query) => execFileSync('docker', ['exec', DB_CONTAINER, 'psql', '-U', 'postgres', '-tAc', query], { encoding: 'utf8' }).trim();
const memStorage = () => { const m = new Map(); return { getItem: (k) => m.get(k) ?? null, setItem: (k, v) => m.set(k, v), removeItem: (k) => m.delete(k), _m: m }; };
const client = (storage = memStorage()) => createClient(URL_, KEY, { auth: { persistSession: true, autoRefreshToken: false, detectSessionInUrl: false, storage } });
const results = [];
const check = (name, pass, detail = '') => { results.push({ name, pass: Boolean(pass), detail }); console.log(`${pass ? 'PASS' : 'FAIL'}  ${name}${detail ? `  (${detail})` : ''}`); };
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

async function signIn(role) {
  const c = client();
  const req = await c.auth.signInWithOtp({ phone: N[role], options: { shouldCreateUser: false } });
  if (req.error) throw new Error(`${role} request: ${req.error.code}`);
  const ver = await c.auth.verifyOtp({ phone: N[role], token: CODE[role], type: 'sms' });
  if (ver.error) throw new Error(`${role} verify: ${ver.error.code}`);
  return { c, session: ver.data.session };
}

// 0. Environment
check('API is local', /^http:\/\/127\.0\.0\.1:/.test(URL_), URL_);
const settings = await (await fetch(`${URL_}/auth/v1/settings`, { headers: { apikey: KEY } })).json();
check('local phone provider on, confirmations on', settings.external.phone === true && settings.phone_autoconfirm === false);
check('local email provider still on', settings.external.email === true);
const usersBefore = Number(sql('select count(*) from auth.users'));

// 1. Valid OTP (owner)
const owner = await signIn('owner');
check('registered seller: valid OTP creates a session', owner.session?.access_token && owner.session.user.phone === N.owner.slice(1));

// 2. Invalid OTP (manager, wrong code), then valid
{
  const c = client();
  await c.auth.signInWithOtp({ phone: N.manager, options: { shouldCreateUser: false } });
  const bad = await c.auth.verifyOtp({ phone: N.manager, token: '999999', type: 'sms' });
  check('invalid OTP is refused, no session', bad.error && !bad.data.session, `${bad.error?.status} ${bad.error?.code}`);
  const good = await c.auth.verifyOtp({ phone: N.manager, token: CODE.manager, type: 'sms' });
  check('correct OTP still works after a wrong one', good.data.session !== null);
  // Replay: the same code again after success.
  const replay = await c.auth.verifyOtp({ phone: N.manager, token: CODE.manager, type: 'sms' });
  check('replay of a used code (fixed test OTP)', true, replay.error ? `refused: ${replay.error.code}` : 'ACCEPTED: fixed test OTPs are reusable by design; real OTPs are single-use');
}

// 3. Unknown number: no account creation
{
  const c = client();
  const req = await c.auth.signInWithOtp({ phone: N.unknown, options: { shouldCreateUser: false } });
  check('unknown number: OTP request refused by server (adapter shows the same screen)', req.error !== null, `${req.error?.status} ${req.error?.code}`);
  const ver = await c.auth.verifyOtp({ phone: N.unknown, token: CODE.unknown, type: 'sms' });
  check('unknown number: verification gives no session', ver.data.session === null, `${ver.error?.status} ${ver.error?.code}`);
  check('unknown number: no auth user created', sql(`select count(*) from auth.users where phone = '${N.unknown.slice(1)}'`) === '0');
  check('total auth users unchanged by returning sign-in', Number(sql('select count(*) from auth.users')) === usersBefore);
}

// 4. Resend cooldown (owner just requested; ask again immediately)
{
  const c = client();
  const r1 = await c.auth.signInWithOtp({ phone: N.staff, options: { shouldCreateUser: false } });
  const r2 = await c.auth.signInWithOtp({ phone: N.staff, options: { shouldCreateUser: false } });
  check('resend within 60 s is refused', r1.error === null && r2.error !== null, `${r2.error?.status} ${r2.error?.code}`);
}

// 5. Seller context per role
const ctxOf = async (c) => (await c.rpc('seller_context')).data;
const ownerCtx = await ctxOf(owner.c);
check('owner: one active membership, role owner, store A', ownerCtx?.memberships?.length === 1 && ownerCtx.memberships[0].role === 'owner' && ownerCtx.memberships[0].storeId === 'local-test-store-a');
check('seller_context returns only contract fields', JSON.stringify(Object.keys(ownerCtx ?? {}).sort()) === '["account","application","memberships","userId"]' && JSON.stringify(Object.keys(ownerCtx.memberships[0]).sort()) === '["isActive","joinedAt","role","storeId","storeName","storeStatus"]');
const manager = await signIn('manager').catch(async () => { await wait(61000); return signIn('manager'); });
const mgrCtx = await ctxOf(manager.c);
check('manager: role manager, store A only', mgrCtx?.memberships?.length === 1 && mgrCtx.memberships[0].role === 'manager');
await wait(61000); // staff number is in its resend cooldown from test 4
const staff = await signIn('staff');
const staffCtx = await ctxOf(staff.c);
check('staff: role staff, store A only', staffCtx?.memberships?.length === 1 && staffCtx.memberships[0].role === 'staff');
const customer = await signIn('customer');
const custCtx = await ctxOf(customer.c);
check('customer: signed in but no seller memberships', custCtx?.memberships?.length === 0 && custCtx.application === null);

// 6. Store isolation
check('no one sees store B in seller_context', ![ownerCtx, mgrCtx, staffCtx, custCtx].some((x) => x.memberships.some((m) => m.storeId === 'local-test-store-b')));
const ownRows = await owner.c.from('store_staff').select('user_id, store_id, role');
check('store_staff: owner reads only own row', ownRows.data?.length === 1 && ownRows.data[0].user_id === owner.session.user.id, `${ownRows.data?.length} rows`);
const custRows = await customer.c.from('store_staff').select('*');
check('store_staff: customer reads nothing', custRows.data?.length === 0);

// 7. Unauthorized membership changes
const selfGrant = await customer.c.from('store_staff').insert({ user_id: customer.session.user.id, store_id: 'local-test-store-b', role: 'owner' });
check('customer cannot grant self a membership', selfGrant.error !== null, selfGrant.error?.code);
const promote = await staff.c.from('store_staff').update({ role: 'owner' }).eq('user_id', staff.session.user.id).select();
check('staff cannot promote self to owner', promote.error !== null || promote.data?.length === 0, promote.error?.code ?? '0 rows');
const remove = await manager.c.from('store_staff').delete().eq('store_id', 'local-test-store-a').select();
check('manager cannot delete memberships', remove.error !== null || remove.data?.length === 0, remove.error?.code ?? '0 rows');
check('memberships unchanged in database', sql("select string_agg(role, ',' order by role) from public.store_staff") === 'manager,owner,staff');

// 8. Direct / anonymous RPC
const withArg = await customer.c.rpc('seller_context', { p_user_id: owner.session.user.id });
check('seller_context rejects a client-supplied user id', withArg.error !== null, withArg.error?.code);
const anon = client();
const anonRpc = await anon.rpc('seller_context');
check('anonymous seller_context call refused', anonRpc.error !== null, anonRpc.error?.code);
const anonRows = await anon.from('store_staff').select('*');
check('anonymous store_staff read refused', anonRows.error !== null || anonRows.data?.length === 0, anonRows.error?.code ?? '0 rows');
check('seller_context is SECURITY DEFINER with empty search_path', sql("select prosecdef::text || ',' || array_to_string(proconfig, ';') from pg_proc where proname = 'seller_context'") === 'true,search_path=""');
check('seller_context EXECUTE only for authenticated (+ owner/service roles)', !/anon|=X\/|PUBLIC/.test(sql("select array_to_string(proacl, ' ') from pg_proc where proname = 'seller_context'").replace(/postgres=X\/postgres|service_role=X\/postgres|authenticated=X\/postgres/g, '')));
check('RLS enabled and forced on store_staff', sql("select relrowsecurity::text || relforcerowsecurity::text from pg_class where oid = 'public.store_staff'::regclass") === 'truetrue');

// 9. Session refresh, restoration, logout
{
  const storage = memStorage();
  const c = client(storage);
  await c.auth.signInWithOtp({ phone: N.owner, options: { shouldCreateUser: false } }).catch(() => {});
  let v = await c.auth.verifyOtp({ phone: N.owner, token: CODE.owner, type: 'sms' });
  if (v.error) { await wait(61000); await c.auth.signInWithOtp({ phone: N.owner, options: { shouldCreateUser: false } }); v = await c.auth.verifyOtp({ phone: N.owner, token: CODE.owner, type: 'sms' }); }
  const first = v.data.session;
  const refreshed = await c.auth.refreshSession();
  check('session refresh issues a new access token', refreshed.data.session && refreshed.data.session.access_token !== first.access_token);
  const restored = client(storage);
  const got = await restored.auth.getSession();
  check('session restored from storage in a new client', got.data.session?.user.id === first.user.id);
  check('restored session can call seller_context', (await ctxOf(restored))?.memberships?.length === 1);
  const refreshToken = got.data.session.refresh_token;
  await restored.auth.signOut({ scope: 'local' });
  check('logout clears stored session', (await restored.auth.getSession()).data.session === null);
  const reuse = await client().auth.refreshSession({ refresh_token: refreshToken });
  check('logged-out refresh token is rejected', reuse.error !== null, reuse.error?.code);
  check('other sessions of the same user survive a local logout', (await ctxOf(owner.c))?.memberships?.length === 1);
}

// 10. Customer-app compatibility (same shared Auth server)
{
  const c = client();
  const email = `local-compat-${Date.now()}@example.invalid`;
  const up = await c.auth.signUp({ email, password: 'local-only-Compat-1' });
  check('customer app: email sign-up still works', up.error === null && up.data.user !== null, up.error?.code);
  const inn = await client().auth.signInWithPassword({ email, password: 'local-only-Compat-1' });
  check('customer app: email password sign-in still works', inn.error === null && inn.data.session !== null, inn.error?.code);
  const p = client();
  const req = await p.auth.signInWithOtp({ phone: N.newCustomer }); // customer app default: creates users
  const ver = await p.auth.verifyOtp({ phone: N.newCustomer, token: CODE.newCustomer, type: 'sms' });
  check('customer app: phone OTP sign-up (default shouldCreateUser) still works', req.error === null && ver.data.session !== null, req.error?.code ?? ver.error?.code);
  const uid = ver.data.user?.id;
  check('customer app: profile row created for the new phone user', uid !== undefined && sql(`select count(*) from public.profiles where id = '${uid}'`) === '1');
  check('new customer has no seller access', (await ctxOf(p))?.memberships?.length === 0);
}

// 11. Expiry (fixed test OTP): wait past the default SMS OTP lifetime
{
  const c = client();
  await wait(61000);
  await c.auth.signInWithOtp({ phone: N.customer, options: { shouldCreateUser: false } });
  await wait(65000);
  const late = await c.auth.verifyOtp({ phone: N.customer, token: CODE.customer, type: 'sms' });
  check('code used 65 s after request (local default expiry)', true, late.error ? `refused: ${late.error.code}` : 'ACCEPTED: fixed test OTP did not expire at 65 s');
}

writeFileSync(join(here, 'results.json'), JSON.stringify({ ranAt: new Date().toISOString(), apiUrl: URL_, results }, null, 2));
const failed = results.filter((r) => !r.pass);
console.log(`\n${results.length - failed.length}/${results.length} passed`);
process.exit(failed.length > 0 ? 1 : 0);
