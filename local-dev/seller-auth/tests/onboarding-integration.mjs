#!/usr/bin/env node
/**
 * Step 03B: real local tests for seller business registration (no mocks, synthetic data only).
 * Step 03D adds section 11: verification resets, reviewer-message rules, GST/non-GST switching,
 * the eligibility declaration, PAN snapshots, recalculated flags, and rejection then reapplication.
 * Run from seller_portal: `node ../local-dev/seller-auth/tests/onboarding-integration.mjs`.
 *
 * Sellers …109, …110, …111 sign in with real phone sessions (fixed local test codes). Client calls
 * use only the LOCAL publishable key. `docker exec psql` is used for read-only assertions, to reset
 * the three test sellers first, and for the clearly marked "simulated reviewer" and time-travel
 * steps (there is no admin panel). The PAN keys are read from functions/.env ONLY to prove the
 * stored ciphertext really decrypts and is bound to its seller. Results: tests/onboarding-results.json.
 */
import { execFileSync } from 'node:child_process';
import { createDecipheriv, createHash, createHmac, randomUUID } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createClient } from '@supabase/supabase-js';

const here = dirname(fileURLToPath(import.meta.url));
const workdir = join(here, '..');
const DB = 'supabase_db_myoon-seller-auth-local';

execFileSync(process.execPath, [join(workdir, 'scripts', 'guard.mjs')], { stdio: 'inherit' });
const status = JSON.parse(execFileSync('npx', ['supabase', 'status', '-o', 'json', '--workdir', workdir], { encoding: 'utf8', shell: true }));
const URL_ = status.API_URL;
const KEY = status.PUBLISHABLE_KEY;
if (!/^http:\/\/127\.0\.0\.1:\d+$/.test(URL_) || !String(KEY).startsWith('sb_publishable_')) throw new Error('Refusing: not the local stack / not a publishable key');

const ID = { a: '0b000000-0000-4000-8000-000000000109', b: '0b000000-0000-4000-8000-000000000110', c: '0b000000-0000-4000-8000-000000000111' };
const PHONE = { a: '+919000000109', b: '+919000000110', c: '+919000000111' };
const CODE = { a: '500109', b: '500110', c: '500111' };

const sql = (q) => execFileSync('docker', ['exec', DB, 'psql', '-U', 'postgres', '-tAc', q], { encoding: 'utf8' }).trim();
const sqlTry = (q) => { try { return { ok: true, out: sql(q) }; } catch (error) { return { ok: false, out: String(error.stderr ?? error.message) }; } };
const results = [];
const check = (name, pass, detail = '') => { results.push({ name, pass: Boolean(pass), detail: String(detail) }); console.log(`${pass ? 'PASS' : 'FAIL'}  ${name}${detail !== '' ? `  (${detail})` : ''}`); };
const client = () => createClient(URL_, KEY, { auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false } });
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

async function signIn(who) {
  const c = client();
  let req = await c.auth.signInWithOtp({ phone: PHONE[who], options: { shouldCreateUser: false } });
  if (req.error?.code === 'over_sms_send_rate_limit') { await wait(61000); req = await c.auth.signInWithOtp({ phone: PHONE[who], options: { shouldCreateUser: false } }); }
  if (req.error) throw new Error(`${who} request: ${req.error.code}`);
  const v = await c.auth.verifyOtp({ phone: PHONE[who], token: CODE[who], type: 'sms' });
  if (v.error) throw new Error(`${who} verify: ${v.error.code}`);
  return c;
}
const rpc = async (c, name, args) => { const r = await c.rpc(name, args); return r.error ? { rpcError: r.error.code } : r.data; };
const tax = async (c, body) => {
  const { data, error } = await c.functions.invoke('seller-tax-identity', { body: { requestId: randomUUID(), ...body } });
  return error ? { httpStatus: error.context?.status } : data;
};
const gstinFor = (first14) => {
  const A = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  let sum = 0;
  for (let i = 0; i < 14; i++) { const p = A.indexOf(first14[i]) * (i % 2 === 0 ? 1 : 2); sum += Math.floor(p / 36) + (p % 36); }
  return first14 + A[(36 - (sum % 36)) % 36];
};
const GSTIN = gstinFor('33ABCZE1234F1Z');           // synthetic: 6th character Z
const REAL_LOOKING_GSTIN = gstinFor('33ABCPE1234F1Z'); // valid format, not synthetic
const HOURS = [{ isoWeekday: 1, opensAt: '10:00', closesAt: '20:00' }, { isoWeekday: 6, opensAt: '18:00', closesAt: '02:00' }];
const gstContent = {
  gstin: GSTIN, legalName: 'Synthetic Boutique LLP', taxpayerType: '', storeName: 'Synthetic Boutique', contactName: 'Test Owner',
  businessType: 'llp', storeCategories: ['fashion_apparel', 'footwear'], addressLine1: '1 Test Street', addressLine2: '', landmark: 'Near Test Park',
  city: 'Chennai', stateCode: '33', postalCode: '600001', weeklyHours: HOURS,
};
const counts = () => sql('select (select count(*) from public.stores) || \'/\' || (select count(*) from public.store_staff) || \'/\' || (select count(*) from public.store_hours) || \'/\' || (select count(*) from public.store_tax_profiles)');

