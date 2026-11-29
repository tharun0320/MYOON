/**
 * seller-email-code (Step 02B, LOCAL ONLY): issues a business-email verification code.
 *
 * 1. Confirms the caller with the Auth server (GET /auth/v1/user) and requires a phone-OTP session.
 * 2. Asks the database (service-role-only RPC) to create the challenge. The database enforces the
 *    limits, generates the code with a CSPRNG, and stores only an HMAC keyed by a Vault secret.
 *    The plaintext code comes back to this function once, is emailed, and is never stored or logged.
 * 3. On delivery failure the challenge is voided, so a code nobody received can never be used.
 *
 * The browser only ever receives { result, challengeId, expiresInSeconds, resendAfterSeconds }.
 */
import { CORS, phoneSessionCaller, reply, serviceRpc, SERVICE_KEY, SUPABASE_URL } from '../_shared/caller.ts';
import { createMailer } from './mailer.ts';

const mailer = createMailer(Deno.env.get('MAIL_PROVIDER'), Deno.env.get('MAILPIT_URL'));

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });
  if (req.method !== 'POST') return reply(405, { result: 'method_not_allowed' });
  if (mailer === null || SUPABASE_URL === '' || SERVICE_KEY === '') return reply(503, { result: 'mail_not_configured' });

  const caller = await phoneSessionCaller(req);
  if (caller instanceof Response) return caller;

  const body = (await req.json().catch(() => ({}))) as { email?: unknown };
  if (typeof body.email !== 'string') return reply(400, { result: 'invalid_email' });

  // The database creates the challenge (limits, CSPRNG code, keyed HMAC) under a row lock.
  const created = await serviceRpc('seller_business_email_challenge_create', { p_user: caller.userId, p_email: body.email });
  if (!created.ok) return reply(500, { result: 'error' });
  const outcome = (await created.json()) as Record<string, unknown>;
  if (outcome.result !== 'created') return reply(200, outcome); // too_soon, hourly_limit, invalid_email, not_pending, …

  const { challengeId, code, expiresInSeconds, resendAfterSeconds, email } = outcome as {
    challengeId: string; code: string; expiresInSeconds: number; resendAfterSeconds: number; email: string;
  };
  // Deliver. The code exists only in this request's memory from here on.
  const delivered = await mailer.send({
    to: email,
    subject: 'Your MYOON business email code',
    text: `${code} is your MYOON business email verification code. It expires in ${String(Math.round(expiresInSeconds / 60))} minutes.\n\nIf you did not ask for this, ignore this email.`,
  });
  if (!delivered) {
    await serviceRpc('seller_business_email_challenge_delivery_failed', { p_challenge: challengeId });
    return reply(200, { result: 'delivery_failed' });
  }
  return reply(200, { result: 'created', challengeId, expiresInSeconds, resendAfterSeconds });
});
