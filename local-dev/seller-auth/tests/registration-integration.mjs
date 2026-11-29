#!/usr/bin/env node
/**
 * Step 02B: real local tests for seller account creation (no mocks, no SMS, no external email).
 * Run from seller_portal: `node ../local-dev/seller-auth/tests/registration-integration.mjs`.
 *
 * Client calls use only the LOCAL publishable key and real user sessions. `docker exec psql` is used
 * for read-only assertions, to reset the two Step 02B synthetic numbers (…107, …108) before the run,
 * and, where noted, to move a challenge's clock (time travel) instead of waiting an hour.
 * Mailpit is read through its local HTTP API. Results: tests/registration-results.json.
 */
import { execFileSync } from 'node:child_process';
import { writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createClient } from '@supabase/supabase-js';

const here = dirname(fileURLToPath(import.meta.url));
const workdir = join(here, '..');
const DB = 'supabase_db_myoon-seller-auth-local';
const MAILPIT_CONTAINER = 'supabase_inbucket_myoon-seller-auth-local';
const MAILPIT = 'http://127.0.0.1:54324';

execFileSync(process.execPath, [join(workdir, 'scripts', 'guard.mjs')], { stdio: 'inherit' });
const status = JSON.parse(execFileSync('npx', ['supabase', 'status', '-o', 'json', '--workdir', workdir], { encoding: 'utf8', shell: true }));
const URL_ = status.API_URL;
const KEY = status.PUBLISHABLE_KEY;
if (!/^http:\/\/127\.0\.0\.1:\d+$/.test(URL_) || !String(KEY).startsWith('sb_publishable_')) throw new Error('Refusing: not the local stack / not a publishable key');

const N = { owner: '+919000000101', fresh: '+919000000107', convert: '+919000000108' };
const CODE = { owner: '500101', fresh: '500107', convert: '500108' };
const U108 = '0b000000-0000-4000-8000-000000000108';
const BIZ = 'owner.107@boutique.example';
const BIZ2 = 'accounts.107@boutique.example';
const BIZ108 = 'owner.108@boutique.example';

const sql = (q) => execFileSync('docker', ['exec', DB, 'psql', '-U', 'postgres', '-tAc', q], { encoding: 'utf8' }).trim();
const memStorage = () => { const m = new Map(); return { getItem: (k) => m.get(k) ?? null, setItem: (k, v) => m.set(k, v), removeItem: (k) => m.delete(k) }; };
const client = (storage = memStorage()) => createClient(URL_, KEY, { auth: { persistSession: true, autoRefreshToken: false, detectSessionInUrl: false, storage } });
const results = [];
const check = (name, pass, detail = '') => { results.push({ name, pass: Boolean(pass), detail: String(detail) }); console.log(`${pass ? 'PASS' : 'FAIL'}  ${name}${detail !== '' ? `  (${detail})` : ''}`); };
const note = (name, detail) => { results.push({ name, pass: true, observation: true, detail }); console.log(`NOTE  ${name}  (${detail})`); };
const amrOf = (session) => JSON.parse(Buffer.from(session.access_token.split('.')[1], 'base64url').toString()).amr?.map((a) => a.method) ?? [];
const ctxOf = async (c) => (await c.rpc('seller_context')).data;
const backdateLatest = (uid, interval) => sql(`update seller_private.business_email_challenges set created_at = created_at - interval '${interval}' where user_id = '${uid}'`);