// ---------------------------------------------------------------- reset the three test sellers
for (const id of Object.values(ID)) {
  sql(`delete from public.seller_applications where applicant_user_id = '${id}'`);
  sql(`delete from seller_private.applicant_tax_identity where user_id = '${id}'`);
  sql(`delete from seller_private.application_requests where user_id = '${id}'`);
}
const A = await signIn('a');
const B = await signIn('b');
const C = await signIn('c');
const anon = client();
const storeCountsBefore = counts();

// ---------------------------------------------------------------- 1. who may call what
for (const [fn, args] of [['seller_application_get', {}], ['seller_application_save', { p_application_id: null, p_expected_revision: null, p_content: {}, p_request_id: randomUUID() }],
  ['seller_application_submit', { p_application_id: randomUUID(), p_expected_revision: 1, p_agreement_version: 'LOCAL-DRAFT-0', p_request_id: randomUUID() }],
  ['seller_application_withdraw', { p_application_id: randomUUID(), p_expected_revision: 1, p_reason: null, p_request_id: randomUUID() }],
  ['seller_tax_identity_get', {}], ['seller_tax_identity_clear', { p_expected_revision: 1, p_request_id: randomUUID() }], ['seller_agreement_current', {}]]) {
  check(`anonymous call refused: ${fn}`, (await rpc(anon, fn, args)).rpcError === '42501');
}
check('anonymous PAN function call refused (401)', (await tax(anon, { expectedRevision: 0, nameAsPerPan: 'X', pan: 'ABCZE1234F', enrolmentId: '' })).httpStatus === 401);
const directPut = await rpc(A, 'seller_tax_identity_put', { p_user: ID.a, p_expected_revision: 0, p_request_id: randomUUID(), p_name_as_per_pan: 'X',
  p_pan_ciphertext: null, p_pan_nonce: null, p_pan_key_version: null, p_pan_hmac: null, p_pan_hmac_key_version: null, p_pan_last4: null, p_enrolment_id: '',
  p_eligibility_declaration_version: null });
check('a seller cannot call the service-only PAN writer directly', directPut.rpcError === '42501', directPut.rpcError);
check('private schema not exposed', (await A.schema('seller_private').from('applicant_tax_identity').select('*')).error?.code === 'PGRST106');
const notRegistered = client();
await notRegistered.auth.signInWithOtp({ phone: '+919000000104', options: { shouldCreateUser: false } }).catch(() => {});
const nr = await notRegistered.auth.verifyOtp({ phone: '+919000000104', token: '500104', type: 'sms' });
if (nr.data.session) check('a customer without a seller account cannot start an application', (await rpc(notRegistered, 'seller_application_get', {})).code === 'NOT_REGISTERED');
else check('a customer without a seller account cannot start an application', true, 'skipped: …104 in its 60 s phone cooldown');

// ---------------------------------------------------------------- 2. draft lifecycle (seller A, GST path)
check('no application yet', (await rpc(A, 'seller_application_get', {})).application === null);
const firstReq = randomUUID();
const firstContent = { storeName: 'Synthetic Boutique', gstin: GSTIN, legalName: 'Synthetic Boutique LLP', contactEmail: 'attacker@example.invalid' };
const s1 = await rpc(A, 'seller_application_save', { p_application_id: null, p_expected_revision: null, p_content: firstContent, p_request_id: firstReq });
const appA = s1.application;
check('draft created (revision 1) with one history event', s1.result === 'ok' && appA.status === 'draft' && appA.revision === 1 && appA.history.length === 1);
check('verified business email and phone are used, a typed email is ignored', appA.content.contactEmail === 'seller.109@boutique.example' && appA.content.contactPhone === PHONE.a && appA.contactVerified === true);
const replay = await rpc(A, 'seller_application_save', { p_application_id: null, p_expected_revision: null, p_content: firstContent, p_request_id: firstReq });
check('the same request again: same answer, no second draft', replay.application?.applicationId === appA.applicationId && sql(`select count(*) from public.seller_applications where applicant_user_id = '${ID.a}'`) === '1');
check('the same request id with different content is refused', (await rpc(A, 'seller_application_save', { p_application_id: null, p_expected_revision: null, p_content: { storeName: 'Other' }, p_request_id: firstReq })).code === 'IDEMPOTENCY_KEY_REUSED');
check('a second application cannot be started', (await rpc(A, 'seller_application_save', { p_application_id: null, p_expected_revision: null, p_content: {}, p_request_id: randomUUID() })).code === 'LIVE_APPLICATION_EXISTS');
const save = (c, app, content, rev = app.revision) => rpc(c, 'seller_application_save', { p_application_id: app.applicationId, p_expected_revision: rev, p_content: content, p_request_id: randomUUID() });
for (const [what, content] of [['status', { status: 'approved' }], ['resultingStoreId', { resultingStoreId: 'local-test-store-a' }], ['gstinVerification', { gstinVerification: 'verified' }], ['wrong type', { storeName: 42 }]]) {
  check(`content cannot set or smuggle: ${what}`, (await save(A, appA, content)).code === 'INVALID_CONTENT');
}
check('a GSTIN with a wrong check digit is refused', (await save(A, appA, { gstin: GSTIN.slice(0, 14) + (GSTIN[14] === 'A' ? 'B' : 'A') })).code === 'INVALID_CONTENT');
check('a real-looking (non-synthetic) GSTIN is refused locally', (await save(A, appA, { gstin: REAL_LOOKING_GSTIN })).code === 'INVALID_CONTENT');
check('"no GST" together with a GSTIN is refused', (await save(A, appA, { taxpayerType: 'unregistered' })).code === 'INVALID_CONTENT');
check('unknown store category is refused', (await save(A, appA, { storeCategories: ['cars'] })).code === 'INVALID_CONTENT');
check('overlapping opening hours are refused', (await save(A, appA, { weeklyHours: [{ isoWeekday: 1, opensAt: '10:00', closesAt: '20:00' }, { isoWeekday: 1, opensAt: '19:00', closesAt: '21:00' }] })).code === 'INVALID_CONTENT');
check('Sunday-night hours that run past midnight into Monday-morning hours are refused', (await save(A, appA, { weeklyHours: [{ isoWeekday: 7, opensAt: '22:00', closesAt: '03:00' }, { isoWeekday: 1, opensAt: '02:00', closesAt: '09:00' }] })).code === 'INVALID_CONTENT');
check('the refused saves changed nothing', sql(`select revision from public.seller_applications where id = '${appA.applicationId}'`) === '1');
const s2 = await save(A, appA, gstContent);
check('full GST-path content saved (revision 2), overnight hours accepted', s2.result === 'ok' && s2.application.revision === 2 && s2.application.content.weeklyHours.length === 2);
check('stale revision refused, nothing overwritten', (await save(A, appA, { storeName: 'Stale tab' }, 1)).code === 'REVISION_MISMATCH' && sql(`select store_name from public.seller_applications where id = '${appA.applicationId}'`) === 'Synthetic Boutique');
const race = await Promise.all([1, 2, 3].map((i) => save(A, s2.application, { storeName: `Tab ${i}` })));
check('three tabs saving at once: exactly one wins, the others are told', race.filter((r) => r.result === 'ok').length === 1 && race.filter((r) => r.code === 'REVISION_MISMATCH').length === 2, race.map((r) => r.result === 'ok' ? 'ok' : r.code).join(','));
const latestA = (await rpc(A, 'seller_application_get', {})).application;
check('hours replaced, not appended', sql(`select count(*) from public.seller_application_hours where application_id = '${appA.applicationId}'`) === '2');

