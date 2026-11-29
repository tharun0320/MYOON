import { IS_FIXTURE_BUILD } from '../../../app/config';
import { useRepositories } from '../../../app/repositories';
import { useInventoryHistory } from './inventory-queries';

interface StockHistoryViewProps {
  variantId: string;
}

const OPERATION_LABELS = { set: 'Exact count', adjust: 'Adjustment' } as const;

export function StockHistoryView({ variantId }: StockHistoryViewProps) {
  const { mode } = useRepositories();
  const { data: history = [], isLoading } = useInventoryHistory(variantId);
  const showSampleNote = IS_FIXTURE_BUILD && mode === 'fixtures';

  if (isLoading) {
    return <p className="inventory-history__loading">Loading adjustment history…</p>;
  }

  if (history.length === 0) {
    return <p className="inventory-history__empty">No adjustment history recorded yet for this item.</p>;
  }

  return (
    <div className="inventory-history">
      <h3 className="inventory-history__title">Adjustment Ledger</h3>
      {showSampleNote ? (
        <p className="inventory-history__note">Simulated ledger for this preview session. It is not saved anywhere.</p>
      ) : null}
      <ol className="inventory-history__list">
        {history.map((entry) => (
          <li key={entry.id} className="inventory-history__item">
            <div className="inventory-history__header">
              <span
                className="inventory-history__delta"
                data-sign={entry.adjustmentDelta === null ? 'none' : entry.adjustmentDelta >= 0 ? 'pos' : 'neg'}
              >
                {entry.adjustmentDelta === null
                  ? 'First count'
                  : entry.adjustmentDelta > 0
                    ? `+${String(entry.adjustmentDelta)}`
                    : String(entry.adjustmentDelta)}
              </span>
              <span className="inventory-history__transition num">
                {entry.previousQuantity === null ? 'Not entered' : entry.previousQuantity} → {entry.newQuantity}
              </span>
              <time className="inventory-history__time" dateTime={entry.createdAt}>
                {new Date(entry.createdAt).toLocaleString('en-IN', {
                  day: 'numeric',
                  month: 'short',
                  hour: '2-digit',
                  minute: '2-digit',
                })}
              </time>
            </div>
            <p className="inventory-history__reason">
              {OPERATION_LABELS[entry.operation]}: {entry.reason}
            </p>
            <p className="inventory-history__actor">
              By {entry.actorName} · <span title={entry.requestId}>request {entry.requestId.slice(0, 8)}</span>
            </p>
          </li>
        ))}
      </ol>
    </div>
  );
}
