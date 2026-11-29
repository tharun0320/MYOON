import { useRef, useState, type SyntheticEvent } from 'react';
import {
  ISO_WEEKDAY_NAMES,
  isOvernightInterval,
  isRepositoryError,
  validateWeeklyHours,
  type IsoWeekday,
  type SellerStoreDetails,
  type StoreHour,
  type StoreId,
} from '@myoon/contracts';
import { Button, ButtonLink } from '../../../shared/ui/Button';
import { Icon } from '../../../shared/ui/Icon';
import { useActiveStore } from '../../stores/active-store';
import { useReplaceHoursMutation } from '../store-queries';
import { StoreScheduleStatus } from './StoreAvailability';
import { SettingsActions, SettingsDraftGuard, SettingsSection } from './StoreSettingsUi';

const WEEKDAYS: readonly IsoWeekday[] = [1, 2, 3, 4, 5, 6, 7];
const DEFAULT_INTERVAL = { opensAt: '10:00', closesAt: '21:00' };
type Interval = Omit<StoreHour, 'isoWeekday'>;
type DayDrafts = Partial<Record<IsoWeekday, readonly Interval[]>>;
type HoursDraft = { revision: number; saved: readonly StoreHour[]; days: DayDrafts };

function dayIntervals(hours: readonly StoreHour[], day: IsoWeekday): Interval[] {
  return hours.filter(({ isoWeekday }) => isoWeekday === day)
    .map(({ opensAt, closesAt }) => ({ opensAt: opensAt.slice(0, 5), closesAt: closesAt.slice(0, 5) }))
    .sort((a, b) => a.opensAt.localeCompare(b.opensAt));
}

function applyDays(hours: readonly StoreHour[], days: DayDrafts): StoreHour[] {
  return WEEKDAYS.flatMap((isoWeekday) =>
    (days[isoWeekday] ?? dayIntervals(hours, isoWeekday)).map((interval) => ({ isoWeekday, ...interval })));
}

