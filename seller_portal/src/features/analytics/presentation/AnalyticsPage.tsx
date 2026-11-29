import { useEffect, useId, useState, type SubmitEvent } from 'react';
import { isRepositoryError, ORDER_STATUSES } from '@myoon/contracts';
import { ORDER_STATUS_DOT, ORDER_STATUS_LABELS } from '../../orders/presentation/order-labels';
import { Button } from '../../../shared/ui/Button';
import { Icon, type IconName } from '../../../shared/ui/Icon';
import { PageHeader } from '../../../shared/ui/PageHeader';
import { LoadingState, PermissionDeniedState } from '../../../shared/ui/States';
import { useStoreClock } from '../../store/store-clock';
import { useActiveStore } from '../../stores/active-store';
import { useAnalyticsReport } from '../analytics-queries';
import { canViewAnalytics } from '../domain/analytics-access';
import { ANALYTICS_DAY_MS, analyticsPresetDates, resolveAnalyticsWindows } from '../domain/analytics-dates';
import type { AnalyticsDates, AnalyticsMetrics, AnalyticsPreset, AnalyticsReport, AnalyticsPeriod } from '../domain/analytics-types';
import { AnalyticsFashion, AnalyticsInventoryPanel } from './AnalyticsFashion';
import { AnalyticsTrend } from './AnalyticsTrend';
import { analyticsDate, analyticsDateRange, analyticsMoney, analyticsNumber, analyticsPercent, analyticsTimestamp } from './analytics-format';
import './analytics.css';

const PRESETS: ReadonlyArray<{ value: AnalyticsPreset | 'custom'; label: string }> = [
  { value: 'today', label: 'Today' }, { value: '7', label: 'Last 7 days' }, { value: '30', label: 'Last 30 days' },
  { value: '90', label: 'Last 90 days' }, { value: 'custom', label: 'Custom' },
];
const ACTORS = { customer: 'Customer', seller: 'Seller', system: 'System', admin: 'MYOON admin', unknown: 'Unknown' } as const;

function AnalyticsHeader() {
  return <PageHeader title="Analytics" lede="Understand your store’s performance and make informed business decisions." />;
}

export function AnalyticsPage() {
  const { membership, basePath, session } = useActiveStore();
  if (!canViewAnalytics(membership)) {
    return (
      <div className="analytics-page" data-testid="analytics-denied">
        <AnalyticsHeader />
        <div className="an-panel"><PermissionDeniedState what="Analytics" storePath={basePath} /></div>
      </div>
    );
  }
  return <AnalyticsWorkspace key={`${session.userId}:${membership.storeId}`} suspended={membership.storeStatus === 'suspended'} />;
}

