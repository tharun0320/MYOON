import { useId, useRef, useState, type SyntheticEvent } from 'react';
import {
  addDaysToLocalDate,
  formatOperatingHours,
  getLocalDateInTimeZone,
  isOvernightInterval,
  isRepositoryError,
  StoreHourExceptionSchema,
  type StoreHourException,
} from '@myoon/contracts';
import { Button } from '../../../shared/ui/Button';
import { TextField } from '../../../shared/ui/Field';
import { useDialogFocus } from '../../../shared/ui/use-dialog-focus';
import type { StoreExceptionSetOptions } from '../domain/store-repository';
import { useStoreClock } from '../store-clock';

interface ClosureModalProps {
  mode: 'create' | 'edit';
  initialException: StoreHourException | null;
  initialRevision: number;
  existingExceptions: readonly StoreHourException[];
  scheduleRevision: number;
  timeZone: string;
  onClose: () => void;
  onSave: (expectedRevision: number, exception: StoreHourException, options?: StoreExceptionSetOptions) => Promise<void>;
  isSaving: boolean;
}

function exceptionSummary(exception: StoreHourException) {
  const hours = exception.isClosed ? 'Closed all day' : formatOperatingHours(exception.opensAt ?? '', exception.closesAt ?? '');
  return exception.reason ? `${hours} · ${exception.reason}` : hours;
}

