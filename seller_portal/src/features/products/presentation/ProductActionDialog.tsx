import { useId, useRef, type ReactNode, type SyntheticEvent } from 'react';
import { Button } from '../../../shared/ui/Button';
import { useDialogFocus } from '../../../shared/ui/use-dialog-focus';

interface ProductActionDialogProps {
  title: string;
  subtitle: string;
  children?: ReactNode;
  confirmLabel: string;
  confirmVariant?: 'primary' | 'danger';
  pending: boolean;
  error: string | null;
  onConfirm: () => void;
  onClose: () => void;
}

/** Accessible confirmation dialog for catalog actions such as unlisting or re-listing a product. */
export function ProductActionDialog({
  title,
  subtitle,
  children,
  confirmLabel,
  confirmVariant = 'primary',
  pending,
  error,
  onConfirm,
  onClose,
}: ProductActionDialogProps) {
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
            <p className="modal__subtitle">{subtitle}</p>
          </div>
          <button type="button" className="modal__close" onClick={close} aria-label="Close" disabled={pending}>
            ✕
          </button>
        </div>
        {error !== null ? (
          <div className="alert alert--critical" role="alert">
            <p>{error}</p>
          </div>
        ) : null}
        <form className="modal__body" onSubmit={submit} noValidate>
          {children}
          <div className="modal__actions">
            <Button variant="secondary" onClick={close} disabled={pending}>
              Back
            </Button>
            <Button type="submit" variant={confirmVariant} disabled={pending}>
              {pending ? 'Updating…' : confirmLabel}
            </Button>
          </div>
        </form>
      </div>
    </div>
  );
}
