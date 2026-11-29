import { beforeEach, describe, expect, it, vi } from 'vitest';
import { screen, waitFor, within } from '@testing-library/react';
import userEvent, { type UserEvent } from '@testing-library/user-event';
import { EMPTY_APPLICATION_CONTENT } from '@myoon/contracts';
import { createFixtureBackend } from '../../../fixtures';
import { renderApp } from '../../../test/render-app';

// These are whole-wizard journeys: they type 200–250 characters key by key (user-event's
// default pause between keys is kept on purpose, so React renders after every keystroke) and
// re-render the full form each time. On an idle machine the longest take 4.5–4.7s, too close
// to Vitest's 5s default to survive normal CPU load. 15s keeps a real hang a failure.
vi.setConfig({ testTimeout: 15_000 });

async function backendAs(persona: string) {
  const backend = createFixtureBackend({ latencyMs: 0 });
  await backend.repositories.fixtureControls?.startSession(persona);
  return backend;
}

const stepHeading = (name: string) => screen.findByRole('heading', { level: 2, name });

async function fillBoutique(user: UserEvent) {
  await user.type(screen.getByLabelText('Boutique name'), 'Fixture Newcomer Boutique');
  await user.type(screen.getByLabelText('Speciality'), 'Linen essentials');
  await user.click(screen.getByLabelText('Womenswear'));
  await user.type(screen.getByLabelText('About your boutique'), 'Everyday linen shirts and dresses, cut and finished in our studio.');
}

async function fillContact(user: UserEvent) {
  await user.type(screen.getByLabelText('Contact person'), 'Fixture Newcomer');
  await user.type(screen.getByLabelText('Contact email'), 'newcomer@fixture.invalid');
  await user.type(screen.getByLabelText('Contact phone'), '+10000000004');
  await user.type(screen.getByLabelText('Shop or building and street'), '4 Sample Street');
  await user.type(screen.getByLabelText('City'), 'Chennai');
  await user.selectOptions(screen.getByLabelText('State'), 'Tamil Nadu');
  await user.type(screen.getByLabelText('PIN code'), '600004');
}

async function fillBusiness(user: UserEvent) {
  await user.type(screen.getByLabelText('Legal business name'), 'Fixture Newcomer Boutique');
  await user.selectOptions(screen.getByLabelText('Type of business'), 'Sole proprietorship');
  await user.click(screen.getByLabelText('Registered (regular GST)'));
  await user.type(screen.getByLabelText(/^GSTIN/), '33abcde1234f1z7');
}

beforeEach(() => {
  window.sessionStorage.clear();
});

