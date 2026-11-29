import { describe, expect, it, vi } from 'vitest';
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { RepositoryError } from '@myoon/contracts';
import { createNotConfiguredRepositories } from '../../../app/not-configured-repositories';
import { renderApp } from '../../../test/render-app';
import { sanitizeReturnTo } from '../session-queries';

describe('returning seller sign-in (/sign-in)', () => {
  it('renders the mobile-number companion UI, single header registration link, and updated copy without step indicator', async () => {
    await renderApp('/sign-in');

    expect(await screen.findByRole('heading', { level: 1, name: 'Sign in to your store' })).toBeInTheDocument();
    expect(screen.getByText('Welcome back, seller.')).toBeInTheDocument();
    expect(document.querySelector('.reg-hero__title')).toHaveTextContent(/^Welcome back to MYOON$/);
    expect(screen.getByText('Manage your store, track orders and grow your business—all in one place.')).toBeInTheDocument();

    expect(screen.getByText('Order management')).toBeInTheDocument();
    expect(screen.getByText('Inventory control')).toBeInTheDocument();
    expect(screen.getByText('Store performance')).toBeInTheDocument();
    expect(screen.queryByText(/Step 1 of 7/)).not.toBeInTheDocument();

    const mobile = screen.getByLabelText('Mobile number');
    expect(mobile).toBeDisabled();
    expect(mobile).toHaveAttribute('type', 'tel');
    expect(mobile).toHaveAttribute('inputmode', 'numeric');
    expect(mobile).toHaveAttribute('autocomplete', 'tel-national');
    expect(mobile).toHaveAttribute('placeholder', 'Enter your mobile number');
    expect(screen.getByText('+91')).toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Send code' })).toBeDisabled();

    expect(screen.getByText('Sign-in is unavailable in this preview. No verification code will be sent.')).toBeInTheDocument();
    expect(screen.getByText('Use the mobile number registered with MYOON.')).toBeInTheDocument();

    const registerLinks = screen.getAllByRole('link', { name: /create/i });
    expect(registerLinks).toHaveLength(1);
    expect(registerLinks[0]).toHaveAttribute('href', '/register');
    const card = screen.getByRole('region', { name: 'Sign in to your store' });
    expect(within(card).queryByRole('link')).not.toBeInTheDocument();
  });

  it('keeps fixture personas collapsed outside the card and returns focus on Escape', async () => {
    const user = userEvent.setup();
    await renderApp('/sign-in');
    await screen.findByRole('heading', { level: 1, name: 'Sign in to your store' });

    const card = screen.getByRole('region', { name: 'Sign in to your store' });
    expect(within(card).queryByRole('button', { name: /^Preview as:/ })).not.toBeInTheDocument();
    expect(within(card).queryByText('Open fixture preview')).not.toBeInTheDocument();

    const disclosure = screen.getByRole('complementary', { name: 'Fixture preview accounts' });
    const details = disclosure.querySelector('details');
    if (details === null) throw new Error('Expected details element in SignInDevPanel');
    expect(details).not.toHaveAttribute('open');

    await user.click(screen.getByText('Open fixture preview'));
    expect(details).toHaveAttribute('open');
    expect(within(disclosure).getAllByRole('button', { name: /^Preview as:/ })).toHaveLength(8);

    const firstPersona = within(disclosure).getByRole('button', { name: /Preview as: Owner of several stores/ });
    firstPersona.focus();
    await user.keyboard('{Escape}');
    expect(details).not.toHaveAttribute('open');
    expect(screen.getByText('Open fixture preview').closest('summary')).toHaveFocus();
  });

  it('recovers cleanly if session verification fails initially', async () => {
    const user = userEvent.setup();
    const base = createNotConfiguredRepositories();
    const getSession = vi
      .fn<() => ReturnType<typeof base.session.getSession>>()
      .mockRejectedValueOnce(new RepositoryError('unknown', 'Session unavailable'))
      .mockResolvedValueOnce(null);

    await renderApp('/sign-in', {
      repositories: {
        ...base,
        session: {
          getSession,
          signOut: () => base.session.signOut(),
        },
      },
    });

    const alert = await screen.findByRole('alert');
    expect(alert).toHaveTextContent('Could not verify your session status.');
    await user.click(within(alert).getByRole('button', { name: 'Try again' }));
    await waitFor(() => {
      expect(screen.queryByRole('alert')).not.toBeInTheDocument();
    });
    expect(screen.getByText('This build has no seller backend connected.')).toBeInTheDocument();
  });

  it('fails closed in production/not-configured mode without exposing any fixture controls', async () => {
    await renderApp('/sign-in', { repositories: createNotConfiguredRepositories() });
    expect(await screen.findByRole('heading', { level: 1, name: 'Sign in to your store' })).toBeInTheDocument();
    expect(screen.getByLabelText('Mobile number')).toBeDisabled();
    expect(screen.getByRole('button', { name: 'Send code' })).toBeDisabled();
    expect(screen.getByText('This build has no seller backend connected.')).toBeInTheDocument();
    expect(screen.queryByText('Open fixture preview')).not.toBeInTheDocument();
    expect(screen.queryByRole('complementary', { name: 'Fixture preview accounts' })).not.toBeInTheDocument();
  });

  it('sanitizes returnTo parameters against open redirects, sign-in loops, and bearer tokens', () => {
    expect(sanitizeReturnTo('/s/devfx-indigo-loom/orders')).toBe('/s/devfx-indigo-loom/orders');
    expect(sanitizeReturnTo('/accept-invite')).toBe('/accept-invite');
    expect(sanitizeReturnTo('https://evil.invalid')).toBeNull();
    expect(sanitizeReturnTo('//evil.invalid/path')).toBeNull();
    expect(sanitizeReturnTo('/sign-in?returnTo=/s/devfx-indigo-loom')).toBeNull();
    expect(sanitizeReturnTo('/accept-invite?token=secret')).toBeNull();
  });

  it('preserves post-login routing for every supported account state', async () => {
    const cases: { persona: string; expectedPath: string }[] = [
      { persona: 'approved-owner', expectedPath: '/s/devfx-kalam-craft-house' },
      { persona: 'owner-multi', expectedPath: '/select-store' },
      { persona: 'staff-single', expectedPath: '/s/devfx-indigo-loom' },
      { persona: 'applicant', expectedPath: '/apply/status' },
      { persona: 'applicant-draft', expectedPath: '/apply/status' },
      { persona: 'applicant-changes', expectedPath: '/apply/status' },
      { persona: 'applicant-rejected', expectedPath: '/apply/status' },
      { persona: 'newcomer', expectedPath: '/apply' },
    ];

    for (const entry of cases) {
      window.sessionStorage.clear();
      const rendered = await renderApp('/', { persona: entry.persona });
      await waitFor(() => {
        expect(rendered.router.state.location.pathname).toBe(entry.expectedPath);
      });
      rendered.unmount();
    }
  });
});
