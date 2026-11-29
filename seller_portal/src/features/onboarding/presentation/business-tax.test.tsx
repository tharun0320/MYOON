import { describe, expect, it, vi } from 'vitest';
import { screen, waitFor } from '@testing-library/react';
import userEvent, { type UserEvent } from '@testing-library/user-event';
import { EMPTY_APPLICATION_CONTENT, RequestIdSchema } from '@myoon/contracts';
import { createNotConfiguredRepositories } from '../../../app/not-configured-repositories';
import { createFixtureRepositories } from '../../../fixtures';
import { renderApp } from '../../../test/render-app';

// Several whole-form journeys type into many fields; see onboarding.test.tsx for the reasoning.
vi.setConfig({ testTimeout: 15_000 });

const SYNTHETIC_GSTIN = '33ABCDE1234F1Z7';
const SYNTHETIC_PAN = 'ABCZE1234F';
const URL = '/onboarding/business';

const heading = () => screen.findByRole('heading', { level: 1, name: 'Tell us about your business' });
const save = (user: UserEvent) => user.click(screen.getByRole('button', { name: 'Save and continue' }));
const requestId = () => RequestIdSchema.parse(crypto.randomUUID());

async function newcomerWithDraft(content: Partial<typeof EMPTY_APPLICATION_CONTENT>) {
  const repositories = createFixtureRepositories({ latencyMs: 0 });
  await repositories.fixtureControls?.startSession('newcomer');
  await repositories.applications.save({
    applicationId: null,
    expectedRevision: null,
    content: { ...EMPTY_APPLICATION_CONTENT, ...content },
    requestId: requestId(),
  });
  return repositories;
}