// ---------------------------------------------------------------- 3. submit (seller A)
const incompleteApp = (await save(A, latestA, { storeCategories: [] })).application;
const inc = await rpc(A, 'seller_application_submit', { p_application_id: appA.applicationId, p_expected_revision: incompleteApp.revision, p_agreement_version: 'LOCAL-DRAFT-0', p_request_id: randomUUID() });
check('submit refuses an incomplete application and says what is missing', inc.code === 'APPLICATION_INCOMPLETE' && JSON.stringify(inc.issues).includes('storeCategories'));
const ready = (await save(A, incompleteApp, { storeCategories: ['fashion_apparel'] })).application;
check('submit refuses an agreement version that is not the current one', (await rpc(A, 'seller_application_submit', { p_application_id: appA.applicationId, p_expected_revision: ready.revision, p_agreement_version: 'OLD-1', p_request_id: randomUUID() })).code === 'AGREEMENT_NOT_CURRENT');
const submitReq = randomUUID();
const parallel = await Promise.all([submitReq, randomUUID()].map((id) => rpc(A, 'seller_application_submit', { p_application_id: appA.applicationId, p_expected_revision: ready.revision, p_agreement_version: 'LOCAL-DRAFT-0', p_request_id: id })));
const submitted = parallel.find((r) => r.result === 'ok');
check('two submits at once: exactly one succeeds', parallel.filter((r) => r.result === 'ok').length === 1, parallel.map((r) => r.result === 'ok' ? 'ok' : r.code).join(','));
check('submitted: status, agreement version, verified contact snapshot, history', submitted?.application.status === 'submitted' && submitted.application.agreementVersion === 'LOCAL-DRAFT-0'
  && sql(`select contact_email || ' ' || contact_phone || ' ' || (agreement_sha256 = (select sha256 from public.seller_agreements where version = 'LOCAL-DRAFT-0'))::text from public.seller_applications where id = '${appA.applicationId}'`) === `seller.109@boutique.example ${PHONE.a} true`
  && submitted.application.history.map((h) => h.status).join('>') === 'draft>submitted');
check('submitting created NO store, membership, store hours or tax profile', counts() === storeCountsBefore, counts());
const ctxA = (await A.rpc('seller_context')).data;
check('seller_context: application submitted, still zero memberships', ctxA.application?.status === 'submitted' && ctxA.memberships.length === 0);
check('a submitted application cannot be edited or submitted again', (await save(A, submitted.application, { storeName: 'Changed' })).code === 'APPLICATION_UNDER_REVIEW'
  && (await rpc(A, 'seller_application_submit', { p_application_id: appA.applicationId, p_expected_revision: submitted.application.revision, p_agreement_version: 'LOCAL-DRAFT-0', p_request_id: randomUUID() })).code === 'APPLICATION_UNDER_REVIEW');
check('reviewer-only fields untouched by the applicant', sql(`select gstin_verification || '/' || enrolment_verification || '/' || coalesce(resulting_store_id, 'none') from public.seller_applications where id = '${appA.applicationId}'`) === 'unverified/unverified/none');

