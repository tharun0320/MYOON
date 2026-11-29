import { RepositoryError } from '@myoon/contracts';
import type { AnalyticsDates, AnalyticsPreset, AnalyticsRequest, AnalyticsWindow } from './analytics-types';

export const ANALYTICS_DAY_MS = 86_400_000;
const IST_OFFSET_MS = (5 * 60 + 30) * 60_000;
const PRESET_DAYS: Readonly<Record<AnalyticsPreset, number>> = { today: 1, '7': 7, '30': 30, '90': 90 };

export function analyticsDateAt(timestamp: number): string {
  return new Date(timestamp + IST_OFFSET_MS).toISOString().slice(0, 10);
}

function istMidnight(date: string): number {
  if (typeof date !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(date)) {
    throw new RepositoryError('invalid', 'Enter valid start and end dates.');
  }
  const timestamp = Date.parse(`${date}T00:00:00.000+05:30`);
  if (!Number.isFinite(timestamp) || analyticsDateAt(timestamp) !== date) {
    throw new RepositoryError('invalid', 'Enter valid start and end dates.');
  }
  return timestamp;
}

export function analyticsPresetDates(preset: AnalyticsPreset, now: Date): AnalyticsDates {
  const days = PRESET_DAYS[preset];
  const timestamp = now.getTime();
  if (!Number.isFinite(timestamp) || !Number.isInteger(days)) {
    throw new RepositoryError('invalid', 'Select a valid Analytics date range.');
  }
  return { startDate: analyticsDateAt(timestamp - (days - 1) * ANALYTICS_DAY_MS), endDate: analyticsDateAt(timestamp) };
}

export function resolveAnalyticsWindows(request: AnalyticsRequest, now: Date): {
  current: AnalyticsWindow;
  previous: AnalyticsWindow | null;
} {
  if (typeof request.compare !== 'boolean') {
    throw new RepositoryError('invalid', 'Select a valid previous-period comparison option.');
  }

  const timestamp = now.getTime();
  if (!Number.isFinite(timestamp)) throw new RepositoryError('invalid', 'The Analytics report time is invalid.');
  const from = istMidnight(request.startDate);
  const lastDay = istMidnight(request.endDate);
  if (lastDay < from) throw new RepositoryError('invalid', 'Choose an end date on or after the start date.');
  if (lastDay > timestamp) throw new RepositoryError('invalid', 'Choose an end date on or before today (IST).');

  const duration = lastDay + ANALYTICS_DAY_MS - from;
  const days = duration / ANALYTICS_DAY_MS;
  if (days > 90) throw new RepositoryError('invalid', 'Choose a date range of up to 90 days.');

  const to = Math.min(lastDay + ANALYTICS_DAY_MS, timestamp);
  const current = { from, to, days, startDate: request.startDate, endDate: request.endDate };
  const previous = request.compare ? {
    from: from - duration,
    to: to - duration,
    days,
    startDate: analyticsDateAt(from - duration),
    endDate: analyticsDateAt(lastDay - duration),
  } : null;
  return { current, previous };
}