function AnalyticsWorkspace({ suspended }: { suspended: boolean }) {
  const now = useStoreClock();
  const [preset, setPreset] = useState<AnalyticsPreset | 'custom'>('7');
  const [dates, setDates] = useState<AnalyticsDates>(() => analyticsPresetDates('7', now()));
  const [draft, setDraft] = useState<AnalyticsDates>(dates);
  const [compare, setCompare] = useState(false);
  const [invalid, setInvalid] = useState(false);
  const [latestDay, setLatestDay] = useState(dates.endDate);
  const errorId = useId();
  const query = useAnalyticsReport({ ...dates, compare });

  useEffect(() => {
    let timer: ReturnType<typeof setTimeout>;

    function schedule(instant: Date) {
      const today = analyticsPresetDates('today', instant);
      const { from } = resolveAnalyticsWindows({ ...today, compare: false }, instant).current;
      timer = setTimeout(refresh, from + ANALYTICS_DAY_MS - instant.getTime());
    }

    function refresh() {
      clearTimeout(timer);
      const instant = now();
      const today = analyticsPresetDates('today', instant).endDate;
      setLatestDay(today);
      if (preset !== 'custom') {
        setDates((current) => current.endDate === today ? current : analyticsPresetDates(preset, instant));
      }
      schedule(instant);
    }

    function refreshWhenVisible() {
      if (document.visibilityState === 'visible') refresh();
    }

    schedule(now());
    window.addEventListener('focus', refresh);
    document.addEventListener('visibilitychange', refreshWhenVisible);
    return () => {
      clearTimeout(timer);
      window.removeEventListener('focus', refresh);
      document.removeEventListener('visibilitychange', refreshWhenVisible);
    };
  }, [now, preset]);

  function selectPreset(value: AnalyticsPreset | 'custom') {
    setPreset(value);
    setInvalid(false);
    if (value === 'custom') {
      setDraft(dates);
      return;
    }
    setDates(analyticsPresetDates(value, now()));
  }

  function applyCustom(event: SubmitEvent<HTMLFormElement>) {
    event.preventDefault();
    try {
      resolveAnalyticsWindows({ ...draft, compare }, now());
      setDates(draft);
      setInvalid(false);
    } catch {
      setInvalid(true);
    }
  }

  return (
    <div className="analytics-page">
      <AnalyticsHeader />
      {suspended && (
        <div className="an-notice an-notice--suspended">
          <Icon name="lock" size={18} />
          <p><strong>Store suspended.</strong> Analytics is read-only. Inventory shows its recorded snapshot while the store cannot accept orders.</p>
        </div>
      )}
      <div className="an-panel an-controls">
        <div className="an-controls__row">
          <div className="an-presets" role="group" aria-label="Date range">
            {PRESETS.map(({ value, label }) => (
              <button type="button" aria-pressed={value === preset} onClick={() => { selectPreset(value); }} key={value}>{label}</button>
            ))}
          </div>
          <label className="an-compare">
            <input type="checkbox" checked={compare} onChange={(event) => { setCompare(event.target.checked); }} />
            <span>Compare previous period</span>
          </label>
        </div>
        {preset === 'custom' && (
          <form className="an-custom" noValidate onSubmit={applyCustom}>
            <label>
              <span>Start date</span>
              <input type="date" value={draft.startDate} max={latestDay} aria-invalid={invalid} aria-describedby={invalid ? errorId : undefined}
                onChange={(event) => { setDraft({ ...draft, startDate: event.target.value }); setInvalid(false); }} />
            </label>
            <label>
              <span>End date</span>
              <input type="date" value={draft.endDate} max={latestDay} aria-invalid={invalid} aria-describedby={invalid ? errorId : undefined}
                onChange={(event) => { setDraft({ ...draft, endDate: event.target.value }); setInvalid(false); }} />
            </label>
            <Button type="submit" size="sm">Apply dates</Button>
            {invalid && <p id={errorId} role="alert">Choose a valid date range of up to 90 days, ending today or earlier.</p>}
          </form>
        )}
        <p className="an-controls__dates"><Icon name="clock" size={15} /> <strong>By order date (IST)</strong><span>{analyticsDateRange(dates)}</span></p>
      </div>

      {query.isError ? <AnalyticsError error={query.error} onRetry={() => { void query.refetch(); }} /> :
        query.data ? <AnalyticsContent key={`${dates.startDate}:${dates.endDate}`} report={query.data} /> :
          <div className="an-panel"><LoadingState label="Loading analytics" lines={4} /></div>}
    </div>
  );
}