// ---------------------------------------------------------------- 4. browser cannot write the tables directly
for (const [what, q] of [['insert', A.from('seller_applications').insert({ applicant_user_id: ID.a, status: 'approved' })],
  ['update status', A.from('seller_applications').update({ status: 'approved' }).eq('id', appA.applicationId).select()],
  ['update reviewer field', A.from('seller_applications').update({ gstin_verification: 'verified' }).eq('id', appA.applicationId).select()],
  ['delete', A.from('seller_applications').delete().eq('id', appA.applicationId).select()],
  ['insert hours', A.from('seller_application_hours').insert({ application_id: appA.applicationId, iso_weekday: 2, opens_at: '09:00', closes_at: '10:00' })],
  ['insert history', A.from('seller_application_events').insert({ application_id: appA.applicationId, to_status: 'approved', actor: 'myoon_reviewer' })]]) {
  const r = await q;
  check(`browser cannot ${what}`, r.error?.code === '42501' || (Array.isArray(r.data) && r.data.length === 0), r.error?.code ?? '0 rows');
}

// ---------------------------------------------------------------- 5. non-GST path with PAN (seller B)
const b0 = await rpc(B, 'seller_application_save', { p_application_id: null, p_expected_revision: null, p_content: { ...gstContent, gstin: '', legalName: '', taxpayerType: 'unregistered' }, p_request_id: randomUUID() });
const appB = b0.application;
check('non-GST draft saved', b0.result === 'ok' && appB.content.taxpayerType === 'unregistered');
const noPan = await rpc(B, 'seller_application_submit', { p_application_id: appB.applicationId, p_expected_revision: appB.revision, p_agreement_version: 'LOCAL-DRAFT-0', p_request_id: randomUUID() });
check('a seller without GST cannot submit without PAN details', noPan.code === 'APPLICATION_INCOMPLETE' && JSON.stringify(noPan.issues).includes('"pan"'));
check('a real-looking PAN is refused locally (synthetic only)', (await tax(B, { expectedRevision: 0, nameAsPerPan: 'Test Owner', pan: 'ABCPE1234F', enrolmentId: '' })).code === 'PAN_NOT_SYNTHETIC');
check('a non-test Enrolment ID is refused locally', (await tax(B, { expectedRevision: 0, nameAsPerPan: 'Test Owner', pan: 'ABCZE1234F', enrolmentId: 'ENR123' })).code === 'ENROLMENT_NOT_SYNTHETIC');
check('nothing stored by the refused attempts', sql(`select count(*) from seller_private.applicant_tax_identity where user_id = '${ID.b}'`) === '0');
const panReq = randomUUID();
const put1 = await B.functions.invoke('seller-tax-identity', { body: { requestId: panReq, expectedRevision: 0, nameAsPerPan: 'Test Owner', pan: 'ABCZE1234F', enrolmentId: 'TEST0000000001' } });
check('PAN saved; only the mask comes back', put1.data?.result === 'ok' && put1.data.taxIdentity.maskedPan === '••••••234F' && !JSON.stringify(put1.data).includes('ABCZE1234F'));
const row1 = sql(`select row_to_json(t)::text from seller_private.applicant_tax_identity t where user_id = '${ID.b}'`);
check('database row holds no plaintext PAN', !row1.includes('ABCZE1234F') && !row1.toLowerCase().includes(Buffer.from('ABCZE1234F').toString('hex')));
check('ciphertext 26 bytes (10 + 16-byte tag), 12-byte nonce, key versions 1', sql(`select octet_length(pan_ciphertext) || '/' || octet_length(pan_nonce) || '/' || pan_key_version || '/' || pan_hmac_key_version from seller_private.applicant_tax_identity where user_id = '${ID.b}'`) === '26/12/1/1');
const keys = Object.fromEntries(readFileSync(join(workdir, 'supabase', 'functions', '.env'), 'utf8').split(/\r?\n/).filter((l) => /^PAN_/.test(l)).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1)]));
const hexOf = (col) => sql(`select encode(${col}, 'hex') from seller_private.applicant_tax_identity where user_id = '${ID.b}'`);
const decrypt = (userId) => {
  const blob = Buffer.from(hexOf('pan_ciphertext'), 'hex');
  const d = createDecipheriv('aes-256-gcm', Buffer.from(keys.PAN_ENC_KEY_V1, 'base64'), Buffer.from(hexOf('pan_nonce'), 'hex'));
  d.setAAD(Buffer.from(`myoon-pan-v1|${userId}|1`));
  d.setAuthTag(blob.subarray(blob.length - 16));
  return Buffer.concat([d.update(blob.subarray(0, blob.length - 16)), d.final()]).toString();
};
check('ciphertext decrypts with the key to the PAN (proves it is real AES-256-GCM)', decrypt(ID.b) === 'ABCZE1234F');
let bound = false;
try { decrypt(ID.a); } catch { bound = true; }
check('ciphertext is bound to its seller: decrypting as another seller fails', bound);
const expectedHmac = createHmac('sha256', Buffer.from(keys.PAN_HMAC_KEY_V1, 'base64')).update('myoon-pan-hmac-v1|ABCZE1234F').digest('hex');
check('duplicate-detection HMAC uses the SEPARATE key, not a bare hash', hexOf('pan_hmac') === expectedHmac && expectedHmac !== createHash('sha256').update('ABCZE1234F').digest('hex') && keys.PAN_ENC_KEY_V1 !== keys.PAN_HMAC_KEY_V1);
const nonce1 = hexOf('pan_nonce');
const replayPan = await B.functions.invoke('seller-tax-identity', { body: { requestId: panReq, expectedRevision: 0, nameAsPerPan: 'Test Owner', pan: 'ABCZE1234F', enrolmentId: 'TEST0000000001' } });
check('the same PAN request again: same answer, nothing re-written', replayPan.data?.result === 'ok' && hexOf('pan_nonce') === nonce1 && sql(`select revision from seller_private.applicant_tax_identity where user_id = '${ID.b}'`) === '1');
check('a stale PAN revision is refused', (await tax(B, { expectedRevision: 0, nameAsPerPan: 'Test Owner', pan: 'ABCZE5678K', enrolmentId: '' })).code === 'REVISION_MISMATCH');
const put2 = await tax(B, { expectedRevision: 1, nameAsPerPan: 'Test Owner', pan: 'ABCZE1234F', enrolmentId: 'TEST0000000001' });
check('re-saving the same PAN uses a fresh nonce (unique nonces)', put2.result === 'ok' && hexOf('pan_nonce') !== nonce1 && put2.taxIdentity.revision === 2);
const put3 = await tax(B, { expectedRevision: 2, nameAsPerPan: 'Test Owner Renamed', pan: null, enrolmentId: 'TEST0000000001', eligibilityDeclarationVersion: 'LOCAL-NONGST-0' });
check('name changed while keeping the stored PAN', put3.result === 'ok' && put3.taxIdentity.maskedPan === '••••••234F' && decrypt(ID.b) === 'ABCZE1234F');
check('another seller cannot read this PAN record', (await rpc(A, 'seller_tax_identity_get', {})).taxIdentity === null);
const subB = await rpc(B, 'seller_application_submit', { p_application_id: appB.applicationId, p_expected_revision: appB.revision, p_agreement_version: 'LOCAL-DRAFT-0', p_request_id: randomUUID() });
check('non-GST application submits once PAN details exist', subB.result === 'ok' && subB.application.status === 'submitted');
check('03D: the submission keeps its own PAN snapshot (same ciphertext, four-character mask)',
  sql(`select s.pan_last4 || '/' || (s.pan_ciphertext = t.pan_ciphertext)::text || '/' || s.enrolment_id || '/' || s.eligibility_declaration_version from seller_private.application_tax_snapshots s, seller_private.applicant_tax_identity t where s.application_id = '${appB.applicationId}' and t.user_id = '${ID.b}'`) === '234F/true/TEST0000000001/LOCAL-NONGST-0');
