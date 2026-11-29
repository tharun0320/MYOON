import { useEffect, useId, useRef, useState, type KeyboardEvent as ReactKeyboardEvent, type SyntheticEvent } from 'react';
import { MAX_STOCK_QUANTITY, classifyStock, type SellerInventoryItem } from '@myoon/contracts';
import { Button } from '../../../shared/ui/Button';
import { SelectField, TextField } from '../../../shared/ui/Field';
import { useDialogFocus } from '../../../shared/ui/use-dialog-focus';
import { ProductThumb } from '../../products/presentation/ProductThumb';
import { describeInventoryError } from './inventory-errors';
import { formatVariantLabel, stockStatusDisplay } from './inventory-labels';
import { newRequestId, useAdjustStockMutation, useSetStockMutation } from './inventory-queries';
import { StockHistoryView } from './StockHistoryView';

export interface StockModalProps {
  /** Kept current by the page: after a conflict it is the reloaded row. */
  item: SellerInventoryItem;
  previewSrc?: string | null | undefined;
  onClose: () => void;
  onSuccess?: (updated: SellerInventoryItem) => void;
}

const COMMON_REASONS = [
  'Shipment received',
  'Restock from workshop',
  'Inventory count audit',
  'Damaged / defective item removed',
  'Store display / sample',
  'Returned by customer',
  'Other',
];

const QUICK_DELTAS = [-5, -1, 1, 5, 10] as const;

type Mode = 'set' | 'adjust';

/** Whole, non-negative number of units within the limit, or an error message. */
function parseCount(raw: string): number | string {
  const text = raw.trim();
  if (text.startsWith('-')) return 'Stock cannot be negative. Enter 0 or higher.';
  if (!/^\d+$/.test(text)) return 'Enter a whole number of units, such as 12.';
  const value = Number(text);
  if (value > MAX_STOCK_QUANTITY) return `Stock cannot be more than ${String(MAX_STOCK_QUANTITY)} units.`;
  return value;
}

/** Signed whole number, not zero, or an error message. */
function parseDelta(raw: string): number | string {
  const text = raw.trim();
  if (!/^[+-]?\d+$/.test(text)) return 'Enter a whole number of units to add (+5) or remove (-2).';
  const value = Number(text);
  if (value === 0) return 'Enter a non-zero adjustment amount (+ or -).';
  if (Math.abs(value) > MAX_STOCK_QUANTITY) return `An adjustment cannot be larger than ${String(MAX_STOCK_QUANTITY)} units.`;
  return value;
}