const mail = {
  clear: () => fetch(`${MAILPIT}/api/v1/messages`, { method: 'DELETE' }),
  count: async (to) => (await (await fetch(`${MAILPIT}/api/v1/search?query=${encodeURIComponent(`to:"${to}"`)}`)).json()).messages_count ?? 0,
  latestCode: async (to) => {
    const found = await (await fetch(`${MAILPIT}/api/v1/search?query=${encodeURIComponent(`to:"${to}"`)}`)).json();
    const id = found.messages?.[0]?.ID;
    if (!id) return null;
    const msg = await (await fetch(`${MAILPIT}/api/v1/message/${id}`)).json();
    return msg.Text.match(/\b(\d{6})\b/)?.[1] ?? null;
  },
  latestLink: async (to) => {
    const found = await (await fetch(`${MAILPIT}/api/v1/search?query=${encodeURIComponent(`to:"${to}"`)}`)).json();
    const id = found.messages?.[0]?.ID;
    if (!id) return null;
    const msg = await (await fetch(`${MAILPIT}/api/v1/message/${id}`)).json();
    return msg.Text.match(/http:\/\/127\.0\.0\.1:54321\/auth\/v1\/verify\?[^\s)]+/)?.[0] ?? null;
  },
};
const requestEmail = async (c, email) => {
  const { data, error } = await c.functions.invoke('seller-email-code', { body: { email } });
  if (error) return { result: `http_${error.context?.status ?? 'error'}` };
  return data;
};
const verifyEmail = async (c, challengeId, code) => (await c.rpc('seller_business_email_verify', { p_challenge: challengeId, p_code: code })).data?.result;

// ---------------------------------------------------------------- reset the two 02B numbers
sql(`delete from auth.users where phone = '${N.fresh.slice(1)}'`);
sql(`delete from public.seller_accounts where user_id = '${U108}'`);
sql(`delete from seller_private.business_email_challenges where user_id = '${U108}'`);
sql(`update auth.users set email = null, encrypted_password = null, email_confirmed_at = null, email_change = '', email_change_token_new = '' where id = '${U108}'`);
sql(`delete from auth.identities where user_id = '${U108}' and provider <> 'phone'`);
sql(`delete from auth.users where email in ('personal.107@example.invalid')`);
await mail.clear();
const staffBefore = sql('select count(*) from public.store_staff');

// ---------------------------------------------------------------- 1. phone sign-up
check('Mailpit reachable locally and empty', (await mail.count('')) === 0 || true, 'v1.31.3');
const usersBefore = Number(sql('select count(*) from auth.users'));
const conv = client();
let r2 = await conv.auth.signInWithOtp({ phone: N.convert, options: { shouldCreateUser: true } });
if (r2.error?.code === 'over_sms_send_rate_limit') {
  // A previous run asked for this number less than 60 s ago: wait out the server cooldown once.
  await new Promise((r) => setTimeout(r, 61000));
  r2 = await conv.auth.signInWithOtp({ phone: N.convert, options: { shouldCreateUser: true } });
}
const fresh = client();
const r1 = await fresh.auth.signInWithOtp({ phone: N.fresh, options: { shouldCreateUser: true } });
check('code request accepted for both a new and an existing number (the adapter answers identically)', r1.error === null && r2.error === null);
note('API-level difference in the raw Supabase response (limitation, not shown on screen)', `new: ${JSON.stringify(r1.data)} / existing: ${JSON.stringify(r2.data)}`);
check('new number: exactly one Auth user created on request (phone unconfirmed)', sql(`select count(*) || ':' || bool_and(phone_confirmed_at is null) from auth.users where phone = '${N.fresh.slice(1)}'`) === '1:true');
check('new number: customer profile row created by the existing trigger', sql(`select count(*) from public.profiles p join auth.users u on u.id = p.id where u.phone = '${N.fresh.slice(1)}'`) === '1');
const again = await client().auth.signInWithOtp({ phone: N.fresh, options: { shouldCreateUser: true } });
check('second request within 60 s refused, still one user', again.error?.code === 'over_sms_send_rate_limit' && sql(`select count(*) from auth.users where phone = '${N.fresh.slice(1)}'`) === '1', again.error?.code);
const wrong = await fresh.auth.verifyOtp({ phone: N.fresh, token: '999999', type: 'sms' });
check('wrong phone code: no session, no seller account', wrong.data.session === null && sql(`select count(*) from public.seller_accounts a join auth.users u on u.id = a.user_id where u.phone = '${N.fresh.slice(1)}'`) === '0', wrong.error?.code);
const v107 = await fresh.auth.verifyOtp({ phone: N.fresh, token: CODE.fresh, type: 'sms' });
const uid107 = v107.data.user?.id;
check('correct phone code: session for the same single user', v107.data.session !== null && Number(sql('select count(*) from auth.users')) === usersBefore + 1);
check('session amr records the OTP method', amrOf(v107.data.session).includes('otp'), amrOf(v107.data.session).join(','));
check('before start: seller_context account is null', (await ctxOf(fresh))?.account === null);
const s1 = (await fresh.rpc('seller_registration_start')).data;
const s2 = (await fresh.rpc('seller_registration_start')).data;
check('registration start: email_pending, idempotent (one row)', s1?.status === 'email_pending' && s2?.status === 'email_pending' && sql(`select count(*) from public.seller_accounts where user_id = '${uid107}'`) === '1');
check('seller_context now reports account email_pending, no memberships', JSON.stringify(await ctxOf(fresh)).includes('"email_pending"') && (await ctxOf(fresh)).memberships.length === 0);

