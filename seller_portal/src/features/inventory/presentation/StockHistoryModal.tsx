import { useRef } from 'react';
import type { SellerInventoryItem } from '@myoon/contracts';
import { Button } from '../../../shared/ui/Button';
import { useDialogFocus } from '../../../shared/ui/use-dialog-focus';
import { ProductThumb } from '../../products/presentation/ProductThumb';
import { formatVariantLabel, stockStatusDisplay } from './inventory-labels';
import { StockHistoryView } from './StockHistoryView';

export interface StockHistoryModalProps {
  item: SellerInventoryItem;
  previewSrc?: string | null | undefined;
  onClose: () => void;
}

export function StockHistoryModal({ item, previewSrc, onClose }: StockHistoryModalProps) {
  const dialogRef = useRef<HTMLDivElement>(null);
  useDialogFocus(dialogRef, onClose);
  const statusDisplay = stockStatusDisplay(item.stockStatus);
  const toneClass = statusDisplay.textTone !== undefined ? `inv-status inv-status--${statusDisplay.textTone}` : 'inv-status';

  return (
    <div
      className="modal-backdrop"
      onClick={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div ref={dialogRef} className="modal" role="dialog" aria-modal="true" aria-labelledby="stock-history-modal-title">
        <div className="modal__header">
          <div className="inv-modal-subject">
            <ProductThumb image={item.thumbnail} name={item.productName} size="sm" previewSrc={previewSrc ?? null} />
            <div>
              <h2 id="stock-history-modal-title" className="modal__title">
                Stock Adjustment History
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
            Current stock:{' '}
            <strong className="num">{item.stockQuantity !== null ? `${String(item.stockQuantity)} units` : 'Not entered'}</strong>
          </span>
          <span className={toneClass}>
            <span className={`inv-dot inv-dot--${statusDisplay.dot}`} aria-hidden="true" />
            {statusDisplay.label}
          </span>
        </div>

        <div className="modal__body">
          <StockHistoryView variantId={item.variantId} />
        </div>

        <div className="modal__actions">
          <Button variant="secondary" onClick={onClose}>
            Done
          </Button>
        </div>
      </div>
    </div>
  );
}
