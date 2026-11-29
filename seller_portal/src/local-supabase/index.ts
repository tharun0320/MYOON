/**
 * LOCAL DEVELOPMENT ONLY (Steps 01B and 02B): seller sign-in, seller account creation and seller context
 * against the local Supabase
 * stack in ../local-dev/seller-auth. Loaded only by bootstrap.ts behind `!import.meta.env.PROD`, so
 * a release build contains none of this (vite.config.ts and scripts/scan-bundle.mjs enforce it).
 *
 * Everything else stays `not_configured`; nothing falls back to fixtures.
 */
import {
  FunctionsHttpError,
  createClient,
  isAuthApiError,
  isAuthRetryableFetchError,
  type AuthError,
  type SupabaseClient,
} from '@supabase/supabase-js';
import { ContactEmailSchema, RepositoryError, SellerContextSchema, UserIdSchema, repositoryErrorFromSqlState, type SellerContext } from '@myoon/contracts';
import { createNotConfiguredRepositories } from '../app/not-configured-repositories';
import { createLocalOnboarding, SESSION_ERROR_CODES } from './onboarding';
import type { SellerRepositories } from '../app/repositories';
import type { SellerSession, SessionRepository } from '../features/auth/domain/session-repository';
import type { SignInOtpChallenge, SignInRepository } from '../features/auth/domain/sign-in-repository';
import {
  INDIAN_MOBILE_PATTERN,
  OTP_LENGTH,
  type EmailCodeChallenge,
  type OtpChallenge,
  type OtpVerification,
  type RegistrationRepository,
  type RegistrationResume,
} from '../features/auth/domain/registration-repository';

// Mirrors local-dev/seller-auth/supabase/config.toml (`[auth.sms] max_frequency = "60s"`). The server
// enforces it; this only drives the countdown. GoTrue does not report either value to clients.
const RESEND_AFTER_SECONDS = 60;
// shortcut: the CLI exposes no SMS OTP expiry, so GoTrue's default applies locally; hosted will set 300 (Step 01A).
const EXPIRES_IN_SECONDS = 300;
const LOCAL_HOSTS = new Set(['127.0.0.1', 'localhost', '[::1]']);

export interface LocalSupabaseEnv {
  readonly url: string | undefined;
  readonly publishableKey: string | undefined;
}

/** Refuses anything that is not a local endpoint, so a hosted URL can never be used in this mode. */
export function assertLocalEndpoint(env: LocalSupabaseEnv): { url: string; publishableKey: string } {
  const { url, publishableKey } = env;
  if (url === undefined || url === '' || publishableKey === undefined || publishableKey === '') {
    throw new RepositoryError('not_configured', 'Local Supabase is not configured. Run `npm run local:start` and create .env.local-supabase.local.');
  }
  let parsed: URL;
  try {
    parsed = new URL(url);
  } catch {
    throw new RepositoryError('not_configured', 'VITE_MYOON_SUPABASE_URL is not a valid URL.');
  }
  if (parsed.protocol !== 'http:' || !LOCAL_HOSTS.has(parsed.hostname)) {
    throw new RepositoryError('not_configured', 'Local Supabase mode only talks to http://127.0.0.1 or http://localhost.');
  }
  return { url, publishableKey };
}

/** "9000000101" -> "+919000000101" (E.164). Throws on anything that is not an Indian mobile number. */
export function toE164India(mobile: string): string {
  const digits = mobile.replace(/\D/g, '');
  if (!INDIAN_MOBILE_PATTERN.test(digits)) throw new RepositoryError('invalid', 'Enter a valid 10-digit mobile number.');
  return `+91${digits}`;
}

export function maskPhone(phone: string | undefined): string {
  const digits = (phone ?? '').replace(/\D/g, '');
  return digits.length >= 4 ? `+91 ••••• •${digits.slice(-4)}` : 'Signed in';
}