export function StockModal({ item, previewSrc, onClose, onSuccess }: StockModalProps) {
  const stockKnown = item.stockQuantity !== null;
  const [mode, setMode] = useState<Mode>('set');
  const [exactQuantity, setExactQuantity] = useState(item.stockQuantity !== null ? String(item.stockQuantity) : '');
  const [delta, setDelta] = useState('');
  const [reasonCategory, setReasonCategory] = useState(COMMON_REASONS[0] ?? 'Other');
  const [customReason, setCustomReason] = useState('');
  const [formError, setFormError] = useState<string | null>(null);
  const [conflictMessage, setConflictMessage] = useState<string | null>(null);
  const [showHistory, setShowHistory] = useState(false);
  const [requestId, setRequestId] = useState(newRequestId);

  const dialogRef = useRef<HTMLDivElement>(null);
  useDialogFocus(dialogRef, onClose);
  const countRef = useRef<HTMLInputElement>(null);
  useEffect(() => {
    // Focus the count once on open. Switching tabs keeps focus on the tab (ARIA tabs pattern).
    countRef.current?.focus();
  }, []);
  const ids = useId();
  const tabId = (m: Mode) => `${ids}-tab-${m}`;
  const panelId = `${ids}-panel`;

  const setStockMutation = useSetStockMutation();
  const adjustStockMutation = useAdjustStockMutation();
  const isPending = setStockMutation.isPending || adjustStockMutation.isPending;

  const activeMode: Mode = stockKnown ? mode : 'set';
  const parsedCount = exactQuantity.trim() !== '' ? parseCount(exactQuantity) : null;
  const parsedDelta = delta.trim() !== '' ? parseDelta(delta) : null;
  const resultingAdjustStock =
    item.stockQuantity !== null && typeof parsedDelta === 'number' ? item.stockQuantity + parsedDelta : null;
  const previewResult =
    activeMode === 'set'
      ? typeof parsedCount === 'number'
        ? parsedCount
        : null
      : resultingAdjustStock;
  const previewValid = previewResult !== null && previewResult >= 0 && previewResult <= MAX_STOCK_QUANTITY;
  const previewStatus = previewValid ? stockStatusDisplay(classifyStock(previewResult)) : null;

  function selectMode(next: Mode) {
    if (next === 'adjust' && !stockKnown) return;
    setMode(next);
    setFormError(null);
  }

  function handleTabKey(event: ReactKeyboardEvent<HTMLButtonElement>) {
    if (event.key !== 'ArrowLeft' && event.key !== 'ArrowRight' && event.key !== 'Home' && event.key !== 'End') return;
    event.preventDefault();
    const next: Mode = activeMode === 'set' && stockKnown ? 'adjust' : 'set';
    const target: Mode = event.key === 'Home' ? 'set' : event.key === 'End' ? (stockKnown ? 'adjust' : 'set') : next;
    selectMode(target);
    document.getElementById(tabId(target))?.focus();
  }

  async function handleSubmit(e: SyntheticEvent) {
    e.preventDefault();
    setFormError(null);
    setConflictMessage(null);

    try {
      if (activeMode === 'set') {
        const parsed = parseCount(exactQuantity);
        if (typeof parsed === 'string') {
          setFormError(parsed);
          return;
        }
        const updated = await setStockMutation.mutateAsync({
          storeId: item.storeId,
          productId: item.productId,
          variantId: item.variantId,
          expectedRevision: item.revision,
          stockQuantity: parsed,
          requestId,
        });
        onSuccess?.(updated);
        onClose();
        return;
      }

      const deltaCheck = parseDelta(delta);
      if (typeof deltaCheck === 'string') {
        setFormError(deltaCheck);
        return;
      }
      if (item.stockQuantity === null) return;
      const nextStock = item.stockQuantity + deltaCheck;
      if (nextStock < 0) {
        setFormError(`Resulting stock cannot be negative (current count is ${String(item.stockQuantity)}).`);
        return;
      }
      if (nextStock > MAX_STOCK_QUANTITY) {
        setFormError(`Resulting stock cannot be more than ${String(MAX_STOCK_QUANTITY)} units.`);
        return;
      }
      const finalReason = reasonCategory === 'Other' ? customReason.trim() : reasonCategory;
      if (finalReason === '') {
        setFormError('Adjustment reason is required.');
        return;
      }
      const updated = await adjustStockMutation.mutateAsync({
        storeId: item.storeId,
        productId: item.productId,
        variantId: item.variantId,
        expectedRevision: item.revision,
        adjustmentDelta: deltaCheck,
        reason: finalReason,
        requestId,
      });
      onSuccess?.(updated);
      onClose();
    } catch (err: unknown) {
      const view = describeInventoryError(err, 'stock');
      if (view.newRequestId) setRequestId(newRequestId());
      if (view.tone === 'conflict') setConflictMessage(view.message);
      else setFormError(view.message);
    }
  }

  const currentStatus = stockStatusDisplay(item.stockStatus);
  const currentToneClass = currentStatus.textTone !== undefined ? `inv-status inv-status--${currentStatus.textTone}` : 'inv-status';

  const setChangeText = (() => {
    if (typeof parsedCount !== 'number') return '—';
    if (item.stockQuantity === null) return 'First count';
    const diff = parsedCount - item.stockQuantity;
    if (diff === 0) return 'No change';
    return diff > 0 ? `+${String(diff)}` : String(diff);
  })();

  const adjustChangeText =
    typeof parsedDelta === 'number' ? (parsedDelta > 0 ? `+${String(parsedDelta)}` : String(parsedDelta)) : '—';

  return (
    <div
      className="modal-backdrop"
      onClick={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div ref={dialogRef} className="modal" role="dialog" aria-modal="true" aria-labelledby="stock-modal-title">
        <div className="modal__header">
          <div className="inv-modal-subject">
            <ProductThumb image={item.thumbnail} name={item.productName} size="sm" previewSrc={previewSrc ?? null} />
            <div>
              <h2 id="stock-modal-title" className="modal__title">
                Update Stock
              </h2>
              <p className="modal__subtitle">{item.productName}</p>
              <p className="modal__variant">
                {formatVariantLabel(item.sizeLabel, item.colorName)} {item.sku ? `· SKU: ${item.sku}` : ''}
              </p>
            </div>
          </div>
          <button type="button" className="modal__close" onClick={onClose} aria-label="Close">
            ✕
          </button>
        </div>

        <div className="modal__status-strip">
          <span>
            Current stock: <strong className="num">{item.stockQuantity !== null ? item.stockQuantity : 'Not entered'}</strong>
          </span>
          <span className={currentToneClass}>
            <span className={`inv-dot inv-dot--${currentStatus.dot}`} aria-hidden="true" />
            {currentStatus.label}
          </span>
        </div>

        {conflictMessage !== null && (
          <div className="alert alert--warning" role="alert">
            <p>{conflictMessage}</p>
          </div>
        )}

        {formError !== null && (
          <div className="alert alert--critical" role="alert">
            <p>{formError}</p>
          </div>
        )}

        <div className="modal__tabs" role="tablist" aria-label="Type of stock change">
          <button
            type="button"
            role="tab"
            id={tabId('set')}
            aria-selected={activeMode === 'set'}
            aria-controls={panelId}
            tabIndex={activeMode === 'set' ? 0 : -1}
            className={`tab-btn ${activeMode === 'set' ? 'tab-btn--active' : ''}`}
            onClick={() => {
              selectMode('set');
            }}
            onKeyDown={handleTabKey}
          >
            Set exact count
          </button>
          <button
            type="button"
            role="tab"
            id={tabId('adjust')}
            aria-selected={activeMode === 'adjust'}
            aria-controls={panelId}
            aria-disabled={!stockKnown}
            tabIndex={activeMode === 'adjust' ? 0 : -1}
            className={`tab-btn ${activeMode === 'adjust' ? 'tab-btn--active' : ''}`}
            onClick={() => {
              selectMode('adjust');
            }}
            onKeyDown={handleTabKey}
          >
            Adjust by amount (+/-)
          </button>
        </div>

        <form
          id={panelId}
          role="tabpanel"
          aria-labelledby={tabId(activeMode)}
          onSubmit={(e) => {
            void handleSubmit(e);
          }}
          className="modal__body"
          noValidate
        >
          {activeMode === 'set' ? (
            <>
              <TextField
                label="New stock count"
                type="number"
                min="0"
                max={MAX_STOCK_QUANTITY}
                step="1"
                inputMode="numeric"
                value={exactQuantity}
                onChange={(e) => {
                  setExactQuantity(e.target.value);
                }}
                hint="Direct count from physical inventory. Overwrites current count."
                ref={countRef}
              />
              {!stockKnown && (
                <p className="modal__note">
                  Stock has not been entered for this item yet. Record an exact count first; adding or removing units
                  becomes available after that.
                </p>
              )}
            </>
          ) : (
            <div className="modal__fields">
              <div className="inv-delta-quick" role="group" aria-label="Quick quantity shortcuts">
                <span className="inv-delta-quick__label">Quick adjust:</span>
                {QUICK_DELTAS.map((preset) => (
                  <button
                    key={preset}
                    type="button"
                    className={`inv-quick-chip ${delta.trim() === String(preset) ? 'is-selected' : ''}`}
                    onClick={() => {
                      setDelta(String(preset));
                      setFormError(null);
                    }}
                  >
                    {preset > 0 ? `+${String(preset)}` : String(preset)}
                  </button>
                ))}
              </div>

              <TextField
                label="Change in stock"
                type="number"
                step="1"
                inputMode="numeric"
                value={delta}
                onChange={(e) => {
                  setDelta(e.target.value);
                }}
                hint="Positive number adds stock, negative removes stock (e.g. +5 or -2)."
              />

              <SelectField
                label="Reason for adjustment"
                value={reasonCategory}
                onChange={(e) => {
                  setReasonCategory(e.target.value);
                }}
                options={COMMON_REASONS.map((r) => ({ value: r, label: r }))}
              />

              {reasonCategory === 'Other' && (
                <TextField
                  label="Specific reason"
                  value={customReason}
                  maxLength={250}
                  onChange={(e) => {
                    setCustomReason(e.target.value);
                  }}
                  placeholder="Explain why stock is being adjusted"
                  required
                />
              )}
            </div>
          )}

          <div className="inv-calc-grid" aria-label="Stock quantity review" aria-live="polite">
            <div className="inv-calc-cell">
              <span className="inv-calc-cell__label">Current stock</span>
              <strong className="inv-calc-cell__value inv-calc-cell__value--current num">
                {item.stockQuantity !== null ? `${String(item.stockQuantity)} units` : 'Not entered'}
              </strong>
            </div>
            <div className="inv-calc-cell">
              <span className="inv-calc-cell__label">Adjustment</span>
              <strong
                className={`inv-calc-cell__value num ${
                  (activeMode === 'set' ? setChangeText : adjustChangeText) !== '—'
                    ? 'inv-calc-cell__value--adjust'
                    : 'inv-calc-cell__value--empty'
                }`}
              >
                {activeMode === 'set' ? setChangeText : adjustChangeText}
              </strong>
            </div>
            <div className="inv-calc-cell">
              <span className="inv-calc-cell__label">Resulting stock</span>
              <strong
                className={`inv-calc-cell__value num ${
                  previewResult === null
                    ? 'inv-calc-cell__value--empty'
                    : previewResult < 0 || previewResult > MAX_STOCK_QUANTITY
                      ? 'inv-status--danger'
                      : 'inv-calc-cell__value--result'
                }`}
              >
                {previewResult !== null ? `${String(previewResult)} units` : '—'}
              </strong>
              {previewStatus !== null ? (
                <span className={previewStatus.textTone ? `inv-status inv-status--${previewStatus.textTone}` : 'inv-status'}>
                  <span className={`inv-dot inv-dot--${previewStatus.dot}`} aria-hidden="true" />
                  {previewStatus.label}
                </span>
              ) : null}
            </div>
          </div>

          <div className="modal__actions">
            <Button variant="secondary" onClick={onClose} disabled={isPending}>
              Cancel
            </Button>
            <Button type="submit" variant="primary" disabled={isPending}>
              {isPending ? 'Saving…' : activeMode === 'set' ? 'Save stock' : 'Apply adjustment'}
            </Button>
          </div>
        </form>

        <div className="modal__footer">
          <button
            type="button"
            className="btn-link"
            onClick={() => {
              setShowHistory(!showHistory);
            }}
            aria-expanded={showHistory}
          >
            {showHistory ? 'Hide adjustment ledger' : 'View adjustment ledger'}
          </button>
          {showHistory && <StockHistoryView variantId={item.variantId} />}
        </div>
      </div>
    </div>
  );
}
