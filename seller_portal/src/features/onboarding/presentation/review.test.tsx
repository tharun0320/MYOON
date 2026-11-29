import { beforeEach, describe, expect, it, vi } from 'vitest';
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { EMPTY_APPLICATION_CONTENT, RequestIdSchema } from '@myoon/contracts';
import { createNotConfiguredRepositories } from '../../../app/not-configured-repositories';
import { createFixtureRepositories } from '../../../fixtures';
import { renderApp } from '../../../test/render-app';

vi.setConfig({ testTimeout: 15_000 });

// Synthetic values only.
const ACCOUNT = '000000123456';
const GSTIN = '33ABCDE1234F1Z7';
const URL_PATH = '/onboarding/review';
const heading = () => screen.findByRole('heading', { level: 1, name: 'Review your application' });
const groupNamed = (name: string) => screen.getByRole('region', { name });
const allStorage = () =>
  [window.sessionStorage, window.localStorage]
    .flatMap((store) => Array.from({ length: store.length }, (_, index) => `${store.key(index) ?? ''}=${store.getItem(store.key(index) ?? '') ?? ''}`))
    .join(' ');

beforeEach(() => {
  // jsdom has no object URLs; the fixture store profile makes one per saved image.
  Object.defineProperty(URL, 'createObjectURL', { configurable: true, writable: true, value: () => 'blob:test/1' });
  Object.defineProperty(URL, 'revokeObjectURL', { configurable: true, writable: true, value: () => undefined });
});

/** A newcomer who has completed Screens 2–5 with synthetic values. */
async function completeApplicant() {
  const repositories = createFixtureRepositories({ latencyMs: 0 });
  await repositories.fixtureControls?.startSession('newcomer');
  await repositories.applications.save({
    applicationId: null,
    expectedRevision: null,
    content: {
      ...EMPTY_APPLICATION_CONTENT,
      gstin: GSTIN,
      legalName: 'Sample Threads Private Limited',
      storeName: 'Sample Threads',
      contactName: 'Sample Owner',
      businessType: 'private_limited',
      addressLine1: '12, Sample Street',
      city: 'Chennai',
      stateCode: '33',
      postalCode: '600001',
    },
    requestId: RequestIdSchema.parse(crypto.randomUUID()),
  });
  await repositories.storeProfile.save({
    categories: ['jewellery', 'accessories'],
    logo: { kind: 'replace', file: new File([new Uint8Array(10)], 'logo.png', { type: 'image/png' }) },
    storefront: { kind: 'keep' },
  });
  await repositories.storeLocation.save({
    landmark: 'Near the clock tower',
    weeklyHours: [1, 2, 3, 4, 5, 6].map((isoWeekday) => ({ isoWeekday, opensAt: '09:00', closesAt: '21:00' })),
  });
  await repositories.bankDetails.save({ accountHolderName: 'Sample Threads Private Limited', accountNumber: ACCOUNT, ifsc: 'ZZZZ0000001' });
  return repositories;
}