function authError(error: AuthError): RepositoryError {
  if (isAuthRetryableFetchError(error)) return new RepositoryError('unreachable', 'MYOON could not be reached.', { cause: error });
  if (isAuthApiError(error)) {
    if (error.code === 'otp_expired' || error.code === 'otp_disabled') return new RepositoryError('invalid', 'That code is not correct.', { code: 'OTP_INCORRECT' });
    if (error.code === 'over_sms_send_rate_limit') return new RepositoryError('business_rule', 'A code was sent a moment ago.', { code: 'OTP_RESEND_TOO_SOON' });
    if (error.status === 429) return new RepositoryError('business_rule', 'Too many attempts.', { code: 'RATE_LIMITED' });
  }
  // Generic: never echo raw auth messages (they can say whether an account exists).
  return new RepositoryError('unknown', 'Sign-in did not work.');
}

async function fetchContext(client: SupabaseClient): Promise<SellerContext> {
  const result = await client.rpc('seller_context');
  const data: unknown = result.data;
  const error = result.error;
  if (error) {
    if (SESSION_ERROR_CODES.has(error.code)) throw new RepositoryError('unauthenticated', 'Sign in to continue.');
    throw error.code === '' ? new RepositoryError('unreachable', 'MYOON could not be reached.') : repositoryErrorFromSqlState(error.code, 'Could not load your stores.');
  }
  const parsed = SellerContextSchema.safeParse(data);
  if (!parsed.success) throw new RepositoryError('unknown', 'Your store access could not be read.');
  return parsed.data;
}

/** Any server-confirmed seller standing: a membership, an application, or a seller account. */
export function hasSellerStanding(context: SellerContext): boolean {
  return context.memberships.some((m) => m.isActive) || context.application !== null || (context.account ?? null) !== null;
}

const registrationExpired = () => new RepositoryError('business_rule', 'Verify your mobile number again.', { code: 'REGISTRATION_EXPIRED' });
const SIX_DIGITS = new RegExp(`^\\d{${String(OTP_LENGTH)}}$`);

/** Calls a Step 02B RPC that reports business outcomes as `{ result }` JSON (never as exceptions). */
async function rpcOutcome(client: SupabaseClient, name: string, args?: Record<string, unknown>): Promise<Record<string, unknown>> {
  const response = await client.rpc(name, args);
  if (response.error) {
    if (SESSION_ERROR_CODES.has(response.error.code)) throw registrationExpired();
    throw response.error.code === ''
      ? new RepositoryError('unreachable', 'MYOON could not be reached.')
      : repositoryErrorFromSqlState(response.error.code, 'Registration did not work.');
  }
  const data: unknown = response.data;
  if (typeof data !== 'object' || data === null) throw new RepositoryError('unknown', 'Registration did not work.');
  const outcome = data as Record<string, unknown>;
  if (outcome.result === 'phone_session_required') throw registrationExpired();
  return outcome;
}