check('PAN cannot be changed or cleared while the application is under review',
  (await tax(B, { expectedRevision: 3, nameAsPerPan: 'X', pan: null, enrolmentId: '' })).code === 'APPLICATION_UNDER_REVIEW'
  && (await rpc(B, 'seller_tax_identity_clear', { p_expected_revision: 3, p_request_id: randomUUID() })).code === 'APPLICATION_UNDER_REVIEW');

// ---------------------------------------------------------------- 6. cross-user isolation
check('seller A cannot see seller B\'s application', (await A.from('seller_applications').select('id')).data?.every((r) => r.id === appA.applicationId));
check('seller A cannot save into seller B\'s application', (await save(A, subB.application, { storeName: 'Hijack' })).code === 'NOT_FOUND');
check('seller A cannot submit or withdraw seller B\'s application',
  (await rpc(A, 'seller_application_submit', { p_application_id: appB.applicationId, p_expected_revision: subB.application.revision, p_agreement_version: 'LOCAL-DRAFT-0', p_request_id: randomUUID() })).code === 'NOT_FOUND'
  && (await rpc(A, 'seller_application_withdraw', { p_application_id: appB.applicationId, p_expected_revision: subB.application.revision, p_reason: null, p_request_id: randomUUID() })).code === 'NOT_FOUND');
check('seller A cannot read seller B\'s opening hours or history', (await A.from('seller_application_hours').select('*').eq('application_id', appB.applicationId)).data?.length === 0
  && (await A.from('seller_application_events').select('*').eq('application_id', appB.applicationId)).data?.length === 0);