describe('application wizard (/apply)', () => {
  it('Next validates the step, lists the problems and moves focus to the summary', async () => {
    const user = userEvent.setup();
    await renderApp('/apply', { persona: 'newcomer' });
    expect(await stepHeading('Your boutique')).toBeInTheDocument();
    expect(screen.getByRole('button', { name: /Your boutique/ })).toHaveAttribute('aria-current', 'step');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    const summary = await screen.findByRole('alert');
    expect(summary).toHaveTextContent('Fix 4 things before continuing');
    expect(summary).toHaveFocus();
    await user.click(within(summary).getByRole('button', { name: /Boutique name/ }));
    await waitFor(() => {
      expect(screen.getByLabelText('Boutique name')).toHaveFocus();
    });
  });

  it('moves between steps with Next and Back, focusing each step heading', async () => {
    const user = userEvent.setup();
    const { router } = await renderApp('/apply', { persona: 'newcomer' });
    await stepHeading('Your boutique');
    await fillBoutique(user);
    await user.click(screen.getByRole('button', { name: 'Next' }));
    expect(await stepHeading('Contact and address')).toHaveFocus();
    expect(router.state.location.search).toBe('?step=contact');
    await user.click(screen.getByRole('button', { name: 'Back' }));
    expect(await stepHeading('Your boutique')).toHaveFocus();
    expect(screen.getByLabelText('Boutique name')).toHaveValue('Fixture Newcomer Boutique');
  });

  it('saves a partial draft and the seller context follows', async () => {
    const user = userEvent.setup();
    const backend = await backendAs('newcomer');
    await renderApp('/apply', { repositories: backend.repositories });
    await stepHeading('Your boutique');
    await user.type(screen.getByLabelText('Boutique name'), 'Half Done Boutique');
    await user.click(screen.getByRole('button', { name: 'Save draft' }));
    expect(await screen.findByText(/^Draft saved at/)).toBeInTheDocument();
    expect(screen.getByText(/All changes saved/)).toBeInTheDocument();
    const context = await backend.repositories.sellerContext.getContext();
    expect(context.application).toMatchObject({ status: 'draft', proposedStoreName: 'Half Done Boutique' });
  });

  it('refuses to save a malformed value', async () => {
    const user = userEvent.setup();
    const backend = await backendAs('newcomer');
    await renderApp('/apply?step=contact', { repositories: backend.repositories });
    await stepHeading('Contact and address');
    await user.type(screen.getByLabelText('PIN code'), '12');
    await user.click(screen.getByRole('button', { name: 'Save draft' }));
    expect(await screen.findByRole('alert')).toHaveTextContent('PIN code: Enter a 6-digit PIN code.');
    expect(await backend.repositories.applications.get()).toBeNull();
  });

  it('resumes a saved draft at the first incomplete step', async () => {
    await renderApp('/apply', { persona: 'applicant-draft' });
    expect(await stepHeading('Contact and address')).toBeInTheDocument();
    expect(screen.getByLabelText('Contact email')).toHaveValue('draft.applicant@fixture.invalid');
    expect(screen.getByText(/All changes saved/)).toBeInTheDocument();
  });

  it('completes, reviews and submits an application exactly once', async () => {
    const user = userEvent.setup();
    const backend = await backendAs('newcomer');
    const { router } = await renderApp('/apply', { repositories: backend.repositories });
    await stepHeading('Your boutique');
    await fillBoutique(user);
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await stepHeading('Contact and address');
    await fillContact(user);
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await stepHeading('Business and tax');
    await fillBusiness(user);
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await stepHeading('Logo and cover');
    await user.click(screen.getAllByLabelText('Teal')[0] as HTMLElement);
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await stepHeading('Review and submit');

    expect(screen.getByText('33ABCDE1234F1Z7')).toBeInTheDocument();
    expect(screen.getByText('Not verified')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Submit application' }));
    expect(await screen.findByRole('alert')).toHaveTextContent('Declaration: Confirm that the details are correct.');
    await user.click(screen.getByLabelText(/I confirm these details are correct/));
    await user.click(screen.getByRole('button', { name: 'Submit application' }));

    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/apply/status');
    });
    expect(await screen.findByText('Application submitted. The MYOON team will review it.')).toBeInTheDocument();
    const app = await backend.repositories.applications.get();
    expect(app).toMatchObject({ status: 'submitted', gstinVerification: 'unverified' });
    expect(app?.history.filter((h) => h.status === 'submitted')).toHaveLength(1);
  });

  it('hides the GSTIN for a business that is not registered for GST', async () => {
    const user = userEvent.setup();
    await renderApp('/apply?step=business', { persona: 'newcomer' });
    await stepHeading('Business and tax');
    expect(screen.getByLabelText(/^GSTIN/)).toBeInTheDocument();
    await user.click(screen.getByLabelText('Not registered for GST'));
    expect(screen.queryByLabelText(/^GSTIN/)).not.toBeInTheDocument();
  });

  it('shows the reviewer’s corrections on the right step and resubmits', async () => {
    const user = userEvent.setup();
    const backend = await backendAs('applicant-changes');
    const { router } = await renderApp('/apply?step=contact', { repositories: backend.repositories });
    await stepHeading('Contact and address');
    expect(screen.getByText(/Two details need correcting/)).toBeInTheDocument();
    expect(screen.getByRole('list', { name: 'Corrections asked for on this step' })).toHaveTextContent('Add the shop or building number');
    const street = screen.getByLabelText('Shop or building and street');
    await user.clear(street);
    await user.type(street, 'Shop 12, Sample Road');
    await user.click(screen.getByRole('button', { name: /Review and submit/ }));
    await stepHeading('Review and submit');
    expect(screen.getByText(/MYOON asked: Use the legal name exactly/)).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Resubmit application' }));
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/apply/status');
    });
    expect((await backend.repositories.applications.get())?.status).toBe('submitted');
  });

  it('a save from another session shows a conflict and keeps the form until the seller reloads', async () => {
    const user = userEvent.setup();
    const backend = await backendAs('applicant-draft');
    await renderApp('/apply?step=contact', { repositories: backend.repositories });
    await stepHeading('Contact and address');
    const app = await backend.repositories.applications.get();
    if (app === null) throw new Error('missing draft');
    backend.applicationReviewer.concurrentApplicantEdit(app.applicationId, { city: 'Madurai' });
    await user.type(screen.getByLabelText('City'), 'Chennai');
    await user.click(screen.getByRole('button', { name: 'Save draft' }));
    expect(await screen.findByText(/changed in another tab or session/)).toBeInTheDocument();
    expect(screen.getByLabelText('City')).toHaveValue('Chennai');
    await user.click(screen.getByRole('button', { name: 'Load the latest saved version' }));
    await waitFor(() => {
      expect(screen.getByLabelText('City')).toHaveValue('Madurai');
    });
  });

  it('a submitted application is locked; an existing seller gets a notice instead of the form', async () => {
    const applicant = await renderApp('/apply', { persona: 'applicant' });
    expect(await screen.findByText('Under review')).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Save draft' })).not.toBeInTheDocument();
    applicant.unmount();
    window.sessionStorage.clear();
    await renderApp('/apply', { persona: 'owner-multi' });
    expect(await screen.findByText(/This account already manages stores on MYOON/)).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Save draft' })).not.toBeInTheDocument();
  });
});