function createLocalRegistration(client: SupabaseClient): RegistrationRepository {
  // challengeId -> E.164 number, and registrationToken -> user id. Memory only, never stored.
  const pending = new Map<string, string>();
  const tokens = new Map<string, string>();
  const currentUserId = async () => (await client.auth.getSession()).data.session?.user.id ?? null;
  const requireToken = async (registrationToken: string) => {
    const owner = tokens.get(registrationToken);
    if (owner === undefined || owner !== (await currentUserId())) throw registrationExpired();
  };
  const issueToken = async () => {
    const userId = await currentUserId();
    if (userId === null) throw registrationExpired();
    const token = crypto.randomUUID();
    tokens.set(token, userId);
    return token;
  };

  return {
    async requestOtp({ mobile }): Promise<OtpChallenge> {
      const phone = toE164India(mobile);
      // Sign-up: Supabase creates the Auth user for a new number (one user per phone, always).
      // The answer is identical for new and existing numbers.
      const { error } = await client.auth.signInWithOtp({ phone, options: { shouldCreateUser: true } });
      if (error) throw authError(error);
      const challengeId = crypto.randomUUID();
      pending.set(challengeId, phone);
      return { challengeId, resendAfterSeconds: RESEND_AFTER_SECONDS, expiresInSeconds: EXPIRES_IN_SECONDS };
    },

    async verifyOtp({ challengeId, code }): Promise<OtpVerification> {
      const phone = pending.get(challengeId);
      if (phone === undefined || !SIX_DIGITS.test(code)) throw new RepositoryError('invalid', 'That code is not correct.', { code: 'OTP_INCORRECT' });
      const { error } = await client.auth.verifyOtp({ phone, token: code, type: 'sms' });
      if (error) throw authError(error);
      pending.delete(challengeId);
      const context = await fetchContext(client);
      if (context.memberships.some((m) => m.isActive) || context.application !== null || context.account?.status === 'registered') {
        return { outcome: 'existing_account' };
      }
      const started = await rpcOutcome(client, 'seller_registration_start');
      if (started.result === 'existing_seller') return { outcome: 'existing_account' };
      if (started.result !== 'ok') throw new RepositoryError('unknown', 'Registration did not work.');
      return { outcome: 'new_account', registrationToken: await issueToken() };
    },

    async requestEmailCode({ registrationToken, email }): Promise<EmailCodeChallenge> {
      await requireToken(registrationToken);
      const address = email.trim();
      if (!ContactEmailSchema.safeParse(address).success) throw new RepositoryError('invalid', 'Enter a valid email address.');
      const invoked = await client.functions.invoke<Record<string, unknown> | null>('seller-email-code', { body: { email: address } });
      const data: Record<string, unknown> | null = invoked.data;
      const error: unknown = invoked.error;
      if (error !== null) {
        if (error instanceof FunctionsHttpError && [401, 403].includes((error.context as Response).status)) throw registrationExpired();
        throw new RepositoryError(error instanceof FunctionsHttpError ? 'unknown' : 'unreachable', 'The email code could not be requested.');
      }
      switch (data?.result) {
        case 'created':
          return {
            challengeId: String(data.challengeId),
            resendAfterSeconds: Number(data.resendAfterSeconds),
            expiresInSeconds: Number(data.expiresInSeconds),
            delivery: 'sent',
          };
        case 'too_soon':
          throw new RepositoryError('business_rule', 'A code was requested a moment ago.', { code: 'EMAIL_CODE_RESEND_TOO_SOON' });
        case 'hourly_limit':
          throw new RepositoryError('business_rule', 'Too many codes were requested.', { code: 'EMAIL_CODE_LIMIT_REACHED' });
        case 'delivery_failed':
          throw new RepositoryError('business_rule', 'The email could not be sent.', { code: 'EMAIL_DELIVERY_FAILED' });
        case 'invalid_email':
          throw new RepositoryError('invalid', 'Enter a valid email address.');
        default:
          throw registrationExpired();
      }
    },

    async verifyEmailCode({ challengeId, code }): Promise<void> {
      const outcome = await rpcOutcome(client, 'seller_business_email_verify', { p_challenge: challengeId, p_code: code });
      switch (outcome.result) {
        case 'verified':
          return;
        case 'incorrect':
          throw new RepositoryError('invalid', 'This code is not correct.', { code: 'EMAIL_CODE_INCORRECT' });
        case 'locked':
          throw new RepositoryError('business_rule', 'Too many incorrect codes.', { code: 'EMAIL_CODE_LOCKED' });
        case 'expired':
        case 'invalid':
          throw new RepositoryError('business_rule', 'This code has expired.', { code: 'EMAIL_CODE_EXPIRED' });
        default:
          throw registrationExpired();
      }
    },

    async complete({ registrationToken, email }): Promise<void> {
      await requireToken(registrationToken);
      const outcome = await rpcOutcome(client, 'seller_registration_complete', { p_email: email.trim() });
      if (outcome.result === 'registered') {
        tokens.delete(registrationToken);
        return;
      }
      if (outcome.result === 'email_not_verified') {
        throw new RepositoryError('business_rule', 'Verify your email address first.', { code: 'EMAIL_NOT_VERIFIED' });
      }
      throw registrationExpired();
    },

    async resume(): Promise<RegistrationResume | null> {
      if ((await currentUserId()) === null) return null;
      const context = await fetchContext(client);
      if (context.account?.status !== 'email_pending' || context.memberships.some((m) => m.isActive)) return null;
      const started = await rpcOutcome(client, 'seller_registration_start');
      if (started.result !== 'ok') return null;
      const phone = (await client.auth.getSession()).data.session?.user.phone ?? '';
      return {
        registrationToken: await issueToken(),
        mobile: /^91[6-9]\d{9}$/.test(phone) ? phone.slice(2) : null,
        email: typeof started.email === 'string' ? started.email : null,
        emailVerified: started.emailVerified === true,
      };
    },
  };
}

