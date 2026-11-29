import type { StoreId } from '@myoon/contracts';

/**
 * PROPOSED — NOT DEPLOYED. Delivered sales per day for the dashboard's sales report (7 or 30
 * days), with the period before it for comparison.
 *
 * `SellerDashboardSummary` (Proposal 029) carries one 7-day total and no daily figures, so this
 * is a seller-portal port only: nothing is added to `@myoon/contracts`, no RPC is named and no SQL
 * exists. The fixture adapter computes it from the same fixture orders the dashboard summary uses;
 * every other build refuses with `not_configured`, so no build shows invented sales history.
 *
 * Rules a real implementation must keep:
 * - Figures are computed by the server; the browser only renders them.
 * - Days are calendar days in the store's time zone (Asia/Kolkata), oldest first, ending today.
 * - Same revenue rule as the summary: delivered orders, by the day they were placed.
 * - Roles without `dashboard.view_revenue` are refused (`unauthorised`).
 * - The server resolves membership; the store id is only a selector.
 */
export const SALES_RANGES = [7, 30] as const;
export type SalesRange = (typeof SALES_RANGES)[number];

export interface SalesDay {
  /** `YYYY-MM-DD` in the store's time zone. */
  readonly date: string;
  readonly deliveredPaise: number;
  readonly deliveredOrders: number;
}

export interface SalesReport {
  readonly range: SalesRange;
  /** `range` days, oldest first, the last one is today. */
  readonly days: readonly SalesDay[];
  /** The `range` days just before `days`, oldest first. */
  readonly previousDays: readonly SalesDay[];
  readonly generatedAt: string;
}

export interface SalesReportRepository {
  getReport(storeId: StoreId, range: SalesRange): Promise<SalesReport>;
}
