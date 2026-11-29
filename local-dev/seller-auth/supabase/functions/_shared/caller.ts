/**
 * Shared by the local seller Edge Functions: CORS for the local dev server, JSON replies, the
 * service-role RPC call, and "who is calling, and did they sign in with a phone code?".
 */
export const SUPABASE_URL = Deno.env.get('SUPABASE_URL') ?? '';
const ANON_KEY = Deno.env.get('SUPABASE_ANON_KEY') ?? '';
export const SERVICE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';

// Local dev server only (vite on 5174). The browser never sees a secret from these functions.
export const CORS = {
  'Access-Control-Allow-Origin': 'http://localhost:5174',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  Vary: 'Origin',
};

export const reply = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, 'Content-Type': 'application/json' } });

function claimsOf(jwt: string): { amr?: { method?: string }[] } {
  const part = jwt.split('.')[1] ?? '';
  return JSON.parse(atob(part.replace(/-/g, '+').replace(/_/g, '/').padEnd(Math.ceil(part.length / 4) * 4, '=')));
}

/** The caller's user id, or a ready-made 401/403 reply. The Auth server validates the token first. */
export async function phoneSessionCaller(req: Request): Promise<{ userId: string } | Response> {
  const authorization = req.headers.get('Authorization') ?? '';
  const jwt = authorization.startsWith('Bearer ') ? authorization.slice(7) : '';
  const userResponse = await fetch(`${SUPABASE_URL}/auth/v1/user`, { headers: { Authorization: `Bearer ${jwt}`, apikey: ANON_KEY } });
  if (!userResponse.ok) return reply(401, { result: 'unauthenticated' });
  const user = (await userResponse.json()) as { id?: string };
  if (typeof user.id !== 'string') return reply(401, { result: 'unauthenticated' });
  // A phone-OTP session is required; the database re-checks that the user's only identity is phone.
  if (!(claimsOf(jwt).amr ?? []).some((entry) => entry.method === 'otp')) return reply(403, { result: 'phone_session_required' });
  return { userId: user.id };
}

export async function serviceRpc(name: string, args: Record<string, unknown>): Promise<Response> {
  return await fetch(`${SUPABASE_URL}/rest/v1/rpc/${name}`, {
    method: 'POST',
    headers: { apikey: SERVICE_KEY, Authorization: `Bearer ${SERVICE_KEY}`, 'Content-Type': 'application/json' },
    body: JSON.stringify(args),
  });
}
