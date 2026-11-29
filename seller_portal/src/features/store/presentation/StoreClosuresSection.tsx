import { useRef, useState } from 'react';
import { formatOperatingHours, getLocalDateInTimeZone, isRepositoryError, type StoreHourException } from '@myoon/contracts';
import { Button } from '../../../shared/ui/Button';
import { Icon } from '../../../shared/ui/Icon';
import type { StoreExceptionSetOptions } from '../domain/store-repository';
import { useStoreClock } from '../store-clock';
import { ClosureModal } from './ClosureModal';
import { SettingsConfirm, SettingsSection, SettingsStatus } from './StoreSettingsUi';

interface StoreClosuresSectionProps {
  exceptions: readonly StoreHourException[];
  scheduleRevision: number;
  timeZone: string;
  onSaveException: (revision: number, exception: StoreHourException, options?: StoreExceptionSetOptions) => Promise<void>;
  onDeleteException: (revision: number, localDate: string) => Promise<void>;
  isSaving: boolean;
  canEdit: boolean;
  fixture: boolean;
}

type ExceptionDialog =
  | { kind: 'add'; revision: number }
  | { kind: 'edit'; revision: number; exception: StoreHourException }
  | { kind: 'remove'; revision: number; exception: StoreHourException };

const dateFormat = new Intl.DateTimeFormat('en-IN', { dateStyle: 'medium', timeZone: 'UTC' });

function exceptionHours(exception: StoreHourException) {
  return exception.isClosed ? 'Closed all day' : formatOperatingHours(exception.opensAt ?? '', exception.closesAt ?? '');
}

function formatDate(date: string) {
  const instant = new Date(`${date}T00:00:00Z`);
  return Number.isNaN(instant.getTime()) ? date : dateFormat.format(instant);
}

export function StoreClosuresSection({
  exceptions, scheduleRevision, timeZone, onSaveException, onDeleteException, isSaving, canEdit, fixture,
}: StoreClosuresSectionProps) {
  const now = useStoreClock();
  const today = getLocalDateInTimeZone(now(), timeZone);
  const [dialog, setDialog] = useState<ExceptionDialog | null>(null);
  const [failure, setFailure] = useState<string>();
  const [saved, setSaved] = useState<string>();
  const [stale, setStale] = useState(false);
  const deleting = useRef(false);

  function open(next: ExceptionDialog) {
    setDialog(next);
    setFailure(undefined);
    setSaved(undefined);
    setStale(false);
  }

  async function remove(selection: Extract<ExceptionDialog, { kind: 'remove' }>) {
    if (!canEdit || deleting.current) return;
    deleting.current = true;
    setFailure(undefined);
    try {
      await onDeleteException(selection.revision, selection.exception.localDate);
      setDialog(null);
      setSaved(fixture ? 'Exception removed in this preview.' : 'Exception removed.');
    } catch (error) {
      setDialog(null);
      setStale(isRepositoryError(error) && error.code === 'REVISION_MISMATCH');
      setFailure('The exception could not be removed. Review the saved schedule and try again.');
    } finally {
      deleting.current = false;
    }
  }

  return (
    <SettingsSection title="Date exceptions" description="Use a date exception for a holiday, a one-day closure or special opening hours. Removing an exception restores the regular schedule for that date.">
      <div className="settings-fields">
        {canEdit && <Button variant="secondary" className="settings-add-exception" disabled={isSaving}
          onClick={() => { open({ kind: 'add', revision: scheduleRevision }); }} data-testid="add-closure-btn">
          <Icon name="plus" size={16} /> Add date exception
        </Button>}
        {failure && <div className="store-alert store-alert--warning" role="alert" data-testid={stale ? 'closures-conflict-alert' : undefined}>{failure}</div>}
        {saved && <div className="store-alert store-alert--info" role="status">{saved}</div>}
        {exceptions.length === 0 ? (
          <p className="settings-empty" data-testid="no-closures-msg">No date exceptions are scheduled.</p>
        ) : (
          <ul className="settings-exceptions" aria-label="Saved date exceptions" data-testid="closures-table">
            {exceptions.map((exception) => {
              const date = exception.localDate;
              const past = date < today;
              return (
                <li key={date} data-testid={`closure-row-${date}`}>
                  <div>
                    <time dateTime={date}>{formatDate(date)}</time>
                    {past && <span className="settings-hint">Past date</span>}
                  </div>
                  <div>
                    <SettingsStatus tone={exception.isClosed ? 'muted' : 'ok'}>{exceptionHours(exception)}</SettingsStatus>
                    {exception.reason && <span className="settings-hint">{exception.reason}</span>}
                  </div>
                  {canEdit && <div className="settings-inline-actions">
                    {!past && <Button variant="ghost" disabled={isSaving} aria-label={`Edit closure on ${date}`} data-testid={`edit-closure-${date}`}
                      onClick={() => { open({ kind: 'edit', revision: scheduleRevision, exception }); }}>Edit</Button>}
                    <Button variant="ghost" disabled={isSaving} aria-label={`Remove closure on ${date}`} data-testid={`remove-closure-${date}`}
                      onClick={() => { open({ kind: 'remove', revision: scheduleRevision, exception }); }}>Remove</Button>
                  </div>}
                </li>
              );
            })}
          </ul>
        )}
      </div>
      {canEdit && dialog?.kind === 'remove' && (
        <SettingsConfirm title="Remove date exception?"
          description={`The weekly schedule will apply on ${dialog.exception.localDate}.`}
          confirmLabel="Remove exception" busy={isSaving} onCancel={() => { setDialog(null); }}
          onConfirm={() => void remove(dialog)} />
      )}
      {canEdit && (dialog?.kind === 'add' || dialog?.kind === 'edit') && (
        <ClosureModal mode={dialog.kind === 'add' ? 'create' : 'edit'}
          initialException={dialog.kind === 'edit' ? dialog.exception : null} existingExceptions={exceptions}
          initialRevision={dialog.revision} scheduleRevision={scheduleRevision} timeZone={timeZone}
          onClose={() => { setDialog(null); }}
          onSave={async (revision, exception, options) => {
            await onSaveException(revision, exception, options);
            setSaved(fixture ? 'Date exception saved in this preview.' : 'Date exception saved.');
          }}
          isSaving={isSaving}
        />
      )}
    </SettingsSection>
  );
}
