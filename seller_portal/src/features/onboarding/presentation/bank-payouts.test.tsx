import { describe, expect, it, vi } from 'vitest';
import { screen, waitFor } from '@testing-library/react';
import userEvent, { type UserEvent } from '@testing-library/user-event';
import { createNotConfiguredRepositories } from '../../../app/not-configured-repositories';
import { createFixtureRepositories } from '../../../fixtures';
import { renderApp } from '../../../test/render-app';

// Whole-form journeys; see onboarding.test.tsx for the reasoning.
vi.setConfig({ testTimeout: 15_000 });

// Synthetic values only.
const ACCOUNT = '000000123456';
const IFSC = 'ZZZZ0000001';
const URL_PATH = '/onboarding/bank';
const heading = () => screen.findByRole('heading', { level: 1, name: 'Set up your payout account' });
const save = (user: UserEvent) => user.click(screen.getByRole('button', { name: 'Save and continue' }));
const holder = () => screen.getByRole('textbox', { name: 'Account holder name' });
// Concealed account numbers are password-type inputs, which have no textbox role.
const account = () => screen.getByLabelText<HTMLInputElement>('Bank account number');
const confirm = () => screen.getByLabelText<HTMLInputElement>('Confirm bank account number');
const ifsc = () => screen.getByRole('textbox', { name: 'IFSC code' });
/** Everything in session and local storage, as one string. */
const allStorage = () =>
  [window.sessionStorage, window.localStorage]
    .flatMap((store) => Array.from({ length: store.length }, (_, index) => `${store.key(index) ?? ''}=${store.getItem(store.key(index) ?? '') ?? ''}`))
    .join(' ');
const card = () => screen.getByRole('region', { name: 'Set up your payout account' });

