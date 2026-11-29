import { useState } from 'react';
import { isRepositoryError } from '@myoon/contracts';
import { ErrorState, LoadingState } from '../../../shared/ui/States';
import { useSalesReportQuery } from '../dashboard-queries';
import { SALES_RANGES, type SalesDay, type SalesRange } from '../domain/sales-report-repository';
import { axisLabel, axisTicksPaise, dayLabel, longDayLabel, monotonePath, niceAxisMaxPaise, rupees, salesFigures } from '../sales-chart';

/** Delivered sales for 7 or 30 days: figures on the left, the daily line chart on the right. */
export function SalesReport() {
  const [range, setRange] = useState<SalesRange>(7);
  const query = useSalesReportQuery(range, true);

  let body;
  if (query.isPending) {
    body = <LoadingState label="Loading sales" lines={3} />;
  } else if (query.isError) {
    body =
      isRepositoryError(query.error) && query.error.kind === 'not_configured' ? (
        <p className="ov-unavailable">Sales history isn&rsquo;t available in this build yet. The delivered total above comes from the store summary.</p>
      ) : (
        <ErrorState error={query.error} onRetry={() => void query.refetch()} />
      );
  } else {
    const figures = salesFigures(query.data.days);
    body = (
      <div className="ov-sales__body">
        <div className="ov-sales__figures">
          <p className="ov-sales__total num">{rupees(figures.totalPaise)}</p>
          <p className="ov-sales__caption">Delivered in the last {range} days</p>
          <dl className="ov-sales__facts">
            <div>
              <dt>Delivered orders</dt>
              <dd className="num">{figures.orders}</dd>
            </div>
            <div>
              <dt>Average order value</dt>
              <dd className="num">{figures.averagePaise === null ? 'None yet' : rupees(figures.averagePaise)}</dd>
            </div>
            <div>
              <dt>Best day</dt>
              <dd>{figures.bestDay === null ? 'None yet' : longDayLabel(figures.bestDay)}</dd>
            </div>
          </dl>
        </div>
        <SalesChart days={query.data.days} previous={query.data.previousDays} range={range} />
      </div>
    );
  }

  return (
    <section className="ov-card ov-sales" aria-labelledby="ov-sales-title">
      <div className="ov-card__head">
        <div>
          <h2 className="ov-card__title" id="ov-sales-title">
            Sales report
          </h2>
          <p className="ov-card__sub">Delivered sales over the last {range} days</p>
        </div>
        <div className="ov-range" role="group" aria-label="Sales period">
          {SALES_RANGES.map((option) => (
            <button
              key={option}
              type="button"
              className="ov-range__btn"
              aria-pressed={range === option}
              onClick={() => {
                setRange(option);
              }}
            >
              {option} days
            </button>
          ))}
        </div>
      </div>
      {body}
    </section>
  );
}

const W = 600;
const H = 220;
const PAD_X = 24;
const x = (index: number, count: number) =>
  count <= 1 ? W / 2 : PAD_X + (index / (count - 1)) * (W - PAD_X * 2);
const y = (paise: number, max: number) => H - (paise / max) * H;
const curve = (days: readonly SalesDay[], max: number) =>
  monotonePath(days.map((day, index) => ({ x: x(index, days.length), y: y(day.deliveredPaise, max) })));

/**
 * Line chart drawn in an SVG that stretches to its box (lines keep their width); points, axis
 * labels and the legend are HTML so text and dots never distort.
 */
function SalesChart({ days, previous, range }: { days: readonly SalesDay[]; previous: readonly SalesDay[]; range: SalesRange }) {
  const hasPrevious = previous.some((day) => day.deliveredPaise > 0);
  const max = niceAxisMaxPaise(Math.max(...days.map((day) => day.deliveredPaise), ...(hasPrevious ? previous.map((day) => day.deliveredPaise) : [0])));
  const ticks = axisTicksPaise(max);
  // 30 days: label about every fifth day and always today.
  const labelEvery = range === 7 ? 1 : 5;
  const showLabel = (index: number) => index === days.length - 1 || (days.length - 1 - index) % labelEvery === 0;
  const total = days.reduce((sum, day) => sum + day.deliveredPaise, 0);

  return (
    <figure className="ov-chart">
      <div className="ov-chart__plot-area">
        <div className="ov-chart__y" aria-hidden="true">
          {ticks.map((tick) => (
            <span key={tick} style={{ top: `${String(100 - (tick / max) * 100)}%` }}>
              {axisLabel(tick)}
            </span>
          ))}
        </div>
        <div
          className="ov-chart__plot"
          role="img"
          aria-label={`Delivered sales per day for the last ${String(range)} days, ${rupees(total)} in total. Daily figures follow in a table.`}
        >
          <svg viewBox={`0 0 ${String(W)} ${String(H)}`} preserveAspectRatio="none" aria-hidden="true" focusable="false">
            {ticks.map((tick) => (
              <line key={tick} className="ov-chart__grid" x1="0" x2={W} y1={y(tick, max)} y2={y(tick, max)} vectorEffect="non-scaling-stroke" />
            ))}
            {hasPrevious ? <path className="ov-chart__line ov-chart__line--previous" d={curve(previous, max)} vectorEffect="non-scaling-stroke" /> : null}
            <path className="ov-chart__line" d={curve(days, max)} vectorEffect="non-scaling-stroke" />
          </svg>
          {range === 7 && hasPrevious
            ? previous.map((day, index) => (
                <span
                  key={`prev-${day.date}`}
                  className="ov-chart__point ov-chart__point--previous"
                  style={{
                    left: `${String((x(index, previous.length) / W) * 100)}%`,
                    top: `${String((y(day.deliveredPaise, max) / H) * 100)}%`,
                  }}
                  aria-hidden="true"
                />
              ))
            : null}
          {range === 7
            ? days.map((day, index) => (
                <span
                  key={day.date}
                  className="ov-chart__point"
                  title={`${longDayLabel(day.date)}: ${rupees(day.deliveredPaise)}`}
                  style={{
                    left: `${String((x(index, days.length) / W) * 100)}%`,
                    top: `${String((y(day.deliveredPaise, max) / H) * 100)}%`,
                  }}
                  aria-hidden="true"
                />
              ))
            : null}
        </div>
      </div>
      <div className="ov-chart__x" aria-hidden="true">
        {days.map((day, index) => (
          <span key={day.date} style={{ left: `${String((x(index, days.length) / W) * 100)}%` }}>
            {showLabel(index) ? dayLabel(day.date, index === days.length - 1) : ''}
          </span>
        ))}
      </div>
      <figcaption className="ov-chart__legend">
        <span>
          <span className="ov-chart__key" aria-hidden="true" />
          This period
        </span>
        {hasPrevious ? (
          <span>
            <span className="ov-chart__key ov-chart__key--previous" aria-hidden="true" />
            Previous period
          </span>
        ) : (
          <span className="ov-muted">No sales in the previous {range} days to compare</span>
        )}
      </figcaption>
      {/* The figures for screen readers; the wrapper (not the table) is hidden, so it takes no width. */}
      <div className="visually-hidden">
        <table>
          <caption>Delivered sales per day</caption>
          <thead>
            <tr>
              <th scope="col">Day</th>
              <th scope="col">Delivered sales</th>
              <th scope="col">Delivered orders</th>
            </tr>
          </thead>
          <tbody>
            {days.map((day) => (
              <tr key={day.date}>
                <th scope="row">{longDayLabel(day.date)}</th>
                <td>{rupees(day.deliveredPaise)}</td>
                <td>{day.deliveredOrders}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </figure>
  );
}
