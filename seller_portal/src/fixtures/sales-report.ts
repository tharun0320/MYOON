import type { SalesDay, SalesRange, SalesReport } from '../features/dashboard/domain/sales-report-repository';

/** One fixture order as the sales report needs it. */
export interface SalesOrder {
  readonly status: string;
  readonly placedAt: string;
  readonly totalPaise: number;
}

const STORE_TIME_ZONE = 'Asia/Kolkata';
const dayKey = new Intl.DateTimeFormat('en-CA', { timeZone: STORE_TIME_ZONE, year: 'numeric', month: '2-digit', day: '2-digit' });

/**
 * Delivered sales per calendar day (store time zone) for the last `range` days ending today, and
 * the `range` days before them. Same revenue rule as the fixture dashboard summary.
 */
export function buildSalesReport(orders: readonly SalesOrder[], now: Date, range: SalesRange): SalesReport {
  // 2 × range calendar days, oldest first. Noon UTC steps avoid daylight-saving edge cases.
  const dates: string[] = [];
  for (let offset = range * 2 - 1; offset >= 0; offset -= 1) {
    dates.push(dayKey.format(new Date(now.getTime() - offset * 86_400_000)));
  }
  const totals = new Map<string, { paise: number; orders: number }>(dates.map((date) => [date, { paise: 0, orders: 0 }]));
  for (const order of orders) {
    if (order.status !== 'delivered') continue;
    const bucket = totals.get(dayKey.format(new Date(order.placedAt)));
    if (bucket === undefined) continue;
    bucket.paise += order.totalPaise;
    bucket.orders += 1;
  }
  const toDay = (date: string): SalesDay => {
    const bucket = totals.get(date) ?? { paise: 0, orders: 0 };
    return { date, deliveredPaise: bucket.paise, deliveredOrders: bucket.orders };
  };
  return {
    range,
    previousDays: dates.slice(0, range).map(toDay),
    days: dates.slice(range).map(toDay),
    generatedAt: now.toISOString(),
  };
}
