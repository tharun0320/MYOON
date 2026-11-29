import { describe, expect, it } from 'vitest';
import { isRepositoryError } from '@myoon/contracts';
import { createFixtureBackend } from './index';
import { FIXTURE_EMAIL_CODE, FIXTURE_EXPIRED_OTP, FIXTURE_OTP, FIXTURE_OTP_LIFETIME_SECONDS, FIXTURE_OTP_RESEND_SECONDS } from './registration';

const NEW_NUMBER = '9000000012';
const EXISTING_NUMBER = '9000000000';

function setup() {
  let time = Date.parse('2026-11-16T10:00:00Z');
  const { repositories } = createFixtureBackend({ latencyMs: 0, now: () => new Date(time) });
  return {
    registration: repositories.registration,
    session: repositories.session,
    advance: (seconds: number) => {
      time += seconds * 1000;
    },
  };
}

/** The business code (or the error kind) a call was refused with. */
async function refusal(call: Promise<unknown>): Promise<string> {
  try {
    await call;
    return 'accepted';
  } catch (error) {
    return isRepositoryError(error) ? (error.code ?? error.kind) : 'unknown';
  }
}

describe('fixture registration (PROPOSED port)', () => {
  it('answers a request the same way whether or not the number has an account', async () => {
    const { registration } = setup();
    const fresh = await registration.requestOtp({ mobile: NEW_NUMBER });
    const existing = await registration.requestOtp({ mobile: EXISTING_NUMBER });
    expect({ ...fresh, challengeId: '' }).toEqual({ ...existing, challengeId: '' });
    expect(Object.keys(fresh).sort()).toEqual(['challengeId', 'expiresInSeconds', 'resendAfterSeconds']);
  });

  it('refuses a malformed number', async () => {
    const { registration } = setup();
    expect(await refusal(registration.requestOtp({ mobile: '12345' }))).toBe('invalid');
    expect(await refusal(registration.requestOtp({ mobile: '5000000012' }))).toBe('invalid');
  });

  it('refuses a wrong code and still accepts the right one afterwards', async () => {
    const { registration } = setup();
    const { challengeId } = await registration.requestOtp({ mobile: NEW_NUMBER });
    expect(await refusal(registration.verifyOtp({ challengeId, code: '111111' }))).toBe('OTP_INCORRECT');
    expect((await registration.verifyOtp({ challengeId, code: FIXTURE_OTP })).outcome).toBe('new_account');
  });

  it('expires a code by the clock, and lets a new one be requested at once', async () => {
    const { registration, advance } = setup();
    const { challengeId } = await registration.requestOtp({ mobile: NEW_NUMBER });
    advance(FIXTURE_OTP_LIFETIME_SECONDS + 1);
    expect(await refusal(registration.verifyOtp({ challengeId, code: FIXTURE_OTP }))).toBe('OTP_EXPIRED');
    expect(await refusal(registration.requestOtp({ mobile: NEW_NUMBER }))).toBe('accepted');
  });

  it('treats the review code as expired, and an expired challenge stays unusable', async () => {
    const { registration } = setup();
    const { challengeId } = await registration.requestOtp({ mobile: NEW_NUMBER });
    expect(await refusal(registration.verifyOtp({ challengeId, code: FIXTURE_EXPIRED_OTP }))).toBe('OTP_EXPIRED');
    expect(await refusal(registration.verifyOtp({ challengeId, code: FIXTURE_OTP }))).toBe('OTP_EXPIRED');
  });

  it('makes a second request for a live code wait', async () => {
    const { registration, advance } = setup();
    await registration.requestOtp({ mobile: NEW_NUMBER });
    expect(await refusal(registration.requestOtp({ mobile: NEW_NUMBER }))).toBe('OTP_RESEND_TOO_SOON');
    advance(FIXTURE_OTP_RESEND_SECONDS);
    expect(await refusal(registration.requestOtp({ mobile: NEW_NUMBER }))).toBe('accepted');
  });

  it('a new number gets no session until the email step completes', async () => {
    const { registration, session } = setup();
    const { challengeId } = await registration.requestOtp({ mobile: NEW_NUMBER });
    const result = await registration.verifyOtp({ challengeId, code: FIXTURE_OTP });
    if (result.outcome !== 'new_account') throw new Error('expected a new account');
    expect(await session.getSession()).toBeNull();
    expect(await refusal(registration.complete({ registrationToken: result.registrationToken, email: 'not-an-email' }))).toBe('invalid');
    expect(await session.getSession()).toBeNull();
    const emailChallenge = await registration.requestEmailCode({ registrationToken: result.registrationToken, email: 'owner@fixture.invalid' });
    await registration.verifyEmailCode({ challengeId: emailChallenge.challengeId, code: FIXTURE_EMAIL_CODE });
    await registration.complete({ registrationToken: result.registrationToken, email: 'owner@fixture.invalid' });
    expect(await session.getSession()).not.toBeNull();
    // The token is spent: it cannot create a second account.
    expect(await refusal(registration.complete({ registrationToken: result.registrationToken, email: 'owner@fixture.invalid' }))).toBe('REGISTRATION_EXPIRED');
  });

  it('an existing number is signed in after its code is proved, never registered again', async () => {
    const { registration, session } = setup();
    const { challengeId } = await registration.requestOtp({ mobile: EXISTING_NUMBER });
    expect(await session.getSession()).toBeNull();
    expect(await registration.verifyOtp({ challengeId, code: FIXTURE_OTP })).toEqual({ outcome: 'existing_account' });
    expect(await session.getSession()).not.toBeNull();
  });

  it('verifies the email by code, says nothing was sent, and refuses an unverified or changed address', async () => {
    const { registration, session, advance } = setup();
    const { challengeId } = await registration.requestOtp({ mobile: NEW_NUMBER });
    const result = await registration.verifyOtp({ challengeId, code: FIXTURE_OTP });
    if (result.outcome !== 'new_account') throw new Error('expected a new account');
    const token = result.registrationToken;

    expect(await refusal(registration.complete({ registrationToken: token, email: 'owner@fixture.invalid' }))).toBe('EMAIL_NOT_VERIFIED');
    expect(await refusal(registration.requestEmailCode({ registrationToken: token, email: 'not-an-email' }))).toBe('invalid');

    const first = await registration.requestEmailCode({ registrationToken: token, email: 'owner@fixture.invalid' });
    expect(first.delivery).toBe('simulated');
    expect(await refusal(registration.requestEmailCode({ registrationToken: token, email: 'owner@fixture.invalid' }))).toBe('EMAIL_CODE_RESEND_TOO_SOON');
    expect(await refusal(registration.verifyEmailCode({ challengeId: first.challengeId, code: '111111' }))).toBe('EMAIL_CODE_INCORRECT');
    expect(await refusal(registration.verifyEmailCode({ challengeId: first.challengeId, code: FIXTURE_EXPIRED_OTP }))).toBe('EMAIL_CODE_EXPIRED');

    // A corrected address needs its own code, and only the proved address can complete.
    const corrected = await registration.requestEmailCode({ registrationToken: token, email: 'shop@fixture.invalid' });
    await registration.verifyEmailCode({ challengeId: corrected.challengeId, code: FIXTURE_EMAIL_CODE });
    expect(await refusal(registration.complete({ registrationToken: token, email: 'owner@fixture.invalid' }))).toBe('EMAIL_NOT_VERIFIED');
    expect(await session.getSession()).toBeNull();

    // Codes expire by the clock too.
    advance(FIXTURE_OTP_RESEND_SECONDS);
    const late = await registration.requestEmailCode({ registrationToken: token, email: 'owner@fixture.invalid' });
    advance(FIXTURE_OTP_LIFETIME_SECONDS + 1);
    expect(await refusal(registration.verifyEmailCode({ challengeId: late.challengeId, code: FIXTURE_EMAIL_CODE }))).toBe('EMAIL_CODE_EXPIRED');
    expect(await refusal(registration.complete({ registrationToken: token, email: 'shop@fixture.invalid' }))).toBe('EMAIL_NOT_VERIFIED');
  });

  it('refuses the email step without a token from a verified number', async () => {
    const { registration } = setup();
    expect(await refusal(registration.requestEmailCode({ registrationToken: 'made-up', email: 'owner@fixture.invalid' }))).toBe('REGISTRATION_EXPIRED');
  });

  it('refuses to complete without a token from a verified number', async () => {
    const { registration } = setup();
    expect(await refusal(registration.complete({ registrationToken: 'made-up', email: 'owner@fixture.invalid' }))).toBe('REGISTRATION_EXPIRED');
  });
});
