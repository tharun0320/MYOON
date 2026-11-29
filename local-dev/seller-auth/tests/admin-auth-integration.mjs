import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { join } from 'node:path';
import { writeFileSync } from 'node:fs';
import {
  acceptMail, challenge, claims, client, edge, enroll, passwordLogin, rpc, sql, workdir,
} from './admin-auth-support.mjs';

const results = [];
const report = join(workdir, 'tests', 'admin-auth-results.json');
const browserChecks = process.env.MYOON_ADMIN_SCREENSHOTS === '1';
async function check(name, run) {
  try {
    const result = await run();
    results.push({ name, pass: true });
    console.log('PASS  ' + name);
    return result;
  } catch (error) {
    const detail = error.message.replace(/(token_hash=)[\w-]+/g, '$1[redacted]');
    results.push({ name, pass: false, error: detail });
    console.error('FAIL  ' + name + ' (' + detail + ')');
    throw error;
  } finally {
    writeFileSync(report, JSON.stringify({ results }, null, 2) + '\n');
  }
}
const denied = (r) => assert.ok([401, 403].includes(r.status), 'Expected a denied request, received ' + r.status + ' ' + (r.code ?? ''));
const good = (r) => {
  assert.ok(r.status >= 200 && r.status < 300, 'Expected success, received ' + r.status + ' ' + (r.code ?? JSON.stringify(r.data)));
  return r.data;
};
const expectSqlRefusal = (query) => assert.throws(() => sql(query), /Command failed/);
const roleChange = (c, user, revision, role, action = 'set_role') => rpc(c, 'admin_employee_change', {
  p_user_id: user, p_expected_revision: revision, p_role: role, p_action: action, p_reason: 'Synthetic concurrency exercise',
});
const suffix = Date.now().toString(36);
const account = (role) => ({
  email: role + '-' + suffix + '@myoon-admin.test',
  password: 'Local-test!' + randomBytes(12).toString('hex'),
});
const owner = account('super');
const officer = account('officer');
const manager = account('manager');
const unrelated = account('customer');
const testActor = async (record, kind = 'invite') => {
  const accepted = await acceptMail(record.email, record.password, kind);
  record.c = accepted.auth;
  record.hash = accepted.hash;
  good(await rpc(record.c, 'admin_login_eligible'));
};

