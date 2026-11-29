import type { CancellationActor, OrderStatus, ProductImage, StockStatus, StoreId } from '@myoon/contracts';

export type AnalyticsPreset = 'today' | '7' | '30' | '90';
export interface AnalyticsDates { readonly startDate: string; readonly endDate: string }
export interface AnalyticsRequest extends AnalyticsDates { readonly compare: boolean }
export interface AnalyticsWindow extends AnalyticsDates { readonly from: number; readonly to: number; readonly days: number }

export interface AnalyticsItem {
  readonly id: string;
  readonly productId: string;
  readonly name: string;
  readonly variantId: string | null;
  readonly size: string | null;
  readonly color: string | null;
  readonly quantity: number | null;
}

export interface AnalyticsOrder {
  readonly id: string;
  readonly placedAt: string;
  readonly status: OrderStatus;
  readonly totalPaise: number | null;
  readonly items: readonly AnalyticsItem[] | null;
  readonly cancellationActor: CancellationActor | null;
}

export interface AnalyticsCatalogProduct {
  readonly productId: string;
  readonly categoryId: string | null;
  readonly categoryName: string | null;
  readonly thumbnail: ProductImage | null;
  /** Whether this approved product is currently listed by the store. */
  readonly currentlyListed?: boolean;
}

export interface AnalyticsStockRow {
  readonly productId: string;
  readonly variantId: string | null;
  readonly productName: string;
  readonly label: string | null;
  readonly quantity: number | null;
  readonly status: StockStatus;
}

export interface AnalyticsInventory {
  readonly knownUnits: number;
  readonly unenteredRows: number;
  readonly trackedRows: number;
  readonly low: readonly AnalyticsStockRow[];
  readonly out: readonly AnalyticsStockRow[];
}

export interface AnalyticsTrendValues {
  readonly totalOrders: number;
  readonly deliveredValuePaise: number | null;
  readonly deliveredUnits: number | null;
}
export type AnalyticsTrendMetric = keyof AnalyticsTrendValues;

export interface AnalyticsBucket extends AnalyticsDates { readonly values: AnalyticsTrendValues | null }

export interface AnalyticsMetrics extends AnalyticsTrendValues {
  readonly deliveredOrders: number;
  readonly inProgressOrders: number;
  readonly cancelledOrders: number;
  readonly averagePaise: number | null;
  /** Fraction between 0 and 1. */
  readonly cancellationRate: number | null;
}

export interface AnalyticsPeriod {
  readonly window: AnalyticsWindow;
  readonly coverage: 'partial' | 'empty';
  readonly firstObserved: string | null;
  readonly lastObserved: string | null;
  readonly metrics: AnalyticsMetrics | null;
  readonly statuses: Readonly<Record<OrderStatus, number>> | null;
  readonly actors: Readonly<Record<CancellationActor | 'unknown', number>> | null;
  readonly buckets: readonly AnalyticsBucket[];
}

export interface AnalyticsProduct {
  readonly id: string;
  readonly name: string;
  readonly catalogAvailable: boolean;
  readonly image: ProductImage | null;
  readonly units: number;
  readonly orders: number;
  readonly variants: readonly AnalyticsVariant[];
}
export interface AnalyticsVariant {
  readonly variantId: string | null;
  readonly size: string | null;
  readonly color: string | null;
  readonly units: number;
}
export interface AnalyticsCategory { readonly id: string | null; readonly name: string; readonly units: number }

export interface AnalyticsReport {
  readonly generatedAt: string;
  readonly hasHistory: boolean;
  readonly current: AnalyticsPeriod;
  readonly previous: AnalyticsPeriod | null;
  /** The current fixture source has no certified complete periods. */
  readonly changes: Readonly<Record<keyof AnalyticsMetrics, number | null>> | null;
  readonly products: readonly AnalyticsProduct[];
  readonly categories: readonly AnalyticsCategory[];
  readonly itemCoverage: 'observed' | 'incomplete' | 'unavailable';
  readonly currentAssortment: {
    readonly withRecordedDeliveries: number | null;
    readonly withoutRecordedDeliveries: null;
  };
  readonly inventory: AnalyticsInventory;
}

export interface AnalyticsRepository {
  getReport(storeId: StoreId, request: AnalyticsRequest, signal?: AbortSignal): Promise<AnalyticsReport>;
}