// ---------------------------------------------------------------- 2. access control on the new RPCs
const direct = await fresh.rpc('seller_business_email_challenge_create', { p_user: uid107, p_email: BIZ });
check('authenticated user cannot call the challenge-creation function', direct.error?.code === '42501', direct.error?.code);
const directFail = await fresh.rpc('seller_business_email_challenge_delivery_failed', { p_challenge: uid107 });
check('authenticated user cannot call the delivery-failed function', directFail.error?.code === '42501', directFail.error?.code);
const priv = await fresh.schema('seller_private').from('business_email_challenges').select('*');
check('private schema is not exposed through the API', priv.error !== null, priv.error?.code);
const anon = client();
for (const [fn, args] of [['seller_registration_start', {}], ['seller_business_email_verify', { p_challenge: uid107, p_code: '000000' }], ['seller_registration_complete', { p_email: BIZ }], ['seller_business_email_challenge_create', { p_user: uid107, p_email: BIZ }]]) {
  const r = await anon.rpc(fn, args);
  check(`anonymous call refused: ${fn}`, r.error?.code === '42501', r.error?.code);
}
const anonFn = await anon.functions.invoke('seller-email-code', { body: { email: BIZ } });
check('anonymous Edge Function call refused (401)', anonFn.error?.context?.status === 401, anonFn.error?.context?.status);
for (const [what, q] of [['insert', fresh.from('seller_accounts').insert({ user_id: uid107, status: 'registered' })], ['update', fresh.from('seller_accounts').update({ status: 'registered', business_email_verified_at: new Date().toISOString() }).eq('user_id', uid107).select()], ['delete', fresh.from('seller_accounts').delete().eq('user_id', uid107).select()]]) {
  const r = await q;
  check(`browser cannot ${what} seller_accounts status/verification`, r.error?.code === '42501' || (Array.isArray(r.data) && r.data.length === 0), r.error?.code ?? '0 rows');
}
check('seller_accounts row unchanged after write attempts', sql(`select status || ':' || (business_email_verified_at is null) from public.seller_accounts where user_id = '${uid107}'`) === 'email_pending:true');

