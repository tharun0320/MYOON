import { useEffect, useRef, useState, type SyntheticEvent } from 'react';
import { Link, useNavigate } from 'react-router';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  EDITABLE_APPLICATION_STATUSES,
  EMPTY_APPLICATION_CONTENT,
  GST_STATES,
  ISO_WEEKDAY_NAMES,
  isRepositoryError,
  type SellerApplication,
} from '@myoon/contracts';
import { useRepositories } from '../../../app/repositories';
import { useRequiredSession } from '../../../app/session-context';
import { Icon } from '../../../shared/ui/Icon';
import { newApplicationRequestId, useEditableApplication, useSaveApplication } from '../application-queries';
import { LANDMARK_MAX, type StoreLocationDetails } from '../domain/store-location-repository';
import {
  ADDRESS_FIELD_ORDER,
  ADDRESS_LINE_MAX,
  CITY_MAX,
  addressFromContent,
  applyAddress,
  closesNextDay,
  copyMondayToOpenDays,
  daysFromHours,
  gstinStateMismatch,
  hasLocationErrors,
  hoursFromDays,
  validateLocation,
  type AddressField,
  type AddressValues,
  type DayHours,
  type LocationErrors,
} from '../location-hours';
import { describedBy } from '../onboarding-frame';
import { describeApplicationError } from './application-labels';
import { ErrorCard, Field, LoadingCard, LockedCard, OnboardingShell, Progress } from './OnboardingFrame';
import { StoreProfileIcon } from './StoreProfileIcons';
// Screen 3's styles supply the select arrow, the outlined button and Back; Screen 4 adds its own.
import '../../../shared/styles/store-profile.css';
import '../../../shared/styles/location-hours.css';

const CURRENT_STEP = 4;
const PREVIOUS_SCREEN = '/onboarding/store';
/** Screen 5: bank and payouts. */
const NEXT_SCREEN = '/onboarding/bank';

const FIELD_IDS: Record<AddressField, string> = {
  addressLine1: 'lh-line1',
  addressLine2: 'lh-line2',
  landmark: 'lh-landmark',
  postalCode: 'lh-pin',
  city: 'lh-city',
  stateCode: 'lh-state',
};
const STATES_BY_NAME = [...GST_STATES].sort((a, b) => a.name.localeCompare(b.name));
const dayName = (isoWeekday: number) => ISO_WEEKDAY_NAMES[isoWeekday] ?? 'Day';
const dayFieldId = (isoWeekday: number, part: 'open' | 'opens' | 'closes' | 'error') => `lh-day-${String(isoWeekday)}-${part}`;

function useStoreLocation() {
  const { storeLocation } = useRepositories();
  const session = useRequiredSession();
  return useQuery({ queryKey: ['store-location', session.userId], queryFn: () => storeLocation.get(), retry: false });
}

/** `/onboarding/location` — Screen 4 of the seven-screen seller onboarding. */
export function LocationHoursPage() {
  const applicationQuery = useEditableApplication();
  const locationQuery = useStoreLocation();

  let body;
  if (applicationQuery.isPending || locationQuery.isPending) {
    body = <LoadingCard />;
  } else if (applicationQuery.isError || locationQuery.isError) {
    body = (
      <ErrorCard
        message={describeApplicationError(applicationQuery.error ?? locationQuery.error).message}
        onRetry={() => {
          void applicationQuery.refetch();
          void locationQuery.refetch();
        }}
      />
    );
  } else if (applicationQuery.data !== null && !(EDITABLE_APPLICATION_STATUSES as readonly string[]).includes(applicationQuery.data.status)) {
    body = <LockedCard title="Location and hours" />;
  } else {
    body = <LocationHoursForm application={applicationQuery.data} saved={locationQuery.data} />;
  }

  return <OnboardingShell step={CURRENT_STEP}>{body}</OnboardingShell>;
}

