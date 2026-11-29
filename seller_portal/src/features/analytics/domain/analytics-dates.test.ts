import { describe, expect, it } from 'vitest';
import { analyticsPresetDates, resolveAnalyticsWindows } from './analytics-dates';
import type { AnalyticsRequest } from './analytics-types';

describe('Analytics date windows', () => {
  it('rolls presets over at IST midnight', () => {
    expect(analyticsPresetDates('today', new Date('2026-11-24T18:29:59.999Z'))).toEqual({
      startDate: '2026-11-24', endDate: '2026-11-24',
    });
    expect(analyticsPresetDates('7', new Date('2026-11-24T18:30:00.000Z'))).toEqual({
      startDate: '2026-11-19', endDate: '2026-11-25',
    });
    expect(analyticsPresetDates('30', new Date('2026-11-24T18:30:00.000Z')).startDate).toBe('2026-10-27');
    expect(analyticsPresetDates('90', new Date('2026-11-24T18:30:00.000Z')).startDate).toBe('2026-08-28');
  });

  it('caps current windows at now and aligns the comparison cutoff at the same IST time', () => {
    const { current, previous } = resolveAnalyticsWindows(
      { startDate: '2026-11-19', endDate: '2026-11-25', compare: true },
      new Date('2026-11-25T09:03:14.123Z'),
    );

    expect(current).toEqual({
      startDate: '2026-11-19', endDate: '2026-11-25', days: 7,
      from: Date.parse('2026-11-18T18:30:00.000Z'), to: Date.parse('2026-11-25T09:03:14.123Z'),
    });
    expect(previous).toEqual({
      startDate: '2026-11-12', endDate: '2026-11-18', days: 7,
      from: Date.parse('2026-11-11T18:30:00.000Z'), to: Date.parse('2026-11-18T09:03:14.123Z'),
    });
  });

  it('keeps the selected inclusive date label on a zero-duration day at midnight', () => {
    const { current, previous } = resolveAnalyticsWindows(
      { startDate: '2026-11-25', endDate: '2026-11-25', compare: true },
      new Date('2026-11-24T18:30:00.000Z'),
    );

    expect(current).toMatchObject({ from: current.to, endDate: '2026-11-25', days: 1 });
    expect(previous).toEqual({
      startDate: '2026-11-24', endDate: '2026-11-24', days: 1,
      from: Date.parse('2026-11-23T18:30:00.000Z'), to: Date.parse('2026-11-23T18:30:00.000Z'),
    });
  });

  it('includes all time before the next midnight for a completed date', () => {
    const { current, previous } = resolveAnalyticsWindows(
      { startDate: '2024-02-29', endDate: '2024-02-29', compare: false },
      new Date('2024-03-01T13:00:00Z'),
    );

    expect(current.from).toBe(Date.parse('2024-02-28T18:30:00Z'));
    expect(current.to).toBe(Date.parse('2024-02-29T18:30:00Z'));
    expect(previous).toBeNull();
  });

  it.each([
    ['impossible leap date', '2026-02-29', '2026-03-01', false],
    ['impossible month day', '2026-09-30', '2026-09-31', false],
    ['noncanonical date', '2026-9-01', '2026-09-02', true],
    ['reversed range', '2026-11-25', '2026-11-21', false],
    ['future end date', '2026-11-25', '2026-11-26', true],
    ['91 inclusive days', '2026-08-27', '2026-11-25', true],
    ['invalid comparison', '2026-11-24', '2026-11-25', 'false'],
  ])('rejects %s with a typed invalid error', (_, startDate, endDate, compare) => {
    const request = { startDate, endDate, compare } as unknown as AnalyticsRequest;

    expect(() => resolveAnalyticsWindows(request, new Date('2026-11-25T05:00:00Z')))
      .toThrow(expect.objectContaining({ kind: 'invalid' }));
  });
});