describe('Screen 5: bank and payouts (/onboarding/bank)', () => {
  it('opens on step 5 of 7 with steps 1–4 complete and nothing pre-filled', async () => {
    await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    expect(screen.getByText('Step 5 of 7')).toBeInTheDocument();
    const steps = screen.getByRole('navigation', { name: 'Seller registration steps' });
    expect(steps).toHaveTextContent('Location and hours, completed');
    expect(steps).toHaveTextContent('Bank and payouts, current step');
    expect(holder()).toHaveValue('');
    expect(account()).toHaveValue('');
    expect(confirm()).toHaveValue('');
    expect(account()).toHaveAttribute('autocomplete', 'off');
    expect(confirm()).toHaveAttribute('autocomplete', 'off');
    expect(screen.getByText('Your bank details will be verified before payouts are enabled.')).toBeInTheDocument();
    expect(screen.queryByText(/^verified$|pending/i)).not.toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Back' })).toHaveAttribute('href', '/onboarding/location');
  });

  it('gives one message per empty field and focuses the first', async () => {
    const user = userEvent.setup();
    const { router } = await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    await save(user);
    expect(screen.getByText('Enter the account holder name.')).toBeInTheDocument();
    expect(screen.getByText('Enter your bank account number.')).toBeInTheDocument();
    expect(screen.getByText('Re-enter your bank account number.')).toBeInTheDocument();
    expect(screen.getByText('Enter your IFSC code.')).toBeInTheDocument();
    expect(screen.queryByRole('alert')).not.toBeInTheDocument();
    expect(holder()).toHaveFocus();
    expect(account()).toHaveAccessibleDescription('Enter your bank account number.');
    expect(router.state.location.pathname).toBe(URL_PATH);
  });

  it('strips spaces, uppercases the IFSC, catches a mismatch and keeps valid fields', async () => {
    const user = userEvent.setup();
    await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    await user.type(holder(), 'Sample Threads Private Limited');
    await user.type(account(), '0000 0012 3456');
    expect(account()).toHaveValue(ACCOUNT);
    await user.type(confirm(), '000000123465');
    await user.type(ifsc(), 'zzzz000001');
    expect(ifsc()).toHaveValue('ZZZZ000001');
    await save(user);
    expect(screen.getByText('Account numbers do not match.')).toBeInTheDocument();
    expect(screen.getByText(/valid IFSC code/)).toBeInTheDocument();
    expect(confirm()).toHaveFocus();
    expect(holder()).toHaveValue('Sample Threads Private Limited');
    expect(account()).toHaveValue(ACCOUNT);
    // No message repeats a number.
    expect(card().querySelectorAll('.bt-field__error').length).toBe(2);
    for (const message of card().querySelectorAll('.bt-field__error')) expect(message.textContent).not.toContain(ACCOUNT);
  });

  it('conceals both account numbers until Show, and Show/Hide never changes the value', async () => {
    const user = userEvent.setup();
    await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    expect(account()).toHaveAttribute('type', 'password');
    expect(confirm()).toHaveAttribute('type', 'password');
    expect(account()).toHaveAttribute('inputmode', 'numeric');
    expect(confirm()).toHaveAttribute('inputmode', 'numeric');
    await user.type(account(), ACCOUNT);
    await user.type(confirm(), '000000123465');

    await user.click(screen.getByRole('button', { name: 'Show bank account number' }));
    expect(account()).toHaveAttribute('type', 'text');
    expect(account()).toHaveValue(ACCOUNT);
    // Each field has its own control; the confirmation stays concealed.
    expect(confirm()).toHaveAttribute('type', 'password');
    expect(screen.getByRole('button', { name: 'Hide bank account number' })).toHaveFocus();

    await user.keyboard('{Enter}');
    expect(account()).toHaveAttribute('type', 'password');
    expect(account()).toHaveValue(ACCOUNT);

    await user.click(screen.getByRole('button', { name: 'Show confirmation number' }));
    expect(confirm()).toHaveAttribute('type', 'text');
    expect(confirm()).toHaveValue('000000123465');
    await user.click(screen.getByRole('button', { name: 'Hide confirmation number' }));
    expect(confirm()).toHaveAttribute('type', 'password');
    expect(confirm()).toHaveValue('000000123465');
  });

  it('accepts a pasted confirmation, which must still match', async () => {
    const user = userEvent.setup();
    const { router } = await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    await user.type(holder(), 'Sample Threads Private Limited');
    await user.type(account(), ACCOUNT);
    await user.click(confirm());
    await user.paste('000000123465');
    expect(confirm()).toHaveValue('000000123465');
    await user.type(ifsc(), IFSC);
    await save(user);
    expect(screen.getByText('Account numbers do not match.')).toBeInTheDocument();
    expect(card().querySelectorAll('.bt-field__error').length).toBe(1);
    expect(confirm()).toHaveFocus();

    await user.clear(confirm());
    await user.paste('0000 0012 3456');
    expect(confirm()).toHaveValue(ACCOUNT);
    expect(confirm()).not.toHaveAccessibleDescription();
    await save(user);
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/onboarding/review');
    });
  });

  it('refuses real-looking bank details in the preview, on the right field', async () => {
    const user = userEvent.setup();
    const { repositories } = await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    await user.type(holder(), 'Sample Owner');
    await user.type(account(), ACCOUNT);
    await user.type(confirm(), ACCOUNT);
    await user.type(ifsc(), 'ABCD0123456');
    await save(user);
    expect(await screen.findByText(/accepts only synthetic test bank details/)).toBeInTheDocument();
    await waitFor(() => {
      expect(ifsc()).toHaveFocus();
    });
    expect(await repositories.bankDetails.get()).toBeNull();
  });

  it('saves synthetic details, keeps only a mask, leaves no number behind, and goes on to Screen 6', async () => {
    const user = userEvent.setup();
    const { router, repositories, queryClient } = await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    await user.type(holder(), 'Sample Threads Private Limited');
    await user.type(account(), ACCOUNT);
    await user.type(confirm(), ACCOUNT);
    await user.type(ifsc(), IFSC);
    await save(user);
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/onboarding/review');
    });
    expect(await repositories.bankDetails.get()).toEqual({ accountHolderName: 'Sample Threads Private Limited', maskedAccountNumber: '•••• 3456', ifsc: IFSC });
    // Nothing kept the full number: browser storage, the query cache or the mutation cache.
    expect(allStorage()).not.toContain(ACCOUNT);
    expect(JSON.stringify(queryClient.getQueryCache().getAll().map((query) => query.state.data))).not.toContain(ACCOUNT);
    expect(JSON.stringify(queryClient.getMutationCache().getAll().map((mutation) => mutation.state.variables))).not.toContain(ACCOUNT);
  });

  it('a returning seller sees only the masked number and can keep it', async () => {
    const user = userEvent.setup();
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await repositories.fixtureControls?.startSession('newcomer');
    await repositories.bankDetails.save({ accountHolderName: 'Saved Holder', accountNumber: ACCOUNT, ifsc: IFSC });
    const { router } = await renderApp(URL_PATH, { repositories });
    await heading();
    expect(holder()).toHaveValue('Saved Holder');
    expect(account()).toHaveValue('');
    expect(account()).toHaveAccessibleDescription(/Saved: •••• 3456/);
    expect(card()).not.toHaveTextContent(ACCOUNT);
    expect(account()).toHaveAttribute('type', 'password');
    // A replacement number still needs its confirmation.
    await user.type(account(), '000000654321');
    await save(user);
    expect(screen.getByText('Re-enter your bank account number.')).toBeInTheDocument();
    expect(confirm()).toHaveFocus();
    await user.clear(account());
    await save(user);
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/onboarding/review');
    });
    expect(await repositories.bankDetails.get()).toEqual({ accountHolderName: 'Saved Holder', maskedAccountNumber: '•••• 3456', ifsc: IFSC });
  });

  it('a submitted application cannot be changed here', async () => {
    await renderApp(URL_PATH, { persona: 'applicant' });
    expect(await screen.findByText(/can no longer be changed here/)).toBeInTheDocument();
  });

  it('needs a signed-in seller; without a backend nothing is offered', async () => {
    await renderApp(URL_PATH, { repositories: createNotConfiguredRepositories() });
    expect(await screen.findByRole('link', { name: 'Go to sign-in' })).toHaveAttribute('href', '/sign-in?returnTo=%2Fonboarding%2Fbank');
  });

  it('shows the synthetic values only in a labelled development panel', async () => {
    await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    expect(screen.getByRole('complementary', { name: 'Development bank test values' })).toHaveTextContent(ACCOUNT);
    expect(card()).not.toHaveTextContent(ACCOUNT);
  });
});
