import { useId, useRef, type ReactNode, type SyntheticEvent } from 'react';
import { Button } from '../../../shared/ui/Button';
import { useDialogFocus } from '../../../shared/ui/use-dialog-focus';

interface OrderActionDialogProps {
  title: string;
  orderReference: string;
  children?: ReactNode;
  confirmLabel: string;
  confirmVariant?: 'primary' | 'danger';
  pending: boolean;
  error: string | null;
  onConfirm: () => void;
  onClose: () => void;
}

/**
 * Confirmation dialog for one order action. The action runs only on confirm,
 * the button is disabled while the request is in flight, and errors stay in
 * the dialog so the seller can correct or retry.
 */
export function OrderActionDialog({
  title,
  orderReference,
  children,
  confirmLabel,
  confirmVariant = 'primary',
  pending,
  error,
  onConfirm,
  onClose,
}: OrderActionDialogProps) {
  const dialogRef = useRef<HTMLDivElement>(null);
  const titleId = useId();
  const close = () => {
    if (!pending) onClose();
  };
  useDialogFocus(dialogRef, close);

  function submit(event: SyntheticEvent) {
    event.preventDefault();
    if (!pending) onConfirm();
  }

  return (
    <div
      className="modal-backdrop"
      onClick={(event) => {
        if (event.target === event.currentTarget) close();
      }}
    >
      <div ref={dialogRef} className="modal" role="dialog" aria-modal="true" aria-labelledby={titleId}>
        <div className="modal__header">
          <div>
            <h2 id={titleId} className="modal__title">
              {title}
            </h2>
            <p className="modal__subtitle">{orderReference}</p>
          </div>
          <button type="button" className="modal__close" onClick={close} aria-label="Close" disabled={pending}>
            ✕
          </button>
        </div>
        {error !== null && (
          <div className="alert alert--critical" role="alert">
            <p>{error}</p>
          </div>
        )}
        <form className="modal__body" onSubmit={submit} noValidate>
          {children}
          <div className="modal__actions">
            <Button variant="secondary" onClick={close} disabled={pending}>
              Back
            </Button>
            <Button type="submit" variant={confirmVariant} disabled={pending}>
              {pending ? 'Sending…' : confirmLabel}
            </Button>
          </div>
        </form>
      </div>
    </div>
  );
}