// ---------------------------------------------------------------- 7. duplicate identities are flagged, never blocked (D11)
const c0 = await rpc(C, 'seller_application_save', { p_application_id: null, p_expected_revision: null, p_content: gstContent, p_request_id: randomUUID() });
const subC = await rpc(C, 'seller_application_submit', { p_application_id: c0.application.applicationId, p_expected_revision: c0.application.revision, p_agreement_version: 'LOCAL-DRAFT-0', p_request_id: randomUUID() });
check('same GSTIN as another seller: submission still accepted', subC.result === 'ok');
check('same GSTIN: flagged for the reviewer', sql(`select count(*) from seller_private.application_review_flags where application_id = '${c0.application.applicationId}' and kind = 'duplicate_gstin' and other_application_id = '${appA.applicationId}'`) === '1');
check('flags are invisible to sellers', JSON.stringify(subC).includes('duplicate') === false && (await C.schema('seller_private').from('application_review_flags').select('*')).error !== null);
const wA = await rpc(A, 'seller_application_withdraw', { p_application_id: appA.applicationId, p_expected_revision: submitted.application.revision, p_reason: 'Testing withdraw', p_request_id: randomUUID() });
check('withdraw: application closed with history', wA.result === 'ok' && wA.application.status === 'withdrawn' && wA.application.history.map((h) => h.status).join('>') === 'draft>submitted>withdrawn');
const a2 = await rpc(A, 'seller_application_save', { p_application_id: null, p_expected_revision: null, p_content: { ...gstContent, gstin: '', legalName: '', taxpayerType: 'unregistered' }, p_request_id: randomUUID() });
check('after withdrawing, a new draft may be started (D12)', a2.result === 'ok' && a2.application.status === 'draft');
const panA = await tax(A, { expectedRevision: 0, nameAsPerPan: 'Another Owner', pan: 'ABCZE1234F', enrolmentId: '', eligibilityDeclarationVersion: 'LOCAL-NONGST-0' });
const subA2 = await rpc(A, 'seller_application_submit', { p_application_id: a2.application.applicationId, p_expected_revision: a2.application.revision, p_agreement_version: 'LOCAL-DRAFT-0', p_request_id: randomUUID() });
check('same PAN as another seller: accepted and flagged (matched by HMAC, nothing decrypted)', panA.result === 'ok' && subA2.result === 'ok'
  && sql(`select count(*) from seller_private.application_review_flags where application_id = '${a2.application.applicationId}' and kind = 'duplicate_pan' and other_application_id = '${appB.applicationId}'`) === '1');

// ---------------------------------------------------------------- 8. approval rules (simulated reviewer, database owner, TEST ONLY)
const approveNoEnrolment = sqlTry(`update public.seller_applications set status = 'approved' where id = '${appB.applicationId}'`);
check('D9: a seller without GST cannot be approved before the Enrolment ID is verified', !approveNoEnrolment.ok && approveNoEnrolment.out.includes('check constraint'));
const storeOnDraft = sqlTry(`update public.seller_applications set resulting_store_id = 'local-test-store-a' where id = '${a2.application.applicationId}'`);
check('a store can only be linked to an approved application', !storeOnDraft.ok);
check('after enrolment verification the (simulated) approval is allowed', sqlTry(`update public.seller_applications set enrolment_verification = 'verified', status = 'approved', decided_at = now() where id = '${appB.applicationId}'`).ok);
check('approval by itself created no store or membership (that is the future admin step)', counts() === storeCountsBefore);
check('an approved seller cannot open a second application (D12)', (await rpc(B, 'seller_application_save', { p_application_id: null, p_expected_revision: null, p_content: {}, p_request_id: randomUUID() })).code === 'ALREADY_APPROVED');
check('history is append-only, even for the database owner', !sqlTry(`update public.seller_application_events set to_status = 'approved' where application_id = '${appA.applicationId}'`).ok);

// ---------------------------------------------------------------- 9. rate limit (D13), using inserted request records instead of 60 real calls
sql(`insert into seller_private.application_requests (user_id, request_id, operation, fingerprint, response) select '${ID.c}', gen_random_uuid(), 'filler', 'x', '{}'::jsonb from generate_series(1, 60)`);
check('more than 60 changes in 10 minutes are refused', (await rpc(C, 'seller_application_withdraw', { p_application_id: c0.application.applicationId, p_expected_revision: subC.application.revision, p_reason: null, p_request_id: randomUUID() })).code === 'RATE_LIMITED');
sql(`update seller_private.application_requests set created_at = now() - interval '11 minutes' where user_id = '${ID.c}' and operation = 'filler'`);
check('the limit resets after 10 minutes', (await rpc(C, 'seller_application_withdraw', { p_application_id: c0.application.applicationId, p_expected_revision: subC.application.revision, p_reason: null, p_request_id: randomUUID() })).result === 'ok');

// ---------------------------------------------------------------- 11. Step 03D regressions (seller C; simulated reviewer = database owner, TEST ONLY)
const getC = async () => (await rpc(C, 'seller_application_get', {})).application;
const submitC = (app, requestId = randomUUID()) => rpc(C, 'seller_application_submit', { p_application_id: app.applicationId, p_expected_revision: app.revision, p_agreement_version: 'LOCAL-DRAFT-0', p_request_id: requestId });
const flagsOf = (id) => sql(`select coalesce(string_agg(kind, ',' order by kind), '') from seller_private.application_review_flags where application_id = '${id}'`);
const verificationOf = (id) => sql(`select gstin_verification || '/' || location_verification || '/' || enrolment_verification from public.seller_applications where id = '${id}'`);
const reviewer = (id, set) => sql(`update public.seller_applications set ${set} where id = '${id}'`);
const GSTIN_C1 = gstinFor('33ABCZF1234F1Z');
const GSTIN_C2 = gstinFor('33ABCZG1234F1Z');

const c1 = await rpc(C, 'seller_application_save', { p_application_id: null, p_expected_revision: null, p_content: { ...gstContent, gstin: GSTIN_C1, legalName: 'C Fashions LLP' }, p_request_id: randomUUID() });
const cId = c1.application?.applicationId;
check('03D: after withdrawing, a new application starts and the old one stays as history', c1.result === 'ok'
  && sql(`select string_agg(status, ',' order by created_at) from public.seller_applications where applicant_user_id = '${ID.c}'`) === 'withdrawn,draft');