describe('Screen 6: agreement and review (/onboarding/review)', () => {
  it('opens on step 6 of 7 with steps 1–5 complete', async () => {
    await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    expect(screen.getByText('Step 6 of 7')).toBeInTheDocument();
    const steps = screen.getByRole('navigation', { name: 'Seller registration steps' });
    expect(steps).toHaveTextContent('Bank and payouts, completed');
    expect(steps).toHaveTextContent('Agreement and review, current step');
    expect(screen.getByRole('link', { name: 'Back' })).toHaveAttribute('href', '/onboarding/bank');
  });

  it('with nothing saved, shows truthful empty states and the screens that fix them', async () => {
    await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    expect(screen.getByText(/Some details are missing: Business and tax, Store profile, Location and hours, Bank and payouts\./)).toBeInTheDocument();
    expect(within(groupNamed('Account')).getByText('Mobile number').nextElementSibling).toHaveTextContent('Not available');
    expect(within(groupNamed('Account')).queryByRole('link')).not.toBeInTheDocument();
    expect(within(groupNamed('Bank and payouts')).getAllByText('Not provided')).toHaveLength(3);
    expect(screen.getByRole('link', { name: 'Edit business and tax' })).toHaveAttribute('href', '/onboarding/business');
    expect(screen.getByRole('link', { name: 'Edit store profile' })).toHaveAttribute('href', '/onboarding/store');
    expect(screen.getByRole('link', { name: 'Edit location and hours' })).toHaveAttribute('href', '/onboarding/location');
    expect(screen.getByRole('link', { name: 'Edit bank and payouts' })).toHaveAttribute('href', '/onboarding/bank');
    expect(screen.getAllByText('Details missing')).toHaveLength(4);
  });

  it('summarises saved details with sensitive values masked', async () => {
    const repositories = await completeApplicant();
    await renderApp(URL_PATH, { repositories });
    await heading();
    expect(screen.queryByText(/Some details are missing/)).not.toBeInTheDocument();
    const business = groupNamed('Business and tax');
    expect(business).toHaveTextContent('33••••••••••1Z7');
    expect(business).toHaveTextContent('Tamil Nadu');
    expect(business).toHaveTextContent('Not yet verified');
    const store = groupNamed('Store profile');
    expect(store).toHaveTextContent('Jewellery, Accessories');
    expect(store).toHaveTextContent('Private limited');
    expect(within(store).getByText('Store logo').nextElementSibling).toHaveTextContent('Preview added, not uploaded');
    expect(within(store).getByText('Storefront photo').nextElementSibling).toHaveTextContent('Not added');
    const location = groupNamed('Location and hours');
    expect(location).toHaveTextContent('Monday to Saturday: 09:00–21:00');
    expect(within(location).getByText('Closed').nextElementSibling).toHaveTextContent('Sunday');
    expect(location).toHaveTextContent('Near the clock tower');
    expect(location).not.toHaveTextContent(/pickup/i);
    const bank = groupNamed('Bank and payouts');
    expect(bank).toHaveTextContent('•••• 3456');
    expect(document.body).not.toHaveTextContent(ACCOUNT);
    expect(document.body).not.toHaveTextContent(GSTIN);
    expect(allStorage()).not.toContain(ACCOUNT);
    expect(allStorage()).not.toContain(GSTIN);
  });

  it('shows the agreement and fees as not yet available, with no invented terms', async () => {
    await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    expect(screen.getByRole('heading', { name: 'Seller terms are being finalized' })).toBeInTheDocument();
    expect(screen.getByText('Commission, applicable fees, and payout terms will be provided before you accept the seller agreement.')).toBeInTheDocument();
    expect(document.body).not.toHaveTextContent(/%|₹|\baccept the seller agreement\b.*checkbox/i);
    // Only the accuracy confirmation exists; nothing accepts terms.
    expect(screen.getAllByRole('checkbox')).toHaveLength(1);
    expect(screen.getByRole('checkbox', { name: 'I confirm that the information I provided is accurate.' })).toHaveAccessibleDescription(
      'This is not acceptance of the seller agreement.',
    );
  });

  it('Submit application is genuinely disabled, with its reason as visible text', async () => {
    await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    const submit = screen.getByRole('button', { name: 'Submit application' });
    expect(submit).toBeDisabled();
    expect(submit).not.toHaveAttribute('aria-disabled');
    expect(submit).toHaveAccessibleDescription('Submission opens once the seller agreement and fees are published.');
    expect(screen.getByText('Submission opens once the seller agreement and fees are published.')).toBeVisible();
    expect(submit.closest('form')).toBeNull();
  });

  it('neither mouse nor keyboard can submit; the draft and its declaration stay unchanged', async () => {
    const user = userEvent.setup();
    const repositories = await completeApplicant();
    const submitSpy = vi.spyOn(repositories.applications, 'submit');
    const saveSpy = vi.spyOn(repositories.applications, 'save');
    const before = await repositories.applications.get();
    const { router } = await renderApp(URL_PATH, { repositories });
    await heading();
    const submit = screen.getByRole('button', { name: 'Submit application' });
    const checkbox = screen.getByRole('checkbox', { name: 'I confirm that the information I provided is accurate.' });

    await user.click(checkbox);
    expect(checkbox).toBeChecked();
    await user.click(submit);
    // Keyboard: the disabled button is not in the tab order; Enter and Space on the checkbox do nothing else.
    checkbox.focus();
    await user.tab();
    expect(submit).not.toHaveFocus();
    expect(screen.getByRole('link', { name: 'Back' })).toHaveFocus();
    checkbox.focus();
    await user.keyboard('{Enter}');

    expect(submitSpy).not.toHaveBeenCalled();
    expect(saveSpy).not.toHaveBeenCalled();
    expect(screen.queryByRole('alert')).not.toBeInTheDocument();
    expect(screen.queryByRole('status')).not.toBeInTheDocument();
    expect(screen.queryByText(/Nothing has been sent/)).not.toBeInTheDocument();
    const after = await repositories.applications.get();
    expect(after?.status).toBe('draft');
    expect(after?.revision).toBe(before?.revision);
    expect(after?.content.declarationAccepted).toBe(false);
    expect(router.state.location.pathname).toBe(URL_PATH);
  });

  it('Edit opens the screen with its saved details', async () => {
    const user = userEvent.setup();
    const repositories = await completeApplicant();
    const { router } = await renderApp(URL_PATH, { repositories });
    await heading();
    await user.click(screen.getByRole('link', { name: 'Edit bank and payouts' }));
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/onboarding/bank');
    });
    expect(await screen.findByRole('textbox', { name: 'Account holder name' })).toHaveValue('Sample Threads Private Limited');
  });

  it('a submitted application cannot be reviewed here', async () => {
    await renderApp(URL_PATH, { persona: 'applicant' });
    expect(await screen.findByText(/can no longer be changed here/)).toBeInTheDocument();
  });

  it('fails closed when a details store is not available in this build', async () => {
    const repositories = await completeApplicant();
    await renderApp(URL_PATH, { repositories: { ...repositories, bankDetails: createNotConfiguredRepositories().bankDetails } });
    expect(await screen.findByRole('alert')).toHaveTextContent('Your application can’t be reviewed in this build yet.');
    expect(screen.queryByRole('button', { name: 'Submit application' })).not.toBeInTheDocument();
  });

  it('needs a signed-in seller; without a backend nothing is offered', async () => {
    await renderApp(URL_PATH, { repositories: createNotConfiguredRepositories() });
    expect(await screen.findByRole('link', { name: 'Go to sign-in' })).toHaveAttribute('href', '/sign-in?returnTo=%2Fonboarding%2Freview');
  });
});