describe('application status (/apply/status)', () => {
  it('changes requested: the message, each correction and a link to fix it', async () => {
    await renderApp('/apply/status', { persona: 'applicant-changes' });
    // Feedback panel and history both carry the reviewer message.
    expect((await screen.findAllByText(/Two details need correcting/)).length).toBe(2);
    expect(screen.getByRole('link', { name: 'Fix shop or building and street' })).toHaveAttribute('href', '/apply?step=contact');
    expect(screen.getByRole('link', { name: 'Fix legal business name' })).toHaveAttribute('href', '/apply?step=business');
    expect(screen.getAllByText(/Not verified/).length).toBeGreaterThan(0);
  });

  it('rejected: the reason, then a new application can be started', async () => {
    const user = userEvent.setup();
    const backend = await backendAs('applicant-rejected');
    await renderApp('/apply/status', { repositories: backend.repositories });
    expect((await screen.findAllByText(/outside the launch area/)).length).toBe(2);
    await user.click(screen.getByRole('link', { name: 'Start a new application' }));
    await stepHeading('Your boutique');
    expect(screen.getByLabelText('Boutique name')).toHaveValue('');
    await user.type(screen.getByLabelText('Boutique name'), 'Second Try');
    await user.click(screen.getByRole('button', { name: 'Save draft' }));
    expect(await screen.findByText(/^Draft saved at/)).toBeInTheDocument();
    expect((await backend.repositories.applications.get())?.status).toBe('draft');
  });

  it('withdraws a submitted application from a focus-trapped dialog', async () => {
    const user = userEvent.setup();
    const backend = await backendAs('applicant');
    await renderApp('/apply/status', { repositories: backend.repositories });
    const opener = await screen.findByRole('button', { name: 'Withdraw application' });
    await user.click(opener);
    expect(screen.getByRole('dialog', { name: 'Withdraw this application?' })).toBeInTheDocument();
    await user.keyboard('{Escape}');
    expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
    expect(opener).toHaveFocus();
    await user.click(opener);
    await user.type(screen.getByLabelText(/Reason/), 'Opening later');
    await user.click(within(screen.getByRole('dialog')).getByRole('button', { name: 'Withdraw application' }));
    expect(await screen.findByText('Withdrawn', { selector: '.badge' })).toBeInTheDocument();
    expect((await backend.repositories.applications.get())?.status).toBe('withdrawn');
  });

  it('approved: the store it created, with its own separate store status', async () => {
    await renderApp('/apply/status', { persona: 'approved-owner' });
    expect(await screen.findByText('Application approved', { selector: '.badge' })).toBeInTheDocument();
    expect(screen.getByText('Awaiting approval')).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Open Kalam Craft House' })).toHaveAttribute('href', '/s/devfx-kalam-craft-house');
  });

  it('an approval made in this preview says no store was created', async () => {
    const backend = await backendAs('applicant');
    const app = await backend.repositories.applications.get();
    if (app === null) throw new Error('missing application');
    backend.applicationReviewer.approve(app.applicationId, 'Welcome to MYOON.');
    await renderApp('/apply/status', { repositories: backend.repositories });
    expect(await screen.findByText(/This preview does not create stores or memberships/)).toBeInTheDocument();
  });

  it('the approved owner lands in their new store', async () => {
    const { router } = await renderApp('/', { persona: 'approved-owner' });
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/s/devfx-kalam-craft-house');
    });
  });
});