try {
  await check('anonymous context and employee mutations are refused', async () => {
    denied(await rpc(client(), 'admin_context'));
    denied(await edge(client(), { action: 'invite', email: officer.email, role: 'verification_officer', reason: 'Anonymous negative test' }));
  });
  if (process.argv.includes('--preflight')) process.exit(0);

  await check('operator bootstraps the first synthetic Super Admin through Mailpit', async () => {
    const bootstrap = join(workdir, 'scripts', 'bootstrap-admin.mjs');
    execFileSync(process.execPath, [bootstrap, owner.email], { stdio: ['ignore', 'pipe', 'pipe'] });
    if (browserChecks) {
      const { captureMailPage } = await import('./admin-auth-browser.mjs');
      await captureMailPage(owner, 'invite');
    }
    await testActor(owner);
    owner.factor = await enroll(owner.c);
    assert.equal((await challenge(owner.c, owner.factor)).error?.code, undefined);
    owner.context = good(await rpc(owner.c, 'admin_session_start'));
    assert.equal(owner.context.role, 'super_admin');
    assert.equal(owner.context.email, owner.email);
  });

  await check('password login rejects an incorrect password and requires MFA for protected reads', async () => {
    const bad = await client().auth.signInWithPassword({ email: owner.email, password: 'wrong-password-for-synthetic-account' });
    assert.ok(bad.error);
    assert.equal(bad.data.session, null);
    const before = await passwordLogin(owner.email, owner.password);
    good(await rpc(before, 'admin_login_eligible'));
    denied(await rpc(before, 'admin_session_start'));
    denied(await rpc(before, 'admin_context'));
    await before.auth.signOut({ scope: 'local' });
  });

  await check('legacy super-admin authority and direct employee table access are absent', async () => {
    const id = owner.context.userId;
    assert.equal(sql("select count(*) from public.admin_users where user_id='" + id + "' and is_active"), '0');
    const result = await owner.c.from('admin_users').select('user_id');
    assert.ok(result.error);
    denied(await rpc(owner.c, 'admin_bind_employee_invite', { p_operation_id: id, p_user_id: id }));
  });

  await check('an ordinary customer cannot self-promote or be invited over their existing Auth identity', async () => {
    const customer = client();
    const signed = await customer.auth.signUp({ email: unrelated.email, password: unrelated.password, options: { data: { role: 'super_admin' } } });
    assert.equal(signed.error?.code, undefined);
    assert.ok(signed.data.session);
    denied(await rpc(customer, 'admin_login_eligible'));
    denied(await rpc(customer, 'admin_session_start'));
    denied(await rpc(customer, 'admin_employees_list'));
    denied(await edge(customer, { action: 'invite', email: officer.email, role: 'verification_officer', reason: 'Customer negative test' }));
    const collision = await edge(owner.c, { action: 'invite', email: unrelated.email, role: 'verification_officer', reason: 'Synthetic collision exercise' });
    assert.ok(collision.status >= 400 && collision.status < 500);
    assert.equal(sql("select count(*) from public.admin_users where employee_email='" + unrelated.email + "'"), '0');
    await customer.auth.signOut({ scope: 'local' });
  });

  await check('a real seller phone session has no employee access', async () => {
    const seller = client();
    const phone = '+919000000101';
    assert.equal((await seller.auth.signInWithOtp({ phone, options: { shouldCreateUser: false } })).error?.code, undefined);
    assert.equal((await seller.auth.verifyOtp({ phone, token: '500101', type: 'sms' })).error?.code, undefined);
    assert.ok((await rpc(seller, 'seller_context')).data?.memberships.length);
    denied(await rpc(seller, 'admin_context'));
    denied(await rpc(seller, 'admin_login_eligible'));
    await seller.auth.signOut({ scope: 'local' });
  });

  await check('Super Admin invites both separate employee roles and Mailpit tokens are single-use', async () => {
    good(await edge(owner.c, { action: 'invite', email: officer.email, role: 'verification_officer', reason: 'Synthetic Officer invitation' }));
    good(await edge(owner.c, { action: 'invite', email: manager.email, role: 'approval_manager', reason: 'Synthetic Manager invitation' }));
    await testActor(officer, 'invite');
    await testActor(manager, 'invite');
    const replay = await client().auth.verifyOtp({ token_hash: officer.hash, type: 'invite' });
    assert.ok(replay.error);
    assert.equal(replay.data.session, null);
  });

  await check('an expired pending invitation cannot open an employee session and can be replaced cleanly', async () => {
    const query = " where email='" + manager.email + "' and cancelled_at is null";
    sql("update admin_private.invitations set expires_at=now()-interval '1 hour',created_at=now()-interval '2 hours'" + query);
    denied(await rpc(manager.c, 'admin_login_eligible'));
    denied(await rpc(manager.c, 'admin_session_start'));
    const oldManagerHash = manager.hash;
    const oldManagerPassword = manager.password;
    await manager.c.auth.signOut({ scope: 'local' });

    // Super Admin issues a replacement invitation for the same intended Manager
    assert.equal((await challenge(owner.c, owner.factor)).error?.code, undefined);
    good(await edge(owner.c, { action: 'invite', email: manager.email, role: 'approval_manager', reason: 'Replacement Manager invitation after expiry' }));
    const oldSignIn = await client().auth.signInWithPassword({ email: manager.email, password: oldManagerPassword });
    assert.ok(oldSignIn.error, 'Old password from expired invitation must be rejected');

    manager.password = 'Local-replaced!' + randomBytes(12).toString('hex');
    const replaced = await acceptMail(manager.email, manager.password, 'invite', [oldManagerHash]);
    assert.notEqual(replaced.hash, oldManagerHash);
    manager.c = replaced.auth;
    manager.hash = replaced.hash;
    good(await rpc(manager.c, 'admin_login_eligible'));
  });

  await check('actual TOTP enrollment, rejection and verification yield independent role capabilities', async () => {
    officer.factor = await enroll(officer.c);
    manager.factor = await enroll(manager.c);
    assert.ok((await challenge(officer.c, officer.factor, true)).error);
    denied(await rpc(officer.c, 'admin_session_start'));
    assert.equal((await challenge(officer.c, officer.factor)).error?.code, undefined);
    assert.equal((await challenge(manager.c, manager.factor)).error?.code, undefined);
    officer.context = good(await rpc(officer.c, 'admin_session_start'));
    manager.context = good(await rpc(manager.c, 'admin_session_start'));
    assert.equal(officer.context.role, 'verification_officer');
    assert.equal(manager.context.role, 'approval_manager');
    assert.notDeepEqual(officer.context.capabilities, manager.context.capabilities);
    assert.ok(!owner.context.capabilities.includes('applications.verify'));
    assert.ok(!owner.context.capabilities.includes('applications.decide'));
    denied(await rpc(officer.c, 'admin_employees_list'));
    denied(await rpc(manager.c, 'admin_audit_log_list'));
    denied(await roleChange(officer.c, officer.context.userId, 1, 'super_admin'));
  });

  await check('signed stale MFA and token refresh cannot authorize a sensitive employee operation', async () => {
    const session = await claims(owner.c);
    const where = " where session_id='" + session.session_id + "' and authentication_method='totp'";
    const timestamp = sql('select updated_at::text from auth.mfa_amr_claims' + where);
    assert.ok(timestamp, 'Auth recorded the actual TOTP method');
    try {
      sql("update auth.mfa_amr_claims set updated_at=now()-interval '10 minutes'" + where);
      const refreshed = await owner.c.auth.refreshSession();
      assert.equal(refreshed.error?.code, undefined);
      denied(await roleChange(owner.c, officer.context.userId, 1, 'approval_manager'));
    } finally {
      sql("update auth.mfa_amr_claims set updated_at='" + timestamp + "'" + where);
    }
    assert.equal((await challenge(owner.c, owner.factor)).error?.code, undefined);
  });

  await check('idle and absolute expiry are server-enforced and an old token cannot restart its admin session', async () => {
    for (const clock of ['last_seen_at', 'expires_at']) {
      if (clock === 'expires_at') {
        manager.c = await passwordLogin(manager.email, manager.password);
        assert.equal((await challenge(manager.c, manager.factor)).error?.code, undefined);
        good(await rpc(manager.c, 'admin_session_start'));
      }
      const session = await claims(manager.c);
      const assignment = clock === 'last_seen_at'
        ? "last_seen_at=now()-interval '16 minutes',started_at=now()-interval '17 minutes'"
        : "expires_at=now()-interval '1 minute',started_at=now()-interval '8 hours 1 minute',last_seen_at=now()-interval '2 minutes'";
      sql("update admin_private.sessions set " + assignment + " where session_id='" + session.session_id + "'");
      denied(await rpc(manager.c, 'admin_context'));
      denied(await rpc(manager.c, 'admin_session_start'));
    }
  });

  await check('self-role edits and a second first-Super-Admin bootstrap are denied', async () => {
    const members = good(await rpc(owner.c, 'admin_employees_list')).employees;
    const self = members.find((item) => item.userId === owner.context.userId);
    denied(await roleChange(owner.c, self.userId, self.revision, 'approval_manager'));
    denied(await roleChange(owner.c, self.userId, self.revision, null, 'revoke'));
    expectSqlRefusal("select admin_private.reserve_bootstrap('another-" + suffix + "@myoon-admin.test');");
    assert.equal(sql("select count(*) from public.admin_users where role='super_admin' and employee_status='active'"), '1');
  });

  await check('concurrent permission changes allow one write and old tokens lose admin access', async () => {
    const members = good(await rpc(owner.c, 'admin_employees_list')).employees;
    const target = members.find((item) => item.userId === officer.context.userId);
    const attempts = await Promise.all([
      roleChange(owner.c, target.userId, target.revision, 'approval_manager'),
      roleChange(owner.c, target.userId, target.revision, 'approval_manager'),
    ]);
    assert.equal(attempts.filter((result) => result.status >= 200 && result.status < 300).length, 1);
    assert.equal(attempts.filter((result) => result.code === '40001').length, 1);
    denied(await rpc(officer.c, 'admin_context'));
    denied(await rpc(officer.c, 'admin_session_start'));
    const after = good(await rpc(owner.c, 'admin_employees_list')).employees.find((item) => item.userId === target.userId);
    good(await roleChange(owner.c, after.userId, after.revision, 'verification_officer'));
  });

  if (browserChecks) {
    await check('browser routes, local sign-in, MFA and accessibility checks', async () => {
      const { captureAdminScreens } = await import('./admin-auth-browser.mjs');
      await captureAdminScreens(owner, { suffix });
    });
  }

  await check('controlled recovery kills prior access, retires the old password and requires new TOTP', async () => {
    officer.c = await passwordLogin(officer.email, officer.password);
    assert.equal((await challenge(officer.c, officer.factor)).error?.code, undefined);
    good(await rpc(officer.c, 'admin_session_start'));
    const members = good(await rpc(owner.c, 'admin_employees_list')).employees;
    const target = members.find((item) => item.userId === officer.context.userId);
    const request = { action: 'recover', userId: target.userId, expectedRevision: target.revision, reason: 'Synthetic identity confirmed locally' };
    good(await edge(owner.c, request));
    denied(await rpc(officer.c, 'admin_context'));
    const old = await client().auth.signInWithPassword({ email: officer.email, password: officer.password });
    assert.ok(old.error);
    officer.password = 'Local-recovered!' + randomBytes(12).toString('hex');
    if (browserChecks) {
      const { captureMailPage } = await import('./admin-auth-browser.mjs');
      await captureMailPage(officer, 'recovery');
    }
    await testActor(officer, 'recovery');
    denied(await rpc(officer.c, 'admin_session_start'));
    if (browserChecks) {
      const { captureSetup } = await import('./admin-auth-browser.mjs');
      await captureSetup(officer);
    }
    officer.factor = await enroll(officer.c);
    assert.equal((await challenge(officer.c, officer.factor)).error?.code, undefined);
    assert.equal(good(await rpc(officer.c, 'admin_session_start')).role, 'verification_officer');
  });

  await check('revocation and sign-out reject existing access tokens', async () => {
    const target = good(await rpc(owner.c, 'admin_employees_list')).employees.find((item) => item.userId === officer.context.userId);
    good(await roleChange(owner.c, target.userId, target.revision, null, 'revoke'));
    denied(await rpc(officer.c, 'admin_context'));
    denied(await rpc(officer.c, 'admin_session_start'));
    const events = good(await rpc(owner.c, 'admin_audit_log_list')).events;
    assert.ok(events.length >= 5);
    expectSqlRefusal("set role service_role; update admin_private.audit_log set reason='altered'");
    expectSqlRefusal('set role service_role; delete from admin_private.audit_log');
    expectSqlRefusal('set role service_role; truncate admin_private.audit_log');
    expectSqlRefusal("update admin_private.audit_log set reason='altered'");
    expectSqlRefusal('delete from admin_private.audit_log');
    expectSqlRefusal('truncate admin_private.audit_log');
    good(await rpc(owner.c, 'admin_session_end'));
    denied(await rpc(owner.c, 'admin_context'));
    denied(await rpc(owner.c, 'admin_session_start'));
    await owner.c.auth.signOut({ scope: 'local' });
  });

  console.log('Result ' + results.length + '/' + results.length + ' real-auth checks passed');
} catch {
  process.exitCode = 1;
}

