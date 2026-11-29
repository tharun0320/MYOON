/**
 * Fixture implementation of the PROPOSED registration port. Development only.
 *
 * It sends nothing and creates nothing. One fixed code is accepted, a second fixed code
 * behaves as an expired one (so the state can be reviewed without waiting), and codes also
 * expire by the clock. "Existing account" is decided by the last two digits of the number,
 * because fixture personas have no phone numbers and the bundle scan forbids phone-shaped
 * strings in source.
 *
 * The rules match the port: the same answer for every number until the code is proved, an
 * existing account is signed in rather than duplicated, and the email step needs a token.
 * Email verification is simulated the same way: no email is sent (`delivery: 'simulated'`),
 * one fixed code proves the address, and `complete` refuses an address not proved under the
 * same token.
 */
import { ContactEmailSchema, RepositoryError } from '@myoon/contracts';
import {
  INDIAN_MOBILE_PATTERN,
  type EmailCodeChallenge,
  type OtpChallenge,
  type OtpVerification,
  type RegistrationRepository,
} from '../features/auth/domain/registration-repository';

export const FIXTURE_OTP = '246810';
export const FIXTURE_EXPIRED_OTP = '000000';
/** The synthetic email verification code. FIXTURE_EXPIRED_OTP also acts as an expired email code. */
export const FIXTURE_EMAIL_CODE = '135790';
export const FIXTURE_OTP_LIFETIME_SECONDS = 300;
export const FIXTURE_OTP_RESEND_SECONDS = 30;
/** Persona a completed registration opens: an account with no application. */
export const FIXTURE_NEW_ACCOUNT_PERSONA = 'newcomer';
/** Last two digits of a number → the persona that number "already belongs to". */
export const FIXTURE_EXISTING_NUMBER_ENDINGS: Readonly<Record<string, string>> = {
  '00': 'applicant',
  '01': 'approved-owner',
};

interface RegistrationAccess {
  now(): Date;
  wait(): Promise<void>;
  startSession(personaId: string): void;
}

interface EmailChallenge {
  token: string;
  email: string;
  issuedAt: number;
}

const sameEmail = (a: string, b: string) => a.trim().toLowerCase() === b.trim().toLowerCase();

interface Challenge {
  mobile: string;
  issuedAt: number;
}