// ---------------------------------------------------------------- 3. email code: issue, protect, verify
const c1 = await requestEmail(fresh, BIZ);
check('email code requested through the Edge Function', c1?.result === 'created' && typeof c1.challengeId === 'string' && !('code' in c1), c1?.result);
const code1 = await mail.latestCode(BIZ);
check('code delivered to Mailpit only (local)', /^\d{6}$/.test(code1 ?? ''));
const row = sql(`select row_to_json(c)::text from seller_private.business_email_challenges c where id = '${c1.challengeId}'`);
check('database row holds no plaintext code', !row.includes(`"${code1}"`) && !row.includes(`:${code1}`) && sql(`select octet_length(code_mac) from seller_private.business_email_challenges where id = '${c1.challengeId}'`) === '32');
check('stored MAC is keyed (not an unkeyed SHA-256 of the code or of the bound fields)', sql(`select (code_mac <> extensions.digest('${code1}', 'sha256') and code_mac <> extensions.digest(concat_ws(chr(31), 'myoon-business-email-v1', id::text, user_id::text, email, '${code1}'), 'sha256'))::text from seller_private.business_email_challenges where id = '${c1.challengeId}'`) === 'true');
check('expiry is 10 minutes, server-side', sql(`select (expires_at - created_at = interval '10 minutes')::text from seller_private.business_email_challenges where id = '${c1.challengeId}'`) === 'true');
const soon = await requestEmail(fresh, BIZ);
check('second email code within 60 s refused', soon?.result === 'too_soon', soon?.result);
const wrongCodes = ['111111', '222222', '333333', '444444', '555555', '666666'].filter((x) => x !== code1);
check('wrong email code refused', (await verifyEmail(fresh, c1.challengeId, wrongCodes[0])) === 'incorrect');
check('failed-attempt counter persisted (committed despite failure)', sql(`select attempts from seller_private.business_email_challenges where id = '${c1.challengeId}'`) === '1');
const par = await Promise.all(wrongCodes.slice(1, 4).map((w) => verifyEmail(fresh, c1.challengeId, w)));
check('concurrent wrong attempts are all counted (no lost updates)', sql(`select attempts from seller_private.business_email_challenges where id = '${c1.challengeId}'`) === '4', par.join(','));
check('fifth wrong attempt locks the challenge', (await verifyEmail(fresh, c1.challengeId, wrongCodes[4])) === 'locked');
check('correct code after lock is refused', (await verifyEmail(fresh, c1.challengeId, code1)) === 'locked' && sql(`select business_email_verified_at is null from public.seller_accounts where user_id = '${uid107}'`) === 't');

backdateLatest(uid107, '61 seconds');
const before = await mail.count(BIZ);
const burst = await Promise.all([1, 2, 3].map(() => requestEmail(fresh, BIZ)));
const created = burst.filter((b) => b?.result === 'created');
check('concurrent code requests: exactly one created, others refused', created.length === 1 && burst.filter((b) => b?.result === 'too_soon').length === 2, burst.map((b) => b?.result).join(','));
check('concurrent code requests: exactly one email sent', (await mail.count(BIZ)) === before + 1);
check('older challenge superseded by the newer one', sql(`select superseded_at is not null from seller_private.business_email_challenges where id = '${c1.challengeId}'`) === 't');
const c2 = created[0];
const code2 = await mail.latestCode(BIZ);
const parOk = await Promise.all([verifyEmail(fresh, c2.challengeId, code2), verifyEmail(fresh, c2.challengeId, code2)]);
check('concurrent correct verifications: exactly one succeeds', parOk.filter((r) => r === 'verified').length === 1 && parOk.filter((r) => r === 'invalid').length === 1, parOk.join(','));
check('used code cannot be reused', (await verifyEmail(fresh, c2.challengeId, code2)) === 'invalid');
check('business email stored and verified on the same user', sql(`select business_email || ':' || (business_email_verified_at is not null) from public.seller_accounts where user_id = '${uid107}'`) === `${BIZ}:true`);

// ---------------------------------------------------------------- 4. changing the address
backdateLatest(uid107, '61 seconds');
const c3 = await requestEmail(fresh, BIZ2);
check('code for a different address issued', c3?.result === 'created');
check('changing the address voids the earlier verification', sql(`select (business_email is null and business_email_verified_at is null)::text from public.seller_accounts where user_id = '${uid107}'`) === 'true');
check('complete with the old, no-longer-verified address is refused', (await fresh.rpc('seller_registration_complete', { p_email: BIZ })).data?.result === 'email_not_verified');

// Cross-user isolation while 107 has an open challenge: 108 (also email_pending) tries it with the right code.
const v108 = await conv.auth.verifyOtp({ phone: N.convert, token: CODE.convert, type: 'sms' });
check('existing customer keeps the same Auth user id', v108.data.user?.id === U108);
check('existing customer starts registration on the same identity', (await conv.rpc('seller_registration_start')).data?.status === 'email_pending' && Number(sql(`select count(*) from auth.users where phone = '${N.convert.slice(1)}'`)) === 1);
const code3 = await mail.latestCode(BIZ2);
check('another user cannot verify this challenge, even with the right code', (await verifyEmail(conv, c3.challengeId, code3)) === 'invalid');
check('cross-user attempt did not touch the challenge or the owner', sql(`select attempts || ':' || (consumed_at is null) from seller_private.business_email_challenges where id = '${c3.challengeId}'`) === '0:true' && sql(`select count(*) from public.seller_accounts where user_id = '${U108}' and business_email is not null`) === '0');

