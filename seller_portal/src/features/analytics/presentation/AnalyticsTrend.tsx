import { useId, useState, type PointerEvent } from 'react';
import { axisLabel, axisTicksPaise, monotonePath, niceAxisMaxPaise, type ChartPoint } from '../../dashboard/sales-chart';
import { Icon } from '../../../shared/ui/Icon';
import type { AnalyticsBucket, AnalyticsPeriod, AnalyticsTrendMetric } from '../domain/analytics-types';
import { analyticsDate, analyticsDateRange, analyticsMoney, analyticsNumber } from './analytics-format';

const METRICS: Readonly<Record<AnalyticsTrendMetric, string>> = {
  deliveredValuePaise: 'Delivered order value',
  totalOrders: 'Total orders',
  deliveredUnits: 'Delivered units',
};
const WIDTH = 800;
const HEIGHT = 200;
const PAD_X = 10;

function xAt(index: number, size: number): number {
  return size === 1 ? WIDTH / 2 : PAD_X + index * (WIDTH - 2 * PAD_X) / (size - 1);
}

function valueLabel(bucket: AnalyticsBucket | undefined, metric: AnalyticsTrendMetric): string {
  if (bucket?.values == null) return 'No observation';
  const value = bucket.values[metric];
  return metric === 'deliveredValuePaise' ? analyticsMoney(value) : analyticsNumber(value);
}

function scale(values: readonly (number | null)[], money: boolean) {
  const highest = Math.max(0, ...values.map((value) => value ?? 0));
  if (money && highest >= 100_000) {
    const max = niceAxisMaxPaise(highest);
    return { max, ticks: axisTicksPaise(max) };
  }
  const roughStep = Math.max(money ? 25 : 1, highest / 4);
  const power = 10 ** Math.floor(Math.log10(roughStep));
  const step = ([1, 2, 5, 10].find((candidate) => candidate * power >= roughStep) ?? 10) * power;
  return { max: step * 4, ticks: [4 * step, 3 * step, 2 * step, step, 0] };
}

function TrendSeries({ values, max, tone }: { values: readonly (number | null)[]; max: number; tone: 'current' | 'previous' }) {
  const runs: ChartPoint[][] = [];
  let lastRun: ChartPoint[] = [];
  values.forEach((value, index) => {
    if (value === null) {
      lastRun = [];
      return;
    }
    if (lastRun.length === 0) runs.push(lastRun);
    lastRun.push({ x: xAt(index, values.length), y: HEIGHT - (value / max) * HEIGHT });
  });
  return (
    <g className={`an-series an-series--${tone}`}>
      {runs.filter((run) => run.length > 1).map((run) => (
        <path key={run[0]?.x} d={monotonePath(run)} vectorEffect="non-scaling-stroke" />
      ))}
      {runs.flat().map(({ x, y }) => <circle key={x} cx={x} cy={y} r="3.4" vectorEffect="non-scaling-stroke" />)}
    </g>
  );
}

function TrendTable({ current, previous, metric }: { current: AnalyticsPeriod; previous: AnalyticsPeriod | null; metric: AnalyticsTrendMetric }) {
  return (
    <table className="an-table an-trend__table">
      <caption className="visually-hidden">Exact trend data</caption>
      <thead>
        <tr>
          <th scope="col">Current dates</th><th scope="col">Current value</th>
          {previous && <><th scope="col">Previous dates</th><th scope="col">Previous value</th></>}
        </tr>
      </thead>
      <tbody>
        {current.buckets.map((bucket, index) => {
          const prior = previous?.buckets[index];
          return (
            <tr key={bucket.startDate}>
              <th scope="row">{analyticsDateRange(bucket)}</th><td>{valueLabel(bucket, metric)}</td>
              {previous && <><td>{prior ? analyticsDateRange(prior) : '—'}</td><td>{valueLabel(prior, metric)}</td></>}
            </tr>
          );
        })}
      </tbody>
    </table>
  );
}

function labelIndexes(size: number): number[] {
  const count = Math.min(size, 7);
  if (count === 0) return [];
  if (count === 1) return [0];
  return Array.from({ length: count }, (_, index) => Math.round(index * (size - 1) / (count - 1)));
}

