import assert from 'node:assert/strict';
import test from 'node:test';
import { createAdminEmployeeHandler } from './handler.ts';

const configuration = { url: 'http://kong:8000', anonKey: 'publishable-key-for-test', serviceKey: 'service-key-for-test' };
const origin = 'http://localhost:5175';
const operationId = 'a6d81848-9279-4f7d-9b4e-36446074ec30';
const userId = 'b9316c70-293c-481c-a5f0-b8afb7bad619';
const email = 'officer@myoon-admin.test';
const nonce = 'internal-delivery-nonce';
const invite = { action: 'invite', email, role: 'verification_officer', reason: 'Synthetic onboarding' };

function request(body, requestOrigin = origin) {
  return new Request('http://127.0.0.1:54321/functions/v1/admin-employee', {
    method: 'POST',
    headers: { Origin: requestOrigin, Authorization: 'Bearer employee-token', 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
}

function localServices(steps) {
  const remaining = [...steps];
  return {
    fetch: async (url, options) => {
      const expected = remaining.shift();
      assert.ok(expected, 'Unexpected call to an upstream service');
      const incoming = new Request(url, options);
      assert.equal(incoming.url, `${configuration.url}${expected.path}`);
      assert.equal(incoming.headers.get('Authorization'), `Bearer ${expected.bearer}`);
      assert.deepEqual(await incoming.json(), expected.body);
      return Response.json(expected.response, { status: expected.status ?? 200 });
    },
    assertComplete: () => assert.deepEqual(remaining, []),
  };
}

test('an untrusted browser origin and malformed operation cannot reach a privileged service', async () => {
  const upstream = localServices([]);
  const handle = createAdminEmployeeHandler(configuration, upstream.fetch);
  const wrongOrigin = await handle(request(invite, 'http://localhost:5174'));
  assert.equal(wrongOrigin.status, 403);
  const extraActor = await handle(request({ ...invite, actorId: userId }));
  assert.equal(extraActor.status, 400);
  for (const outsideNamespace of ['someone@example.com', 'someone@myoon.test', 'someone@sub.myoon-admin.test', '+someone@myoon-admin.test']) {
    const invalidAddress = await handle(request({ ...invite, email: outsideNamespace }));
    assert.equal(invalidAddress.status, 400, outsideNamespace);
    assert.deepEqual(await invalidAddress.json(), { result: 'invalid_request' });
  }
  upstream.assertComplete();
});

test('the caller RPC rejects stale MFA before any service-role call', async () => {
  const upstream = localServices([{
    path: '/rest/v1/rpc/admin_reserve_employee_invite',
    bearer: 'employee-token',
    body: { p_email: email, p_role: 'verification_officer', p_reason: 'Synthetic onboarding' },
    response: { code: '42501', message: 'MFA_FRESH_REQUIRED', details: 'internal detail' },
    status: 403,
  }]);
  const response = await createAdminEmployeeHandler(configuration, upstream.fetch)(request(invite));
  assert.equal(response.status, 403);
  assert.deepEqual(await response.json(), { result: 'mfa_required' });
  upstream.assertComplete();
});

test('the invite endpoint returns safe and specific results for invitation conflicts', async () => {
  for (const [message, result] of [
    ['EMAIL_UNAVAILABLE', 'email_unavailable'],
    ['INVITE_CONFLICT', 'email_unavailable'],
    ['REVISION_CONFLICT', 'revision_conflict'],
  ]) {
    const upstream = localServices([{
      path: '/rest/v1/rpc/admin_reserve_employee_invite', bearer: 'employee-token',
      body: { p_email: email, p_role: 'verification_officer', p_reason: 'Synthetic onboarding' },
      response: { code: '40001', message, details: 'internal detail' }, status: 409,
    }]);
    const response = await createAdminEmployeeHandler(configuration, upstream.fetch)(request(invite));
    assert.equal(response.status, 409);
    assert.deepEqual(await response.json(), { result });
    upstream.assertComplete();
  }
});

test('only the server sends the bound invite nonce, with a fixed callback and a minimized response', async () => {
  const upstream = localServices([
    {
      path: '/rest/v1/rpc/admin_reserve_employee_invite', bearer: 'employee-token',
      body: { p_email: email, p_role: 'verification_officer', p_reason: 'Synthetic onboarding' },
      response: { operationId, email, userId: null },
    },
    {
      path: '/rest/v1/rpc/admin_prepare_employee_invite', bearer: configuration.serviceKey,
      body: { p_operation_id: operationId }, response: { operationId, email, userId: null, deliveryNonce: nonce },
    },
    {
      path: '/auth/v1/invite?redirect_to=http%3A%2F%2Flocalhost%3A5175%2Faccept-invite', bearer: configuration.serviceKey,
      body: { email, data: { myoon_employee_invite: nonce } }, response: { id: userId, email, user_metadata: { myoon_employee_invite: nonce } },
    },
    {
      path: '/rest/v1/rpc/admin_bind_employee_invite', bearer: configuration.serviceKey,
      body: { p_operation_id: operationId, p_user_id: userId }, response: { operationId, email, userId },
    },
  ]);
  const response = await createAdminEmployeeHandler(configuration, upstream.fetch)(request(invite));
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { result: 'invited' });
  upstream.assertComplete();
});

test('retry reconciles a delivered invitation whose previous worker did not finish binding', async () => {
  const upstream = localServices([
    {
      path: '/rest/v1/rpc/admin_reserve_employee_invite', bearer: 'employee-token',
      body: { p_email: email, p_role: 'verification_officer', p_reason: 'Synthetic onboarding' },
      response: { operationId, email, userId: null },
    },
    {
      path: '/rest/v1/rpc/admin_prepare_employee_invite', bearer: configuration.serviceKey,
      body: { p_operation_id: operationId }, response: { operationId, email, userId, deliveryNonce: nonce },
    },
    {
      path: '/rest/v1/rpc/admin_bind_employee_invite', bearer: configuration.serviceKey,
      body: { p_operation_id: operationId, p_user_id: userId }, response: { operationId, email, userId },
    },
  ]);
  const response = await createAdminEmployeeHandler(configuration, upstream.fetch)(request(invite));
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { result: 'invited' });
  upstream.assertComplete();
});

test('a worker that loses authorization after reservation cannot dispatch an invite', async () => {
  const upstream = localServices([
    {
      path: '/rest/v1/rpc/admin_reserve_employee_invite', bearer: 'employee-token',
      body: { p_email: email, p_role: 'verification_officer', p_reason: 'Synthetic onboarding' },
      response: { operationId, email, userId: null },
    },
    {
      path: '/rest/v1/rpc/admin_prepare_employee_invite', bearer: configuration.serviceKey,
      body: { p_operation_id: operationId }, response: { code: '42501', message: 'ACCESS_DENIED' }, status: 403,
    },
  ]);
  const response = await createAdminEmployeeHandler(configuration, upstream.fetch)(request(invite));
  assert.equal(response.status, 403);
  assert.deepEqual(await response.json(), { result: 'forbidden' });
  upstream.assertComplete();
});

test('recovery sends only to the target returned after the database disables old access', async () => {
  const upstream = localServices([
    {
      path: '/rest/v1/rpc/admin_reserve_employee_recovery', bearer: 'employee-token',
      body: { p_user_id: userId, p_expected_revision: 3, p_reason: 'Synthetic identity check' },
      response: { operationId, email, userId },
    },
    {
      path: '/auth/v1/recover?redirect_to=http%3A%2F%2Flocalhost%3A5175%2Frecover-account', bearer: configuration.anonKey,
      body: { email }, response: {},
    },
  ]);
  const response = await createAdminEmployeeHandler(configuration, upstream.fetch)(request({
    action: 'recover', userId, expectedRevision: 3, reason: 'Synthetic identity check',
  }));
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { result: 'recovery_sent' });
  upstream.assertComplete();
});