export function StoreHoursForm({ details, storeId, canEdit, fixture, onReload }: {
  details: SellerStoreDetails;
  storeId: StoreId;
  canEdit: boolean;
  fixture: boolean;
  onReload: () => void;
}) {
  const { basePath } = useActiveStore();
  const replace = useReplaceHoursMutation(storeId);
  const [draft, setDraft] = useState<HoursDraft | null>(null);
  const [lastOpen, setLastOpen] = useState<DayDrafts>({});
  const [error, setError] = useState<string>();
  const [saved, setSaved] = useState(false);
  const [stale, setStale] = useState(false);
  const saving = useRef(false);
  const busy = replace.isPending;
  const disabled = !canEdit || busy;
  const latestAvailable = draft !== null && details.scheduleRevision > draft.revision;
  const conflict = draft !== null && (stale || (latestAvailable && !busy));
  const draftDays = draft?.days ?? {};
  const day = (weekday: IsoWeekday) => draftDays[weekday] ?? dayIntervals(draft?.saved ?? details.weeklyHours, weekday);
  const validation = validateWeeklyHours(applyDays(draft?.saved ?? details.weeklyHours, draftDays));

  function changeDays(edits: DayDrafts) {
    setError(undefined);
    setSaved(false);
    setDraft((current) => {
      const base = current ?? { revision: details.scheduleRevision, saved: details.weeklyHours, days: {} };
      const combined = { ...base.days, ...edits };
      const days: DayDrafts = {};
      for (const weekday of WEEKDAYS) {
        const intervals = combined[weekday];
        if (intervals !== undefined && JSON.stringify(intervals) !== JSON.stringify(dayIntervals(base.saved, weekday))) {
          days[weekday] = intervals;
        }
      }
      return Object.keys(days).length > 0 ? { ...base, days } : null;
    });
  }

  function toggleDay(weekday: IsoWeekday) {
    const intervals = day(weekday);
    if (intervals.length > 0) {
      setLastOpen((previous) => ({ ...previous, [weekday]: intervals }));
      changeDays({ [weekday]: [] });
    } else {
      changeDays({ [weekday]: lastOpen[weekday] ?? [DEFAULT_INTERVAL] });
    }
  }

  function changeTime(weekday: IsoWeekday, index: number, key: keyof Interval, value: string) {
    changeDays({ [weekday]: day(weekday).map((interval, position) => position === index ? { ...interval, [key]: value } : interval) });
  }

  function copyMonday() {
    const monday = day(1);
    const openDays = WEEKDAYS.filter((weekday) => weekday !== 1 && day(weekday).length > 0);
    changeDays(Object.fromEntries(openDays.map((weekday) => [weekday, monday])));
  }

  function discard() {
    setDraft(null);
    setLastOpen({});
    setError(undefined);
    setSaved(false);
    setStale(false);
  }

  async function save(useLatest = false) {
    if (!canEdit || saving.current || !draft || (conflict && !(useLatest && latestAvailable))) return;
    const hours = applyDays(useLatest ? details.weeklyHours : draft.saved, draft.days);
    const check = validateWeeklyHours(hours);
    setSaved(false);
    if (!check.valid) {
      setError(check.issues[0]?.message ?? 'Check the opening and closing times.');
      return;
    }
    setError(undefined);
    saving.current = true;
    try {
      await replace.mutateAsync({ expectedRevision: useLatest ? details.scheduleRevision : draft.revision, hours });
      discard();
      setSaved(true);
    } catch (cause) {
      if (isRepositoryError(cause) && cause.code === 'REVISION_MISMATCH') setStale(true);
      else setError('Business hours could not be saved. Review your edits and try again.');
    } finally {
      saving.current = false;
    }
  }

  function submit(event: SyntheticEvent) {
    event.preventDefault();
    void save();
  }

  return (
    <form noValidate onSubmit={submit}>
      <SettingsDraftGuard dirty={draft !== null} busy={busy} />
      <SettingsSection title="Weekly business hours" description="Set the usual opening times for each day. A closing time earlier than its opening time means the store closes the next day.">
        <div className="settings-hours__toolbar">
          <StoreScheduleStatus details={details} />
          {canEdit && <Button variant="secondary" disabled={busy || day(1).length === 0 || !WEEKDAYS.slice(1).some((weekday) => day(weekday).length > 0)}
            onClick={copyMonday}><Icon name="copy" size={16} /> Copy Monday to open days</Button>}
        </div>
        <div className="settings-hours__head" aria-hidden="true">
          <div className="settings-day__columns"><span>Day</span><span>Status</span></div>
          <span>Opening and closing times</span>
        </div>
        <ul className="settings-hours" aria-label="Weekly schedule" data-testid="weekly-hours-table">
          {WEEKDAYS.map((weekday) => {
            const name = ISO_WEEKDAY_NAMES[weekday];
            const intervals = day(weekday);
            const open = intervals.length > 0;
            const issues = [...new Set(validation.issues.filter((issue) => issue.isoWeekday === weekday).map((issue) => issue.message))];
            const errorId = `hours-error-${weekday}`;
            return (
              <li className="settings-day" key={weekday}>
                <div className="settings-day__label">
                  <strong>{name}</strong>
                  <label className="settings-toggle">
                    <input type="checkbox" checked={open} disabled={disabled} aria-label={`Open on ${name}`}
                      onChange={() => { toggleDay(weekday); }} />
                    <span>{open ? 'Open' : 'Closed'}</span>
                  </label>
                </div>
                <div className="settings-day__times">
                  {!open && <span className="settings-hint">Closed all day</span>}
                  {intervals.map(({ opensAt, closesAt }, index) => {
                    const position = index === 0 ? '' : ` ${index + 1}`;
                    return (
                      <div className="settings-interval" key={index}>
                        <input type="time" className="field__control" aria-label={`${name} opening time${position}`} value={opensAt}
                          aria-invalid={issues.length > 0 || undefined} aria-describedby={issues.length ? errorId : undefined} disabled={disabled}
                          onChange={(event) => { changeTime(weekday, index, 'opensAt', event.target.value); }} />
                        <span aria-hidden="true">–</span>
                        <input type="time" className="field__control" aria-label={`${name} closing time${position}`} value={closesAt}
                          aria-describedby={issues.length ? errorId : undefined} disabled={disabled}
                          onChange={(event) => { changeTime(weekday, index, 'closesAt', event.target.value); }} />
                        {canEdit && intervals.length > 1 && (
                          <Button variant="ghost" disabled={busy} aria-label={`Remove ${name} interval ${index + 1}`}
                            onClick={() => { changeDays({ [weekday]: intervals.filter((_, current) => current !== index) }); }}>
                            <Icon name="close" size={16} />
                          </Button>
                        )}
                        {opensAt && closesAt && isOvernightInterval(opensAt, closesAt) && <span className="settings-overnight">Closes next day</span>}
                      </div>
                    );
                  })}
                  {canEdit && open && (
                    <Button variant="ghost" disabled={busy} className="settings-add-interval"
                      data-testid={`add-interval-day-${weekday}`} aria-label={`Add interval on ${name}`}
                      onClick={() => { changeDays({ [weekday]: [...intervals, { opensAt: '', closesAt: '' }] }); }}>
                      <Icon name="plus" size={15} /> Add interval
                    </Button>
                  )}
                  {issues.length > 0 && (
                    <p className="field__error" id={errorId} data-testid={`hours-day-error-${weekday}`}>{issues.join(' ')}</p>
                  )}
                </div>
              </li>
            );
          })}
        </ul>
        <ButtonLink variant="ghost" to={`${basePath}/store/availability`}>Manage date exceptions <Icon name="arrowRight" size={16} /></ButtonLink>
      </SettingsSection>
      {error && <div className="store-alert store-alert--danger settings-feedback" role="alert" data-testid="hours-error-msg">{error}</div>}
      {saved && <div className="store-alert store-alert--info settings-feedback" role="status" data-testid="hours-success-msg">
        {fixture ? 'Business hours saved in this preview.' : 'Business hours saved.'}
      </div>}
      {conflict && (
        <div className="store-alert store-alert--warning settings-feedback settings-feedback--stack" role="alert" data-testid="hours-conflict-alert">
          <strong>The schedule changed elsewhere.</strong>
          <span>{latestAvailable ? 'Review the latest hours for the days you edited.' : 'Reload the latest schedule before applying your edits.'}</span>
          {latestAvailable && <ul>
            {WEEKDAYS.filter((weekday) => draftDays[weekday] !== undefined).map((weekday) => (
              <li key={weekday}>{ISO_WEEKDAY_NAMES[weekday]} · {dayIntervals(details.weeklyHours, weekday)
                .map(({ opensAt, closesAt }) => `${opensAt}–${closesAt}`).join(', ') || 'Closed'}</li>
            ))}
          </ul>}
          <div className="settings-inline-actions">
            {latestAvailable ? <>
              <Button variant="secondary" onClick={discard} disabled={busy}>Use saved schedule</Button>
              <Button onClick={() => void save(true)} disabled={busy}>Apply my edited days</Button>
            </> : <Button variant="secondary" onClick={onReload}>Reload saved schedule</Button>}
          </div>
        </div>
      )}
      {canEdit && <SettingsActions dirty={draft !== null} busy={busy} blocked={conflict} onDiscard={discard} testId="save-hours-btn" />}
    </form>
  );
}
