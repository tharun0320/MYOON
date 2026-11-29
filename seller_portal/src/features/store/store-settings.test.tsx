import { act, fireEvent, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { RepositoryError, StoreIdSchema } from '@myoon/contracts';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createFixtureRepositories } from '../../fixtures';
import { queryKeys } from '../../shared/lib/query-keys';
import { renderApp } from '../../test/render-app';

const INDIGO = StoreIdSchema.parse('devfx-indigo-loom');
const KORA = StoreIdSchema.parse('devfx-kora-threads');
const BASE = `/s/${INDIGO}/store`;
const SETTINGS = { persona: 'owner-multi' } as const;

beforeEach(() => { window.sessionStorage.clear(); });

describe('Phase 6 store settings', () => {
  it('only saves dirty valid fields and retains the draft after a failed write', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    const update = vi.spyOn(repositories.store, 'updateProfile');
    await renderApp(BASE, { ...SETTINGS, repositories });
    const input = await screen.findByLabelText('Store name');
    const save = screen.getByTestId('save-profile-btn');
    expect(save).toBeDisabled();
    fireEvent.change(input, { target: { value: '  ' } });
    fireEvent.click(save);
    expect(screen.getByTestId('profile-error-msg')).toHaveTextContent('Enter a store name.');
    expect(update).not.toHaveBeenCalled();

    update.mockRejectedValueOnce(new RepositoryError('unreachable', 'Fixture write failed'));
    fireEvent.change(input, { target: { value: 'Indigo revised' } });
    fireEvent.click(save);
    expect(await screen.findByTestId('profile-error-msg')).toBeVisible();
    expect(input).toHaveValue('Indigo revised');
    fireEvent.click(save);
    expect(await screen.findByTestId('profile-success-msg')).toHaveTextContent('Changes saved in this preview.');
    expect(save).toBeDisabled();
  });

  it('rebases a profile edit without overwriting another editor’s unrelated values', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await renderApp(BASE, { ...SETTINGS, repositories });
    const input = await screen.findByLabelText('Store name');
    fireEvent.change(input, { target: { value: 'Indigo revised' } });
    const { profile } = await repositories.store.getStore(INDIGO);
    await repositories.store.updateProfile(INDIGO, {
      address: profile.address, name: 'Other editor', expectedRevision: profile.revision, description: 'Concurrent description',
    });
    fireEvent.click(screen.getByTestId('save-profile-btn'));
    expect(await screen.findByTestId('profile-conflict-alert')).toHaveTextContent('Other editor');
    expect(input).toHaveValue('Indigo revised');
    fireEvent.click(screen.getByRole('button', { name: 'Apply my edits' }));
    await screen.findByTestId('profile-success-msg');
    expect((await repositories.store.getStore(INDIGO)).profile).toMatchObject({
      name: 'Indigo revised', description: 'Concurrent description',
    });
  });

  it('keeps a successful save visible when refreshing the profile fails', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    const getStore = vi.spyOn(repositories.store, 'getStore');
    await renderApp(BASE, { ...SETTINGS, repositories });
    const input = await screen.findByLabelText('Store name');
    getStore.mockRejectedValue(new RepositoryError('unreachable', 'Fixture read failed', { retryable: false }));
    fireEvent.change(input, { target: { value: 'Indigo saved' } });
    fireEvent.click(screen.getByTestId('save-profile-btn'));
    await screen.findByTestId('profile-success-msg');
    expect(input).toHaveValue('Indigo saved');
    expect(screen.getByText('Settings could not be refreshed. Showing the last loaded version.')).toBeVisible();
  });

  it('copies Monday to open days and leaves closed days closed', async () => {
    await renderApp(`${BASE}/hours`, SETTINGS);
    const monday = await screen.findByLabelText('Monday opening time');
    fireEvent.change(monday, { target: { value: '09:00' } });
    fireEvent.click(screen.getByRole('button', { name: 'Copy Monday to open days' }));
    expect(screen.getByLabelText('Friday opening time')).toHaveValue('09:00');
    expect(screen.getByLabelText('Open on Sunday')).not.toBeChecked();
    fireEvent.click(screen.getByRole('button', { name: 'Discard changes' }));
    expect(monday).toHaveValue('10:30');
  });

  it('preserves unrelated weekly hours when applying edits after a schedule conflict', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await renderApp(`${BASE}/hours`, { ...SETTINGS, repositories });
    const monday = await screen.findByLabelText('Monday opening time');
    fireEvent.change(monday, { target: { value: '09:00' } });
    const snapshot = await repositories.store.getStore(INDIGO);
    await repositories.store.replaceHours(INDIGO, snapshot.scheduleRevision,
      snapshot.weeklyHours.map((row) => row.isoWeekday === 2 ? { ...row, opensAt: '11:00' } : row));
    fireEvent.click(screen.getByTestId('save-hours-btn'));
    expect(await screen.findByTestId('hours-conflict-alert')).toHaveTextContent('Monday');
    expect(monday).toHaveValue('09:00');
    fireEvent.click(screen.getByRole('button', { name: 'Apply my edited days' }));
    await screen.findByTestId('hours-success-msg');
    expect(screen.getByLabelText('Tuesday opening time')).toHaveValue('11:00');
  });

  it('requires review of a changed exception before replacing it', async () => {
    const fixed = () => new Date('2026-11-10T06:30:00Z');
    const repositories = createFixtureRepositories({ latencyMs: 0, now: fixed });
    const user = userEvent.setup();
    await renderApp(`${BASE}/availability`, { ...SETTINGS, repositories, now: fixed });
    await user.click(await screen.findByTestId('edit-closure-2026-11-15'));
    const dialog = within(await screen.findByRole('dialog'));
    const reason = dialog.getByLabelText(/Reason or holiday name/);
    fireEvent.change(reason, { target: { value: 'Seller holiday update' } });
    const details = await repositories.store.getStore(INDIGO);
    await repositories.store.setException(INDIGO, details.scheduleRevision, {
      localDate: '2026-11-15', isClosed: true, reason: 'Concurrent holiday update',
    }, { allowOverwrite: true });
    await user.click(dialog.getByRole('button', { name: 'Save changes' }));
    expect(await dialog.findByTestId('closure-conflict-alert')).toHaveTextContent('Concurrent holiday update');
    expect(reason).toHaveValue('Seller holiday update');
    await user.click(dialog.getByRole('button', { name: 'Apply to latest schedule' }));
    expect(await screen.findByText('Seller holiday update')).toBeVisible();
  });

  it('discards unsaved drafts only after confirming navigation', async () => {
    const user = userEvent.setup();
    await renderApp(BASE, SETTINGS);
    const input = await screen.findByLabelText('Store name');
    fireEvent.change(input, { target: { value: 'Unsaved sample name' } });
    const link = within(screen.getByRole('navigation', { name: 'Store settings sections' })).getByRole('link', { name: 'Business hours' });
    await user.click(link);
    const dialog = await screen.findByRole('alertdialog', { name: 'Leave without saving?' });
    await user.click(within(dialog).getByRole('button', { name: 'Cancel' }));
    expect(input).toHaveValue('Unsaved sample name');
    await user.click(link);
    await user.click(within(await screen.findByRole('alertdialog')).getByRole('button', { name: 'Discard and leave' }));
    expect(await screen.findByRole('heading', { name: 'Weekly business hours' })).toBeVisible();
  });

  it('isolates delayed reads during rapid store changes and shows failed reads without old data', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    const getStore = repositories.store.getStore.bind(repositories.store);
    const response = await (async () => {
      await repositories.fixtureControls?.startSession('owner-multi');
      return getStore(INDIGO);
    })();
    let resolve: (() => void) | undefined;
    const held = new Promise<typeof response>((done) => { resolve = () => { done(response); }; });
    const read = vi.spyOn(repositories.store, 'getStore').mockImplementation((storeId) => storeId === INDIGO ? held : getStore(storeId));
    const { router } = await renderApp(`${BASE}/business`, { ...SETTINGS, repositories });
    await waitFor(() => { expect(read).toHaveBeenCalledWith(INDIGO); });
    expect(await screen.findByText('Loading store settings')).toBeInTheDocument();
    await act(() => router.navigate(`/s/${KORA}/store/business`));
    expect(await screen.findByText('Kora Threads Private Limited')).toBeInTheDocument();
    await act(async () => {
      resolve?.();
      await held;
    });
    expect(screen.queryByText('Indigo Loom Handlooms LLP')).not.toBeInTheDocument();
    expect(screen.getByText('Kora Threads Private Limited')).toBeInTheDocument();

    read.mockRejectedValue(new RepositoryError('not_found', 'Unavailable'));
    await act(() => router.navigate('/s/devfx-sutra-lane/store/business'));
    expect(await screen.findByText('Not found')).toBeInTheDocument();
    expect(screen.queryByText('Kora Threads Private Limited')).not.toBeInTheDocument();
  });

  it('does not reuse a delayed owner response when the account changes within the same store', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await repositories.fixtureControls?.startSession('owner-multi');
    const owner = await repositories.session.getSession();
    if (!owner) throw new Error('Owner fixture session is unavailable');
    const snapshot = await repositories.store.getStore(INDIGO);
    let resolve: (() => void) | undefined;
    const held = new Promise<typeof snapshot>((done) => {
      resolve = () => { done({ ...snapshot, profile: { ...snapshot.profile, name: 'Prior account result' } }); };
    });
    const read = vi.spyOn(repositories.store, 'getStore').mockReturnValueOnce(held);
    const { queryClient } = await renderApp(BASE, { ...SETTINGS, repositories });
    await waitFor(() => { expect(read).toHaveBeenCalledWith(INDIGO); });
    await repositories.fixtureControls?.startSession('staff-single');
    const staff = await repositories.session.getSession();
    act(() => { queryClient.setQueryData(queryKeys.session, staff); });
    expect(await screen.findByLabelText('Store name')).toHaveValue('Indigo Loom Studio');
    expect(screen.getByTestId('store-staff-alert')).toBeInTheDocument();
    await act(async () => {
      resolve?.();
      await held;
    });
    expect(screen.getByLabelText('Store name')).toHaveValue('Indigo Loom Studio');
    expect(queryClient.getQueryData(queryKeys.storeDetails(owner.userId, INDIGO))).toBeUndefined();
  });
});
