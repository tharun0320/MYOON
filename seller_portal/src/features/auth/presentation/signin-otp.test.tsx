import { describe, expect, it, vi } from 'vitest';
import { screen, within } from '@testing-library/react';
import userEvent, { type UserEvent } from '@testing-library/user-event';
import { RepositoryError } from '@myoon/contracts';
import { createNotConfiguredRepositories } from '../../../app/not-configured-repositories';
import type { SellerRepositories } from '../../../app/repositories';
import { renderApp } from '../../../test/render-app';
import type { SignInOtpChallenge, SignInRepository } from '../domain/sign-in-repository';

const challenge: SignInOtpChallenge = {
  challengeId: 'c1',
  maskedDestination: '+91 ••••• •0101',
  resendAfterSeconds: 60,
  expiresInSeconds: 300,
  delivery: 'simulated',
};

function withSignIn(signIn: Partial<SignInRepository>): SellerRepositories {
  return {
    ...createNotConfiguredRepositories(),
    signIn: { requestOtp: vi.fn().mockResolvedValue(challenge), verifyOtp: vi.fn(), ...signIn },
  };
}

async function requestCode(user: UserEvent, mobile = '9000000101') {
  await user.type(await screen.findByLabelText('Mobile number'), mobile);
  await user.click(screen.getByRole('button', { name: 'Send code' }));
  await screen.findByLabelText('6-digit code');
}

async function enterCode(user: UserEvent, code: string) {
  await user.type(screen.getByLabelText('6-digit code'), code);
  await user.click(screen.getByRole('button', { name: 'Verify and sign in' }));
}

describe('live returning-seller sign-in form (Step 01B)', () => {
  it('keeps the disabled, not-connected form when the build has no sign-in backend', async () => {
    await renderApp('/sign-in', { repositories: createNotConfiguredRepositories() });
    expect(await screen.findByText('This build has no seller backend connected.')).toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Send code' })).toBeDisabled();
  });

  it('validates the number before calling the backend', async () => {
    const user = userEvent.setup();
    const requestOtp = vi.fn();
    await renderApp('/sign-in', { repositories: withSignIn({ requestOtp }) });
    await user.type(await screen.findByLabelText('Mobile number'), '12345');
    await user.click(screen.getByRole('button', { name: 'Send code' }));
    expect(await screen.findByRole('alert')).toHaveTextContent('Enter a valid 10-digit mobile number.');
    expect(screen.getByLabelText('Mobile number')).toHaveFocus();
    expect(requestOtp).not.toHaveBeenCalled();
  });

  it('requests a code, then shows the masked number, the no-SMS note and the resend countdown', async () => {
    const user = userEvent.setup();
    const requestOtp = vi.fn().mockResolvedValue(challenge);
    await renderApp('/sign-in', { repositories: withSignIn({ requestOtp }) });
    await requestCode(user);
    expect(requestOtp).toHaveBeenCalledWith({ mobile: '9000000101' });
    expect(screen.getByText('+91 ••••• •0101')).toBeInTheDocument();
    expect(screen.getByText('Simulated verification preview. No SMS was sent.')).toBeInTheDocument();
    expect(screen.getByText(/Resend code in/)).toHaveTextContent('Resend code in 1:00');
    expect(screen.getByLabelText('6-digit code')).toHaveFocus();
  });

  it('shows one generic message for a wrong or expired code and clears the digits', async () => {
    const user = userEvent.setup();
    const verifyOtp = vi.fn().mockRejectedValue(new RepositoryError('invalid', 'x', { code: 'OTP_INCORRECT' }));
    await renderApp('/sign-in', { repositories: withSignIn({ verifyOtp }) });
    await requestCode(user);
    await enterCode(user, '111111');
    expect(await screen.findByRole('alert')).toHaveTextContent('That code is not correct or has expired.');
    expect(screen.getByLabelText('6-digit code')).toHaveValue('');
  });

  it('tells a verified number without seller access so, and offers registration', async () => {
    const user = userEvent.setup();
    const verifyOtp = vi.fn().mockResolvedValue({ outcome: 'no_seller_account' });
    await renderApp('/sign-in', { repositories: withSignIn({ verifyOtp }) });
    await requestCode(user);
    await enterCode(user, '222222');
    const alert = await screen.findByRole('alert');
    expect(alert).toHaveTextContent('This mobile number does not have seller access.');
    expect(within(alert).getByRole('link', { name: 'Create an account' })).toHaveAttribute('href', '/register');
    expect(screen.getByLabelText('Mobile number')).toBeInTheDocument();
  });

  it('leaves /sign-in for the return path after a successful verification', async () => {
    const user = userEvent.setup();
    const verifyOtp = vi.fn().mockResolvedValue({ outcome: 'signed_in' });
    const { router } = await renderApp('/sign-in?returnTo=/select-store', { repositories: withSignIn({ verifyOtp }) });
    await requestCode(user);
    await enterCode(user, '333333');
    expect(verifyOtp).toHaveBeenCalledWith({ challengeId: 'c1', code: '333333' });
    await vi.waitFor(() => {
      expect(router.state.location.pathname).toBe('/select-store');
    });
  });
});
