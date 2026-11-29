import { useId, useRef, type ReactNode } from 'react';
import { useBeforeUnload, useBlocker } from 'react-router';
import { Button } from '../../../shared/ui/Button';
import { useDialogFocus } from '../../../shared/ui/use-dialog-focus';

export function SettingsSection({ title, description, children }: { title: string; description?: ReactNode; children: ReactNode }) {
  const heading = useId();
  return (
    <section className="settings-section" aria-labelledby={heading}>
      <div className="settings-section__heading">
        <h2 id={heading}>{title}</h2>
        {description && <p>{description}</p>}
      </div>
      <div className="settings-section__body">{children}</div>
    </section>
  );
}

export function SettingsStatus({ tone, children }: { tone: 'ok' | 'warning' | 'danger' | 'muted'; children: ReactNode }) {
  return <span className={`settings-status settings-status--${tone}`}>{children}</span>;
}

export function SettingsActions({ dirty, busy, blocked = false, onDiscard, testId }: { dirty: boolean; busy: boolean; blocked?: boolean; onDiscard: () => void; testId: string }) {
  return (
    <div className="settings-actions">
      {dirty && <span className="settings-actions__note">Unsaved changes</span>}
      <Button variant="ghost" onClick={onDiscard} disabled={!dirty || busy}>Discard changes</Button>
      <Button type="submit" disabled={!dirty || busy || blocked} data-testid={testId}>{busy ? 'Saving…' : 'Save changes'}</Button>
    </div>
  );
}

export function SettingsConfirm({ title, description, confirmLabel, onCancel, onConfirm, busy = false }: {
  title: string;
  description: string;
  confirmLabel: string;
  onCancel: () => void;
  onConfirm: () => void;
  busy?: boolean;
}) {
  const dialogRef = useRef<HTMLDivElement>(null);
  const titleId = useId();
  const descriptionId = useId();
  useDialogFocus(dialogRef, () => { if (!busy) onCancel(); });

  return (
    <div className="store-modal-backdrop">
      <div className="store-modal" role="alertdialog" aria-modal="true" aria-labelledby={titleId}
        aria-describedby={descriptionId} ref={dialogRef}>
        <h2 className="store-modal__title" id={titleId}>{title}</h2>
        <p id={descriptionId}>{description}</p>
        <div className="store-modal__actions">
          <Button variant="ghost" onClick={onCancel} disabled={busy}>Cancel</Button>
          <Button variant="danger" onClick={onConfirm} disabled={busy}>{confirmLabel}</Button>
        </div>
      </div>
    </div>
  );
}

export function SettingsDraftGuard({ dirty, busy }: { dirty: boolean; busy: boolean }) {
  const blocker = useBlocker(({ currentLocation, nextLocation }) =>
    dirty && currentLocation.pathname !== nextLocation.pathname && nextLocation.pathname !== '/sign-in');
  useBeforeUnload((event) => {
    if (!dirty) return;
    event.preventDefault();
  });
  if (blocker.state !== 'blocked') return null;

  return (
    <SettingsConfirm title="Leave without saving?" description="Leaving this page will discard your edits."
      confirmLabel="Discard and leave" onCancel={blocker.reset} onConfirm={blocker.proceed} busy={busy} />
  );
}