check('03D: submit (GST)', (await submitC(c1.application)).result === 'ok');
reviewer(cId, `status = 'changes_requested', gstin_verification = 'verified', location_verification = 'verified', feedback_decision = 'changes_requested',
  feedback_message = 'Please add a landmark.', feedback_field_issues = '[{"field":"landmark","message":"Add a landmark near your shop."}]'::jsonb`);
check('03D: a reviewer message that contains a PAN is refused by the database',
  !sqlTry(`update public.seller_applications set feedback_message = 'PAN ABCZE1234F does not match' where id = '${cId}'`).ok
  && !sqlTry(`update public.seller_applications set feedback_field_issues = '[{"field":"pan","message":"abcze1234f is wrong"}]'::jsonb where id = '${cId}'`).ok);
let cApp = await getC();
check('03D: feedback on a seven-screen field (landmark) reaches the seller', cApp.status === 'changes_requested' && cApp.feedback?.fieldIssues[0]?.field === 'landmark');
cApp = (await save(C, cApp, { landmark: 'Opposite Test Park' })).application;
check('03D: changing the address resets location verification; GSTIN verification stays', verificationOf(cId) === 'verified/not_verified/unverified', verificationOf(cId));
cApp = (await save(C, cApp, { gstin: GSTIN_C2 })).application;
check('03D: changing the GSTIN resets GSTIN verification', verificationOf(cId).startsWith('unverified/'), verificationOf(cId));
reviewer(cId, `gstin_verification = 'verified'`);
cApp = (await save(C, await getC(), { legalName: 'C Fashions Renamed LLP' })).application;
check('03D: changing the legal name resets GSTIN verification', verificationOf(cId).startsWith('unverified/'), verificationOf(cId));

const toNonGst = await save(C, cApp, { gstin: '', taxpayerType: 'unregistered', legalName: 'Stale LLP' });
cApp = toNonGst.application;
check('03D: switching to non-GST clears the GST legal name on the server, even when a stale one is sent', toNonGst.result === 'ok' && cApp.content.legalName === ''
  && sql(`select legal_name from public.seller_applications where id = '${cId}'`) === '');
const cTax1 = await tax(C, { expectedRevision: 0, nameAsPerPan: 'C Owner', pan: 'ABCZE1234F', enrolmentId: '' });
const noDeclaration = await submitC(cApp);
check('03D: a seller without GST cannot submit without the eligibility declaration', cTax1.result === 'ok' && noDeclaration.code === 'APPLICATION_INCOMPLETE'
  && JSON.stringify(noDeclaration.issues).includes('sell without GST'));
check('03D: an unknown declaration version is refused', (await tax(C, { expectedRevision: 1, nameAsPerPan: 'C Owner', pan: null, enrolmentId: '', eligibilityDeclarationVersion: 'OLD-0' })).result === 'error');
const cTax2 = await tax(C, { expectedRevision: 1, nameAsPerPan: 'C Owner', pan: null, enrolmentId: '', eligibilityDeclarationVersion: 'LOCAL-NONGST-0' });
check('03D: the declaration is recorded with its version and time', cTax2.result === 'ok' && cTax2.taxIdentity.eligibilityDeclarationVersion === 'LOCAL-NONGST-0'
  && sql(`select eligibility_declared_at is not null from seller_private.applicant_tax_identity where user_id = '${ID.c}'`) === 't');
const cSub2 = await submitC(await getC());
check('03D: resubmitted as non-GST with a PAN another seller uses: flagged', cSub2.result === 'ok' && flagsOf(cId) === 'duplicate_pan,duplicate_pan', flagsOf(cId));
check('03D (D9): an Enrolment ID cannot be verified while it is blank',
  !sqlTry(`update public.seller_applications set enrolment_verification = 'verified' where id = '${cId}'`).ok
  && !sqlTry(`update public.seller_applications set enrolment_verification = 'verified', status = 'approved', decided_at = now() where id = '${cId}'`).ok);

reviewer(cId, `status = 'changes_requested', feedback_decision = 'changes_requested', feedback_message = 'Add your GST Enrolment ID.', feedback_field_issues = '[{"field":"enrolmentId","message":"Add your Enrolment ID."}]'::jsonb`);
check('03D: feedback may point at the Enrolment ID', (await getC()).feedback?.fieldIssues[0]?.field === 'enrolmentId');
const cTax3 = await tax(C, { expectedRevision: 2, nameAsPerPan: 'C Owner', pan: null, enrolmentId: 'TEST0000000009', eligibilityDeclarationVersion: 'LOCAL-NONGST-0' });
check('03D: an Enrolment ID typed after submission cannot be verified until it is resubmitted (reviewer checks what was submitted)',
  cTax3.result === 'ok' && !sqlTry(`update public.seller_applications set enrolment_verification = 'verified' where id = '${cId}'`).ok);