describe('S1B-4B-2 remediation: new application after rejection or withdrawal (H1)', () => {
  it('stays in the wizard on every step without saving first, then submits a new record', async () => {
    const user = userEvent.setup();
    const backend = await backendAs('applicant-rejected');
    const rejected = await backend.repositories.applications.get();
    const { router } = await renderApp('/apply?new=1', { repositories: backend.repositories });
    await stepHeading('Your boutique');
    await fillBoutique(user);
    await user.click(screen.getByRole('button', { name: 'Next' }));
    expect(await stepHeading('Contact and address')).toBeInTheDocument();
    expect(router.state.location.search).toContain('new=1');
    expect(screen.queryByText('Not approved')).not.toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Back' }));
    expect(screen.getByLabelText('Boutique name')).toHaveValue('Fixture Newcomer Boutique');
    await user.click(screen.getByRole('button', { name: /Contact and address/ }));
    await stepHeading('Contact and address');
    await fillContact(user);
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await stepHeading('Business and tax');
    await fillBusiness(user);
    await user.click(screen.getByRole('button', { name: /Review and submit/ }));
    await stepHeading('Review and submit');
    await user.click(screen.getByLabelText(/I confirm these details are correct/));
    await user.click(screen.getByRole('button', { name: 'Submit application' }));
    await waitFor(() => {
      expect(router.state.location.pathname).toBe('/apply/status');
    });
    const latest = await backend.repositories.applications.get();
    expect(latest?.status).toBe('submitted');
    expect(latest?.applicationId).not.toBe(rejected?.applicationId);
    expect(latest?.content.storeName).toBe('Fixture Newcomer Boutique');
  });

  it('the first save of a new application creates a new draft and leaves the old record closed', async () => {
    const user = userEvent.setup();
    const backend = await backendAs('applicant-rejected');
    const rejected = await backend.repositories.applications.get();
    await renderApp('/apply?new=1', { repositories: backend.repositories });
    await stepHeading('Your boutique');
    await user.type(screen.getByLabelText('Boutique name'), 'Second Try');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    await user.click(screen.getByRole('button', { name: 'Save draft' }));
    expect(await screen.findByText(/^Draft saved at/)).toBeInTheDocument();
    expect(await stepHeading('Your boutique')).toBeInTheDocument();
    const latest = await backend.repositories.applications.get();
    expect(latest).toMatchObject({ status: 'draft', revision: 1 });
    expect(latest?.applicationId).not.toBe(rejected?.applicationId);
  });

  it('after a withdrawal, Next keeps the new application open too', async () => {
    const user = userEvent.setup();
    const backend = await backendAs('applicant');
    const app = await backend.repositories.applications.get();
    if (app === null) throw new Error('missing application');
    await backend.repositories.applications.withdraw({ applicationId: app.applicationId, expectedRevision: app.revision, reason: null, requestId: '00000000-0000-4000-8000-0000000000c1' });
    await renderApp('/apply?new=1', { repositories: backend.repositories });
    await stepHeading('Your boutique');
    await fillBoutique(user);
    await user.click(screen.getByRole('button', { name: 'Next' }));
    expect(await stepHeading('Contact and address')).toBeInTheDocument();
  });
});

