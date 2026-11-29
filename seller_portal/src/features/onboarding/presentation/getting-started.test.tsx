import { describe, expect, it, vi } from 'vitest';
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { RequestIdSchema } from '@myoon/contracts';
import { createNotConfiguredRepositories } from '../../../app/not-configured-repositories';
import { createFixtureRepositories } from '../../../fixtures';
import { renderApp } from '../../../test/render-app';

vi.setConfig({ testTimeout: 15_000 });

const URL_PATH = '/onboarding/status';
const heading = () => screen.findByRole('heading', { level: 1, name: 'Your seller application' });
const status = (name: string) => screen.findByRole('heading', { level: 2, name });
const rail = () => screen.getByRole('navigation', { name: 'Seller registration steps' });

describe('Screen 7: getting started (/onboarding/status)', () => {
  it('no application: not submitted, progress counts only the account step, and a way back to review', async () => {
    await renderApp(URL_PATH, { persona: 'newcomer' });
    await heading();
    await status('Your application is not submitted yet');
    // Not "Step 7 of 7": opening this page reaches no step.
    expect(screen.queryByText('Step 7 of 7')).not.toBeInTheDocument();
    expect(screen.getByText('Application status')).toBeInTheDocument();
    expect(screen.getByText('1 of 7 steps completed')).toBeInTheDocument();
    expect(rail()).toHaveTextContent('Create account, completed');
    expect(rail()).toHaveTextContent('Agreement and review, not started');
    expect(rail()).toHaveTextContent('Getting started, not started');
    expect(rail().querySelector('[aria-current]')).toBeNull();
    expect(screen.getByRole('link', { name: 'Review application' })).toHaveAttribute('href', '/onboarding/review');
    expect(screen.queryByRole('heading', { name: 'Application details' })).not.toBeInTheDocument();
    expect(screen.queryByText(/received|approved within/i)).not.toBeInTheDocument();
  });

  it('a draft is not shown as submitted, and incomplete steps are not marked done', async () => {
    await renderApp(URL_PATH, { persona: 'applicant-draft' });
    await status('Your application is not submitted yet');
    // Shown only while no seller agreement is published (fixtures publish none).
    expect(await screen.findByText(/Submission isn’t available yet/)).toBeInTheDocument();
    expect(screen.queryByText('Step 7 of 7')).not.toBeInTheDocument();
    expect(screen.getByText('1 of 7 steps completed')).toBeInTheDocument();
    expect(rail()).toHaveTextContent('Agreement and review, not started');
    expect(rail()).toHaveTextContent('Bank and payouts, not started');
    expect(rail()).toHaveTextContent('Getting started, not started');
    const details = screen.getByRole('heading', { name: 'Application details' }).parentElement;
    expect(details).toHaveTextContent('Not submitted');
    expect(screen.getByText(/synthetic fixture data/)).toBeInTheDocument();
  });

  it('submitted: under review, steps 1–6 done, review order as plain steps, no action, no promises', async () => {
    await renderApp(URL_PATH, { persona: 'applicant' });
    await status('Your application is under review');
    expect(screen.getByText('Step 7 of 7')).toBeInTheDocument();
    expect(screen.queryByText(/steps completed/)).not.toBeInTheDocument();
    expect(rail()).toHaveTextContent('Agreement and review, completed');
    expect(rail()).toHaveTextContent('Getting started, current step');
    const next = screen.getByRole('heading', { name: 'What happens next?' }).parentElement;
    expect(next).toHaveTextContent('not live progress');
    expect(within(next as HTMLElement).getAllByRole('listitem')).toHaveLength(5);
    expect(screen.queryByRole('link', { name: /dashboard|review application/i })).not.toBeInTheDocument();
    expect(document.body).not.toHaveTextContent(/24 hours|guarantee/i);
    expect(screen.getByText(/synthetic fixture data/)).toBeInTheDocument();
  });

  it('changes requested: shows the reviewer’s own message and an edit link per issue', async () => {
    await renderApp(URL_PATH, { persona: 'applicant-changes' });
    await status('Your application needs some updates');
    expect(screen.getByText(/Two details need correcting/)).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Edit shop or building and street' })).toHaveAttribute('href', '/onboarding/location');
    expect(screen.getByRole('link', { name: /^Edit legal business name/i })).toHaveAttribute('href', '/onboarding/business');
    expect(screen.getByRole('link', { name: 'Review details' })).toHaveAttribute('href', '/onboarding/review');
  });

  it('rejected: shows the stored reason, offers a new application (Step 03D), and no dashboard or resubmission', async () => {
    await renderApp(URL_PATH, { persona: 'applicant-rejected' });
    await status('Your application was not approved');
    expect(screen.getByText(/outside the launch area/)).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Start a new application' })).toHaveAttribute('href', '/onboarding/business');
    expect(screen.queryByRole('link', { name: /dashboard|submit/i })).not.toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Withdraw application' })).not.toBeInTheDocument();
  });

  it('withdraws only after confirmation, then offers a new application (Step 03D)', async () => {
    const user = userEvent.setup();
    await renderApp(URL_PATH, { persona: 'applicant-draft' });
    await status('Your application is not submitted yet');
    await user.click(screen.getByRole('button', { name: 'Withdraw application' }));
    const dialog = screen.getByRole('dialog', { name: 'Withdraw this application?' });
    await user.click(within(dialog).getByRole('button', { name: 'Keep application' }));
    expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
    await status('Your application is not submitted yet');

    await user.click(screen.getByRole('button', { name: 'Withdraw application' }));
    await user.click(within(screen.getByRole('dialog')).getByRole('button', { name: 'Withdraw application' }));
    await status('You withdrew your application');
    expect(screen.getByRole('link', { name: 'Start a new application' })).toHaveAttribute('href', '/onboarding/business');
  });

  it('approved: the dashboard link goes through the store guard, and store status stays separate', async () => {
    const user = userEvent.setup();
    const { router } = await renderApp(URL_PATH, { persona: 'approved-owner' });
    await status('Your seller application has been approved');
    const details = screen.getByRole('heading', { name: 'Application details' }).parentElement as HTMLElement;
    expect(within(details).getByText('Store status').nextElementSibling).toHaveTextContent('Awaiting approval');
    expect(screen.getByText(/approval and store activation are separate/)).toBeInTheDocument();
    expect(screen.getByText('Step 7 of 7')).toBeInTheDocument();
    const ready = screen.getByRole('heading', { name: 'Get your store ready' }).parentElement as HTMLElement;
    expect(within(ready).getAllByRole('link').map((link) => [link.textContent, link.getAttribute('href')])).toEqual([
      ['Complete your store profile', '/s/devfx-kalam-craft-house/store'],
      ['Review your store hours', '/s/devfx-kalam-craft-house/store/hours'],
      ['Add your first product', '/s/devfx-kalam-craft-house/products/new'],
      ['Check your inventory', '/s/devfx-kalam-craft-house/inventory'],
    ]);
    await user.click(screen.getByRole('link', { name: 'Go to seller dashboard' }));
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/s/devfx-kalam-craft-house');
    });
  });

  it('an approved application alone opens nothing: without a store membership there is no dashboard or store action', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await repositories.fixtureControls?.startSession('approved-owner');
    const context = await repositories.sellerContext.getContext();
    vi.spyOn(repositories.sellerContext, 'getContext').mockResolvedValue({ ...context, memberships: [] });
    await renderApp(URL_PATH, { repositories });
    await status('Your seller application has been approved');
    expect(screen.getByText(/isn’t linked to this account yet/)).toBeInTheDocument();
    expect(screen.queryByRole('link', { name: /dashboard/i })).not.toBeInTheDocument();
    expect(screen.queryByRole('heading', { name: 'Get your store ready' })).not.toBeInTheDocument();
  });

  it('copies the exact application ID and announces it', async () => {
    const user = userEvent.setup();
    const writeText = vi.fn(() => Promise.resolve());
    const { repositories } = await renderApp(URL_PATH, { persona: 'applicant' });
    Object.defineProperty(navigator, 'clipboard', { configurable: true, value: { writeText } });
    await status('Your application is under review');
    const id = (await repositories.applications.get())?.applicationId;
    await user.click(screen.getByRole('button', { name: 'Copy application ID' }));
    expect(writeText).toHaveBeenCalledWith(id);
    expect(await screen.findByRole('status')).toHaveTextContent('Copied');
  });

  it('says so when copying is refused', async () => {
    const user = userEvent.setup();
    await renderApp(URL_PATH, { persona: 'applicant' });
    Object.defineProperty(navigator, 'clipboard', { configurable: true, value: { writeText: () => Promise.reject(new Error('denied')) } });
    await status('Your application is under review');
    await user.click(screen.getByRole('button', { name: 'Copy application ID' }));
    expect(await screen.findByRole('status')).toHaveTextContent('Couldn’t copy. Select the ID to copy it.');
  });

  it('withdrawn: says so, without inventing a next step', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await repositories.fixtureControls?.startSession('applicant-draft');
    const draft = await repositories.applications.get();
    if (draft === null) throw new Error('fixture draft missing');
    await repositories.applications.withdraw({ applicationId: draft.applicationId, expectedRevision: draft.revision, reason: null, requestId: RequestIdSchema.parse(crypto.randomUUID()) });
    await renderApp(URL_PATH, { repositories });
    await status('You withdrew your application');
    expect(rail()).toHaveTextContent('Business and tax, not started');
    expect(screen.queryByRole('link', { name: /review application|dashboard/i })).not.toBeInTheDocument();
  });

  it('reading the page changes nothing', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await repositories.fixtureControls?.startSession('applicant');
    const spies = [vi.spyOn(repositories.applications, 'save'), vi.spyOn(repositories.applications, 'submit'), vi.spyOn(repositories.applications, 'withdraw')];
    const before = await repositories.applications.get();
    await renderApp(URL_PATH, { repositories });
    await status('Your application is under review');
    for (const spy of spies) expect(spy).not.toHaveBeenCalled();
    expect((await repositories.applications.get())?.revision).toBe(before?.revision);
  });

  it('the development panel previews other personas without touching any application', async () => {
    const user = userEvent.setup();
    await renderApp(URL_PATH, { persona: 'applicant' });
    await status('Your application is under review');
    const panel = screen.getByRole('complementary', { name: 'Development status preview' });
    await user.click(within(panel).getByText('Development only: preview another status'));
    await user.click(within(panel).getByRole('button', { name: 'Applicant asked for changes' }));
    await status('Your application needs some updates');
  });

  it('fails closed when the application service is not available', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await repositories.fixtureControls?.startSession('applicant');
    await renderApp(URL_PATH, { repositories: { ...repositories, applications: createNotConfiguredRepositories().applications } });
    expect(await screen.findByRole('alert')).toHaveTextContent('Your application status isn’t available in this build yet.');
    expect(screen.queryByRole('link', { name: /dashboard/i })).not.toBeInTheDocument();
  });

  it('needs a signed-in seller', async () => {
    await renderApp(URL_PATH, { repositories: createNotConfiguredRepositories() });
    expect(await screen.findByRole('link', { name: 'Go to sign-in' })).toHaveAttribute('href', '/sign-in?returnTo=%2Fonboarding%2Fstatus');
  });
});
