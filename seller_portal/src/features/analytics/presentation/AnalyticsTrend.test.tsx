import { render, screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import type { AnalyticsPeriod } from '../domain/analytics-types';
import { AnalyticsTrend } from './AnalyticsTrend';

const current: AnalyticsPeriod = {
  window: { startDate: '2026-11-21', endDate: '2026-11-25', from: 0, to: 1, days: 5 },
  coverage: 'partial', firstObserved: '2026-11-21', lastObserved: '2026-11-25',
  metrics: null, statuses: null, actors: null,
  buckets: [
    { startDate: '2026-11-21', endDate: '2026-11-21', values: { totalOrders: 1, deliveredValuePaise: 120012, deliveredUnits: 1 } },
    { startDate: '2026-11-22', endDate: '2026-11-22', values: { totalOrders: 1, deliveredValuePaise: 0, deliveredUnits: 0 } },
    { startDate: '2026-11-23', endDate: '2026-11-23', values: null },
    { startDate: '2026-11-24', endDate: '2026-11-24', values: { totalOrders: 2, deliveredValuePaise: 230045, deliveredUnits: 3 } },
    { startDate: '2026-11-25', endDate: '2026-11-25', values: { totalOrders: 1, deliveredValuePaise: null, deliveredUnits: null } },
  ],
};

describe('analytics trend', () => {
  it('shows the exact gross value, an observed zero and separate missing states through keyboard navigation', async () => {
    const user = userEvent.setup();
    render(<AnalyticsTrend current={current} previous={null} />);
    screen.getByRole('button', { name: 'View trend data' }).focus();
    await user.keyboard('{Enter}');
    const table = within(screen.getByRole('table', { name: 'Exact trend data' }));
    expect(table.getByRole('row', { name: /21 Nov 2026/ })).toHaveTextContent('1,200.12');
    expect(table.getByRole('row', { name: /22 Nov 2026/ })).toHaveTextContent('₹0');
    expect(table.getByRole('row', { name: /23 Nov 2026/ })).toHaveTextContent('No observation');
    expect(table.getByRole('row', { name: /25 Nov 2026/ })).toHaveTextContent('Unavailable');
    await user.selectOptions(screen.getByRole('combobox', { name: 'Trend metric' }), 'totalOrders');
    expect(table.getByRole('row', { name: /25 Nov 2026/ })).toHaveTextContent('1');
  });

  it('breaks plotted lines at missing and unavailable buckets', () => {
    render(<AnalyticsTrend current={current} previous={null} />);
    const chart = screen.getByRole('img', { name: /Observed trend for delivered order value/i });
    expect(chart.querySelectorAll('path')).toHaveLength(1);
    expect(chart.querySelectorAll('circle')).toHaveLength(3);
    expect(chart.querySelector('path')?.getAttribute('d')).toMatch(/^M[^M]+ L[^ML]+$/);
  });

  it('retains exact paise even at the largest supported total', async () => {
    const user = userEvent.setup();
    render(<AnalyticsTrend current={{
      ...current,
      buckets: [{ startDate: '2026-11-25', endDate: '2026-11-25', values: { totalOrders: 1, deliveredValuePaise: Number.MAX_SAFE_INTEGER, deliveredUnits: 1 } }],
    }} previous={null} />);
    await user.click(screen.getByRole('button', { name: 'View trend data' }));
    expect(within(screen.getByRole('table', { name: 'Exact trend data' })).getByRole('cell')).toHaveTextContent('₹9,00,71,99,25,47,409.91');
  });
});