describe('S1B-4B-2 remediation: GST registration switch (H2) and GSTIN checksum (L1)', () => {
  it('choosing "not registered" clears the GSTIN; the saved draft keeps the other tax answers', async () => {
    const user = userEvent.setup();
    const backend = await backendAs('newcomer');
    await renderApp('/apply?step=business', { repositories: backend.repositories });
    await stepHeading('Business and tax');
    await fillBusiness(user);
    await user.click(screen.getByLabelText('Not registered for GST'));
    expect(screen.queryByLabelText(/^GSTIN/)).not.toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Next' }));
    expect(await stepHeading('Logo and cover')).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Save draft' }));
    expect(await screen.findByText(/^Draft saved at/)).toBeInTheDocument();
    const saved = await backend.repositories.applications.get();
    expect(saved?.content).toMatchObject({ taxpayerType: 'unregistered', gstin: '', legalName: 'Fixture Newcomer Boutique', businessType: 'sole_proprietorship' });
  });

  it('a GSTIN left behind "not registered" stays visible and its error link focuses it', async () => {
    const user = userEvent.setup();
    const backend = await backendAs('applicant-draft');
    const draft = await backend.repositories.applications.get();
    if (draft === null) throw new Error('missing draft');
    backend.applicationReviewer.concurrentApplicantEdit(draft.applicationId, { taxpayerType: 'unregistered', gstin: '33ABCDE1234F1Z7' });
    await renderApp('/apply?step=business', { repositories: backend.repositories });
    await stepHeading('Business and tax');
    const gstin = screen.getByLabelText(/^GSTIN/);
    expect(gstin).toHaveValue('33ABCDE1234F1Z7');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    const summary = await screen.findByRole('alert');
    await user.click(within(summary).getByRole('button', { name: /GSTIN: Remove the GSTIN/ }));
    expect(gstin).toHaveFocus();
    expect(gstin).toHaveAttribute('aria-invalid', 'true');
    await user.clear(gstin);
    expect(screen.queryByRole('button', { name: /GSTIN: Remove the GSTIN/ })).not.toBeInTheDocument();
  });

  it('a GSTIN with a wrong check digit is refused with its own message', async () => {
    const user = userEvent.setup();
    await renderApp('/apply?step=business', { persona: 'newcomer' });
    await stepHeading('Business and tax');
    await user.click(screen.getByLabelText('Registered (regular GST)'));
    await user.type(screen.getByLabelText(/^GSTIN/), '33ABCDE1234F1Z5');
    await user.click(screen.getByRole('button', { name: 'Save draft' }));
    expect(await screen.findByRole('alert')).toHaveTextContent('GSTIN: The last character of this GSTIN does not match its check digit');
  });
});

