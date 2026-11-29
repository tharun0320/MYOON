import type { ReactNode } from 'react';
import { isRepositoryError } from '@myoon/contracts';
import { formatDate } from '../../../shared/lib/format';
import { Button } from '../../../shared/ui/Button';
import { Icon } from '../../../shared/ui/Icon';
import { EmptyState } from '../../../shared/ui/States';
import { SUPPORT_STATUS_LABELS, type SupportStatus } from '../domain/support-types';

const dateTime = new Intl.DateTimeFormat('en-IN', {
  day: 'numeric', month: 'short', year: 'numeric', hour: 'numeric', minute: '2-digit', timeZone: 'Asia/Kolkata',
});

export function SupportDate({ value, showTime = false }: { value: string; showTime?: boolean }) {
  return <time dateTime={value}>{showTime ? dateTime.format(new Date(value)) : formatDate(value)}</time>;
}

export function SupportStatusDot({ status }: { status: SupportStatus }) {
  return <span className="support-status" data-status={status}><span aria-hidden="true" />{SUPPORT_STATUS_LABELS[status]}</span>;
}

export function SupportPreviewNotice({ writing = false }: { writing?: boolean }) {
  return (
    <div className="notice support-preview">
      <Icon name="info" size={19} />
      <div>
        <strong>Fixture ticket preview</strong>
        <p>Simulated tickets and replies are never sent to MYOON support. Changes clear when you reload.</p>
        {writing && <p>Use synthetic information only. Keep personal information, passwords and payment details out of your message.</p>}
      </div>
    </div>
  );
}

export function UnavailableTicket() {
  return (
    <EmptyState
      icon="lock" title="This ticket is unavailable"
      detail={<p>Check that you opened the link from your current store and account.</p>}
    />
  );
}

export function SupportReadError({ error, detail, onRetry }: { error: unknown; detail?: boolean; onRetry: () => void }) {
  const kind = isRepositoryError(error) ? error.kind : 'unknown';
  const unavailable = kind === 'not_configured' || kind === 'unauthorised' || kind === 'unauthenticated' || kind === 'not_found';
  return (
    <div className="support-feedback" role="alert">
      <Icon name={unavailable ? 'lock' : 'alert'} size={20} />
      <div>
        <p><strong>{detail === true ? 'This ticket is unavailable' : 'Support tickets are unavailable'}</strong></p>
        <p>{kind === 'not_configured' ? 'Support tickets are unavailable in this environment.' : unavailable
          ? 'Ticket access is unavailable for your current store or account.'
          : detail === true ? 'The ticket could not load. Try again to view it.' : 'The tickets could not load. Try again to refresh the list.'}</p>
        {!unavailable && <Button size="sm" variant="secondary" onClick={onRetry}><Icon name="refresh" size={16} />Try again</Button>}
      </div>
    </div>
  );
}

export function SupportFormError({ children }: { children: ReactNode }) {
  return (
    <div className="support-form-error" role="alert" tabIndex={-1}
      ref={(summary) => { summary?.focus(); }}>
      <Icon name="alert" size={19} />
      <p>{children}</p>
    </div>
  );
}
