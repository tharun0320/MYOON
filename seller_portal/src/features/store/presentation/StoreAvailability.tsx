import { useEffect, useState } from 'react';
import {
  evaluateStoreOpenState,
  formatOperatingHours,
  isOvernightInterval,
  type SellerStoreDetails,
  type StoreHour,
  type StoreId,
  type StoreOpenEvaluation,
} from '@myoon/contracts';
import { ButtonLink } from '../../../shared/ui/Button';
import { Icon } from '../../../shared/ui/Icon';
import { useActiveStore } from '../../stores/active-store';
import { useStoreClock } from '../store-clock';
import { useDeleteExceptionMutation, useSetExceptionMutation } from '../store-queries';
import { StoreClosuresSection } from './StoreClosuresSection';
import { StoreDeliveryPolicy } from './StoreConfigOverview';
import { SettingsSection, SettingsStatus } from './StoreSettingsUi';
import { STORE_APPROVAL } from '../store-settings-labels';

function useScheduleEvaluation(details: SellerStoreDetails) {
  const now = useStoreClock();
  const [, refresh] = useState(0);
  useEffect(() => {
    const timer = window.setInterval(() => { refresh((tick) => tick + 1); }, 30_000);
    return () => { window.clearInterval(timer); };
  }, []);

  return evaluateStoreOpenState({
    timeZone: details.profile.timeZone,
    weeklyHours: details.weeklyHours,
    exceptions: details.exceptions,
    at: now(),
  });
}

export function StoreScheduleStatus({ details }: { details: SellerStoreDetails }) {
  const { state } = useScheduleEvaluation(details);
  const label = state === 'open' ? 'Open now' : state === 'closed' ? 'Closed now' : 'Status unknown';
  return (
    <div className="settings-clock" data-testid="timezone-live-banner">
      <Icon name="clock" size={17} />
      <span><span className="visually-hidden">Store timezone: </span>{details.profile.timeZone}</span>
      <span data-testid="live-open-badge"><SettingsStatus tone={state === 'open' ? 'ok' : 'muted'}>{label}</SettingsStatus></span>
    </div>
  );
}

function scheduleContext(evaluation: StoreOpenEvaluation, weeklyHours: readonly StoreHour[]) {
  const { state, todayException, previousException, todayScheduleLabel, exceptionNote, isoWeekday } = evaluation;
  if (todayException) {
    return {
      hours: todayScheduleLabel,
      note: todayException.reason ? `Date exception · ${todayException.reason}` : 'Date exception',
    };
  }
  // The existing evaluator sets this note only when an overnight date exception carries into today.
  if (exceptionNote && previousException?.opensAt && previousException.closesAt) {
    return {
      hours: formatOperatingHours(previousException.opensAt, previousException.closesAt),
      note: previousException.reason ? `Overnight date exception · ${previousException.reason}` : 'Overnight date exception',
    };
  }
  if (todayScheduleLabel || state !== 'open') {
    return {
      hours: todayScheduleLabel ? `Today's schedule: ${todayScheduleLabel}` : null,
      note: state === 'closed' && !todayScheduleLabel ? 'No scheduled intervals today.' : null,
    };
  }

  const previousWeekday = isoWeekday === 1 ? 7 : isoWeekday - 1;
  const overnight = weeklyHours.find((hour) =>
    hour.isoWeekday === previousWeekday && isOvernightInterval(hour.opensAt, hour.closesAt));
  return {
    hours: overnight ? formatOperatingHours(overnight.opensAt, overnight.closesAt) : null,
    note: 'Overnight hours from the previous day',
  };
}

export function StoreAvailability({ details, storeId, canEdit, fixture }: {
  details: SellerStoreDetails;
  storeId: StoreId;
  canEdit: boolean;
  fixture: boolean;
}) {
  const { basePath } = useActiveStore();
  const evaluation = useScheduleEvaluation(details);
  const setException = useSetExceptionMutation(storeId);
  const deleteException = useDeleteExceptionMutation(storeId);
  const { status, timeZone } = details.profile;
  const approval = STORE_APPROVAL[status];
  const scheduleLabel = {
    open: 'Within opening hours',
    closed: evaluation.todayScheduleLabel ? 'Outside opening hours' : 'Closed today',
    unknown: 'Hours unavailable',
  }[evaluation.state];
  const schedule = scheduleContext(evaluation, details.weeklyHours);
  const suspended = status === 'suspended';
  const availabilityExplanation = {
    suspended: "Your scheduled business hours do not override MYOON's suspension.",
    approved: 'Customer availability depends on store activation, which remains unconfirmed here.',
    pending: 'Scheduled business hours do not establish customer availability before MYOON approval.',
    draft: 'Scheduled business hours do not establish customer availability before MYOON approval.',
  }[status];

  return (
    <>
      <SettingsSection title="Store availability" description="Review scheduled hours, MYOON approval and customer availability.">
        <dl className="settings-summary">
          <div>
            <dt>Scheduled business hours</dt>
            <dd><SettingsStatus tone="muted">{scheduleLabel}</SettingsStatus>
              <span className="settings-hint">{schedule.hours ? `${schedule.hours} · ${timeZone}` : timeZone}</span>
              {schedule.note && <span className="settings-hint">{schedule.note}</span>}
            </dd>
          </div>
          <div>
            <dt>MYOON store approval</dt>
            <dd><SettingsStatus tone={approval.tone}>{approval.label}</SettingsStatus>
              <span className="settings-hint">MYOON manages approval and suspension.</span>
            </dd>
          </div>
          <div>
            <dt>Customer availability</dt>
            <dd>
              <SettingsStatus tone={suspended ? 'danger' : 'muted'}>
                {suspended ? 'Unavailable to customers' : 'Availability unconfirmed'}
              </SettingsStatus>
              <span className="settings-hint">{availabilityExplanation}</span>
            </dd>
          </div>
        </dl>
        <ButtonLink variant="ghost" to={`${basePath}/store/hours`}>View weekly hours <Icon name="arrowRight" size={16} /></ButtonLink>
      </SettingsSection>

      <StoreClosuresSection
        exceptions={details.exceptions}
        scheduleRevision={details.scheduleRevision}
        timeZone={details.profile.timeZone}
        onSaveException={async (expectedRevision, exception, options) => {
          if (!canEdit) return;
          await setException.mutateAsync({ expectedRevision, exception, ...(options !== undefined && { options }) });
        }}
        onDeleteException={async (expectedRevision, localDate) => {
          if (!canEdit) return;
          await deleteException.mutateAsync({ expectedRevision, localDate });
        }}
        isSaving={setException.isPending || deleteException.isPending}
        canEdit={canEdit}
        fixture={fixture}
      />

      <StoreDeliveryPolicy policy={details.deliveryPolicy} />
    </>
  );
}