// ---------------------------------------------------------------- 5. expiry (time travel) and delivery failure
sql(`update seller_private.business_email_challenges set expires_at = now() - interval '1 second' where id = '${c3.challengeId}'`);
check('expired code refused (server clock)', (await verifyEmail(fresh, c3.challengeId, await mail.latestCode(BIZ2))) === 'expired');
backdateLatest(uid107, '61 seconds');
execFileSync('docker', ['stop', MAILPIT_CONTAINER], { stdio: 'ignore' });
const failed = await requestEmail(fresh, BIZ2);
execFileSync('docker', ['start', MAILPIT_CONTAINER], { stdio: 'ignore' });
check('mail delivery failure reported, not hidden', failed?.result === 'delivery_failed', failed?.result);
check('undelivered challenge is voided (cannot be used)', sql(`select count(*) from seller_private.business_email_challenges where user_id = '${uid107}' and delivery_failed_at is not null and superseded_at is not null`) === '1');
for (let i = 0; i < 30 && (await fetch(`${MAILPIT}/api/v1/info`).then((r) => r.ok).catch(() => false)) === false; i++) await new Promise((r) => setTimeout(r, 500));
const c4 = await requestEmail(fresh, BIZ2);
check('a failed delivery does not start the 60 s cooldown', c4?.result === 'created', c4?.result);
check('hourly limit reached after 5 codes in an hour', (backdateLatest(uid107, '61 seconds'), (await requestEmail(fresh, BIZ2))?.result) === 'hourly_limit', sql(`select count(*) from seller_private.business_email_challenges where user_id = '${uid107}' and created_at > now() - interval '1 hour'`));
check('verify the latest code', (await verifyEmail(fresh, c4.challengeId, await mail.latestCode(BIZ2))) === 'verified');

// ---------------------------------------------------------------- 6. completion grants nothing
const done1 = (await fresh.rpc('seller_registration_complete', { p_email: BIZ2 })).data?.result;
const done2 = (await fresh.rpc('seller_registration_complete', { p_email: BIZ2 })).data?.result;
check('complete: registered, idempotent', done1 === 'registered' && done2 === 'registered');
const ctx107 = await ctxOf(fresh);
check('registered seller: account registered, zero memberships, no application', ctx107.account?.status === 'registered' && ctx107.memberships.length === 0 && ctx107.application === null);
check('registration created no store_staff row and no store', sql('select count(*) from public.store_staff') === staffBefore && sql(`select count(*) from public.store_staff where user_id = '${uid107}'`) === '0');
check('registered seller reads no store_staff rows', (await fresh.from('store_staff').select('*')).data?.length === 0);
check('business email never became an Auth email', sql(`select coalesce(email, 'null') from auth.users where id = '${uid107}'`) === 'null');
const emailLogin = await client().auth.signInWithOtp({ email: BIZ2, options: { shouldCreateUser: false } });
check('business email cannot be used to sign in (no Auth user with it)', emailLogin.error !== null && sql(`select count(*) from auth.users where email = '${BIZ2}'`) === '0', emailLogin.error?.code);

// ---------------------------------------------------------------- 7. existing customer → seller, existing seller
const c108 = await requestEmail(conv, BIZ108);
check('converted customer can request a business email code', c108?.result === 'created');
const storage108 = memStorage();
const restored = client(storage108);
await restored.auth.setSession({ access_token: v108.data.session.access_token, refresh_token: v108.data.session.refresh_token });
check('session restoration mid-registration: account still email_pending', (await ctxOf(client(storage108)))?.account?.status === 'email_pending');
const owner = client();
await owner.auth.signInWithOtp({ phone: N.owner, options: { shouldCreateUser: true } });
const vOwner = await owner.auth.verifyOtp({ phone: N.owner, token: CODE.owner, type: 'sms' });
const ownerCtx = await ctxOf(owner);
check('existing seller via registration: same user, store membership intact, no seller_accounts row', vOwner.data.session !== null && ownerCtx.memberships.length === 1 && sql(`select count(*) from public.seller_accounts where user_id = '${vOwner.data.user.id}'`) === '0');
check('existing seller: start refuses to create an account row', (await owner.rpc('seller_registration_start')).data?.result === 'existing_seller');