export function createLocalSupabaseRepositories(env: LocalSupabaseEnv): SellerRepositories {
  const { url, publishableKey } = assertLocalEndpoint(env);
  const client = createClient(url, publishableKey, {
    auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: false, storageKey: 'myoon-seller-local-auth' },
  });
  // challengeId -> E.164 number; kept in memory only, never in the URL or storage.
  const pending = new Map<string, string>();

  const session: SessionRepository = {
    async getSession(): Promise<SellerSession | null> {
      const { data, error } = await client.auth.getSession();
      if (error) throw authError(error);
      if (data.session === null) return null;
      return { userId: UserIdSchema.parse(data.session.user.id), displayLabel: maskPhone(data.session.user.phone), kind: 'supabase' };
    },
    async signOut() {
      // 'local' ends this browser's session only, not the same person's customer-app sessions.
      const { error } = await client.auth.signOut({ scope: 'local' });
      if (error && !isAuthApiError(error)) throw authError(error);
    },
  };

  const signIn: SignInRepository = {
    async requestOtp({ mobile }): Promise<SignInOtpChallenge> {
      const phone = toE164India(mobile);
      const { error } = await client.auth.signInWithOtp({ phone, options: { shouldCreateUser: false } });
      // An unregistered number is refused here (signups disabled for this call). Answer exactly as
      // for a registered one, so the screen cannot reveal which numbers have accounts.
      // Observed locally: 422 `otp_disabled` ("Signups not allowed for otp").
      if (error && !(isAuthApiError(error) && error.code === 'otp_disabled')) throw authError(error);
      const challengeId = crypto.randomUUID();
      pending.set(challengeId, phone);
      return { challengeId, maskedDestination: maskPhone(phone), resendAfterSeconds: RESEND_AFTER_SECONDS, expiresInSeconds: EXPIRES_IN_SECONDS, delivery: 'simulated' };
    },
    async verifyOtp({ challengeId, code }) {
      const phone = pending.get(challengeId);
      if (phone === undefined) throw new RepositoryError('invalid', 'Request a new code.', { code: 'OTP_INCORRECT' });
      if (!new RegExp(`^\\d{${String(OTP_LENGTH)}}$`).test(code)) throw new RepositoryError('invalid', 'That code is not correct.', { code: 'OTP_INCORRECT' });
      const { error } = await client.auth.verifyOtp({ phone, token: code, type: 'sms' });
      if (error) throw authError(error);
      pending.delete(challengeId);
      // Identity is proved; access is the server's call.
      const context = await fetchContext(client);
      // Step 02B: a seller account (registered, or still verifying its email) counts as standing.
      if (!hasSellerStanding(context)) {
        await client.auth.signOut({ scope: 'local' });
        return { outcome: 'no_seller_account' };
      }
      return { outcome: 'signed_in' };
    },
  };

  return {
    ...createNotConfiguredRepositories(),
    mode: 'local-supabase',
    session,
    signIn,
    registration: createLocalRegistration(client),
    // Step 03B: the seven-screen onboarding (application, PAN, categories, location, agreement; bank deferred).
    ...createLocalOnboarding(client),
    sellerContext: { getContext: () => fetchContext(client) },
  };
}
