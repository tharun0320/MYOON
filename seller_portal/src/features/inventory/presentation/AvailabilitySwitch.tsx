import { useId, useState } from 'react';
import type { SellerInventoryItem, StoreStatus } from '@myoon/contracts';
import { listingLabel } from '../../products/presentation/product-labels';
import { describeInventoryError } from './inventory-errors';
import { formatVariantLabel, listingBlockReason } from './inventory-labels';
import { newRequestId, useSetActiveMutation } from './inventory-queries';

export interface AvailabilitySwitchProps {
  item: SellerInventoryItem;
  /** `offers.price_and_activation` presentation hint. The server re-checks every call. */
  canManage: boolean;
  storeStatus: StoreStatus;
}

export function AvailabilitySwitch({ item, canManage, storeStatus }: AvailabilitySwitchProps) {
  const setActiveMutation = useSetActiveMutation();
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const reasonId = useId();

  const blockReason = listingBlockReason(item, canManage, storeStatus);
  const isDisabled = blockReason !== null || setActiveMutation.isPending;

  async function handleToggle() {
    if (isDisabled) return;
    setErrorMsg(null);
    try {
      await setActiveMutation.mutateAsync({
        storeId: item.storeId,
        productId: item.productId,
        offerId: item.offerId,
        isActive: !item.isListed,
        requestId: newRequestId(),
      });
    } catch (err: unknown) {
      setErrorMsg(describeInventoryError(err, 'offer').message);
    }
  }

  return (
    <div className="availability-switch" title={blockReason ?? undefined}>
      <button
        type="button"
        role="switch"
        aria-checked={item.isListed}
        aria-label={`Listed for sale: ${item.productName}, ${formatVariantLabel(item.sizeLabel, item.colorName)}`}
        aria-describedby={blockReason !== null ? reasonId : undefined}
        disabled={isDisabled}
        onClick={() => {
          void handleToggle();
        }}
        className={`switch-btn ${item.isListed ? 'switch-btn--active' : ''}`}
      >
        <span className="switch-btn__handle" aria-hidden="true" />
      </button>
      {/* Same wording as the product pages: moderation can hide a product the seller has listed. */}
      <span className="availability-switch__label">{listingLabel(item).label}</span>
      {blockReason !== null && (
        <span id={reasonId} className="visually-hidden">
          {blockReason}
        </span>
      )}
      {errorMsg !== null && (
        <span className="field__error" role="alert">
          {errorMsg}
        </span>
      )}
    </div>
  );
}
