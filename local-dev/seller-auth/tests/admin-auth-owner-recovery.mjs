import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { join } from 'node:path';
import {
  acceptMail, challenge, claims, client, edge, enroll, mailLink, publicKey, rpc, sql, workdir,
} from './admin-auth-support.mjs';
import { verifySeparateBrowserSessions } from './admin-seller-session-isolation.mjs';

const results = [];
async function check(name, run) {
  try {
    const out = await run();
    results.push({ name, pass: true });
    console.log('PASS  ' + name);
    return out;
  } catch (error) {
    const detail = error.message.replace(/(token_hash=)[\w-]+/g, '$1[redacted]');
    results.push({ name, pass: false, error: detail });
    console.error('FAIL  ' + name + ' (' + detail + ')');
    throw error;
  }
}

const denied = (r) => assert.ok([401, 403].includes(r.status), 'Expected 401/403, got ' + r.status + ' ' + (r.code ?? '') + ' ' + (r.message ?? ''));
const good = (r) => {
  assert.ok(r.status >= 200 && r.status < 300, 'Expected 2xx, got ' + r.status + ' ' + (r.code ?? JSON.stringify(r.data)));
  return r.data;
};

const script = join(workdir, 'scripts', 'bootstrap-admin.mjs');
const suffix = Date.now().toString(36);
const ownerEmail = sql("select employee_email from public.admin_users where role = 'super_admin' and employee_status = 'active'");
assert.match(ownerEmail, /^[a-z0-9-]+@myoon-admin[.]test$/, 'Exactly one synthetic Super Admin is active');

const managerEmail = sql("select employee_email from public.admin_users where role = 'approval_manager' and employee_status = 'active' limit 1");
const revokedEmployees = [];
let ownerClient;
let ownerPassword;
let ownerFactor;