function HoursRow({
  day,
  error,
  scheduleError,
  disabled,
  onChange,
}: {
  day: DayHours;
  error: string | undefined;
  /** True when the one schedule-wide message applies. */
  scheduleError: boolean;
  disabled: boolean;
  onChange: (next: DayHours) => void;
}) {
  const name = dayName(day.isoWeekday);
  const errorId = dayFieldId(day.isoWeekday, 'error');
  const describe = error !== undefined ? errorId : scheduleError ? 'lh-hours-error' : undefined;
  return (
    <li className={error === undefined ? 'lh-day' : 'lh-day has-error'}>
      <span className="lh-day__name">{name}</span>
      <label className="lh-switch lh-day__switch">
        <input
          id={dayFieldId(day.isoWeekday, 'open')}
          type="checkbox"
          role="switch"
          checked={day.open}
          disabled={disabled}
          aria-label={`Open on ${name}`}
          aria-describedby={describe}
          onChange={(event) => {
            onChange({ ...day, open: event.target.checked });
          }}
        />
        <span className="lh-switch__track" aria-hidden="true" />
        <span className="lh-switch__text" aria-hidden="true">
          {day.open ? 'Open' : 'Closed'}
        </span>
      </label>
      {day.open ? (
        <span className="lh-day__times">
          {/* Captions show only on phones, where the two times stack; the inputs carry their own labels. */}
          <span className="lh-day__cap" aria-hidden="true">
            Opens
          </span>
          <input
            id={dayFieldId(day.isoWeekday, 'opens')}
            type="time"
            className="bt-input lh-time"
            value={day.opensAt}
            disabled={disabled}
            aria-label={`${name} opening time`}
            aria-invalid={error !== undefined || undefined}
            aria-describedby={describe}
            onChange={(event) => {
              onChange({ ...day, opensAt: event.target.value.slice(0, 5) });
            }}
          />
          <span className="lh-day__to" aria-hidden="true">
            to
          </span>
          <span className="lh-day__cap" aria-hidden="true">
            Closes
          </span>
          <input
            id={dayFieldId(day.isoWeekday, 'closes')}
            type="time"
            className="bt-input lh-time"
            value={day.closesAt}
            disabled={disabled}
            aria-label={`${name} closing time`}
            aria-invalid={error !== undefined || undefined}
            aria-describedby={describe}
            onChange={(event) => {
              onChange({ ...day, closesAt: event.target.value.slice(0, 5) });
            }}
          />
          {closesNextDay(day) ? <span className="lh-day__note">Closes next day</span> : null}
        </span>
      ) : (
        // The switch already says "Closed"; the times cell stays empty.
        <span className="lh-day__closed" aria-hidden="true" />
      )}
      {error !== undefined ? (
        <p className="bt-field__error lh-day__error" id={errorId}>
          <Icon name="alert" size={16} />
          <span>{error}</span>
        </p>
      ) : null}
    </li>
  );
}

