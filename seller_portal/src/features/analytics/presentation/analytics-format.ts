import { paise, paiseToRupeesInput } from '@myoon/contracts';
import type { AnalyticsDates } from '../domain/analytics-types';

const numbers = new Intl.NumberFormat('en-IN');
const rupees = new Intl.NumberFormat('en-IN', { style: 'currency', currency: 'INR', maximumFractionDigits: 0 });
const percentages = new Intl.NumberFormat('en-IN', { style: 'percent', maximumFractionDigits: 1 });
const shortDates = new Intl.DateTimeFormat('en-IN', { day: 'numeric', month: 'short', timeZone: 'UTC' });
const fullDates = new Intl.DateTimeFormat('en-IN', { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC' });
const timestamps = new Intl.DateTimeFormat('en-IN', {
  day: 'numeric', month: 'short', year: 'numeric', hour: 'numeric', minute: '2-digit', timeZone: 'Asia/Kolkata',
});

export function analyticsDate(date: string, short = false): string {
  return (short ? shortDates : fullDates).format(new Date(`${date}T00:00:00Z`));
}

export function analyticsDateRange({ startDate, endDate }: AnalyticsDates): string {
  if (startDate === endDate) return analyticsDate(startDate);
  const sameYear = startDate.slice(0, 4) === endDate.slice(0, 4);
  return `${analyticsDate(startDate, sameYear)} – ${analyticsDate(endDate)}`;
}

export function analyticsTimestamp(timestamp: string): string {
  return `${timestamps.format(new Date(timestamp))} IST`;
}

export const analyticsNumber = (value: number | null): string => value === null ? 'Unavailable' : numbers.format(value);
export const analyticsPercent = (value: number | null): string => value === null ? 'Unavailable' : percentages.format(value);
export function analyticsMoney(value: number | null): string {
  if (value === null) return 'Unavailable';
  // Preserve the integer paise remainder at totals where fractional rupees lose precision.
  const [whole = '0', fraction] = paiseToRupeesInput(paise(value)).split('.');
  const amount = rupees.format(Number(whole));
  return fraction === undefined ? amount : `${amount}.${fraction}`;
}