function AnalyticsError({ error, onRetry }: { error: unknown; onRetry: () => void }) {
  const { basePath } = useActiveStore();
  if (isRepositoryError(error) && (error.kind === 'unauthorised' || error.kind === 'unauthenticated' || error.kind === 'not_found')) {
    return <div className="an-panel" data-testid="analytics-denied"><PermissionDeniedState what="Analytics" storePath={basePath} /></div>;
  }
  const unconfigured = isRepositoryError(error) && error.kind === 'not_configured';
  const conflict = isRepositoryError(error) && error.code === 'ANALYTICS_DATA_QUALITY';
  return (
    <div className="an-panel an-error" role="alert">
      <Icon name="alert" size={22} />
      <div>
        <h2>Analytics unavailable</h2>
        <p>{unconfigured ? 'Analytics reporting is unavailable in this environment.' : conflict ? 'Some records conflict. The report could not be verified.' : 'The report could not load. Try again to refresh the figures.'}</p>
        {!unconfigured && <Button variant="secondary" size="sm" onClick={onRetry}><Icon name="refresh" size={16} /> Try again</Button>}
      </div>
    </div>
  );
}

type Kpi = {
  readonly field: keyof AnalyticsMetrics;
  readonly label: string;
  readonly icon: IconName;
  readonly format: (value: number | null) => string;
  readonly note?: string;
};
const KPIS: readonly Kpi[] = [
  { field: 'deliveredValuePaise', label: 'Delivered order value', icon: 'rupee', format: analyticsMoney, note: 'Customer-facing gross order total' },
  { field: 'totalOrders', label: 'Total orders', icon: 'orders', format: analyticsNumber },
  { field: 'deliveredOrders', label: 'Delivered orders', icon: 'check', format: analyticsNumber },
  { field: 'deliveredUnits', label: 'Delivered units', icon: 'bag', format: analyticsNumber },
  { field: 'averagePaise', label: 'Average delivered order value', icon: 'rupee', format: analyticsMoney },
  { field: 'cancellationRate', label: 'Cancellation rate', icon: 'close', format: analyticsPercent },
];

function AnalyticsKpis({ report }: { report: AnalyticsReport }) {
  const { current, previous } = report;
  const cards = KPIS.map(({ field, format, ...card }) => {
    const amount = current.metrics?.[field] ?? null;
    const previousAmount = previous?.metrics?.[field] ?? null;
    const value = format(amount);
    const previousValue = previous === null ? null : format(previousAmount);
    const wide = (amount !== null && value.length > 9) ||
      (previousAmount !== null && (previousValue?.length ?? 0) > 9);
    return { ...card, field, value, previousValue, unavailable: amount === null, wide };
  });
  const cancelled = current.metrics?.cancelledOrders;
  const total = current.metrics?.totalOrders;
  return (
    <section aria-label="Observed period metrics" className="an-kpis" data-wide-values={cards.some(({ wide }) => wide)}>
      {cards.map(({ field, label, icon, note, value, previousValue, unavailable, wide }) => (
        <article className="an-panel an-kpi" key={field} data-wide-value={wide}>
          <h2>{label}</h2>
          <div className="an-kpi__value">
            <strong data-unavailable={unavailable}>{value}</strong><span aria-hidden="true"><Icon name={icon} size={17} /></span>
          </div>
          {note && <p>{note}</p>}
          {field === 'cancellationRate' && cancelled !== undefined && total !== undefined && (
            <p>{analyticsNumber(cancelled)} of {analyticsNumber(total)} orders cancelled</p>
          )}
          {previousValue !== null && <p className="an-kpi__previous">Previous <b>{previousValue}</b></p>}
        </article>
      ))}
    </section>
  );
}

