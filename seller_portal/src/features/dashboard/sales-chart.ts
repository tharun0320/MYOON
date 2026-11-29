import { PaiseSchema, formatPaise } from '@myoon/contracts';
import type { SalesDay } from './domain/sales-report-repository';

/** "₹14,939" for whole rupees, with paise only when there are some. Display only. */
export const rupees = (paise: number) => formatPaise(PaiseSchema.parse(paise), { whole: true });

/** "6 min ago", "2 hr ago", "3 days ago": the compact form the dashboard table uses. */
export function shortAgo(iso: string, now: Date = new Date()): string {
  const minutes = Math.max(0, Math.round((now.getTime() - new Date(iso).getTime()) / 60_000));
  if (minutes < 1) return 'Just now';
  if (minutes < 60) return `${String(minutes)} min ago`;
  const hours = Math.round(minutes / 60);
  if (hours < 24) return `${String(hours)} hr ago`;
  const days = Math.round(hours / 24);
  return days === 1 ? '1 day ago' : `${String(days)} days ago`;
}

/** The smallest "round" axis maximum (1, 2, 2.5 or 5 × 10ⁿ rupees) at or above the largest day. */
export function niceAxisMaxPaise(maxPaise: number): number {
  const rupees = Math.max(maxPaise / 100, 1000);
  const power = 10 ** Math.floor(Math.log10(rupees));
  const step = [1, 2, 2.5, 5, 10].find((factor) => factor * power >= rupees) ?? 10;
  return step * power * 100;
}

/** "₹2.5k" style axis labels; whole rupees under a thousand. */
export function axisLabel(paise: number): string {
  const rupees = paise / 100;
  if (rupees >= 100_000) return `₹${String(+(rupees / 100_000).toFixed(1))}L`;
  if (rupees >= 1000) return `₹${String(+(rupees / 1000).toFixed(1))}k`;
  return `₹${String(Math.round(rupees))}`;
}

const weekday = new Intl.DateTimeFormat('en-IN', { weekday: 'short', day: 'numeric', timeZone: 'UTC' });
const longDay = new Intl.DateTimeFormat('en-IN', { weekday: 'short', day: 'numeric', month: 'short', timeZone: 'UTC' });
const asDate = (day: string) => new Date(`${day}T00:00:00Z`);

/** "Thu 13" for a `YYYY-MM-DD` calendar day; the last day of the series is "Today". */
export function dayLabel(day: string, isToday: boolean): string {
  return isToday ? 'Today' : weekday.format(asDate(day)).replace(',', '');
}

/** "Mon 17 Nov". */
export function longDayLabel(day: string): string {
  return longDay.format(asDate(day)).replace(',', '');
}

export interface SalesFigures {
  readonly totalPaise: number;
  readonly orders: number;
  /** Rounded to whole rupees for display; null without delivered orders. */
  readonly averagePaise: number | null;
  /** The day with the most delivered sales (the latest on a tie); null when nothing was delivered. */
  readonly bestDay: string | null;
}

export function salesFigures(days: readonly SalesDay[]): SalesFigures {
  const totalPaise = days.reduce((sum, day) => sum + day.deliveredPaise, 0);
  const orders = days.reduce((sum, day) => sum + day.deliveredOrders, 0);
  let best: SalesDay | null = null;
  for (const day of days) if (day.deliveredPaise > 0 && (best === null || day.deliveredPaise >= best.deliveredPaise)) best = day;
  return { totalPaise, orders, averagePaise: orders === 0 ? null : Math.round(totalPaise / orders / 100) * 100, bestDay: best?.date ?? null };
}

export interface ChartPoint {
  readonly x: number;
  readonly y: number;
}

/**
 * Fritsch–Carlson monotone cubic Hermite spline path so the sales curve stays smooth
 * while flat zero segments never dip below the ₹0 baseline.
 */
export function monotonePath(points: readonly ChartPoint[]): string {
  const n = points.length;
  if (n === 0) return '';
  const first = points[0];
  if (first === undefined) return '';
  if (n === 1) return `M${first.x.toFixed(1)},${first.y.toFixed(1)}`;
  const second = points[1];
  if (n === 2 && second !== undefined) {
    return `M${first.x.toFixed(1)},${first.y.toFixed(1)} L${second.x.toFixed(1)},${second.y.toFixed(1)}`;
  }

  const dx: number[] = [];
  const delta: number[] = [];
  for (let i = 0; i < n - 1; i += 1) {
    const p0 = points[i];
    const p1 = points[i + 1];
    if (p0 === undefined || p1 === undefined) continue;
    const h = p1.x - p0.x;
    dx.push(h);
    delta.push(h === 0 ? 0 : (p1.y - p0.y) / h);
  }

  const m: number[] = new Array<number>(n).fill(0);
  m[0] = delta[0] ?? 0;
  m[n - 1] = delta[n - 2] ?? 0;
  for (let i = 1; i < n - 1; i += 1) {
    const dPrev = delta[i - 1] ?? 0;
    const dNext = delta[i] ?? 0;
    m[i] = dPrev * dNext <= 0 ? 0 : (dPrev + dNext) / 2;
  }

  for (let i = 0; i < n - 1; i += 1) {
    const d = delta[i] ?? 0;
    if (d === 0) {
      m[i] = 0;
      m[i + 1] = 0;
    } else {
      const a = (m[i] ?? 0) / d;
      const b = (m[i + 1] ?? 0) / d;
      const sq = a * a + b * b;
      if (sq > 9) {
        const t = 3 / Math.sqrt(sq);
        m[i] = t * a * d;
        m[i + 1] = t * b * d;
      }
    }
  }

  const parts = [`M${first.x.toFixed(1)},${first.y.toFixed(1)}`];
  for (let i = 0; i < n - 1; i += 1) {
    const p0 = points[i];
    const p1 = points[i + 1];
    if (p0 === undefined || p1 === undefined) continue;
    const h = dx[i] ?? 0;
    const cp1x = p0.x + h / 3;
    const cp1y = p0.y + ((m[i] ?? 0) * h) / 3;
    const cp2x = p1.x - h / 3;
    const cp2y = p1.y - ((m[i + 1] ?? 0) * h) / 3;
    parts.push(
      `C${cp1x.toFixed(1)},${cp1y.toFixed(1)} ${cp2x.toFixed(1)},${cp2y.toFixed(1)} ${p1.x.toFixed(1)},${p1.y.toFixed(1)}`,
    );
  }
  return parts.join(' ');
}

/** 4 intervals (e.g. ₹0, ₹2.5k, ₹5k, ₹7.5k, ₹10k) when every quarter tick is exact in `axisLabel`, else 2 intervals. */
export function axisTicksPaise(maxPaise: number): readonly number[] {
  const quarterRupees = maxPaise / 400;
  if (quarterRupees > 0 && ((quarterRupees < 1000 && quarterRupees % 250 === 0) || quarterRupees % 2500 === 0)) {
    return [maxPaise, maxPaise * 0.75, maxPaise * 0.5, maxPaise * 0.25, 0];
  }
  return [maxPaise, maxPaise / 2, 0];
}
