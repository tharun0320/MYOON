import { useRef, useState, type SyntheticEvent } from 'react';
import { formatPaise, paise, paiseToRupeesInput, parseRupeesToPaise, type SellerInventoryItem } from '@myoon/contracts';
import { IS_FIXTURE_BUILD } from '../../../app/config';
import { useRepositories } from '../../../app/repositories';
import { Button } from '../../../shared/ui/Button';
import { TextField } from '../../../shared/ui/Field';
import { useDialogFocus } from '../../../shared/ui/use-dialog-focus';
import { ProductThumb } from '../../products/presentation/ProductThumb';
import { discountPercent as computeDiscountPercent } from '../../products/presentation/product-labels';
import { describeInventoryError } from './inventory-errors';
import { formatVariantLabel } from './inventory-labels';
import { newRequestId, useSetPriceMutation } from './inventory-queries';

export interface PriceModalProps {
  /** Kept current by the page: after a conflict it is the reloaded row. */
  item: SellerInventoryItem;
  previewSrc?: string | null | undefined;
  onClose: () => void;
  onSuccess?: (updated: SellerInventoryItem) => void;
}

type Step = 'edit' | 'confirm' | 'held';

const TITLES: Record<Step, string> = {
  edit: 'Edit Price',
  confirm: 'Confirm Price Update',
  held: 'Price change pending review',
};