export function createFixtureRegistration(access: RegistrationAccess): RegistrationRepository {
  const challenges = new Map<string, Challenge>();
  const lastSent = new Map<string, number>();
  const tokens = new Set<string>();
  const emailChallenges = new Map<string, EmailChallenge>();
  const lastEmailSent = new Map<string, number>();
  /** Registration token -> the address proved for it. */
  const verifiedEmail = new Map<string, string>();
  const requireToken = (registrationToken: string) => {
    if (!tokens.has(registrationToken)) {
      throw new RepositoryError('business_rule', 'Verify your mobile number again.', { code: 'REGISTRATION_EXPIRED' });
    }
  };

  return {
    async requestOtp({ mobile }): Promise<OtpChallenge> {
      await access.wait();
      if (!INDIAN_MOBILE_PATTERN.test(mobile)) throw new RepositoryError('invalid', 'Enter a 10-digit mobile number.');
      const now = access.now().getTime();
      const previous = lastSent.get(mobile);
      if (previous !== undefined && now - previous < FIXTURE_OTP_RESEND_SECONDS * 1000) {
        throw new RepositoryError('business_rule', 'A code was sent a moment ago.', { code: 'OTP_RESEND_TOO_SOON' });
      }
      const challengeId = crypto.randomUUID();
      challenges.set(challengeId, { mobile, issuedAt: now });
      lastSent.set(mobile, now);
      // Identical for every number: nothing here depends on whether an account exists.
      return { challengeId, resendAfterSeconds: FIXTURE_OTP_RESEND_SECONDS, expiresInSeconds: FIXTURE_OTP_LIFETIME_SECONDS };
    },

    async verifyOtp({ challengeId, code }): Promise<OtpVerification> {
      await access.wait();
      const challenge = challenges.get(challengeId);
      const age = challenge === undefined ? Infinity : access.now().getTime() - challenge.issuedAt;
      if (challenge === undefined || code === FIXTURE_EXPIRED_OTP || age > FIXTURE_OTP_LIFETIME_SECONDS * 1000) {
        challenges.delete(challengeId);
        // An expired code may be replaced at once; the resend wait only guards a live one.
        if (challenge !== undefined) lastSent.delete(challenge.mobile);
        throw new RepositoryError('business_rule', 'This code has expired.', { code: 'OTP_EXPIRED' });
      }
      if (code !== FIXTURE_OTP) throw new RepositoryError('invalid', 'This code is not correct.', { code: 'OTP_INCORRECT' });
      challenges.delete(challengeId);
      lastSent.delete(challenge.mobile);

      const existing = FIXTURE_EXISTING_NUMBER_ENDINGS[challenge.mobile.slice(-2)];
      if (existing !== undefined) {
        access.startSession(existing);
        return { outcome: 'existing_account' };
      }
      const registrationToken = crypto.randomUUID();
      tokens.add(registrationToken);
      return { outcome: 'new_account', registrationToken };
    },

    async requestEmailCode({ registrationToken, email }): Promise<EmailCodeChallenge> {
      await access.wait();
      requireToken(registrationToken);
      if (!ContactEmailSchema.safeParse(email.trim()).success) throw new RepositoryError('invalid', 'Enter a valid email address.');
      const key = `${registrationToken} ${email.trim().toLowerCase()}`;
      const now = access.now().getTime();
      const previous = lastEmailSent.get(key);
      if (previous !== undefined && now - previous < FIXTURE_OTP_RESEND_SECONDS * 1000) {
        throw new RepositoryError('business_rule', 'A code was requested a moment ago.', { code: 'EMAIL_CODE_RESEND_TOO_SOON' });
      }
      // A new address, or a new code, means the address is not proved until this code is.
      verifiedEmail.delete(registrationToken);
      const challengeId = crypto.randomUUID();
      emailChallenges.set(challengeId, { token: registrationToken, email: email.trim(), issuedAt: now });
      lastEmailSent.set(key, now);
      return { challengeId, resendAfterSeconds: FIXTURE_OTP_RESEND_SECONDS, expiresInSeconds: FIXTURE_OTP_LIFETIME_SECONDS, delivery: 'simulated' };
    },

    async verifyEmailCode({ challengeId, code }): Promise<void> {
      await access.wait();
      const challenge = emailChallenges.get(challengeId);
      const age = challenge === undefined ? Infinity : access.now().getTime() - challenge.issuedAt;
      if (challenge === undefined || code === FIXTURE_EXPIRED_OTP || age > FIXTURE_OTP_LIFETIME_SECONDS * 1000) {
        emailChallenges.delete(challengeId);
        if (challenge !== undefined) lastEmailSent.delete(`${challenge.token} ${challenge.email.toLowerCase()}`);
        throw new RepositoryError('business_rule', 'This code has expired.', { code: 'EMAIL_CODE_EXPIRED' });
      }
      if (code !== FIXTURE_EMAIL_CODE) throw new RepositoryError('invalid', 'This code is not correct.', { code: 'EMAIL_CODE_INCORRECT' });
      requireToken(challenge.token);
      emailChallenges.delete(challengeId);
      verifiedEmail.set(challenge.token, challenge.email);
    },

    async complete({ registrationToken, email }): Promise<void> {
      await access.wait();
      requireToken(registrationToken);
      if (!ContactEmailSchema.safeParse(email.trim()).success) throw new RepositoryError('invalid', 'Enter a valid email address.');
      const proved = verifiedEmail.get(registrationToken);
      if (proved === undefined || !sameEmail(proved, email)) {
        throw new RepositoryError('business_rule', 'Verify your email address first.', { code: 'EMAIL_NOT_VERIFIED' });
      }
      tokens.delete(registrationToken);
      verifiedEmail.delete(registrationToken);
      access.startSession(FIXTURE_NEW_ACCOUNT_PERSONA);
    },

    // Fixture sessions are personas, which never have an unfinished registration.
    resume: () => Promise.resolve(null),
  };
}