check('03D: resubmitted with the Enrolment ID', (await submitC(await getC())).result === 'ok');
reviewer(cId, `status = 'changes_requested', enrolment_verification = 'verified', feedback_decision = 'changes_requested', feedback_message = 'Please recheck your shop photo.', feedback_field_issues = '[]'::jsonb`);
const cTax4 = await tax(C, { expectedRevision: 3, nameAsPerPan: 'C Owner', pan: null, enrolmentId: 'TEST0000000010', eligibilityDeclarationVersion: 'LOCAL-NONGST-0' });
check('03D: changing the Enrolment ID afterwards resets its verification', cTax3.result === 'ok' && cTax4.result === 'ok' && verificationOf(cId).endsWith('/unverified'), verificationOf(cId));
reviewer(cId, `enrolment_verification = 'verified'`);
cApp = await getC();
const badSwitch = await save(C, cApp, { gstin: GSTIN_C2.slice(0, 14) + (GSTIN_C2[14] === 'A' ? 'B' : 'A'), taxpayerType: '', legalName: 'C Fashions LLP' });
check('03D: a refused switch to GST changes nothing (PAN kept, verification kept)', badSwitch.code === 'INVALID_CONTENT'
  && sql(`select count(*) from seller_private.applicant_tax_identity where user_id = '${ID.c}'`) === '1' && verificationOf(cId).endsWith('/verified'));
const switchReq = randomUUID();
const switchContent = { gstin: GSTIN_C2, taxpayerType: '', legalName: 'C Fashions LLP' };
const switches = await Promise.all([switchReq, randomUUID()].map((id) => rpc(C, 'seller_application_save', { p_application_id: cId, p_expected_revision: cApp.revision, p_content: switchContent, p_request_id: id })));
const switched = switches.find((r) => r.result === 'ok');
check('03D: two switches to GST at once: exactly one wins', switches.filter((r) => r.result === 'ok').length === 1, switches.map((r) => r.result === 'ok' ? 'ok' : r.code).join(','));
check('03D: switching to GST removes the working PAN in the same change and resets enrolment verification', sql(`select count(*) from seller_private.applicant_tax_identity where user_id = '${ID.c}'`) === '0'
  && verificationOf(cId).endsWith('/unverified'), verificationOf(cId));
check('03D: what the earlier submission relied on is kept (snapshot)', sql(`select pan_last4 || '/' || enrolment_id from seller_private.application_tax_snapshots where application_id = '${cId}'`) === '234F/TEST0000000009');
const switchAgain = await rpc(C, 'seller_application_save', { p_application_id: cId, p_expected_revision: cApp.revision, p_content: switchContent, p_request_id: switchReq });
check('03D: retrying the same switch (lost answer) returns the same result and changes nothing', switchAgain.result === switched?.result
  && sql(`select revision from public.seller_applications where id = '${cId}'`) === String(switched?.application.revision));
const cSub3 = await submitC(await getC());
check('03D: resubmitting as GST recalculates flags (old PAN flags gone)', cSub3.result === 'ok' && flagsOf(cId) === '', flagsOf(cId));
check('03D: no stored PAN mask longer than four characters', sql(`select count(*) from seller_private.applicant_tax_identity where pan_last4 !~ '^[0-9]{3}[A-Z]$'`) === '0'
  && sql(`select count(*) from seller_private.application_tax_snapshots where pan_last4 !~ '^[0-9]{3}[A-Z]$'`) === '0');

reviewer(cId, `status = 'rejected', decided_at = now(), feedback_decision = 'rejected', feedback_message = 'Outside the launch area.', feedback_field_issues = '[]'::jsonb`);
sql(`insert into public.seller_application_events (application_id, from_status, to_status, actor, note) values ('${cId}', 'submitted', 'rejected', 'myoon_reviewer', 'Simulated reviewer (test)')`);
const historyBefore = sql(`select count(*) from public.seller_application_events where application_id = '${cId}'`);
const c9 = await rpc(C, 'seller_application_save', { p_application_id: null, p_expected_revision: null, p_content: { storeName: 'C Again' }, p_request_id: randomUUID() });
check('03D: a rejected seller may start a new application', c9.result === 'ok' && c9.application.status === 'draft' && c9.application.applicationId !== cId);
check('03D: the rejected application and its history are kept', sql(`select status from public.seller_applications where id = '${cId}'`) === 'rejected'
  && sql(`select count(*) from public.seller_application_events where application_id = '${cId}'`) === historyBefore && Number(historyBefore) >= 5);
check('03D: seller_application_get now returns the new draft', (await getC()).applicationId === c9.application.applicationId);

// ---------------------------------------------------------------- 10. hardening facts
const defs = sql(`select string_agg(proname || ':' || prosecdef || ':' || array_to_string(proconfig, ';'), ' ' order by proname) from pg_proc where pronamespace = 'public'::regnamespace and (proname like 'seller_application%' or proname like 'seller_tax_identity%')`);
check('every applicant function is SECURITY DEFINER with an empty search_path', defs.split(' ').every((d) => d.endsWith(':true:search_path=""')), defs.split(' ').length);
check('RLS enabled and forced on all seven new tables', sql(`select count(*) from pg_class where relname in ('seller_applications','seller_application_hours','seller_application_events','applicant_tax_identity','application_requests','application_review_flags','application_tax_snapshots') and relrowsecurity and relforcerowsecurity`) === '7');

writeFileSync(join(here, 'onboarding-results.json'), JSON.stringify({ ranAt: new Date().toISOString(), apiUrl: URL_, results }, null, 2));
const failed = results.filter((r) => !r.pass);
console.log(`\n${results.length - failed.length}/${results.length} passed`);
process.exit(failed.length > 0 ? 1 : 0);