export function PriceModal({ item, previewSrc, onClose, onSuccess }: PriceModalProps) {
  const { mode } = useRepositories();
  const [step, setStep] = useState<Step>('edit');
  const [sellingRupees, setSellingRupees] = useState(item.pricePaise !== null ? paiseToRupeesInput(item.pricePaise) : '');
  const [originalRupees, setOriginalRupees] = useState(
    item.originalPricePaise !== null ? paiseToRupeesInput(item.originalPricePaise) : '',
  );
  const [formError, setFormError] = useState<string | null>(null);
  const [conflictMessage, setConflictMessage] = useState<string | null>(null);
  const [heldItem, setHeldItem] = useState<SellerInventoryItem | null>(null);
  const [requestId, setRequestId] = useState(newRequestId);

  const dialogRef = useRef<HTMLDivElement>(null);
  useDialogFocus(dialogRef, onClose);
  const setPriceMutation = useSetPriceMutation();

  const parsedSelling = parseRupeesToPaise(sellingRupees);
  const parsedOriginal = originalRupees.trim() !== '' ? parseRupeesToPaise(originalRupees) : null;

  function handleReview(e: SyntheticEvent) {
    e.preventDefault();
    setFormError(null);
    setConflictMessage(null);

    if (parsedSelling === null || parsedSelling <= 0) {
      setFormError('Please enter a valid selling price in rupees greater than 0.');
      return;
    }
    if (originalRupees.trim() !== '' && parsedOriginal === null) {
      setFormError('Please enter a valid original price in rupees.');
      return;
    }
    if (parsedOriginal !== null && parsedOriginal <= parsedSelling) {
      setFormError('Original price must be higher than the selling price to show a discount.');
      return;
    }
    setStep('confirm');
  }

  async function handleConfirmApply() {
    if (parsedSelling === null) return;
    setFormError(null);
    setConflictMessage(null);

    try {
      const result = await setPriceMutation.mutateAsync({
        storeId: item.storeId,
        productId: item.productId,
        offerId: item.offerId,
        expectedRevision: item.revision,
        pricePaise: parsedSelling,
        originalPricePaise: parsedOriginal,
        requestId,
      });
      onSuccess?.(result.item);
      if (result.reviewStatus === 'requires_review') {
        // The effective price did not change. Say so instead of closing as if it had.
        setHeldItem(result.item);
        setStep('held');
        return;
      }
      onClose();
    } catch (err: unknown) {
      const view = describeInventoryError(err, 'offer');
      if (view.newRequestId) setRequestId(newRequestId());
      if (view.tone === 'conflict') setConflictMessage(view.message);
      else setFormError(view.message);
      setStep('edit');
    }
  }

  const current = item.pricePaise;
  const priceDelta = parsedSelling !== null && current !== null ? parsedSelling - current : null;
  const percentChange = priceDelta !== null && current !== null && current > 0 ? Math.round((priceDelta / current) * 100) : null;
  const discountPercent = computeDiscountPercent(parsedSelling, parsedOriginal);
  const currentDiscountPercent = computeDiscountPercent(current, item.originalPricePaise);
  const showSampleHeldNote = IS_FIXTURE_BUILD && mode === 'fixtures';

  return (
    <div
      className="modal-backdrop"
      onClick={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div ref={dialogRef} className="modal" role="dialog" aria-modal="true" aria-labelledby="price-modal-title">
        <div className="modal__header">
          <div className="inv-modal-subject">
            <ProductThumb image={item.thumbnail} name={item.productName} size="sm" previewSrc={previewSrc ?? null} />
            <div>
              <h2 id="price-modal-title" className="modal__title">
                {TITLES[step]}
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

        {step === 'edit' && (
          <form onSubmit={handleReview} className="modal__body" noValidate>
            {item.pendingPrice !== null && (
              <div className="alert alert--warning">
                <p>
                  <strong>Price change pending review:</strong> {formatPaise(item.pendingPrice.pricePaise)} is waiting
                  for MYOON. Customers still pay {current !== null ? formatPaise(current) : 'nothing yet'}. Sending a new
                  price replaces that request.
                </p>
              </div>
            )}

            <div className="inv-price-preview" aria-label="Current and proposed price summary">
              <div className="inv-price-preview__col">
                <span className="inv-calc-cell__label">Current price</span>
                <strong className="num">
                  {current !== null ? formatPaise(current) : 'Not set'}
                  {item.originalPricePaise !== null && current !== null ? (
                    <span className="inv-price-preview__mrp">
                      {' '}
                      <s>{formatPaise(item.originalPricePaise)}</s>
                      {currentDiscountPercent !== null ? ` (-${String(currentDiscountPercent)}%)` : ''}
                    </span>
                  ) : null}
                </strong>
              </div>
              <div className="inv-price-preview__col">
                <span className="inv-calc-cell__label">Proposed price</span>
                <strong className="num">
                  {parsedSelling !== null && parsedSelling > 0 ? formatPaise(paise(parsedSelling)) : 'Enter price'}
                  {parsedSelling !== null && parsedOriginal !== null && parsedOriginal > parsedSelling ? (
                    <span className="inv-price-preview__mrp">
                      {' '}
                      <s>{formatPaise(paise(parsedOriginal))}</s>
                      {discountPercent !== null ? (
                        <span className="inv-discount-tag">-{String(discountPercent)}% off</span>
                      ) : null}
                    </span>
                  ) : null}
                </strong>
              </div>
            </div>

            <div className="modal__fields">
              <TextField
                label="Selling price (₹)"
                value={sellingRupees}
                inputMode="decimal"
                onChange={(e) => {
                  setSellingRupees(e.target.value);
                }}
                hint="Price charged to the customer. Converted exactly to paise (1 INR = 100 paise)."
                autoFocus
              />
              <TextField
                label="Original price before discount (₹)"
                value={originalRupees}
                inputMode="decimal"
                onChange={(e) => {
                  setOriginalRupees(e.target.value);
                }}
                labelNote="optional"
                hint="If set, customers see a strikethrough original price and discount percentage."
              />
            </div>

            <p className="inv-modal-scope-note">
              This price applies to all sizes and colors under this product offer.
            </p>

            <div className="modal__actions">
              <Button variant="secondary" onClick={onClose} disabled={setPriceMutation.isPending}>
                Cancel
              </Button>
              <Button type="submit" variant="primary" disabled={setPriceMutation.isPending}>
                Review price change
              </Button>
            </div>
          </form>
        )}

        {step === 'confirm' && (
          <div className="modal__body">
            <div className="price-confirm">
              <table className="price-confirm__table">
                <tbody>
                  <tr>
                    <th scope="row">Current Selling Price</th>
                    <td className="num">{current !== null ? formatPaise(current) : 'Not set'}</td>
                  </tr>
                  <tr>
                    <th scope="row">Proposed Selling Price</th>
                    <td className="num">
                      <strong>{parsedSelling !== null ? formatPaise(paise(parsedSelling)) : '—'}</strong>
                      {priceDelta !== null && priceDelta !== 0 && percentChange !== null && (
                        <span className={`price-diff ${priceDelta > 0 ? 'price-diff--inc' : 'price-diff--dec'}`}>
                          {' '}
                          ({priceDelta > 0 ? `+${String(percentChange)}%` : `${String(percentChange)}%`})
                        </span>
                      )}
                    </td>
                  </tr>
                  {parsedOriginal !== null ? (
                    <tr>
                      <th scope="row">Original Price (Strikethrough)</th>
                      <td className="num">
                        {formatPaise(paise(parsedOriginal))}
                        {discountPercent !== null && (
                          <span className="price-diff price-diff--discount"> ({discountPercent}% off)</span>
                        )}
                      </td>
                    </tr>
                  ) : item.originalPricePaise !== null ? (
                    <tr>
                      <th scope="row">Original Price (Strikethrough)</th>
                      <td className="muted">Cleared (no strikethrough MRP)</td>
                    </tr>
                  ) : null}
                </tbody>
              </table>
              <p className="modal__note">
                MYOON may hold some price changes for review. If this one is held, the current price stays live until
                MYOON approves the new one.
              </p>
            </div>

            <div className="modal__actions">
              <Button
                variant="secondary"
                onClick={() => {
                  setStep('edit');
                }}
                disabled={setPriceMutation.isPending}
              >
                Back to edit
              </Button>
              <Button
                variant="primary"
                onClick={() => {
                  void handleConfirmApply();
                }}
                disabled={setPriceMutation.isPending}
              >
                {setPriceMutation.isPending ? 'Applying…' : 'Confirm & apply'}
              </Button>
            </div>
          </div>
        )}

        {step === 'held' && heldItem !== null && heldItem.pendingPrice !== null && (
          <div className="modal__body">
            <div className="alert alert--warning" role="status">
              <p>
                <strong>Price change pending review.</strong> Customers still pay{' '}
                {heldItem.pricePaise !== null ? formatPaise(heldItem.pricePaise) : 'nothing yet'}.{' '}
                {formatPaise(heldItem.pendingPrice.pricePaise)} goes live only if MYOON approves it.
              </p>
            </div>
            {showSampleHeldNote ? (
              <p className="modal__note">
                Review is simulated in this fixture preview. MYOON does not review seller prices on a live server yet.
              </p>
            ) : null}
            <div className="modal__actions">
              <Button variant="primary" onClick={onClose}>
                Done
              </Button>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
