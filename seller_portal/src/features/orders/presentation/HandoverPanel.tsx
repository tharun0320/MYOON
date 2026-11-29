import { useState } from 'react';
import type { SellerOrderDetail } from '@myoon/contracts';
import { formatDateTime } from '../../../shared/lib/format';
import { Button } from '../../../shared/ui/Button';
import { Panel } from '../../../shared/ui/Panel';
import { newHandoverRequestId, useAcknowledgeHandover } from '../order-queries';
import { OrderActionDialog } from './OrderActionDialog';
import { describeOrderError, handoverMessage } from './order-labels';
import type { Flash } from './OrderDetailPage';

const SHOWN_FOR = new Set(['ready_for_delivery', 'out_for_delivery', 'delivered']);

/**
 * Two-party handover (Proposal 018): the boutique acknowledges, then the rider
 * confirms pickup within five minutes. Only the rider's confirmation moves the
 * order to "Out for delivery".
 *
 * Request id: kept for an identical retry (for example after a network failure),
 * replaced after any definitive answer so a later acknowledgement is a new request.
 */
export function HandoverPanel({ detail, onFlash }: { detail: SellerOrderDetail; onFlash: (flash: Flash) => void }) {
  const [requestId, setRequestId] = useState(newHandoverRequestId);
  const [confirming, setConfirming] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const acknowledge = useAcknowledgeHandover(detail.orderId);

  if (!SHOWN_FOR.has(detail.status)) return null;
  const { assignment, handover, pickedUpAt } = detail.delivery;
  const rider = assignment?.riderDisplayName ?? null;
  const canAcknowledge = detail.availableActions.includes('acknowledge_handover') && assignment !== null;

  const confirm = () => {
    if (assignment === null) return;
    acknowledge.mutate(
      { assignmentId: assignment.assignmentId, requestId },
      {
        onSuccess: (result) => {
          setRequestId(newHandoverRequestId());
          setConfirming(false);
          onFlash(handoverMessage(result, rider));
        },
        onError: (err) => {
          const view = describeOrderError(err);
          if (view.final) {
            setRequestId(newHandoverRequestId());
            setConfirming(false);
            onFlash({ tone: 'warning', text: view.message });
          } else {
            setError(view.message);
          }
        },
      },
    );
  };

  let state: string;
  if (pickedUpAt !== null) {
    state = `Picked up${rider !== null ? ` by ${rider}` : ''} on ${formatDateTime(pickedUpAt)}.`;
  } else if (assignment === null || assignment.status === 'revoked' || assignment.status === 'declined') {
    state = 'MYOON is arranging a delivery partner.';
  } else if (assignment.status === 'broadcast') {
    state = 'Looking for a delivery partner. The rider appears here once one accepts.';
  } else if (handover?.status === 'pending') {
    state = `Waiting for ${rider ?? 'the rider'} to confirm pickup before ${formatDateTime(handover.expiresAt)}.`;
  } else if (handover?.status === 'expired') {
    state = `The last acknowledgement expired before ${rider ?? 'the rider'} confirmed. Acknowledge again when the rider is with you.`;
  } else {
    state = `${rider ?? 'A rider'} is assigned. Acknowledge the handover when the rider is with you and has the parcel.`;
  }

  return (
    <Panel title="Handover to delivery partner" className="order-handover">
      <p>{state}</p>
      {canAcknowledge && (
        <div className="order-next__actions">
          <Button
            onClick={() => {
              setError(null);
              setConfirming(true);
            }}
          >
            Acknowledge handover
          </Button>
        </div>
      )}
      {confirming && (
        <OrderActionDialog
          title="Acknowledge handover"
          orderReference={detail.orderReference}
          confirmLabel="Acknowledge handover"
          pending={acknowledge.isPending}
          error={error}
          onConfirm={confirm}
          onClose={() => {
            setConfirming(false);
          }}
        >
          <p>
            Only acknowledge when {rider ?? 'the assigned rider'} is with you and holding the parcel. The rider then has 5
            minutes to confirm pickup in the rider app.
          </p>
        </OrderActionDialog>
      )}
    </Panel>
  );
}