export function ClosureModal({
  mode, initialException, initialRevision, existingExceptions, scheduleRevision, timeZone, onClose, onSave, isSaving,
}: ClosureModalProps) {
  const dialogRef = useRef<HTMLDivElement>(null);
  const saving = useRef(false);
  const titleId = useId();
  useDialogFocus(dialogRef, () => { if (!saving.current) onClose(); });
  const now = useStoreClock();
  const today = getLocalDateInTimeZone(now(), timeZone);
  const [localDate, setLocalDate] = useState(initialException?.localDate ?? addDaysToLocalDate(today, 1));
  const [isClosed, setIsClosed] = useState(initialException?.isClosed ?? true);
  const [opensAt, setOpensAt] = useState(initialException?.opensAt?.slice(0, 5) ?? '11:00');
  const [closesAt, setClosesAt] = useState(initialException?.closesAt?.slice(0, 5) ?? '17:00');
  const [reason, setReason] = useState(initialException?.reason ?? '');
  const [confirmed, setConfirmed] = useState<{ date: string; revision: number }>();
  const [conflict, setConflict] = useState(false);
  const [error, setError] = useState<string>();
  const edit = mode === 'edit';
  const currentException = existingExceptions.find((exception) => exception.localDate === localDate);
  const latest = scheduleRevision > initialRevision;
  const reviewLatest = conflict || (latest && !isSaving);
  const duplicate = !edit && currentException !== undefined;
  const confirmedReplacement = confirmed?.date === localDate && confirmed.revision === scheduleRevision;

  async function submit(event: SyntheticEvent) {
    event.preventDefault();
    if (saving.current || (reviewLatest && !latest) || (edit && latest && !currentException)) return;
    setError(undefined);
    if (!localDate || localDate < today) {
      setError(localDate ? 'Choose today or a later date. Date exceptions cannot be saved in the past.' : 'Choose a date.');
      return;
    }
    if (duplicate && !confirmedReplacement) {
      setError('Confirm that you want to replace the saved exception, or choose a different date.');
      return;
    }

    const candidate = StoreHourExceptionSchema.safeParse({
      localDate, isClosed, opensAt: isClosed ? null : opensAt, closesAt: isClosed ? null : closesAt, reason: reason.trim() || null,
    });
    if (!candidate.success) {
      setError(opensAt === closesAt ? 'Special opening and closing times cannot be equal.' : 'Enter a valid date and 24-hour opening and closing times.');
      return;
    }

    saving.current = true;
    try {
      await onSave(scheduleRevision, candidate.data, { allowOverwrite: edit || confirmedReplacement });
      onClose();
    } catch (cause) {
      if (isRepositoryError(cause) && ['REVISION_MISMATCH', 'DUPLICATE_DATE'].includes(cause.code ?? '')) {
        setConfirmed(undefined);
        setConflict(true);
      } else {
        setError('The date exception could not be saved. Review your changes and try again.');
      }
    } finally {
      saving.current = false;
    }
  }

  return (
    <div className="store-modal-backdrop">
      <div ref={dialogRef} role="dialog" aria-modal="true" aria-labelledby={titleId}
        className="store-modal" data-testid="closure-modal">
        <h2 id={titleId} className="store-modal__title">{edit ? `Edit date exception · ${localDate}` : 'Add date exception'}</h2>
        <form className="settings-fields" noValidate onSubmit={(event) => void submit(event)}>
          <TextField label="Exception date" type="date" value={localDate} min={edit ? undefined : today} disabled={edit || isSaving}
            hint={`Store timezone: ${timeZone}`} required onChange={(event) => {
              setLocalDate(event.target.value);
              setConfirmed(undefined);
              setError(undefined);
            }} />
          {reviewLatest && (
            <div className="store-alert store-alert--warning settings-feedback--stack" role="alert" data-testid="closure-conflict-alert">
              <strong>The schedule changed elsewhere.</strong>
              <span>{latest ? 'Review the latest exception before applying your edits.' : 'Close this dialog and reload the saved exceptions before trying again.'}</span>
              {edit && latest && <span>{currentException ? exceptionSummary(currentException) : 'This exception has already been removed.'}</span>}
            </div>
          )}
          {duplicate && (
            <div className="store-alert store-alert--warning settings-feedback--stack" data-testid="duplicate-date-warning">
              <strong>Saved exception</strong><span>{exceptionSummary(currentException)}</span>
              <label className="settings-choice">
                <input type="checkbox" checked={confirmedReplacement} disabled={isSaving} data-testid="confirm-replace-checkbox"
                  onChange={(event) => {
                    setConfirmed(event.target.checked ? { date: localDate, revision: scheduleRevision } : undefined);
                    setError(undefined);
                  }} />
                Replace the saved exception
              </label>
            </div>
          )}
          <fieldset className="settings-choices" disabled={isSaving}>
            <legend className="field__label">Schedule for this date</legend>
            <label className="settings-choice"><input type="radio" name="exception-type" checked={isClosed} onChange={() => { setIsClosed(true); }} />Closed all day</label>
            <label className="settings-choice"><input type="radio" name="exception-type" checked={!isClosed} onChange={() => { setIsClosed(false); }} />Special opening hours</label>
          </fieldset>
          {!isClosed && (
            <div className="settings-grid">
              <TextField label="Opens at" type="time" value={opensAt} disabled={isSaving} onChange={(event) => { setOpensAt(event.target.value); }} required />
              <TextField label="Closes at" type="time" value={closesAt} disabled={isSaving} onChange={(event) => { setClosesAt(event.target.value); }} required />
              {isOvernightInterval(opensAt, closesAt) && <span className="settings-hint settings-grid__full">Closes next day</span>}
            </div>
          )}
          <TextField label="Reason or holiday name" labelNote="optional" value={reason} disabled={isSaving}
            onChange={(event) => { setReason(event.target.value); }} maxLength={200} />
          {error && <div className="store-alert store-alert--danger" role="alert" data-testid="closure-modal-error">{error}</div>}
          <div className="store-modal__actions">
            <Button variant="ghost" onClick={onClose} disabled={isSaving}>Cancel</Button>
            <Button type="submit" disabled={isSaving || (reviewLatest && !latest) || (edit && latest && !currentException)}>
              {isSaving ? 'Saving…' : latest ? 'Apply to latest schedule' : edit ? 'Save changes' : 'Save exception'}
            </Button>
          </div>
        </form>
      </div>
    </div>
  );
}