try {
  await check('unauthorized operator recovery attempts are refused', async () => {
    for (const badEmail of ['unknown-owner-' + suffix + '@myoon-admin.test', managerEmail].filter(Boolean)) {
      const attempt = spawnSync(process.execPath, [script, '--recover', badEmail, 'Unauthorized recovery probe'], {
        encoding: 'utf8',
      });
      assert.notEqual(attempt.status, 0, 'Must refuse --recover for ' + badEmail);
    }
    assert.equal(sql("select employee_status from public.admin_users where employee_email = '" + ownerEmail + "'"), 'active');
  });

  await check('sole Super Admin completes first Mailpit recovery with mandatory new TOTP and audit trail', async () => {
    execFileSync(process.execPath, [script, '--recover', ownerEmail, 'Verified synthetic owner in local recovery test'], {
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    assert.equal(sql("select employee_status from public.admin_users where employee_email = '" + ownerEmail + "'"), 'recovery_pending');
    ownerPassword = 'Owner-recovered-1!' + randomBytes(12).toString('hex');
    const accepted = await acceptMail(ownerEmail, ownerPassword, 'recovery');
    ownerClient = accepted.auth;
    ownerClient._lastRecoveryHash = accepted.hash;
    // aal1 cannot open an admin session before TOTP enrollment and verification
    assert.equal((await rpc(ownerClient, 'admin_session_start')).code, '42501');
    ownerFactor = await enroll(ownerClient);
    assert.equal((await challenge(ownerClient, ownerFactor)).error?.code, undefined);
    const ctx = good(await rpc(ownerClient, 'admin_session_start'));
    assert.equal(ctx.role, 'super_admin');
    const events = good(await rpc(ownerClient, 'admin_audit_log_list')).events;
    assert.ok(events.some((event) => event.action === 'owner_recovery_started' && event.actorUserId === null));
    assert.ok(events.some((event) => event.action === 'employee_recovered' && event.actorRole === 'super_admin'));
  });

  await check('unapproved direct Auth password recovery cannot overwrite an active employee password', async () => {
    const preLink = await fetch('http://127.0.0.1:54321/auth/v1/recover?redirect_to=' + encodeURIComponent('http://localhost:5175/recover-account'), {
      method: 'POST',
      headers: {
        apikey: publicKey,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ email: ownerEmail }),
    });
    assert.equal(preLink.ok, true);
    const link = await mailLink(ownerEmail, '/recover-account', [ownerClient._lastRecoveryHash]);
    const unauthorizedHash = link.searchParams.get('token_hash');
    const rogue = client();
    const verified = await rogue.auth.verifyOtp({ token_hash: unauthorizedHash, type: 'recovery' });
    assert.equal(verified.error?.code, undefined);
    const updateAttempt = await rogue.auth.updateUser({ password: 'Rogue-password!' + randomBytes(10).toString('hex') });
    assert.ok(updateAttempt.error, 'Trigger must refuse password change on an active employee outside recovery_pending');
    await rogue.auth.signOut({ scope: 'local' });
    ownerClient._lastRecoveryHash = unauthorizedHash;
  });

  await check('controlled sole-Super-Admin recovery immediately revokes live pre-recovery session, old password, and old TOTP', async () => {
    // Ensure ownerClient is live before recovery
    assert.equal(good(await rpc(ownerClient, 'admin_context')).role, 'super_admin');
    const priorClient = ownerClient;
    const priorPassword = ownerPassword;
    const priorHash = ownerClient._lastRecoveryHash;

    execFileSync(process.execPath, [script, '--recover', ownerEmail, 'Second synthetic owner recovery killing live session'], {
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    // Live pre-recovery session token and old password must immediately fail
    denied(await rpc(priorClient, 'admin_context'));
    denied(await rpc(priorClient, 'admin_session_start'));
    const oldLogin = await client().auth.signInWithPassword({ email: ownerEmail, password: priorPassword });
    assert.ok(oldLogin.error, 'Prior password must be retired immediately on recovery');

    ownerPassword = 'Owner-recovered-2!' + randomBytes(12).toString('hex');
    const accepted = await acceptMail(ownerEmail, ownerPassword, 'recovery', [priorHash]);
    ownerClient = accepted.auth;
    assert.equal((await rpc(ownerClient, 'admin_session_start')).code, '42501');
    ownerFactor = await enroll(ownerClient);
    assert.equal((await challenge(ownerClient, ownerFactor)).error?.code, undefined);
    assert.equal(good(await rpc(ownerClient, 'admin_session_start')).role, 'super_admin');
    assert.equal(sql("select count(*) from public.admin_users where role = 'super_admin' and employee_status = 'active'"), '1');
  });

  await check('refreshed stale TOTP is denied specifically as MFA_FRESH_REQUIRED', async () => {
    const session = await claims(ownerClient);
    const where = " where session_id='" + session.session_id + "' and authentication_method='totp'";
    const originalTimestamp = sql('select updated_at::text from auth.mfa_amr_claims' + where);
    const factorWhere = " where id='" + ownerFactor.id + "'";
    const originalFactor = sql('select created_at::text from auth.mfa_factors' + factorWhere);
    try {
      sql("update auth.mfa_factors set created_at=now()-interval '7 minutes'" + factorWhere);
      sql("update auth.mfa_amr_claims set updated_at=now()-interval '6 minutes'" + where);
      assert.equal((await ownerClient.auth.refreshSession()).error?.code, undefined);
      assert.equal(good(await rpc(ownerClient, 'admin_context')).role, 'super_admin');
      const deniedStepUp = await rpc(ownerClient, 'admin_reserve_employee_invite', {
        p_email: 'unused-testing-invitation@myoon-admin.test',
        p_role: 'verification_officer',
        p_reason: 'Verify that old MFA is refused',
      });
      assert.equal(deniedStepUp.message, 'MFA_FRESH_REQUIRED');
    } finally {
      sql("update auth.mfa_amr_claims set updated_at='" + originalTimestamp + "'" + where);
      sql("update auth.mfa_factors set created_at='" + originalFactor + "'" + factorWhere);
    }
    assert.equal((await ownerClient.auth.refreshSession()).error?.code, undefined);
    assert.equal((await challenge(ownerClient, ownerFactor)).error?.code, undefined);
  });

  await check('expired unclicked employee invitation is replaced via Mailpit while old link is permanently rejected', async () => {
    const empEmail = 'expired-unclicked-' + suffix + '@myoon-admin.test';
    good(await edge(ownerClient, {
      action: 'invite', email: empEmail, role: 'verification_officer', reason: 'Initial invite before expiry',
    }));
    const link1 = await mailLink(empEmail, '/accept-invite');
    const hash1 = link1.searchParams.get('token_hash');
    assert.ok(hash1);

    // Expire invitation 1 in DB
    sql("update admin_private.invitations set expires_at = now() - interval '10 minutes' where email = '" + empEmail + "' and cancelled_at is null");

    // Replacement invitation for the same intended employee (with fresh MFA) succeeds
    assert.equal((await challenge(ownerClient, ownerFactor)).error?.code, undefined);
    good(await edge(ownerClient, {
      action: 'invite', email: empEmail, role: 'approval_manager', reason: 'Replacement invite after expiry',
    }));

    // Old link 1 must be completely rejected by GoTrue
    const replayOld = await client().auth.verifyOtp({ token_hash: hash1, type: 'invite' });
    assert.ok(replayOld.error, 'Old expired invitation link must fail in GoTrue');
    assert.equal(replayOld.data.session, null);

    // Replacement link 2 works strictly for empEmail
    const empPassword = 'Replaced-emp-1!' + randomBytes(12).toString('hex');
    const accepted2 = await acceptMail(empEmail, empPassword, 'invite', [hash1]);
    assert.notEqual(accepted2.hash, hash1);
    const empFactor = await enroll(accepted2.auth);
    assert.equal((await challenge(accepted2.auth, empFactor)).error?.code, undefined);
    const empCtx = good(await rpc(accepted2.auth, 'admin_session_start'));
    assert.equal(empCtx.email, empEmail);
    assert.equal(empCtx.role, 'approval_manager');
    assert.equal(sql("select count(*) from public.admin_users where employee_email = '" + empEmail + "'"), '1');
    const events = good(await rpc(ownerClient, 'admin_audit_log_list')).events;
    assert.ok(events.some((event) => event.action === 'employee_invite_expired'));
    await rpc(accepted2.auth, 'admin_session_end');
    await accepted2.auth.auth.signOut({ scope: 'local' });
    revokedEmployees.push(empCtx.userId);
  });

  await check('expired partially-accepted invitation (password set before TOTP) retires old password on replacement', async () => {
    const empEmail = 'expired-partial-' + suffix + '@myoon-admin.test';
    assert.equal((await challenge(ownerClient, ownerFactor)).error?.code, undefined);
    good(await edge(ownerClient, {
      action: 'invite', email: empEmail, role: 'verification_officer', reason: 'Partial setup before expiry',
    }));
    const oldPassword = 'Old-partial-pass!' + randomBytes(12).toString('hex');
    const accepted1 = await acceptMail(empEmail, oldPassword, 'invite');
    // Employee did NOT enroll/verify TOTP; now invite expires
    sql("update admin_private.invitations set expires_at = now() - interval '10 minutes' where email = '" + empEmail + "' and cancelled_at is null");
    denied(await rpc(accepted1.auth, 'admin_login_eligible'));
    denied(await rpc(accepted1.auth, 'admin_session_start'));
    await accepted1.auth.auth.signOut({ scope: 'local' });

    // Super Admin sends replacement invitation
    assert.equal((await challenge(ownerClient, ownerFactor)).error?.code, undefined);
    good(await edge(ownerClient, {
      action: 'invite', email: empEmail, role: 'verification_officer', reason: 'Replacement after abandoned TOTP',
    }));

    // Old password from expired invite must be retired
    const staleSignIn = await client().auth.signInWithPassword({ email: empEmail, password: oldPassword });
    assert.ok(staleSignIn.error, 'Old password from expired unconsumed invite must be rejected');

    // Replacement link completes activation cleanly
    const newPassword = 'New-partial-pass!' + randomBytes(12).toString('hex');
    const accepted2 = await acceptMail(empEmail, newPassword, 'invite', [accepted1.hash]);
    const empFactor = await enroll(accepted2.auth);
    assert.equal((await challenge(accepted2.auth, empFactor)).error?.code, undefined);
    const empCtx = good(await rpc(accepted2.auth, 'admin_session_start'));
    assert.equal(empCtx.role, 'verification_officer');
    assert.equal(sql("select count(*) from public.admin_users where employee_email = '" + empEmail + "'"), '1');
    await rpc(accepted2.auth, 'admin_session_end');
    await accepted2.auth.auth.signOut({ scope: 'local' });
    revokedEmployees.push(empCtx.userId);
  });

  await check('partial Auth/DB failure (unbound invitation) recovers cleanly both while pending and after expiry', async () => {
    // 1. Reserve without calling bind_invite, then retry via Edge Function while still pending
    const pendingRetryEmail = 'partial-pending-' + suffix + '@myoon-admin.test';
    assert.equal((await challenge(ownerClient, ownerFactor)).error?.code, undefined);
    const reserved = good(await rpc(ownerClient, 'admin_reserve_employee_invite', {
      p_email: pendingRetryEmail, p_role: 'verification_officer', p_reason: 'Simulated partial reservation failure',
    }));
    assert.equal(reserved.userId, null);
    // Retrying via Edge Function reconciles the pending reservation and delivers+binds
    good(await edge(ownerClient, {
      action: 'invite', email: pendingRetryEmail, role: 'verification_officer', reason: 'Simulated partial reservation failure',
    }));
    const pendingUid = sql("select user_id from public.admin_users where employee_email = '" + pendingRetryEmail + "'");
    assert.ok(pendingUid, 'Retry must bind the pending reservation');
    revokedEmployees.push(pendingUid);

    // 2. Reserve + simulate Auth user created without binding, then expire, then replace via Edge Function
    const expiredUnboundEmail = 'partial-expired-' + suffix + '@myoon-admin.test';
    const reserved2 = good(await rpc(ownerClient, 'admin_reserve_employee_invite', {
      p_email: expiredUnboundEmail, p_role: 'verification_officer', p_reason: 'Unbound before expiry',
    }));
    assert.equal(reserved2.userId, null);
    sql("update admin_private.invitations set expires_at = now() - interval '10 minutes' where operation_id = '" + reserved2.operationId + "'");
    good(await edge(ownerClient, {
      action: 'invite', email: expiredUnboundEmail, role: 'approval_manager', reason: 'Recovered after unbound expiry',
    }));
    const recoveredUid = sql("select user_id from public.admin_users where employee_email = '" + expiredUnboundEmail + "'");
    assert.ok(recoveredUid, 'Expired unbound reservation must not block replacement');
    revokedEmployees.push(recoveredUid);
  });

  await check('concurrent invitations cannot create duplicate memberships and customer/seller accounts are blocked', async () => {
    const raceEmail = 'race-invite-' + suffix + '@myoon-admin.test';
    assert.equal((await challenge(ownerClient, ownerFactor)).error?.code, undefined);
    const race = await Promise.all([
      edge(ownerClient, { action: 'invite', email: raceEmail, role: 'verification_officer', reason: 'Concurrent invitation attempt one' }),
      edge(ownerClient, { action: 'invite', email: raceEmail, role: 'approval_manager', reason: 'Concurrent invitation attempt two' }),
    ]);
    assert.equal(race.filter((r) => r.status === 200).length, 1, 'Exactly one concurrent invitation succeeds');
    assert.equal(race.filter((r) => r.status === 409).length, 1, 'The competing concurrent invitation conflicts');
    assert.equal(sql("select count(*) from public.admin_users where employee_email = '" + raceEmail + "'"), '1');
    assert.equal(sql("select count(*) from admin_private.invitations where email = '" + raceEmail + "' and cancelled_at is null"), '1');
    revokedEmployees.push(sql("select user_id from public.admin_users where employee_email = '" + raceEmail + "'"));

    // Customer account cannot become an employee through invite conflict
    const customerEmail = 'customer-collision-' + suffix + '@myoon-admin.test';
    const customer = client();
    const signed = await customer.auth.signUp({
      email: customerEmail,
      password: 'Customer-pass!' + randomBytes(10).toString('hex'),
      options: { data: { role: 'super_admin' } },
    });
    assert.equal(signed.error?.code, undefined);
    const collision = await edge(ownerClient, {
      action: 'invite', email: customerEmail, role: 'verification_officer', reason: 'Customer collision check',
    });
    assert.equal(collision.status, 409);
    assert.equal(collision.data?.result, 'email_unavailable');
    assert.equal(sql("select count(*) from public.admin_users where employee_email = '" + customerEmail + "'"), '0');
    await customer.auth.signOut({ scope: 'local' });

    // Seller account (+919000000102) has zero admin access
    const seller = client();
    const phone = '+919000000102';
    assert.equal((await seller.auth.signInWithOtp({ phone, options: { shouldCreateUser: false } })).error?.code, undefined);
    assert.equal((await seller.auth.verifyOtp({ phone, token: '500102', type: 'sms' })).error?.code, undefined);
    assert.ok((await rpc(seller, 'seller_context')).data?.memberships.length);
    denied(await rpc(seller, 'admin_context'));
    denied(await rpc(seller, 'admin_login_eligible'));
    await seller.auth.signOut({ scope: 'local' });
  });

  await check('separate admin and seller browser sessions stay isolated across localhost:5174 and localhost:5175', async () => {
    await verifySeparateBrowserSessions({ email: ownerEmail, password: ownerPassword, factor: ownerFactor });
  });

  // Cleanly revoke temporary synthetic employees created during this run so the workspace stays tidy
  assert.equal((await challenge(ownerClient, ownerFactor)).error?.code, undefined);
  const directory = good(await rpc(ownerClient, 'admin_employees_list')).employees;
  for (const uid of revokedEmployees) {
    const member = directory.find((item) => item.userId === uid && item.status !== 'revoked');
    if (member) {
      good(await rpc(ownerClient, 'admin_employee_change', {
        p_user_id: member.userId,
        p_expected_revision: member.revision,
        p_role: null,
        p_action: 'revoke',
        p_reason: 'Cleanup of synthetic test employee',
      }));
    }
  }
  await rpc(ownerClient, 'admin_session_end');
  await ownerClient.auth.signOut({ scope: 'local' });
  assert.equal(sql("select count(*) from public.admin_users where role = 'super_admin' and employee_status = 'active'"), '1');
  console.log('Result ' + results.length + '/' + results.length + ' recovery, expired-invitation, and session-isolation checks passed');
} catch {
  process.exitCode = 1;
}