function HistoryNotice({ report }: { report: AnalyticsReport }) {
  const { current, previous } = report;
  return (
    <div className="an-notice an-coverage">
      <Icon name="info" size={19} />
      <div>
        <p><strong>Observed fixture records</strong><span className="an-coverage__divider" aria-hidden="true">·</span><span>Partial history</span></p>
        <p>Figures reflect available records. Order outcomes use the current status of orders placed in the selected period.</p>
        <dl className="an-observed">
          <div><dt>First observed</dt><dd>{current.firstObserved ? analyticsDate(current.firstObserved) : '—'}</dd></div>
          <div><dt>Last observed</dt><dd>{current.lastObserved ? analyticsDate(current.lastObserved) : '—'}</dd></div>
          <div><dt>Status evaluated</dt><dd><time dateTime={report.generatedAt}>{analyticsTimestamp(report.generatedAt)}</time></dd></div>
        </dl>
        {previous && (
          <div className="an-coverage__previous">
            <p><strong>Previous period</strong> {analyticsDateRange(previous.window)}. Percentage change unavailable for partial history.</p>
            {previous.coverage === 'empty' ? <p>No fixture orders recorded in the previous period.</p> :
              previous.firstObserved && previous.lastObserved && <p>Previous observations {analyticsDateRange({ startDate: previous.firstObserved, endDate: previous.lastObserved })}.</p>}
          </div>
        )}
      </div>
    </div>
  );
}

function OrderOutcomes({ current }: { current: AnalyticsPeriod }) {
  const { metrics, statuses, actors } = current;
  if (!metrics || !statuses || !actors) return null;
  return (
    <div className="an-pair an-outcomes">
      <section className="an-panel">
        <div className="an-panel__head">
          <div><h2>Order outcomes</h2><p>{analyticsNumber(metrics.inProgressOrders)} in progress · {analyticsNumber(metrics.totalOrders)} observed orders</p></div>
        </div>
        <dl className="an-outcomes__status">
          {ORDER_STATUSES.map((status) => (
            <div key={status}>
              <dt>{ORDER_STATUS_LABELS[status]}</dt>
              <dd>
                <span className="an-outcome-track" aria-hidden="true"><span className={`ord-dot--${ORDER_STATUS_DOT[status]}`} style={{ width: `${metrics.totalOrders ? statuses[status] / metrics.totalOrders * 100 : 0}%` }} /></span>
                <strong>{analyticsNumber(statuses[status])}</strong>
              </dd>
            </div>
          ))}
        </dl>
      </section>
      <section className="an-panel">
        <div className="an-panel__head">
          <div><h2>Cancellations</h2><p>{analyticsNumber(metrics.cancelledOrders)} of {analyticsNumber(metrics.totalOrders)} orders cancelled · {analyticsPercent(metrics.cancellationRate)}</p></div>
        </div>
        <h3 className="an-cancels__label">Recorded cancellation actors</h3>
        {metrics.cancelledOrders > 0 ? (
          <dl className="an-cancels">
            {(Object.keys(ACTORS) as Array<keyof typeof ACTORS>).map((actor) => <div key={actor}><dt>{ACTORS[actor]}</dt><dd>{analyticsNumber(actors[actor])}</dd></div>)}
          </dl>
        ) : <p className="an-quiet">No cancellations in the observed records.</p>}
      </section>
    </div>
  );
}

function AnalyticsContent({ report }: { report: AnalyticsReport }) {
  const hasCurrent = report.current.coverage === 'partial';
  const hasPrevious = report.previous?.coverage === 'partial';
  return (
    <div className="an-report" data-testid="analytics-report">
      <HistoryNotice report={report} />
      {!hasCurrent && (
        <section className="an-panel an-empty" role="status">
          <Icon name="inbox" size={22} />
          <div>
            <h2>{report.hasHistory ? 'No fixture orders recorded in this period.' : 'No sales history yet.'}</h2>
            {!report.hasHistory && <p>No fixture orders recorded in this period.</p>}
            {report.hasHistory && <p>Choose a different date range to check for observed activity.</p>}
          </div>
        </section>
      )}
      {(hasCurrent || hasPrevious) && <>
        <AnalyticsKpis report={report} />
        <AnalyticsTrend current={report.current} previous={report.previous} />
        <OrderOutcomes current={report.current} />
      </>}
      {hasCurrent && <AnalyticsFashion report={report} />}
      <AnalyticsInventoryPanel inventory={report.inventory} generatedAt={report.generatedAt} assortment={report.currentAssortment} />
    </div>
  );
}