describe('S1B-4B-2 remediation: address length (M2)', () => {
  it('shows the full-address length and refuses more than 240 characters on the field to shorten', async () => {
    const user = userEvent.setup();
    await renderApp('/apply?step=contact', { persona: 'newcomer' });
    await stepHeading('Contact and address');
    await user.type(screen.getByLabelText('Shop or building and street'), 'a'.repeat(180));
    await user.type(screen.getByLabelText(/Area or landmark/), 'b'.repeat(70));
    expect(screen.getByText(/Full store address: 252 of 240 characters/)).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Save draft' }));
    expect(await screen.findByRole('alert')).toHaveTextContent('Area or landmark: The full address is 252 characters');
    expect(screen.getByLabelText(/Area or landmark/)).toHaveAttribute('aria-invalid', 'true');
  });
});

describe('S1B-4B-2 remediation: error summary links (M3)', () => {
  it('a link to another step keeps the error, marks the field invalid and focuses it', async () => {
    const user = userEvent.setup();
    await renderApp('/apply?step=review', { persona: 'newcomer' });
    await stepHeading('Review and submit');
    await user.click(screen.getByRole('button', { name: 'Submit application' }));
    const summary = await screen.findByRole('alert');
    await user.click(within(summary).getByRole('button', { name: /^Boutique name:/ }));
    await stepHeading('Your boutique');
    const name = screen.getByLabelText('Boutique name');
    await waitFor(() => {
      expect(name).toHaveFocus();
    });
    expect(name).toHaveAttribute('aria-invalid', 'true');
    expect(screen.getByText('Enter your boutique name.', { selector: '.field__error' })).toBeInTheDocument();
    expect(screen.getByRole('alert')).toBeInTheDocument();
    await user.type(name, 'Fixed Boutique');
    expect(name).not.toHaveAttribute('aria-invalid', 'true');
    expect(screen.queryByText('Enter your boutique name.', { selector: '.field__error' })).not.toBeInTheDocument();
    expect(within(screen.getByRole('alert')).getByRole('button', { name: /^Speciality:/ })).toBeInTheDocument();
  });

  it('the summary takes focus once per attempt, not on every keystroke', async () => {
    const user = userEvent.setup();
    await renderApp('/apply', { persona: 'newcomer' });
    await stepHeading('Your boutique');
    await user.click(screen.getByRole('button', { name: 'Next' }));
    expect(await screen.findByRole('alert')).toHaveFocus();
    const speciality = screen.getByLabelText('Speciality');
    await user.click(speciality);
    await user.type(speciality, 'Linen');
    expect(speciality).toHaveFocus();
  });
});

describe('S1B-4B-2 remediation: first-save conflict recovery (M4)', () => {
  it('another view created the draft first: offer to load it, keep edits until then', async () => {
    const user = userEvent.setup();
    const backend = await backendAs('newcomer');
    await renderApp('/apply', { repositories: backend.repositories });
    await stepHeading('Your boutique');
    await user.type(screen.getByLabelText('Boutique name'), 'Typed In This Tab');
    await backend.repositories.applications.save({
      applicationId: null,
      expectedRevision: null,
      content: { ...EMPTY_APPLICATION_CONTENT, storeName: 'Saved In The Other Tab' },
      requestId: '00000000-0000-4000-8000-0000000000d1',
    });
    await user.click(screen.getByRole('button', { name: 'Save draft' }));
    expect(await screen.findByText(/already started in another tab or session/)).toBeInTheDocument();
    expect(screen.getByLabelText('Boutique name')).toHaveValue('Typed In This Tab');
    await user.click(screen.getByRole('button', { name: 'Load the latest saved version' }));
    await waitFor(() => {
      expect(screen.getByLabelText('Boutique name')).toHaveValue('Saved In The Other Tab');
    });
    await user.type(screen.getByLabelText('Boutique name'), ' Edited');
    await user.click(screen.getByRole('button', { name: 'Save draft' }));
    expect(await screen.findByText(/^Draft saved at/)).toBeInTheDocument();
    const latest = await backend.repositories.applications.get();
    expect(latest?.revision).toBe(2);
    expect(latest?.content.storeName).toBe('Saved In The Other Tab Edited');
  });
});
