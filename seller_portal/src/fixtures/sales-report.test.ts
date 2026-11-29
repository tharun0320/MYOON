import { describe, expect, it } from 'vitest';
import { buildSalesReport } from './sales-report';

// 19 Nov 2026, 15:00 IST.
const NOW = new Date('2026-11-19T09:30:00Z');
const at = (iso: string, status: string, totalPaise: number) => ({ placedAt: iso, status, totalPaise });

describe('fixture sales report', () => {
  it('buckets delivered orders by calendar day in IST, oldest first, ending today', () => {
    const report = buildSalesReport(
      [
        at('2026-11-19T04:00:00Z', 'delivered', 129_900),
        // 18 Nov 23:30 IST: still 18 Nov in the store's time zone.
        at('2026-11-18T18:00:00Z', 'delivered', 50_000),
        // 18 Nov 19:00 UTC is 19 Nov 00:30 IST: counts for 19 Nov.
        at('2026-11-18T19:00:00Z', 'delivered', 10_000),
        at('2026-11-17T06:00:00Z', 'cancelled', 99_900),
        at('2026-11-10T06:00:00Z', 'delivered', 70_000),
      ],
      NOW,
      7,
    );
    expect(report.days.map((day) => day.date)).toEqual(['2026-11-13', '2026-11-14', '2026-11-15', '2026-11-16', '2026-11-17', '2026-11-18', '2026-11-19']);
    expect(report.days.at(-1)).toEqual({ date: '2026-11-19', deliveredPaise: 139_900, deliveredOrders: 2 });
    expect(report.days.at(-2)).toEqual({ date: '2026-11-18', deliveredPaise: 50_000, deliveredOrders: 1 });
    expect(report.days.find((day) => day.date === '2026-11-17')?.deliveredPaise).toBe(0);
    expect(report.previousDays.map((day) => day.date).at(-1)).toBe('2026-11-12');
    expect(report.previousDays.find((day) => day.date === '2026-11-10')?.deliveredPaise).toBe(70_000);
  });

  it('30 days covers 30 calendar days plus the 30 before', () => {
    const report = buildSalesReport([], NOW, 30);
    expect(report.days).toHaveLength(30);
    expect(report.previousDays).toHaveLength(30);
    expect(report.days[0]?.date).toBe('2026-10-21');
  });
});
