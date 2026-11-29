import { cleanup, screen, within } from '@testing-library/react';
import { StoreIdSchema } from '@myoon/contracts';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createFixtureRepositories } from '../../fixtures';
import { renderApp } from '../../test/render-app';

const INDIGO = StoreIdSchema.parse('devfx-indigo-loom');
const SUSPENDED = 'devfx-mira-handloom';
const PENDING = 'devfx-sutra-lane';
const NOON = '2026-11-10T06:30:00Z';
const NIGHT = '2026-11-10T16:30:00Z';
const OWNER = 'owner-multi';

beforeEach(() => { window.sessionStorage.clear(); });

function availabilityRoute(storeId: string) {
  return `/s/${storeId}/store/availability`;
}

async function availabilitySummary() {
  return within(await screen.findByRole('region', { name: 'Store availability' }));
}

describe('Store availability presentation', () => {
  it.each([
    ['approved within opening hours', INDIGO, NOON, 'Within opening hours', 'Approved', 'Availability unconfirmed'],
    ['approved outside opening hours', INDIGO, NIGHT, 'Outside opening hours', 'Approved', 'Availability unconfirmed'],
    ['suspended within opening hours', SUSPENDED, NOON, 'Within opening hours', 'Suspended', 'Unavailable to customers'],
    ['suspended outside opening hours', SUSPENDED, NIGHT, 'Outside opening hours', 'Suspended', 'Unavailable to customers'],
    ['pending within opening hours', PENDING, NOON, 'Within opening hours', 'Awaiting approval', 'Availability unconfirmed'],
  ] as const)('keeps the three statuses separate for %s', async (_, storeId, instant, schedule, approval, availability) => {
    await renderApp(availabilityRoute(storeId), { persona: OWNER, now: () => new Date(instant) });
    const summary = await availabilitySummary();

    expect(summary.getByText('Scheduled business hours')).toBeVisible();
    expect(summary.getByText(schedule)).toBeVisible();
    expect(summary.getByText('MYOON store approval')).toBeVisible();
    expect(summary.getByText(approval)).toBeVisible();
    expect(summary.getByText('Customer availability')).toBeVisible();
    expect(summary.getByText(availability)).toBeVisible();
    expect(summary.queryByText(/^(Open now|Available to customers|Accepting orders)$/i)).not.toBeInTheDocument();

    const explanation = {
      Approved: /store activation, which remains unconfirmed/,
      Suspended: "Your scheduled business hours do not override MYOON's suspension.",
      'Awaiting approval': /scheduled business hours do not establish customer availability/i,
    }[approval];
    expect(summary.getByText(explanation)).toBeVisible();
    expect(summary.getByText(/Today's schedule: .+ · Asia\/Kolkata/)).toBeVisible();
  });

  it('keeps draft availability unconfirmed while showing the supported draft status', async () => {
    const repositories = createFixtureRepositories({ latencyMs: 0 });
    await repositories.fixtureControls?.startSession(OWNER);
    const details = await repositories.store.getStore(INDIGO);
    vi.spyOn(repositories.store, 'getStore').mockResolvedValueOnce({
      ...details, profile: { ...details.profile, status: 'draft' },
    });

    await renderApp(availabilityRoute(INDIGO), { persona: OWNER, now: () => new Date(NOON), repositories });
    const summary = await availabilitySummary();

    expect(summary.getByText('Draft')).toBeVisible();
    expect(summary.getByText('Availability unconfirmed')).toBeVisible();
  });

  it('shows a saved holiday closure as closed today', async () => {
    await renderApp(availabilityRoute(INDIGO), { persona: OWNER, now: () => new Date('2026-11-15T06:30:00Z') });
    const summary = await availabilitySummary();

    expect(summary.getByText('Closed today')).toBeVisible();
    expect(summary.getByText('Date exception · Diwali Festival Holiday')).toBeVisible();
    expect(summary.getByText('Availability unconfirmed')).toBeVisible();
  });

  it('shows a regular closed day when no intervals are scheduled', async () => {
    const now = () => new Date('2026-11-22T06:30:00Z');
    await renderApp(availabilityRoute(INDIGO), { persona: OWNER, now });
    expect((await availabilitySummary()).getByText('Closed today')).toBeVisible();
    expect((await availabilitySummary()).getByText('No scheduled intervals today.')).toBeVisible();
  });

  it('shows unavailable hours for a store with an empty schedule', async () => {
    await renderApp(availabilityRoute('devfx-kalam-craft-house'), {
      persona: 'approved-owner', now: () => new Date(NOON),
    });
    const summary = await availabilitySummary();

    expect(summary.getByText('Hours unavailable')).toBeVisible();
    expect(summary.getByText('Awaiting approval')).toBeVisible();
    expect(summary.getByText('Availability unconfirmed')).toBeVisible();
    expect(summary.queryByText('Closed today')).not.toBeInTheDocument();
  });

  it('displays the saved split shifts and their overnight continuation', async () => {
    let instant = '2026-11-09T13:30:00Z'; // Monday 19:00 IST
    const now = () => new Date(instant);
    const repositories = createFixtureRepositories({ latencyMs: 0, now });
    await repositories.fixtureControls?.startSession(OWNER);
    const { scheduleRevision } = await repositories.store.getStore(INDIGO);
    await repositories.store.replaceHours(INDIGO, scheduleRevision, [
      { isoWeekday: 1, opensAt: '10:00', closesAt: '14:00' },
      { isoWeekday: 1, opensAt: '18:00', closesAt: '02:00' },
    ]);

    await renderApp(availabilityRoute(INDIGO), { persona: OWNER, now, repositories });
    let summary = await availabilitySummary();
    expect(summary.getByText('Within opening hours')).toBeVisible();
    expect(summary.getByText(/10:00 – 14:00, 18:00 – 02:00 \(overnight\)/)).toBeVisible();

    instant = '2026-11-09T19:30:00Z'; // Tuesday 01:00 IST
    cleanup();
    await renderApp(availabilityRoute(INDIGO), { persona: OWNER, now, repositories });
    summary = await availabilitySummary();
    expect(summary.getByText('Within opening hours')).toBeVisible();
    expect(summary.getByText(/18:00 – 02:00 \(overnight\)/)).toBeVisible();
    expect(summary.getByText('Overnight hours from the previous day')).toBeVisible();
    expect(summary.getByText('Availability unconfirmed')).toBeVisible();
  });

  it('shows the previous day’s special overnight hours without claiming orders are open', async () => {
    const now = () => new Date('2026-11-10T19:30:00Z'); // Wednesday 01:00 IST
    const repositories = createFixtureRepositories({ latencyMs: 0, now });
    await repositories.fixtureControls?.startSession(OWNER);
    const details = await repositories.store.getStore(INDIGO);
    const read = repositories.store.getStore.bind(repositories.store);
    vi.spyOn(repositories.store, 'getStore').mockImplementation((id) => id === INDIGO
      ? Promise.resolve({
          ...details,
          exceptions: [...details.exceptions, {
            localDate: '2026-11-10', isClosed: false, opensAt: '18:00', closesAt: '02:00', reason: 'Late trading',
          }],
        })
      : read(id));

    await renderApp(availabilityRoute(INDIGO), { persona: OWNER, now, repositories });
    const summary = await availabilitySummary();

    expect(summary.getByText('Within opening hours')).toBeVisible();
    expect(summary.getByText(/18:00 – 02:00 \(overnight\)/)).toBeVisible();
    expect(summary.getByText('Overnight date exception · Late trading')).toBeVisible();
    expect(summary.queryByText(/Open until/)).not.toBeInTheDocument();
    expect(summary.getByText('Availability unconfirmed')).toBeVisible();
  });

  it('shows the same status separation for staff without giving access to exception editing', async () => {
    await renderApp(availabilityRoute(INDIGO), { persona: 'staff-single', now: () => new Date(NOON) });
    const summary = await availabilitySummary();

    expect(summary.getByText('Within opening hours')).toBeVisible();
    expect(summary.getByText('Approved')).toBeVisible();
    expect(summary.getByText('Availability unconfirmed')).toBeVisible();
    expect(screen.getByTestId('store-staff-alert')).toBeVisible();
    expect(screen.queryByTestId('add-closure-btn')).not.toBeInTheDocument();
  });
});
