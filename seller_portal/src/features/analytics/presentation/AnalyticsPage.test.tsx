import { act, fireEvent, render, screen, within } from '@testing-library/react';
import { SellerContextSchema } from '@myoon/contracts';
import { MemoryRouter } from 'react-router';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { AppProviders } from '../../../app/App';
import { createNotConfiguredRepositories } from '../../../app/not-configured-repositories';
import { StoreClockContext } from '../../store/store-clock';
import { ActiveStoreContext, createActiveStore } from '../../stores/active-store';
import { AnalyticsPage } from './AnalyticsPage';
import { buildAnalyticsReport } from '../domain/analytics-report';
import type { AnalyticsMetrics } from '../domain/analytics-types';

const context = SellerContextSchema.parse({
  userId: '00000000-0000-4000-8000-000000000001', application: null,
  memberships: [{
    storeId: 'devfx-indigo-loom', storeName: 'Indigo Loom Studio', role: 'owner', isActive: true,
    storeStatus: 'approved', joinedAt: '2026-11-25T00:00:00Z',
  }],
});
const [membership] = context.memberships;
if (membership === undefined) throw new Error('Missing Analytics test membership');
const store = createActiveStore({ userId: context.userId, displayLabel: 'Fixture', kind: 'fixture' }, context, membership);

function renderAnalytics(repositories = createNotConfiguredRepositories()) {
  return render(
    <AppProviders repositories={repositories}>
      <MemoryRouter>
        <StoreClockContext value={() => new Date()}>
          <ActiveStoreContext value={store}><AnalyticsPage /></ActiveStoreContext>
        </StoreClockContext>
      </MemoryRouter>
    </AppProviders>,
  );
}

describe('Analytics date controls', () => {
  afterEach(() => { vi.useRealTimers(); });

  it('moves Today to the next IST date while the report is open', () => {
    vi.useFakeTimers();
    vi.setSystemTime(new Date('2026-11-25T18:29:59.900Z'));
    renderAnalytics();
    fireEvent.click(screen.getByRole('button', { name: 'Today' }));
    expect(screen.getByText('25 Nov 2026')).toBeVisible();
    act(() => { vi.advanceTimersByTime(200); });
    expect(screen.getByText('26 Nov 2026')).toBeVisible();
  });

  it('keeps applied custom dates when the tab wakes after IST midnight', () => {
    vi.useFakeTimers();
    vi.setSystemTime(new Date('2026-11-25T18:29:59.900Z'));
    renderAnalytics();
    fireEvent.click(screen.getByRole('button', { name: 'Custom' }));
    fireEvent.click(screen.getByRole('button', { name: 'Apply dates' }));
    vi.setSystemTime(new Date('2026-11-26T00:00:00Z'));
    fireEvent.focus(window);
    expect(screen.getByText('19 Nov – 25 Nov 2026')).toBeVisible();
    expect(screen.getByLabelText('End date')).toHaveAttribute('max', '2026-11-26');
  });
});

it('keeps the maximum exact paise value in current and previous KPI text and requests wide cards', async () => {
  const now = new Date('2026-11-25T06:30:00Z');
  const inventory = { knownUnits: 0, unenteredRows: 0, trackedRows: 0, low: [], out: [] };
  const report = buildAnalyticsReport([], [], inventory, { startDate: '2026-11-19', endDate: '2026-11-25', compare: true }, now);
  if (report.previous === null) throw new Error('Expected a comparison window');
  const metrics: AnalyticsMetrics = {
    totalOrders: 1, deliveredOrders: 1, deliveredUnits: 1, inProgressOrders: 0, cancelledOrders: 0,
    deliveredValuePaise: Number.MAX_SAFE_INTEGER, averagePaise: Number.MAX_SAFE_INTEGER, cancellationRate: 0,
  };
  renderAnalytics({
    ...createNotConfiguredRepositories(),
    analytics: {
      getReport: vi.fn().mockResolvedValue({
        ...report,
        hasHistory: true,
        current: { ...report.current, coverage: 'partial', metrics },
        previous: { ...report.previous, coverage: 'partial', metrics },
      }),
    },
  });
  const grid = await screen.findByRole('region', { name: 'Observed period metrics' });
  const average = within(grid).getByRole('heading', { name: 'Average delivered order value' }).closest('article');
  if (average === null) throw new Error('Expected an average order value card');
  expect(within(average).getAllByText('₹9,00,71,99,25,47,409.91')).toHaveLength(2);
  expect(grid).toHaveAttribute('data-wide-values', 'true');
  expect(average).toHaveAttribute('data-wide-value', 'true');
});
