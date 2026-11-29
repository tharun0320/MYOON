import { act, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { SellerContextSchema, type StoreStaffRole } from '@myoon/contracts';
import { AppProviders } from '../../app/App';
import { createNotConfiguredRepositories } from '../../app/not-configured-repositories';
import { FixtureBanner } from '../../app/layout/FixtureBanner';
import { createQueryClient } from '../../app/query-client';
import { createFixtureRepositories } from '../../fixtures';
import { ActiveStoreContext, createActiveStore, type ActiveStore } from '../stores/active-store';
import { useAnalyticsReport } from './analytics-queries';
import { buildAnalyticsReport } from './domain/analytics-report';
import type { AnalyticsReport, AnalyticsRequest } from './domain/analytics-types';

const NOW = new Date('2026-11-25T06:30:00Z');
const WEEK = { startDate: '2026-11-19', endDate: '2026-11-25', compare: false };
const DAY = { startDate: '2026-11-25', endDate: '2026-11-25', compare: false };
const OWNER = '00000000-0000-4000-8000-000000000001';
const SECOND_USER = '00000000-0000-4000-8000-000000000002';

function storeScope(storeId: string, userId = OWNER, role: StoreStaffRole = 'owner') {
  const context = SellerContextSchema.parse({
    userId,
    application: null,
    memberships: [{
      storeId, role, storeName: storeId, storeStatus: 'approved', isActive: true, joinedAt: NOW.toISOString(),
    }],
  });
  const [membership] = context.memberships;
  if (membership === undefined) throw new Error('Missing test membership');
  return createActiveStore({ userId: context.userId, displayLabel: 'Fixture', kind: 'fixture' }, context, membership);
}

function Probe({ request }: { request: AnalyticsRequest }) {
  const result = useAnalyticsReport(request);
  return <output>{result.data === undefined ? 'Waiting for report' : result.data.generatedAt}</output>;
}

describe('Analytics query scope', () => {
  it('restarts a first load when the fixture scenario changes before the report arrives', async () => {
    const repositories = createFixtureRepositories({ now: () => NOW, latencyMs: 0 });
    const signals: AbortSignal[] = [];
    const getReport = vi.spyOn(repositories.analytics, 'getReport').mockImplementation((_store, _request, signal) => {
      if (signal !== undefined) signals.push(signal);
      return new Promise<AnalyticsReport>(() => {});
    });
    render(
      <AppProviders repositories={repositories}>
        <FixtureBanner />
        <ActiveStoreContext value={storeScope('devfx-indigo-loom')}><Probe request={WEEK} /></ActiveStoreContext>
      </AppProviders>,
    );
    await waitFor(() => { expect(getReport).toHaveBeenCalledTimes(1); });
    fireEvent.change(screen.getByLabelText('Data state'), { target: { value: 'empty' } });
    await waitFor(() => { expect(getReport).toHaveBeenCalledTimes(2); });
    expect(signals[0]?.aborted).toBe(true);
  });

  it('ignores out-of-order reports across dates, stores and accounts and disables reads when the role changes', async () => {
    const emptyInventory = { knownUnits: 0, trackedRows: 0, unenteredRows: 0, low: [], out: [] };
    const calls: { resolve: (report: AnalyticsReport) => void; signal?: AbortSignal }[] = [];
    const repositories = createNotConfiguredRepositories();
    const getReport = vi.spyOn(repositories.analytics, 'getReport').mockImplementation(
      (_store, _request, signal) => new Promise((resolve) => calls.push({ resolve, ...(signal === undefined ? {} : { signal }) })),
    );
    const client = createQueryClient();
    const tree = (active: ActiveStore, request: AnalyticsRequest) => (
      <AppProviders repositories={repositories} queryClient={client}>
        <ActiveStoreContext value={active}><Probe request={request} /></ActiveStoreContext>
      </AppProviders>
    );
    function release(index: number, stamp: string, request: AnalyticsRequest) {
      const pending = calls[index];
      if (pending === undefined) throw new Error('Expected a pending report');
      const report = buildAnalyticsReport([], [], emptyInventory, request, NOW);
      pending.resolve({ ...report, generatedAt: stamp });
    }

    const indigo = storeScope('devfx-indigo-loom');
    const kora = storeScope('devfx-kora-threads');
    const { rerender } = render(tree(indigo, WEEK));
    await waitFor(() => { expect(getReport).toHaveBeenCalledTimes(1); });

    rerender(tree(indigo, DAY));
    await waitFor(() => { expect(getReport).toHaveBeenCalledTimes(2); });
    expect(calls[0]?.signal?.aborted).toBe(true);
    await act(async () => {
      release(1, 'Current date report', DAY);
      release(0, 'Stale date report', WEEK);
      await Promise.resolve();
    });
    expect(await screen.findByText('Current date report')).toBeVisible();
    expect(screen.queryByText('Stale date report')).toBeNull();

    rerender(tree(kora, DAY));
    expect(screen.getByText('Waiting for report')).toBeVisible();
    expect(screen.queryByText('Current date report')).toBeNull();
    await waitFor(() => { expect(getReport).toHaveBeenCalledTimes(3); });

    const newAccount = storeScope('devfx-kora-threads', SECOND_USER);
    rerender(tree(newAccount, DAY));
    await waitFor(() => { expect(getReport).toHaveBeenCalledTimes(4); });
    expect(calls[2]?.signal?.aborted).toBe(true);
    await act(async () => {
      release(2, 'Previous account report', DAY);
      release(3, 'New account report', DAY);
      await Promise.resolve();
    });
    expect(await screen.findByText('New account report')).toBeVisible();
    expect(screen.queryByText('Previous account report')).toBeNull();

    rerender(tree(storeScope('devfx-kora-threads', SECOND_USER, 'staff'), DAY));
    expect(screen.queryByText('New account report')).toBeNull();
    expect(getReport).toHaveBeenCalledTimes(4);
  });
});
