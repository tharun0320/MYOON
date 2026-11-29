import { describe, expect, it, vi } from 'vitest';
import { screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { RepositoryError, UserIdSchema } from '@myoon/contracts';
import { createNotConfiguredRepositories } from '../../../app/not-configured-repositories';
import type { SellerRepositories } from '../../../app/repositories';
import { renderApp } from '../../../test/render-app';
import type { RegistrationRepository, RegistrationResume } from '../domain/registration-repository';

const session = { userId: UserIdSchema.parse('00000000-0000-4000-8000-000000000107'), displayLabel: '+91 ••••• •0107', kind: 'supabase' as const };

function signedInWith(registration: Partial<RegistrationRepository>): SellerRepositories {
  const base = createNotConfiguredRepositories();
  return {
    ...base,
    session: { getSession: () => Promise.resolve(session), signOut: () => Promise.resolve() },
    sellerContext: { getContext: () => Promise.resolve({ userId: session.userId, memberships: [], application: null, account: { status: 'email_pending' } }) },
    registration: { ...base.registration, ...registration },
  };
}

describe('/register resumes an interrupted registration (Step 02B)', () => {
  it('continues at the email step with the pending address after a reload', async () => {
    const resume = vi.fn().mockResolvedValue({ registrationToken: 't1', mobile: '9000000107', email: 'owner@boutique.example', emailVerified: false } satisfies RegistrationResume);
    await renderApp('/register', { repositories: signedInWith({ resume }) });
    expect(await screen.findByRole('heading', { level: 1, name: 'Add your email address' })).toBeInTheDocument();
    expect(screen.getByLabelText('Email address')).toHaveValue('owner@boutique.example');
    expect(screen.getByText('+91 90000 00107 verified')).toBeInTheDocument();
    expect(resume).toHaveBeenCalledTimes(1);
  });

  it('only asks to finish when the email was already proved', async () => {
    const complete = vi.fn().mockResolvedValue(undefined);
    const resume = vi.fn().mockResolvedValue({ registrationToken: 't1', mobile: '9000000107', email: 'owner@boutique.example', emailVerified: true } satisfies RegistrationResume);
    const user = userEvent.setup();
    await renderApp('/register', { repositories: signedInWith({ resume, complete }) });
    expect(await screen.findByText(/owner@boutique\.example verified/)).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Verify and continue' }));
    expect(complete).toHaveBeenCalledWith({ registrationToken: 't1', email: 'owner@boutique.example' });
  });

  it('sends a signed-in user with nothing to resume to the landing rule', async () => {
    const resume = vi.fn().mockResolvedValue(null);
    const { router } = await renderApp('/register', { repositories: signedInWith({ resume }) });
    await vi.waitFor(() => {
      expect(router.state.location.pathname).not.toBe('/register');
    });
  });

  it('shows the server limits and delivery failures in plain words', async () => {
    const user = userEvent.setup();
    const requestEmailCode = vi
      .fn()
      .mockRejectedValueOnce(new RepositoryError('business_rule', 'x', { code: 'EMAIL_DELIVERY_FAILED' }))
      .mockRejectedValueOnce(new RepositoryError('business_rule', 'x', { code: 'EMAIL_CODE_LIMIT_REACHED' }));
    const resume = vi.fn().mockResolvedValue({ registrationToken: 't1', mobile: null, email: null, emailVerified: false } satisfies RegistrationResume);
    await renderApp('/register', { repositories: signedInWith({ resume, requestEmailCode }) });
    await user.type(await screen.findByLabelText('Email address'), 'owner@boutique.example');
    await user.click(screen.getByRole('button', { name: 'Continue' }));
    expect(await screen.findByText('The email could not be sent. Check the address and try again.')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Continue' }));
    expect(await screen.findByText('Too many codes were requested. Wait an hour, then try again.')).toBeInTheDocument();
  });
});
