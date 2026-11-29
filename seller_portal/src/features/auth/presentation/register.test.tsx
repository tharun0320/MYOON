import { describe, expect, it, vi } from 'vitest';
import { fireEvent, screen, waitFor } from '@testing-library/react';
import userEvent, { type UserEvent } from '@testing-library/user-event';
import { createNotConfiguredRepositories } from '../../../app/not-configured-repositories';
import { createFixtureRepositories } from '../../../fixtures';
import { renderApp } from '../../../test/render-app';

const NEW_NUMBER = '9000000012';
const EXISTING_NUMBER = '9000000000';

const heading = (name: string) => screen.findByRole('heading', { level: 1, name });

async function sendOtp(user: UserEvent, mobile: string) {
  await user.type(screen.getByLabelText('Mobile number'), mobile);
  await user.click(screen.getByRole('button', { name: 'Send code' }));
  await heading('Verify your mobile number');
}

async function enterOtp(user: UserEvent, code: string) {
  await user.type(screen.getByLabelText('6-digit OTP'), code);
  await user.click(screen.getByRole('button', { name: 'Verify and continue' }));
}

describe('seller registration (/register)', () => {
  it('opens on the mobile state with the step indicator and a way to sign in', async () => {
    await renderApp('/register');
    expect(await heading('Create your seller account')).toBeInTheDocument();
    expect(screen.getByText('Step 1 of 7')).toBeInTheDocument();
    expect(screen.getByLabelText('Mobile number')).toHaveAttribute('inputmode', 'numeric');
    expect(screen.getByRole('link', { name: 'Sign in' })).toHaveAttribute('href', '/sign-in');
    expect(document.activeElement).toBe(document.body);
  });

  it('keeps the fixture test codes in a separate, labelled development panel', async () => {
    await renderApp('/register');
    await heading('Create your seller account');
    const panel = screen.getByRole('complementary', { name: 'Development test codes' });
    expect(panel).toHaveTextContent('Development only: test codes');
    expect(panel).toHaveTextContent('246810');
    expect(panel).toHaveTextContent('135790');
    // None of it is inside the seller-facing card.
    expect(screen.getByRole('region', { name: 'Create your seller account' })).not.toHaveTextContent('246810');
  });

  it('refuses an incomplete number, marks the field and focuses it', async () => {
    const user = userEvent.setup();
    await renderApp('/register');
    await heading('Create your seller account');
    await user.type(screen.getByLabelText('Mobile number'), '90000');
    await user.click(screen.getByRole('button', { name: 'Send code' }));
    expect(await screen.findByRole('alert')).toHaveTextContent('Enter a valid 10-digit mobile number.');
    expect(screen.getByLabelText('Mobile number')).toHaveAttribute('aria-invalid', 'true');
    expect(screen.getByLabelText('Mobile number')).toHaveFocus();
  });

  it('shows the number being verified, focuses the OTP field and keeps the number when editing', async () => {
    const user = userEvent.setup();
    await renderApp('/register');
    await heading('Create your seller account');
    await sendOtp(user, NEW_NUMBER);
    expect(screen.getByText('+91 90000 00012')).toBeInTheDocument();
    expect(screen.getByText('Step 1 of 7')).toBeInTheDocument();
    const otp = screen.getByLabelText('6-digit OTP');
    expect(otp).toHaveFocus();
    expect(otp).toHaveAttribute('autocomplete', 'one-time-code');
    expect(screen.getByText(/Resend OTP in/)).toBeInTheDocument();

    await user.click(screen.getByRole('button', { name: 'Edit number' }));
    await heading('Create your seller account');
    expect(screen.getByLabelText('Mobile number')).toHaveValue('90000 00012');
    expect(screen.getByLabelText('Mobile number')).toHaveFocus();
  });

  it('tells a wrong OTP from an expired one, and offers a new OTP when it has expired', async () => {
    const user = userEvent.setup();
    await renderApp('/register');
    await heading('Create your seller account');
    await sendOtp(user, NEW_NUMBER);

    await user.click(screen.getByRole('button', { name: 'Verify and continue' }));
    expect(await screen.findByRole('alert')).toHaveTextContent('Enter all 6 digits of the OTP.');

    await enterOtp(user, '111111');
    await waitFor(() => {
      expect(screen.getByRole('alert')).toHaveTextContent('That OTP is not correct. Check it and try again.');
    });
    expect(screen.getByLabelText('6-digit OTP')).toHaveValue('');
    expect(screen.queryByRole('button', { name: 'Resend OTP' })).not.toBeInTheDocument();

    await enterOtp(user, '000000');
    await waitFor(() => {
      expect(screen.getByRole('alert')).toHaveTextContent('This OTP has expired. Request a new one.');
    });
    await user.click(screen.getByRole('button', { name: 'Resend OTP' }));
    await waitFor(() => {
      expect(screen.getByText(/Resend OTP in/)).toBeInTheDocument();
    });
    expect(screen.queryByRole('alert')).not.toBeInTheDocument();
  });

  it('a new number continues to email and then into onboarding', async () => {
    const user = userEvent.setup();
    const { router } = await renderApp('/register');
    await heading('Create your seller account');
    await sendOtp(user, NEW_NUMBER);
    await enterOtp(user, '246810');

    await heading('Add your email address');
    expect(screen.getByText('Step 1 of 7')).toBeInTheDocument();
    expect(screen.getByText('+91 90000 00012 verified')).toBeInTheDocument();
    const email = screen.getByLabelText('Email address');
    expect(email).toHaveFocus();

    await user.click(screen.getByRole('button', { name: 'Continue' }));
    expect(await screen.findByRole('alert')).toHaveTextContent('Enter your email address.');
    await user.type(email, 'owner@fixture');
    await user.click(screen.getByRole('button', { name: 'Continue' }));
    expect(await screen.findByRole('alert')).toHaveTextContent('Enter a valid email address');
    await user.clear(email);
    await user.type(email, 'owner@fixture.invalid');
    await user.click(screen.getByRole('button', { name: 'Continue' }));

    // Email verification: still step 1, honest that nothing was sent, and no account until proved.
    await heading('Verify your email address');
    expect(screen.getByText('Step 1 of 7')).toBeInTheDocument();
    expect(screen.getByText(/This preview sends no email/)).toBeInTheDocument();
    expect(screen.getByText('owner@fixture.invalid')).toBeInTheDocument();
    expect(screen.getByLabelText('6-digit email code')).toHaveFocus();
    expect(router.state.location.pathname).toBe('/register');
    await user.type(screen.getByLabelText('6-digit email code'), '135790');
    await user.click(screen.getByRole('button', { name: 'Verify and continue' }));
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/onboarding/business');
    });
    expect(await screen.findByRole('heading', { level: 1, name: 'Tell us about your business' })).toBeInTheDocument();
  });

  it('checks the email code, refuses wrong and expired codes, and lets the address be corrected', async () => {
    const user = userEvent.setup();
    const { router } = await renderApp('/register');
    await heading('Create your seller account');
    await sendOtp(user, NEW_NUMBER);
    await enterOtp(user, '246810');
    await heading('Add your email address');
    await user.type(screen.getByLabelText('Email address'), 'owner@fixture.invalid');
    await user.click(screen.getByRole('button', { name: 'Continue' }));
    await heading('Verify your email address');

    await user.click(screen.getByRole('button', { name: 'Verify and continue' }));
    expect(await screen.findByRole('alert')).toHaveTextContent('Enter all 6 digits of the code.');
    expect(screen.getByText(/Request a new code in/)).toBeInTheDocument();

    await user.type(screen.getByLabelText('6-digit email code'), '111111');
    await user.click(screen.getByRole('button', { name: 'Verify and continue' }));
    await waitFor(() => {
      expect(screen.getByRole('alert')).toHaveTextContent('That code is not correct. Check it and try again.');
    });
    expect(screen.getByLabelText('6-digit email code')).toHaveValue('');

    await user.type(screen.getByLabelText('6-digit email code'), '000000');
    await user.click(screen.getByRole('button', { name: 'Verify and continue' }));
    await waitFor(() => {
      expect(screen.getByRole('alert')).toHaveTextContent('This code has expired. Request a new one.');
    });
    await user.click(screen.getByRole('button', { name: 'Request another code' }));
    await waitFor(() => {
      expect(screen.getByText(/Request a new code in/)).toBeInTheDocument();
    });

    // Correcting the address goes back with it kept, and needs a fresh code for the new one.
    await user.click(screen.getByRole('button', { name: 'Change email' }));
    await heading('Add your email address');
    const email = screen.getByLabelText('Email address');
    expect(email).toHaveValue('owner@fixture.invalid');
    expect(email).toHaveFocus();
    await user.clear(email);
    await user.type(email, 'shop@fixture.invalid');
    await user.click(screen.getByRole('button', { name: 'Continue' }));
    await heading('Verify your email address');
    expect(screen.getByText('shop@fixture.invalid')).toBeInTheDocument();
    await user.type(screen.getByLabelText('6-digit email code'), '135790');
    await user.click(screen.getByRole('button', { name: 'Verify and continue' }));
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/onboarding/business');
    });
  });

  it('an existing number looks the same until its OTP is proved, then is signed in with no email step', async () => {
    const user = userEvent.setup();
    const { router } = await renderApp('/register');
    await heading('Create your seller account');
    await sendOtp(user, EXISTING_NUMBER);
    // Nothing inside the card says whether this number has an account.
    const card = screen.getByRole('region', { name: 'Verify your mobile number' });
    expect(card).not.toHaveTextContent(/already|existing|registered/i);
    await enterOtp(user, '246810');
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/apply/status');
    });
    expect(screen.queryByRole('heading', { name: 'Add your email address' })).not.toBeInTheDocument();
  });

  it('sends one request when the form is submitted twice at once', async () => {
    const user = userEvent.setup();
    const repositories = createFixtureRepositories({ latencyMs: 20 });
    const requestOtp = vi.spyOn(repositories.registration, 'requestOtp');
    await renderApp('/register', { repositories });
    await heading('Create your seller account');
    await user.type(screen.getByLabelText('Mobile number'), NEW_NUMBER);
    const form = screen.getByLabelText('Mobile number').closest('form');
    if (form === null) throw new Error('form not found');
    fireEvent.submit(form);
    fireEvent.submit(form);
    await waitFor(() => {
      expect(screen.getByRole('button', { name: 'Sending code' })).toBeDisabled();
    });
    await heading('Verify your mobile number');
    expect(requestOtp).toHaveBeenCalledTimes(1);
  });

  it('says so, and creates nothing, in a build with no verification connected', async () => {
    const user = userEvent.setup();
    await renderApp('/register', { repositories: createNotConfiguredRepositories() });
    await heading('Create your seller account');
    expect(screen.queryByText(/Fixture preview/)).not.toBeInTheDocument();
    expect(screen.queryByRole('complementary', { name: 'Development test codes' })).not.toBeInTheDocument();
    await user.type(screen.getByLabelText('Mobile number'), NEW_NUMBER);
    await user.click(screen.getByRole('button', { name: 'Send code' }));
    expect(await screen.findByRole('alert')).toHaveTextContent('Mobile verification is not connected in this build yet');
    expect(screen.getByRole('heading', { level: 1, name: 'Create your seller account' })).toBeInTheDocument();
  });

  it('sends someone who is already signed in to their own landing page', async () => {
    const { router } = await renderApp('/register', { persona: 'newcomer' });
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/apply');
    });
  });

  it('is linked from the sign-in page', async () => {
    await renderApp('/sign-in');
    expect(await screen.findByRole('link', { name: 'Create an account' })).toHaveAttribute('href', '/register');
  });
});