function LocationHoursForm({ application, saved }: { application: SellerApplication | null; saved: StoreLocationDetails | null }) {
  const { storeLocation } = useRepositories();
  const session = useRequiredSession();
  const queryClient = useQueryClient();
  const navigate = useNavigate();
  const content = application?.content ?? EMPTY_APPLICATION_CONTENT;

  const [address, setAddress] = useState<AddressValues>(() => addressFromContent(content, saved?.landmark ?? ''));
  const [days, setDays] = useState<DayHours[]>(() => daysFromHours(saved?.weeklyHours ?? null));
  const [errors, setErrors] = useState<LocationErrors>({});
  const [problem, setProblem] = useState<string | null>(null);
  const inFlight = useRef(false);
  const pendingFocus = useRef<string | null>(null);

  const saveApplication = useSaveApplication();
  const saveLocation = useMutation({
    mutationFn: (input: StoreLocationDetails) => storeLocation.save(input),
    onSettled: () => queryClient.invalidateQueries({ queryKey: ['store-location', session.userId] }),
  });
  const busy = saveApplication.isPending || saveLocation.isPending;

  useEffect(() => {
    if (busy || pendingFocus.current === null) return;
    document.getElementById(pendingFocus.current)?.focus();
    pendingFocus.current = null;
  });

  const setField = (field: AddressField, value: string) => {
    setAddress((current) => ({ ...current, [field]: value }));
    if (errors[field] !== undefined) setErrors((current) => ({ ...current, [field]: undefined }));
  };

  const setDay = (next: DayHours) => {
    setDays((current) => current.map((day) => (day.isoWeekday === next.isoWeekday ? next : day)));
    if (errors.hours !== undefined) {
      setErrors((current) => {
        const rest = { ...current };
        delete rest.hours;
        return rest;
      });
    }
    if (errors.days?.[next.isoWeekday] !== undefined) {
      setErrors((current) => ({ ...current, days: { ...current.days, [next.isoWeekday]: undefined } }));
    }
  };

  const monday = days[0];
  const canCopyMonday = monday !== undefined && monday.open && monday.opensAt !== '' && monday.closesAt !== '';
  const mismatchState = gstinStateMismatch(content, address.stateCode);

  const firstProblemId = (found: LocationErrors): string | null => {
    const field = ADDRESS_FIELD_ORDER.find((name) => found[name] !== undefined);
    if (field !== undefined) return FIELD_IDS[field];
    if (found.hours !== undefined) {
      const firstOpen = days.find((entry) => entry.open);
      return firstOpen === undefined ? null : dayFieldId(firstOpen.isoWeekday, 'opens');
    }
    const day = days.find((entry) => found.days?.[entry.isoWeekday] !== undefined);
    if (day === undefined) return null;
    if (!day.open) return dayFieldId(day.isoWeekday, 'open');
    return dayFieldId(day.isoWeekday, day.opensAt === '' ? 'opens' : 'closes');
  };

  const save = async () => {
    const found = validateLocation(address, days);
    if (hasLocationErrors(found)) {
      setErrors(found);
      setProblem(null);
      const target = firstProblemId(found);
      if (target !== null) document.getElementById(target)?.focus();
      return;
    }
    setErrors({});
    setProblem(null);
    try {
      await saveLocation.mutateAsync({ landmark: address.landmark.trim(), weeklyHours: hoursFromDays(days) });
    } catch (error) {
      if (isRepositoryError(error) && error.kind === 'not_configured') {
        setProblem('Landmark and business hours cannot be saved in this build yet, so nothing was kept.');
      } else if (isRepositoryError(error) && error.kind === 'invalid') {
        setProblem(error.message);
      } else {
        setProblem(describeApplicationError(error).message);
      }
      return;
    }
    try {
      await saveApplication.mutateAsync({
        applicationId: application?.applicationId ?? null,
        expectedRevision: application?.revision ?? null,
        content: applyAddress(content, address),
        requestId: newApplicationRequestId(),
      });
      await navigate(NEXT_SCREEN);
    } catch (error) {
      setProblem(describeApplicationError(error).message);
    }
  };

  const onSubmit = (event: SyntheticEvent) => {
    event.preventDefault();
    if (inFlight.current) return;
    inFlight.current = true;
    void save().finally(() => {
      inFlight.current = false;
    });
  };

  const textField = (field: AddressField, label: string, options: { max: number; placeholder?: string; optional?: boolean; autoComplete?: string; inputMode?: 'numeric' }) => (
    <Field id={FIELD_IDS[field]} label={label} optional={options.optional ?? false} error={errors[field]}>
      <input
        id={FIELD_IDS[field]}
        name={field}
        className="bt-input"
        placeholder={options.placeholder}
        autoComplete={options.autoComplete ?? 'off'}
        inputMode={options.inputMode}
        maxLength={options.max}
        value={address[field]}
        disabled={busy}
        aria-invalid={errors[field] !== undefined || undefined}
        aria-describedby={describedBy(FIELD_IDS[field], errors[field], false)}
        onChange={(event) => {
          setField(field, options.inputMode === 'numeric' ? event.target.value.replace(/\D/g, '').slice(0, options.max) : event.target.value);
        }}
      />
    </Field>
  );

  return (
    <section className="bt-card" aria-labelledby="lh-title">
      <h1 className="bt-title" id="lh-title">
        Where is your store located?
      </h1>
      <Progress step={CURRENT_STEP} />
      <p className="bt-lede">Add your store address and business hours.</p>

      {problem !== null ? (
        <div className="bt-alert" role="alert">
          <Icon name="alert" size={18} />
          <p>{problem}</p>
        </div>
      ) : null}

      <form className="bt-form" noValidate onSubmit={onSubmit}>
        <div className="bt-branch">
          <h2 className="bt-branch__title">Store address</h2>
          {textField('addressLine1', 'Address line 1', { max: ADDRESS_LINE_MAX, placeholder: 'Building number, street or premises', autoComplete: 'address-line1' })}
          {textField('addressLine2', 'Address line 2', { max: ADDRESS_LINE_MAX, placeholder: 'Area, locality or other details', optional: true, autoComplete: 'address-line2' })}
          <div className="bt-grid">
            {textField('landmark', 'Landmark', { max: LANDMARK_MAX, placeholder: 'A well-known place nearby', optional: true })}
            {textField('postalCode', 'PIN code', { max: 6, placeholder: '6-digit PIN code', autoComplete: 'postal-code', inputMode: 'numeric' })}
          </div>
          <div className="lh-grid3">
            {textField('city', 'City / Town', { max: CITY_MAX, placeholder: 'City or town', autoComplete: 'address-level2' })}
            <Field
              id="lh-state"
              label="State"
              error={errors.stateCode}
              hint={mismatchState !== null ? `Your GSTIN is registered in ${mismatchState}. MYOON checks that your store is in the same state when you submit.` : undefined}
            >
              <select
                id="lh-state"
                name="stateCode"
                className="bt-input sp-select lh-select"
                autoComplete="address-level1"
                value={address.stateCode}
                disabled={busy}
                aria-invalid={errors.stateCode !== undefined || undefined}
                aria-describedby={describedBy('lh-state', errors.stateCode, mismatchState !== null)}
                onChange={(event) => {
                  setField('stateCode', event.target.value);
                }}
              >
                <option value="">Choose the state</option>
                {STATES_BY_NAME.map((state) => (
                  <option key={state.code} value={state.code}>
                    {state.name}
                  </option>
                ))}
              </select>
            </Field>
            <div className="bt-field">
              <div className="bt-field__top">
                <span className="bt-field__label" id="lh-country-label">
                  Country
                </span>
              </div>
              <p className="bt-readout" aria-labelledby="lh-country-label">
                India
              </p>
            </div>
          </div>
        </div>

        <div className="bt-branch">
          <h2 className="bt-branch__title">Store location</h2>
          {/* No map provider is connected, so the address above is the location; nothing else is collected. */}
          <p className="lh-location-note">
            <StoreProfileIcon name="pin" size={20} />
            <span>Map selection isn&rsquo;t available yet. Your store address will be used during application review.</span>
          </p>
        </div>

        <div className="bt-branch">
          <h2 className="bt-branch__title">Business hours</h2>
          <p className="bt-branch__desc">Set the days and times your store operates.</p>
          <div className="lh-hours">
            <div className="lh-hours__head" aria-hidden="true">
              <span>Day</span>
              <span>Status</span>
              <span>Opening and closing time</span>
            </div>
            <ul className="lh-hours__list" aria-label="Weekly business hours" aria-describedby={errors.hours !== undefined ? 'lh-hours-error' : undefined}>
              {days.map((day) => (
                <HoursRow
                  key={day.isoWeekday}
                  day={day}
                  error={errors.days?.[day.isoWeekday]}
                  scheduleError={errors.hours !== undefined}
                  disabled={busy}
                  onChange={setDay}
                />
              ))}
            </ul>
          </div>
          {errors.hours !== undefined ? (
            <p className="bt-field__error lh-hours__error" id="lh-hours-error">
              <Icon name="alert" size={16} />
              <span>{errors.hours}</span>
            </p>
          ) : null}
          <div>
            <button
              type="button"
              className="bt-link"
              disabled={busy || !canCopyMonday}
              onClick={() => {
                setDays((current) => copyMondayToOpenDays(current));
                setErrors((current) => {
                  const next = { ...current };
                  delete next.days;
                  delete next.hours;
                  return next;
                });
              }}
            >
              Copy Monday&rsquo;s hours to all open days
            </button>
          </div>
        </div>

        <div className="bt-actions">
          <button type="submit" className="bt-btn" disabled={busy} aria-busy={busy || undefined}>
            {busy ? <span className="bt-spinner" aria-hidden="true" /> : null}
            <span>{busy ? 'Saving' : 'Save and continue'}</span>
          </button>
          <Link className="bt-btn bt-btn--secondary sp-back" to={PREVIOUS_SCREEN} aria-disabled={busy || undefined}>
            Back
          </Link>
          <span className="bt-actions__rule" aria-hidden="true" />
          <p className="bt-actions__note">You can change these details until you submit your application.</p>
        </div>
      </form>
    </section>
  );
}