export function AnalyticsTrend({ current, previous }: { current: AnalyticsPeriod; previous: AnalyticsPeriod | null }) {
  const [metric, setMetric] = useState<AnalyticsTrendMetric>('deliveredValuePaise');
  const [selectedIndex, setSelectedIndex] = useState<number | null>(null);
  const [tableOpen, setTableOpen] = useState(false);
  const [inspecting, setInspecting] = useState(false);
  const headingId = useId();
  const tableId = useId();
  const inspectionId = useId();
  const metricLabel = METRICS[metric];
  const money = metric === 'deliveredValuePaise';
  const currentValues = current.buckets.map((bucket) => bucket.values?.[metric] ?? null);
  const previousValues = previous?.buckets.map((bucket) => bucket.values?.[metric] ?? null) ?? [];
  const plottedValues = [...currentValues, ...previousValues];
  const { max, ticks } = scale(plottedValues, money);
  const indexes = labelIndexes(current.buckets.length);
  const index = selectedIndex ?? currentValues.findLastIndex((value) => value !== null);
  const resolvedIndex = Math.max(0, index);
  const selected = current.buckets[resolvedIndex];
  const prior = previous?.buckets[resolvedIndex];
  const hasValues = plottedValues.some((value) => value !== null);

  function inspectPointer(event: PointerEvent<SVGSVGElement>) {
    const bounds = event.currentTarget.getBoundingClientRect();
    if (bounds.width === 0) return;
    const offset = (event.clientX - bounds.left) / bounds.width;
    setSelectedIndex(Math.min(current.buckets.length - 1, Math.max(0, Math.round(offset * (current.buckets.length - 1)))));
    setInspecting(true);
  }

  return (
    <section className="an-panel an-trend" data-testid="analytics-trend" aria-labelledby={headingId}>
      <div className="an-panel__head">
        <div>
          <h2 id={headingId}>Sales and order trend</h2>
          <p>{current.window.days > 30 ? 'Seven-day buckets from the selected start date.' : 'Daily observations for the selected period.'}</p>
        </div>
        <label className="an-select">
          <span className="visually-hidden">Trend metric</span>
          <select value={metric} onChange={(event) => { setMetric(event.target.value as AnalyticsTrendMetric); }}>
            {Object.entries(METRICS).map(([value, label]) => <option key={value} value={value}>{label}</option>)}
          </select>
        </label>
      </div>

      {hasValues ? (
        <figure className="an-trend__figure">
          <div className="an-trend__grid">
            <div className="an-trend__scale" aria-hidden="true">
              {ticks.map((tick) => (
                <span key={tick} style={{ top: `${100 - tick / max * 100}%` }}>
                  {money ? (tick >= 100_000 ? axisLabel(tick) : analyticsMoney(tick)) : analyticsNumber(tick)}
                </span>
              ))}
            </div>
            <svg
              className="an-trend__plot"
              viewBox={`0 0 ${WIDTH} ${HEIGHT}`}
              preserveAspectRatio="none"
              role="img"
              aria-label={`Observed trend for ${metricLabel}. Gaps indicate missing or unavailable data. Exact values are available below.`}
              onPointerUp={inspectPointer}
            >
              {ticks.map((tick) => {
                const y = HEIGHT - tick / max * HEIGHT;
                return <line key={tick} className="an-trend__gridline" x1="0" x2={WIDTH} y1={y} y2={y} vectorEffect="non-scaling-stroke" />;
              })}
              {inspecting && selected && (
                <line className="an-trend__cursor" x1={xAt(resolvedIndex, current.buckets.length)} x2={xAt(resolvedIndex, current.buckets.length)} y1="0" y2={HEIGHT} vectorEffect="non-scaling-stroke" />
              )}
              {previous && <TrendSeries values={previousValues} max={max} tone="previous" />}
              <TrendSeries values={currentValues} max={max} tone="current" />
            </svg>
            <div className="an-trend__dates" aria-hidden="true">
              {indexes.map((bucketIndex, index) => {
                const bucket = current.buckets[bucketIndex];
                if (!bucket) return null;
                const date = bucketIndex === current.buckets.length - 1 ? bucket.endDate : bucket.startDate;
                return (
                  <span
                    key={bucket.startDate}
                    className={indexes.length > 4 && index !== 0 && index !== Math.floor(indexes.length / 2) && index !== indexes.length - 1 ? 'an-trend__date--optional' : undefined}
                    style={{ left: `${xAt(bucketIndex, current.buckets.length) / WIDTH * 100}%` }}
                  >
                    {analyticsDate(date, true)}
                  </span>
                );
              })}
            </div>
          </div>
          <figcaption className="an-trend__legend" data-testid="analytics-trend-legend">
            <span><i className="an-trend__key" aria-hidden="true" /> Current period</span>
            {previous && <span><i className="an-trend__key an-trend__key--previous" aria-hidden="true" /> Previous period</span>}
            <span className="an-trend__legend-note">Gaps indicate missing observations or values.</span>
          </figcaption>
        </figure>
      ) : (
        <p className="an-quiet an-trend__empty">No observations to plot for this metric.</p>
      )}

      <div className="an-trend__actions">
        <button type="button" aria-expanded={tableOpen} aria-controls={tableId} onClick={() => { setTableOpen(!tableOpen); }}>
          <Icon name="orders" size={15} /> View trend data <Icon name="chevronDown" size={14} />
        </button>
        {hasValues && selected && (
          <button type="button" aria-expanded={inspecting} aria-controls={inspectionId} onClick={() => { setInspecting(!inspecting); }}>
            <Icon name="search" size={15} /> Inspect trend values
          </button>
        )}
      </div>
      <div id={inspectionId} hidden={!inspecting || !selected} className="an-inspection">
        <label className="an-select">
          <span className="visually-hidden">Trend date</span>
          <select value={resolvedIndex} onChange={(event) => { setSelectedIndex(Number(event.target.value)); }}>
            {current.buckets.map((bucket, bucketIndex) => <option value={bucketIndex} key={bucket.startDate}>{analyticsDateRange(bucket)}</option>)}
          </select>
        </label>
        <div aria-live="polite">
          <p>Current: <strong>{valueLabel(selected, metric)}</strong></p>
          {prior && <p>Previous ({analyticsDateRange(prior)}): <strong>{valueLabel(prior, metric)}</strong></p>}
        </div>
      </div>
      <div id={tableId} className="an-trend__data" hidden={!tableOpen}>
        <p className="an-quiet">Exact values for {metricLabel.toLowerCase()} by order date (IST).</p>
        <TrendTable current={current} previous={previous} metric={metric} />
      </div>
    </section>
  );
}