describe('Screen 2: business and tax (/onboarding/business)', () => {
  it('opens on step 2 of 7 with one question and nothing else to fill', async () => {
    await renderApp(URL, { persona: 'newcomer' });
    await heading();
    expect(screen.getByText('Step 2 of 7')).toBeInTheDocument();
    expect(screen.getByRole('group', { name: 'Do you have a GSTIN?' })).toBeInTheDocument();
    expect(screen.queryByRole('textbox')).not.toBeInTheDocument();
    const steps = screen.getByRole('navigation', { name: 'Seller registration steps' });
    expect(steps).toHaveTextContent('Business and tax, current step');
    expect(steps).toHaveTextContent('Store profile');
    expect(steps).not.toHaveTextContent(/boutique/i);
  });

  it('asks for an answer before anything else, and focuses the first choice', async () => {
    const user = userEvent.setup();
    await renderApp(URL, { persona: 'newcomer' });
    await heading();
    await save(user);
    expect(screen.getByText('Choose whether your business has a GSTIN.')).toBeInTheDocument();
    expect(screen.getByRole('radio', { name: /Yes, my business is GST-registered/ })).toHaveFocus();
  });

  it('checks the GSTIN as it is typed, names its state, and refuses a wrong check digit', async () => {
    const user = userEvent.setup();
    await renderApp(URL, { persona: 'newcomer' });
    await heading();
    await user.click(screen.getByRole('radio', { name: /Yes, my business is GST-registered/ }));
    const gstin = screen.getByRole('textbox', { name: 'GSTIN' });
    // Incomplete: no message yet, neither error nor success.
    await user.type(gstin, '33abcde1234');
    expect(screen.queryByText('GSTIN format is correct')).not.toBeInTheDocument();
    expect(gstin).not.toHaveAttribute('aria-invalid');
    // Complete but wrong: a field-level error at once, and no 'format is correct'.
    await user.type(gstin, 'f1z5');
    expect(gstin).toHaveValue('33ABCDE1234F1Z5');
    expect(screen.getByText(/does not match its check digit/)).toBeInTheDocument();
    expect(gstin).toHaveAttribute('aria-invalid', 'true');
    expect(screen.queryByText('GSTIN format is correct')).not.toBeInTheDocument();
    expect(screen.getByText('Tamil Nadu')).toBeInTheDocument();
    expect(screen.getByText('State derived from your GSTIN.')).toBeInTheDocument();
    // No verification badge or 'pending' claim on this screen.
    expect(screen.queryByText(/pending|not yet verified/i)).not.toBeInTheDocument();
    expect(screen.queryByText(/boutique/i)).not.toBeInTheDocument();
    await save(user);
    expect(screen.getByText(/does not match its check digit/)).toBeInTheDocument();
    expect(screen.getByText('Enter your legal business name.')).toBeInTheDocument();
    expect(gstin).toHaveAttribute('aria-invalid', 'true');
    expect(gstin).toHaveFocus();
  });

  it('saves a GSTIN and legal name to the application without inventing a registration type', async () => {
    const user = userEvent.setup();
    const { router, repositories } = await renderApp(URL, { persona: 'newcomer' });
    await heading();
    await user.click(screen.getByRole('radio', { name: /Yes, my business is GST-registered/ }));
    await user.type(screen.getByRole('textbox', { name: 'GSTIN' }), SYNTHETIC_GSTIN);
    // Only now, with pattern and check digit right, the one-line message appears.
    expect(screen.getByText('GSTIN format is correct')).toBeInTheDocument();
    expect(screen.getByText('MYOON will review your GST details after submission.')).toBeInTheDocument();
    expect(screen.getByRole('textbox', { name: 'GSTIN' })).toHaveAccessibleDescription(/GSTIN format is correct/);
    await user.type(screen.getByRole('textbox', { name: 'Legal business name' }), 'Sample Threads Private Limited');
    await save(user);
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/onboarding/store');
    });
    const application = await repositories.applications.get();
    expect(application?.content.gstin).toBe(SYNTHETIC_GSTIN);
    expect(application?.content.legalName).toBe('Sample Threads Private Limited');
    expect(application?.content.taxpayerType).toBe('');
    expect(application?.content.tradeName).toBe('');
    expect(application?.content.businessType).toBe('');
  });

  it('a returning seller sees their answer, and a chosen registration type and other fields are kept', async () => {
    const user = userEvent.setup();
    const repositories = await newcomerWithDraft({
      taxpayerType: 'composition',
      gstin: SYNTHETIC_GSTIN,
      legalName: 'Old Name',
      tradeName: 'Keep This Trade Name',
      storeName: 'Keep This Boutique',
    });
    const { router } = await renderApp(URL, { repositories });
    await heading();
    expect(screen.getByRole('radio', { name: /Yes, my business is GST-registered/ })).toBeChecked();
    const legalName = screen.getByRole('textbox', { name: 'Legal business name' });
    await user.clear(legalName);
    await user.type(legalName, 'New Legal Name');
    await save(user);
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/onboarding/store');
    });
    const content = (await repositories.applications.get())?.content;
    expect(content?.legalName).toBe('New Legal Name');
    expect(content?.taxpayerType).toBe('composition');
    expect(content?.tradeName).toBe('Keep This Trade Name');
    expect(content?.storeName).toBe('Keep This Boutique');
  });

  it('refuses a PAN that could be real, and keeps nothing', async () => {
    const user = userEvent.setup();
    const { repositories } = await renderApp(URL, { persona: 'newcomer' });
    await heading();
    await user.click(screen.getByRole('radio', { name: /No, my business is not GST-registered/ }));
    expect(screen.getByText('Selling without a GSTIN')).toBeInTheDocument();
    expect(screen.queryByText(/pending|not yet verified/i)).not.toBeInTheDocument();
    await user.type(screen.getByRole('textbox', { name: 'Name as per PAN' }), 'Sample Owner');
    await user.type(screen.getByRole('textbox', { name: 'PAN' }), 'abcpe1234f');
    await save(user);
    expect(await screen.findByText(/accepts only synthetic test PANs/)).toBeInTheDocument();
    expect(screen.getByRole('textbox', { name: 'PAN' })).toHaveFocus();
    expect(await repositories.taxIdentity.get()).toBeNull();
    expect(await repositories.applications.get()).toBeNull();
  });

  it('a business without GST saves synthetic PAN details apart from the application, masked and never in storage', async () => {
    const user = userEvent.setup();
    const { router, repositories } = await renderApp(URL, { persona: 'newcomer' });
    await heading();
    await user.click(screen.getByRole('radio', { name: /No, my business is not GST-registered/ }));
    await save(user);
    expect(screen.getByText('Enter the name exactly as it is printed on the PAN card.')).toBeInTheDocument();
    expect(screen.getByText('Enter your PAN.')).toBeInTheDocument();
    await user.type(screen.getByRole('textbox', { name: 'Name as per PAN' }), 'Sample Owner');
    await user.type(screen.getByRole('textbox', { name: 'PAN' }), SYNTHETIC_PAN);
    await user.type(screen.getByRole('textbox', { name: /GST Enrolment ID/ }), 'TEST0000000001');
    await save(user);
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/onboarding/store');
    });
    const content = (await repositories.applications.get())?.content;
    expect(content?.taxpayerType).toBe('unregistered');
    expect(content?.gstin).toBe('');
    expect(await repositories.taxIdentity.get()).toEqual({ nameAsPerPan: 'Sample Owner', maskedPan: '••••••234F', enrolmentId: 'TEST0000000001' });
    const stored = Object.keys(window.sessionStorage).map((key) => window.sessionStorage.getItem(key) ?? '');
    expect(stored.join(' ')).not.toContain(SYNTHETIC_PAN);
  });

  it('switching to "yes" drops saved PAN details', async () => {
    const user = userEvent.setup();
    const repositories = await newcomerWithDraft({ taxpayerType: 'unregistered' });
    await repositories.taxIdentity.save({ nameAsPerPan: 'Sample Owner', pan: SYNTHETIC_PAN, enrolmentId: '' });
    await renderApp(URL, { repositories });
    await heading();
    expect(screen.getByRole('radio', { name: /No, my business is not GST-registered/ })).toBeChecked();
    expect(screen.getByText(/Saved: ••••••234F/)).toBeInTheDocument();
    await user.click(screen.getByRole('radio', { name: /Yes, my business is GST-registered/ }));
    await user.type(screen.getByRole('textbox', { name: 'GSTIN' }), SYNTHETIC_GSTIN);
    await user.type(screen.getByRole('textbox', { name: 'Legal business name' }), 'Sample Threads');
    await save(user);
    await waitFor(async () => {
      expect(await repositories.taxIdentity.get()).toBeNull();
    });
    expect((await repositories.applications.get())?.content.taxpayerType).toBe('');
  });

  it('a submitted application cannot be changed here', async () => {
    await renderApp(URL, { persona: 'applicant' });
    expect(await screen.findByText(/can no longer be changed here/)).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'View application status' })).toHaveAttribute('href', '/onboarding/status');
    expect(screen.queryByRole('group', { name: 'Do you have a GSTIN?' })).not.toBeInTheDocument();
  });

  it('a rejected application is history: Screen 2 starts a fresh one (Step 03D)', async () => {
    await renderApp(URL, { persona: 'applicant-rejected' });
    expect(await screen.findByRole('group', { name: 'Do you have a GSTIN?' })).toBeInTheDocument();
    expect(screen.queryByText(/can no longer be changed here/)).not.toBeInTheDocument();
    for (const radio of screen.getAllByRole('radio')) expect(radio).not.toBeChecked();
  });

  it('shows the synthetic test values only in a labelled development panel', async () => {
    await renderApp(URL, { persona: 'newcomer' });
    await heading();
    const panel = screen.getByRole('complementary', { name: 'Development test values' });
    expect(panel).toHaveTextContent(SYNTHETIC_PAN);
    expect(screen.getByRole('region', { name: 'Tell us about your business' })).not.toHaveTextContent(SYNTHETIC_PAN);
  });

  it('needs a signed-in seller: without one it points to sign-in, and nothing is offered', async () => {
    await renderApp(URL, { repositories: createNotConfiguredRepositories() });
    expect(await screen.findByRole('link', { name: 'Go to sign-in' })).toHaveAttribute('href', '/sign-in?returnTo=%2Fonboarding%2Fbusiness');
    expect(screen.queryByText('Do you have a GSTIN?')).not.toBeInTheDocument();
  });

  it('continues to Screen 3 on the same application', async () => {
    const user = userEvent.setup();
    const { router } = await renderApp(URL, { persona: 'newcomer' });
    await heading();
    await user.click(screen.getByRole('radio', { name: /Yes, my business is GST-registered/ }));
    await user.type(screen.getByRole('textbox', { name: 'GSTIN' }), SYNTHETIC_GSTIN);
    await user.type(screen.getByRole('textbox', { name: 'Legal business name' }), 'Sample Threads');
    await save(user);
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/onboarding/store');
    });
    expect(await screen.findByRole('heading', { level: 1, name: 'Set up your store' })).toBeInTheDocument();
  });
});
