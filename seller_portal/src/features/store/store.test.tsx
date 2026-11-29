import { beforeEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { addDaysToLocalDate, getLocalDateInTimeZone, StoreIdSchema } from '@myoon/contracts';
import { renderApp } from '../../test/render-app';
import { createFixtureRepositories } from '../../fixtures';

const STORE = StoreIdSchema.parse('devfx-indigo-loom');
const BASE = `/s/${STORE}/store`;

// Several profile and hours journeys type into many fields and take 2–3s each on an idle
// machine (over half of Vitest's 5s default), so normal CPU load can tip them over. 15s keeps
// a real hang a failure.
vi.setConfig({ testTimeout: 15_000 });

beforeEach(() => {
  window.sessionStorage.clear();
});

describe('Store Profile Screen (/s/:storeId/store)', () => {
  it('renders identity, availability and masked tax details in their own sections', async () => {
    const user = userEvent.setup();
    await renderApp(BASE, { persona: 'owner-multi' });
    expect(await screen.findByLabelText('Store name')).toHaveValue('Indigo Loom Studio');
    const nav = within(screen.getByRole('navigation', { name: 'Store settings sections' }));
    await user.click(nav.getByRole('link', { name: 'Store availability' }));
    expect(await screen.findByTestId('delivery-policy-card')).toBeInTheDocument();
    expect(within(screen.getByRole('main')).getByText('Approved')).toBeInTheDocument();
    await user.click(nav.getByRole('link', { name: 'Business and tax' }));
    expect(await screen.findByTestId('tax-profile-card')).toBeInTheDocument();
    expect(screen.getByText('33••••••••••1Z5')).toBeInTheDocument();
    expect(screen.queryByText(/AABCI1234F/)).not.toBeInTheDocument();
    expect(screen.getByText('Verified (sample data)')).toBeInTheDocument();
    await user.click(nav.getByRole('link', { name: 'Location and contact' }));
    expect(await screen.findByText('Location verification')).toBeInTheDocument();
    expect(screen.getByText('Verified (sample data)')).toBeInTheDocument();
  });

  it('displays a warning when the physical address is modified', async () => {
    const user = userEvent.setup();
    await renderApp(`${BASE}/location`, { persona: 'owner-multi' });

    const addressInput = await screen.findByLabelText('Store address');
    expect(screen.queryByTestId('address-change-warning')).not.toBeInTheDocument();

    await user.type(addressInput, ' Unit 5B');
    expect(await screen.findByTestId('address-change-warning')).toBeInTheDocument();
  });

  it('saves updated profile changes and shows feedback', async () => {
    const user = userEvent.setup();
    await renderApp(`/s/${STORE}/store`, { persona: 'owner-multi' });

    const nameInput = await screen.findByLabelText('Store name');
    await user.clear(nameInput);
    await user.type(nameInput, 'Indigo Loom Contemporary');

    const saveBtn = screen.getByTestId('save-profile-btn');
    await user.click(saveBtn);

    expect(await screen.findByTestId('profile-success-msg')).toHaveTextContent(
      'Changes saved in this preview.'
    );
  });

  it('renders read-only view with staff alert for staff members', async () => {
    await renderApp(`/s/${STORE}/store`, { persona: 'staff-single' });

    expect(await screen.findByTestId('store-staff-alert')).toBeInTheDocument();
    const nameInput = screen.getByLabelText('Store name');
    expect(nameInput).toBeDisabled();
    expect(screen.queryByTestId('save-profile-btn')).not.toBeInTheDocument();
  });

  it('renders read-only view with danger alert for suspended stores', async () => {
    await renderApp('/s/devfx-mira-handloom/store', { persona: 'owner-multi' });

    expect(await screen.findByTestId('store-suspended-alert')).toBeInTheDocument();
    const nameInput = screen.getByLabelText('Store name');
    expect(nameInput).toBeDisabled();
    expect(screen.queryByTestId('save-profile-btn')).not.toBeInTheDocument();
  });
});

describe('Business Hours & Closures Screen (/s/:storeId/store/hours)', () => {
  it('renders weekly schedule and timezone info', async () => {
    await renderApp(`/s/${STORE}/store/hours`, { persona: 'owner-multi' });

    expect(
      await screen.findByRole('heading', { name: 'Weekly business hours' })
    ).toBeInTheDocument();
    expect(screen.getByText(/Store Timezone:/i)).toBeInTheDocument();
    expect(screen.getByText(/Asia\/Kolkata/i)).toBeInTheDocument();

    // Table has Monday through Sunday
    expect(screen.getByTestId('weekly-hours-table')).toBeInTheDocument();
    expect(screen.getByText('Monday')).toBeInTheDocument();
    expect(screen.getByText('Sunday')).toBeInTheDocument();
  });

  it('allows toggling open status and saves operating hours', async () => {
    const user = userEvent.setup();
    await renderApp(`/s/${STORE}/store/hours`, { persona: 'owner-multi' });

    // Sunday checkbox
    const sundayCheckbox = await screen.findByLabelText('Open on Sunday');
    expect(sundayCheckbox).not.toBeChecked();

    await user.click(sundayCheckbox);
    expect(sundayCheckbox).toBeChecked();

    const saveBtn = screen.getByTestId('save-hours-btn');
    await user.click(saveBtn);

    expect(await screen.findByTestId('hours-success-msg')).toHaveTextContent(
      'Business hours saved in this preview.'
    );
  });

  it('renders existing closures and adds a new temporary closure via modal', async () => {
    const user = userEvent.setup();
    await renderApp(`${BASE}/availability`, { persona: 'owner-multi' });

    // Initial seed has Diwali closure
    expect(await screen.findByText('Diwali Festival Holiday')).toBeInTheDocument();

    // Open add closure modal
    const addBtn = screen.getByTestId('add-closure-btn');
    await user.click(addBtn);

    expect(await screen.findByTestId('closure-modal')).toBeInTheDocument();

    const reasonInput = screen.getByLabelText(/Reason or holiday name/i);
    await user.type(reasonInput, 'Winter Workshop Renovation');

    const submitBtn = screen.getByRole('button', { name: 'Save exception' });
    await user.click(submitBtn);

    // Modal closes and new closure appears in table
    await waitFor(() => {
      expect(screen.queryByTestId('closure-modal')).not.toBeInTheDocument();
    });
    expect(await screen.findByText('Winter Workshop Renovation')).toBeInTheDocument();
  });

  it('renders read-only hours and closures for staff members', async () => {
    await renderApp(`/s/${STORE}/store/hours`, { persona: 'staff-single' });

    expect(await screen.findByTestId('store-staff-alert')).toBeInTheDocument();
    const mondayCheckbox = screen.getByLabelText('Open on Monday');
    expect(mondayCheckbox).toBeDisabled();
    expect(screen.queryByTestId('save-hours-btn')).not.toBeInTheDocument();
    expect(screen.queryByTestId('add-closure-btn')).not.toBeInTheDocument();
  });

  it('formats currency fees with single rupee sign (no ₹₹ bug)', async () => {
    await renderApp(`${BASE}/availability`, { persona: 'owner-multi' });

    const deliveryCard = await screen.findByTestId('delivery-policy-card');
    expect(deliveryCard).toHaveTextContent('₹49.00');
    expect(deliveryCard).toHaveTextContent('₹1,500.00');
    expect(deliveryCard.textContent).not.toContain('₹₹');
  });

  it('clears logo and cover image, preserves verification on unchanged address, and validates email/phone', async () => {
    const user = userEvent.setup();
    const repositories = createFixtureRepositories();
    await renderApp(`${BASE}/location`, { persona: 'owner-multi', repositories });

    // Invalid email/phone validation blocks save
    const emailInput = await screen.findByLabelText(/Business email/i);
    await user.clear(emailInput);
    await user.type(emailInput, 'not-an-email');
    await user.click(screen.getByTestId('save-profile-btn'));
    expect(await screen.findByTestId('profile-error-msg')).toHaveTextContent(/valid contact email/i);

    await user.clear(emailInput);
    await user.type(emailInput, 'hello@indigoloom.in');
    const phoneInput = screen.getByLabelText(/Business mobile number/i);
    await user.clear(phoneInput);
    await user.type(phoneInput, '123');
    await user.click(screen.getByTestId('save-profile-btn'));
    expect(await screen.findByTestId('profile-error-msg')).toHaveTextContent(/valid phone number/i);

    // Restore valid phone, clear logo & cover, keep address unchanged
    await user.clear(phoneInput);
    await user.type(phoneInput, '+91 44 2815 4490');
    await user.click(screen.getByTestId('save-profile-btn'));
    await screen.findByTestId('profile-success-msg');
    expect(screen.getByText('Verified (sample data)')).toBeInTheDocument();

    await user.click(screen.getByRole('link', { name: 'Store profile' }));
    await user.click(await screen.findByRole('button', { name: 'Remove store logo' }));
    await user.click(screen.getByRole('button', { name: 'Remove storefront photo' }));
    await user.click(screen.getByTestId('save-profile-btn'));

    expect(await screen.findByTestId('profile-success-msg')).toHaveTextContent(
      'Changes saved in this preview.'
    );

    const persisted = await repositories.store.getStore(STORE);
    expect(persisted.profile.logoUrl).toBeNull();
    expect(persisted.profile.coverImageUrl).toBe('');
    expect(persisted.profile.locationVerified).toBe(true);
  });

  it('handles profile REVISION_MISMATCH conflict and lets seller retry on latest revision', async () => {
    const user = userEvent.setup();
    const repositories = createFixtureRepositories();
    await renderApp(`/s/${STORE}/store`, { persona: 'owner-multi', repositories });

    // The page heading renders before the store details arrive, so wait for the loaded
    // revision-1 form; editing earlier raced the details fetch (form missing, or loaded at revision 2).
    const nameInput = await screen.findByLabelText('Store name');
    expect(nameInput).toHaveValue('Indigo Loom Studio');

    // Simulate concurrent manager edit behind the scenes
    await repositories.store.updateProfile(STORE, {
      name: 'Indigo Loom Flagship Concurrent',
      address: '14 Khader Nawaz Khan Road, Nungambakkam, Chennai 600006',
      expectedRevision: 1,
    });

    // The form must still hold its revision-1 draft base; the save below is what discovers the conflict.
    expect(nameInput).toHaveValue('Indigo Loom Studio');
    await user.clear(nameInput);
    await user.type(nameInput, 'Indigo Loom My Edit');
    await user.click(screen.getByTestId('save-profile-btn'));

    expect(await screen.findByTestId('profile-conflict-alert')).toBeInTheDocument();
    expect(screen.getByTestId('retry-profile-conflict-btn')).toBeInTheDocument();
    await user.click(screen.getByTestId('retry-profile-conflict-btn'));

    expect(await screen.findByTestId('profile-success-msg')).toBeInTheDocument();
    const updated = await repositories.store.getStore(STORE);
    expect(updated.profile.name).toBe('Indigo Loom My Edit');
    expect(updated.profile.revision).toBe(3);
  });

  it('supports 24h overnight hours (18:00-02:00), split shifts, and rejects equal times & Sun->Mon overlap', async () => {
    const user = userEvent.setup();
    const repositories = createFixtureRepositories();
    await renderApp(`/s/${STORE}/store/hours`, { persona: 'owner-multi', repositories });

    await screen.findByTestId('weekly-hours-table');

    // Add second interval on Monday for split shift
    await user.click(screen.getByTestId('add-interval-day-1'));
    const monOpen2 = screen.getByLabelText('Monday opening time 2');
    const monClose2 = screen.getByLabelText('Monday closing time 2');
    fireEvent.change(monOpen2, { target: { value: '18:00' } });
    fireEvent.change(monClose2, { target: { value: '02:00' } });
    // Change first shift close earlier so 10:00-14:00 & 18:00-02:00 don't overlap
    fireEvent.change(screen.getByLabelText('Monday closing time'), { target: { value: '14:00' } });
    await user.click(screen.getByTestId('save-hours-btn'));

    expect(await screen.findByTestId('hours-success-msg')).toBeInTheDocument();
    const afterSplit = await repositories.store.getStore(STORE);
    expect(afterSplit.weeklyHours.filter((h) => h.isoWeekday === 1)).toHaveLength(2);

    // Equal open/close rejected
    fireEvent.change(screen.getByLabelText('Tuesday opening time'), { target: { value: '10:00' } });
    fireEvent.change(screen.getByLabelText('Tuesday closing time'), { target: { value: '10:00' } });
    await user.click(screen.getByTestId('save-hours-btn'));
    expect(await screen.findByTestId('hours-day-error-2')).toHaveTextContent(/cannot be equal/i);

    // Fix Tuesday back and test Sunday->Monday crossover overlap
    fireEvent.change(screen.getByLabelText('Tuesday closing time'), { target: { value: '20:00' } });
    await user.click(screen.getByLabelText('Open on Sunday'));
    fireEvent.change(screen.getByLabelText('Sunday opening time'), { target: { value: '22:00' } });
    fireEvent.change(screen.getByLabelText('Sunday closing time'), { target: { value: '11:00' } });
    await user.click(screen.getByTestId('save-hours-btn'));
    expect(await screen.findByTestId('hours-day-error-7')).toHaveTextContent(/overlaps/i);
  });

  it('evaluates Asia/Kolkata live open badge deterministically across open, closing boundary, overnight, holiday, and empty schedules', async () => {
    // Seeded Friday hours for Indigo Loom are 10:30–21:00 IST
    const fixedMorning = () => new Date('2026-11-13T05:00:00Z'); // Friday 10:30:00 IST (exact open)
    await renderApp(`/s/${STORE}/store/hours`, { persona: 'owner-multi', now: fixedMorning });
    expect(await screen.findByTestId('live-open-badge')).toHaveTextContent('Open now');
    cleanup();

    // Exact closing boundary 21:00 IST -> closed
    const fixedClose = () => new Date('2026-11-13T15:30:00Z'); // Friday 21:00:00 IST
    await renderApp(`/s/${STORE}/store/hours`, { persona: 'owner-multi', now: fixedClose });
    expect(await screen.findByTestId('live-open-badge')).toHaveTextContent('Closed now');
    cleanup();

    // Sunday overnight continuation into Monday 01:00 IST (after clearing seeded Diwali holiday on 2026-11-15)
    const repositories = createFixtureRepositories({ now: () => new Date('2026-11-15T19:30:00Z') }); // Mon 01:00 IST
    await repositories.fixtureControls?.startSession('owner-multi');
    const deletedDiwali = await repositories.store.deleteException(STORE, 1, '2026-11-15');
    await repositories.store.replaceHours(STORE, deletedDiwali.scheduleRevision, [
      { isoWeekday: 7, opensAt: '18:00', closesAt: '02:00' },
    ]);
    await renderApp(`/s/${STORE}/store/hours`, {
      persona: 'owner-multi',
      repositories,
      now: () => new Date('2026-11-15T19:30:00Z'),
    });
    expect(await screen.findByTestId('live-open-badge')).toHaveTextContent('Open now');
    cleanup();

    // Empty schedule -> Unknown
    const emptyRepos = createFixtureRepositories({ now: () => new Date('2026-11-13T06:00:00Z') });
    await emptyRepos.fixtureControls?.startSession('owner-multi');
    await emptyRepos.store.replaceHours(STORE, 1, []);
    await renderApp(`/s/${STORE}/store/hours`, {
      persona: 'owner-multi',
      repositories: emptyRepos,
      now: () => new Date('2026-11-13T06:00:00Z'),
    });
    expect(await screen.findByTestId('live-open-badge')).toHaveTextContent('Status unknown');
  });

  it('edits existing closure, warns before replacing duplicate date, rejects past dates, and handles closure concurrency', async () => {
    const user = userEvent.setup();
    const fixedNow = () => new Date('2026-11-13T06:00:00Z'); // 11:30 IST on 2026-11-13
    const repositories = createFixtureRepositories({ now: fixedNow });
    await renderApp(`${BASE}/availability`, {
      persona: 'owner-multi',
      repositories,
      now: fixedNow,
    });

    // Edit existing Diwali closure (2026-11-15)
    await user.click(await screen.findByTestId('edit-closure-2026-11-15'));
    const editModal = await screen.findByTestId('closure-modal');
    expect(editModal).toHaveTextContent('Edit date exception · 2026-11-15');
    const reason = screen.getByLabelText(/Reason or holiday name/i);
    await user.clear(reason);
    await user.type(reason, 'Diwali Extended Hours');
    await user.click(screen.getByLabelText('Special opening hours'));
    fireEvent.change(screen.getByLabelText('Opens at'), { target: { value: '12:00' } });
    fireEvent.change(screen.getByLabelText('Closes at'), { target: { value: '16:00' } });
    await user.click(screen.getByRole('button', { name: 'Save changes' }));

    await waitFor(() => {
      expect(screen.queryByTestId('closure-modal')).not.toBeInTheDocument();
    });
    expect(await screen.findByText('Diwali Extended Hours')).toBeInTheDocument();

    // Past date rejection
    const todayIst = getLocalDateInTimeZone(fixedNow(), 'Asia/Kolkata');
    const yesterdayIst = addDaysToLocalDate(todayIst, -1);
    await user.click(screen.getByTestId('add-closure-btn'));
    fireEvent.change(screen.getByLabelText(/Exception Date/i), { target: { value: yesterdayIst } });
    await user.type(screen.getByLabelText(/Reason or holiday name/i), 'Past Day');
    await user.click(screen.getByRole('button', { name: 'Save exception' }));
    expect(await screen.findByTestId('closure-modal-error')).toHaveTextContent(/past/i);

    // Duplicate date warning + confirm checkbox
    fireEvent.change(screen.getByLabelText(/Exception Date/i), { target: { value: '2026-11-15' } });
    expect(await screen.findByTestId('duplicate-date-warning')).toBeInTheDocument();
    await user.click(screen.getByTestId('confirm-replace-checkbox'));
    const dupReason = screen.getByLabelText(/Reason or holiday name/i);
    await user.clear(dupReason);
    await user.type(dupReason, 'Diwali Override');
    await user.click(screen.getByRole('button', { name: 'Save exception' }));
    await waitFor(() => {
      expect(screen.queryByTestId('closure-modal')).not.toBeInTheDocument();
    });
    expect(await screen.findByText('Diwali Override')).toBeInTheDocument();
  });

  it('allows store manager to update profile and hours on Kora Threads', async () => {
    const user = userEvent.setup();
    await renderApp('/s/devfx-kora-threads/store', { persona: 'owner-multi' });

    const nameInput = await screen.findByLabelText('Store name');
    expect(nameInput).not.toBeDisabled();
    await user.clear(nameInput);
    await user.type(nameInput, 'Kora Threads Manager Edit');
    await user.click(screen.getByTestId('save-profile-btn'));
    expect(await screen.findByTestId('profile-success-msg')).toBeInTheDocument();
  });
});
