import { adminOrigin, inviteEmployeeAuthUser, isLocalEmployeeEmail, isUuid, postJson, recoverEmployeeAuthUser } from './auth.ts';

const localGateways = ['http://kong:8000', 'http://supabase_kong_myoon-seller-auth-local:8000'];
const roles = ['verification_officer', 'approval_manager', 'super_admin'];
const cors = {
  'Access-Control-Allow-Origin': adminOrigin,
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Cache-Control': 'no-store',
  Vary: 'Origin',
};

type Configuration = Readonly<{ url: string; anonKey: string; serviceKey: string }>;
type Operation =
  | { action: 'invite'; args: { p_email: string; p_role: string; p_reason: string } }
  | { action: 'recover'; args: { p_user_id: string; p_expected_revision: number; p_reason: string } };

function reply(status: number, result: string) {
  return Response.json({ result }, { status, headers: cors });
}

async function readObject(source: Request | Response): Promise<Record<string, unknown>> {
  const body: unknown = await source.json().catch(() => null);
  return body !== null && typeof body === 'object' && !Array.isArray(body) ? body as Record<string, unknown> : {};
}

async function parseOperation(request: Request): Promise<Operation | null> {
  const input = await readObject(request);
  if (Object.keys(input).length !== 4 || typeof input.reason !== 'string') return null;
  const reason = input.reason.trim();
  if (reason.length < 3 || reason.length > 160 || /[\u0000-\u001f\u007f-\u009f]/.test(reason)) return null;

  if (input.action === 'invite') {
    const email = typeof input.email === 'string' ? input.email.trim().toLowerCase() : null;
    if (!isLocalEmployeeEmail(email) || typeof input.role !== 'string' || !roles.includes(input.role)) return null;
    return { action: 'invite', args: { p_email: email, p_role: input.role, p_reason: reason } };
  }

  if (input.action === 'recover' && isUuid(input.userId) && typeof input.expectedRevision === 'number'
    && Number.isInteger(input.expectedRevision) && input.expectedRevision >= 1 && input.expectedRevision <= 2_147_483_647) {
    return { action: 'recover', args: { p_user_id: input.userId.toLowerCase(), p_expected_revision: input.expectedRevision, p_reason: reason } };
  }
  return null;
}

function rpcError(status: number, { code, message }: Record<string, unknown>, action: Operation['action']) {
  if (status === 401) return reply(401, 'unauthenticated');
  if (code === '42501') return reply(403, message === 'MFA_FRESH_REQUIRED' ? 'mfa_required' : 'forbidden');
  if (code === '22023') return reply(400, 'invalid_request');
  if (code === '40001') {
    if (message === 'REVISION_CONFLICT') return reply(409, 'revision_conflict');
    if (message === 'EMAIL_UNAVAILABLE' || message === 'INVITE_CONFLICT') return reply(409, 'email_unavailable');
    return reply(409, action === 'invite' ? 'email_unavailable' : 'revision_conflict');
  }
  return reply(500, 'error');
}

export function createAdminEmployeeHandler({ url, anonKey, serviceKey }: Configuration, fetcher: typeof fetch = fetch) {
  function serviceRpc(name: string, args: object) {
    return postJson(fetcher, `${url}/rest/v1/rpc/${name}`, serviceKey, `Bearer ${serviceKey}`, args);
  }

  async function invite(operationId: string, email: string) {
    const preparation = await serviceRpc('admin_prepare_employee_invite', { p_operation_id: operationId });
    const prepared = await readObject(preparation);
    if (!preparation.ok) return rpcError(preparation.status, prepared, 'invite');
    if (prepared.operationId !== operationId || prepared.email !== email) return reply(500, 'error');

    let userId = prepared.userId;
    if (userId === null) {
      if (typeof prepared.deliveryNonce !== 'string' || prepared.deliveryNonce.length === 0) return reply(500, 'error');
      const sent = await inviteEmployeeAuthUser(fetcher, url, serviceKey, email, prepared.deliveryNonce).catch(() => null);
      if (sent === null) return reply(502, 'delivery_failed');
      const authUser = await readObject(sent);
      if (!sent.ok && (authUser.code === 'email_exists' || authUser.error_code === 'email_exists')) {
        // Another authorized worker may have delivered and confirmed the invite since preparation.
        // The database can reconcile it by verifying the original nonce and exact employee identity.
        userId = null;
      } else {
        if (!sent.ok) return reply(502, 'delivery_failed');
        if (!isUuid(authUser.id)) return reply(502, 'delivery_failed');
        userId = authUser.id;
      }
    }

    if (userId !== null && !isUuid(userId)) return reply(500, 'error');
    const binding = await serviceRpc('admin_bind_employee_invite', { p_operation_id: operationId, p_user_id: userId });
    const bound = await readObject(binding);
    if (!binding.ok) return rpcError(binding.status, bound, 'invite');
    if (bound.operationId !== operationId || bound.email !== email || !isUuid(bound.userId)
      || (userId !== null && bound.userId !== userId)) return reply(500, 'error');
    return reply(200, 'invited');
  }

  return async function handle(request: Request) {
    const origin = request.headers.get('Origin');
    if (origin !== null && origin !== adminOrigin) return reply(403, 'forbidden');
    if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors });
    if (request.method !== 'POST') return reply(405, 'method_not_allowed');
    if (!localGateways.includes(url) || anonKey === '' || serviceKey === '') return reply(503, 'error');

    const authorization = request.headers.get('Authorization') ?? '';
    if (!/^Bearer \S+$/i.test(authorization)) return reply(401, 'unauthenticated');
    const operation = await parseOperation(request);
    if (operation === null) return reply(400, 'invalid_request');

    try {
      const rpc = operation.action === 'invite' ? 'admin_reserve_employee_invite' : 'admin_reserve_employee_recovery';
      // PostgREST validates the caller's JWT. The RPC checks the live session, capability and fresh MFA.
      const reservation = await postJson(fetcher, `${url}/rest/v1/rpc/${rpc}`, anonKey, authorization, operation.args);
      const reserved = await readObject(reservation);
      if (!reservation.ok) return rpcError(reservation.status, reserved, operation.action);
      if (!isUuid(reserved.operationId) || !isLocalEmployeeEmail(reserved.email)) return reply(500, 'error');

      if (operation.action === 'invite') {
        if (reserved.email !== operation.args.p_email) return reply(500, 'error');
        return await invite(reserved.operationId, reserved.email);
      }

      if (reserved.userId !== operation.args.p_user_id) return reply(500, 'error');
      const sent = await recoverEmployeeAuthUser(fetcher, url, anonKey, reserved.email).catch(() => null);
      return sent?.ok ? reply(200, 'recovery_sent') : reply(502, 'delivery_failed');
    } catch {
      return reply(500, 'error');
    }
  };
}