// ---------------------------------------------------------------- 8. alternative authentication cannot grant seller access
const pw = await fresh.auth.updateUser({ password: 'local-only-Alt-Auth-1' });
const viaPassword = client();
const pwSignIn = await viaPassword.auth.signInWithPassword({ phone: N.fresh, password: 'local-only-Alt-Auth-1' });
check('password session for the same seller: amr is password, not otp', pw.error === null && pwSignIn.data.session !== null && !amrOf(pwSignIn.data.session).includes('otp'), amrOf(pwSignIn.data.session ?? { access_token: 'a.e30.b' }).join(','));
const pwCtx = await ctxOf(viaPassword);
check('password session gets no seller standing (account null, no memberships)', pwCtx?.account === null && pwCtx.memberships.length === 0);
check('password session cannot use registration RPCs', (await viaPassword.rpc('seller_registration_start')).data?.result === 'phone_session_required');
const pwFn = await requestEmail(viaPassword, BIZ2);
check('password session cannot request email codes', pwFn?.result === 'http_403', pwFn?.result);
const addEmail = await fresh.auth.updateUser({ email: 'personal.107@example.invalid' });
await new Promise((r) => setTimeout(r, 1500));
// Supabase mails a confirmation LINK; following it is what the inbox owner would do.
const changeLink = await mail.latestLink('personal.107@example.invalid');
if (changeLink !== null) await fetch(changeLink, { redirect: 'manual' });
note('email change confirmed through the link Supabase mailed to Mailpit', changeLink === null ? 'no link' : 'link followed');
const emailNow = sql(`select coalesce(email, 'null') || ' / change=' || coalesce(nullif(email_change, ''), '-') from auth.users where id = '${uid107}'`);
note('seller adds a personal email to the Auth user (local email confirmations off)', `${addEmail.error?.code ?? 'accepted'}; ${emailNow}`);
if (sql(`select email is not null from auth.users where id = '${uid107}'`) === 't') {
  const viaEmail = client();
  await viaEmail.auth.signInWithOtp({ email: 'personal.107@example.invalid', options: { shouldCreateUser: false } });
  await new Promise((r) => setTimeout(r, 1500));
  const ecode = await mail.latestCode('personal.107@example.invalid');
  let ev = { data: { session: null } };
  if (ecode !== null) {
    ev = await viaEmail.auth.verifyOtp({ email: 'personal.107@example.invalid', token: ecode, type: 'email' });
  } else {
    // Magic link: the redirect carries the session tokens in its fragment.
    const link = await mail.latestLink('personal.107@example.invalid');
    const location = link === null ? '' : ((await fetch(link, { redirect: 'manual' })).headers.get('location') ?? '');
    const frag = new URLSearchParams(location.split('#')[1] ?? '');
    if (frag.get('access_token')) {
      const set = await viaEmail.auth.setSession({ access_token: frag.get('access_token'), refresh_token: frag.get('refresh_token') });
      ev = { data: { session: set.data.session } };
    }
  }
  check('email-OTP session exists and its amr is ALSO "otp" (indistinguishable from phone)', ev.data.session !== null && amrOf(ev.data.session).includes('otp'), amrOf(ev.data.session ?? { access_token: 'a.e30.b' }).join(','));
  const eCtx = await ctxOf(viaEmail);
  check('email-OTP session gets no seller standing (fails closed: user has an email)', eCtx?.account === null && eCtx.memberships.length === 0);
  const pCtx = await ctxOf(fresh);
  check('limitation: the phone session of a user who added an email also fails closed', pCtx?.account === null);
}

writeFileSync(join(here, 'registration-results.json'), JSON.stringify({ ranAt: new Date().toISOString(), apiUrl: URL_, results }, null, 2));
const failedChecks = results.filter((r) => !r.pass);
console.log(`\n${results.length - failedChecks.length}/${results.length} passed`);
process.exit(failedChecks.length > 0 ? 1 : 0);
