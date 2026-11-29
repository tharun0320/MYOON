import { describe, expect, it } from 'vitest';
import { axisLabel, axisTicksPaise, dayLabel, longDayLabel, monotonePath, niceAxisMaxPaise, salesFigures } from './sales-chart';

const day = (date: string, deliveredPaise: number, deliveredOrders: number) => ({ date, deliveredPaise, deliveredOrders });

describe('sales chart helpers', () => {
  it('rounds the axis up to 1, 2, 2.5 or 5 × 10ⁿ rupees, never below ₹1,000', () => {
    expect(niceAxisMaxPaise(0)).toBe(100_000);
    expect(niceAxisMaxPaise(459_900)).toBe(500_000);
    expect(niceAxisMaxPaise(1_200_000)).toBe(2_000_000);
    expect(niceAxisMaxPaise(2_100_000)).toBe(2_500_000);
    expect(niceAxisMaxPaise(500_000)).toBe(500_000);
  });

  it('labels axis values compactly', () => {
    expect(axisLabel(0)).toBe('₹0');
    expect(axisLabel(250_000)).toBe('₹2.5k');
    expect(axisLabel(500_000)).toBe('₹5k');
    expect(axisLabel(25_000_000)).toBe('₹2.5L');
  });

  it('labels days in the series', () => {
    expect(dayLabel('2026-11-13', false)).toBe('Fri 13');
    expect(dayLabel('2026-11-19', true)).toBe('Today');
    expect(longDayLabel('2026-11-17')).toBe('Tue 17 Nov');
  });

  it('sums the period, averages per delivered order and finds the best day', () => {
    expect(salesFigures([day('2026-11-17', 459_900, 1), day('2026-11-18', 300_000, 2), day('2026-11-19', 0, 0)])).toEqual({
      totalPaise: 759_900,
      orders: 3,
      averagePaise: 253_300,
      bestDay: '2026-11-17',
    });
    expect(salesFigures([day('2026-11-19', 0, 0)])).toEqual({ totalPaise: 0, orders: 0, averagePaise: null, bestDay: null });
  });

  it('builds 4-interval ticks when evenly divisible by 250 rupees, otherwise 2 intervals', () => {
    expect(axisTicksPaise(1_000_000)).toEqual([1_000_000, 750_000, 500_000, 250_000, 0]);
    expect(axisTicksPaise(100_000)).toEqual([100_000, 75_000, 50_000, 25_000, 0]);
    expect(axisTicksPaise(500_000)).toEqual([500_000, 250_000, 0]);
  });

  it('produces a smooth monotone cubic spline without baseline undershoot', () => {
    expect(monotonePath([])).toBe('');
    expect(monotonePath([{ x: 10, y: 20 }])).toBe('M10.0,20.0');
    expect(monotonePath([{ x: 0, y: 10 }, { x: 100, y: 50 }])).toBe('M0.0,10.0 L100.0,50.0');

    // Flat zero segment (y=220 -> y=220) followed by a peak and drop back to 220
    const path = monotonePath([
      { x: 24, y: 220 },
      { x: 116, y: 220 },
      { x: 208, y: 60 },
      { x: 300, y: 140 },
      { x: 392, y: 220 },
    ]);
    expect(path).toContain('C');
    // Control points along flat segment [24..116] must stay strictly on y=220.0 (no undershoot)
    expect(path).toContain('M24.0,220.0 C54.7,220.0 85.3,220.0 116.0,220.0');
  });
});
