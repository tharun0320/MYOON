import { useState, type SubmitEvent } from 'react';
import { Link, useLocation, useParams } from 'react-router';
import { isRepositoryError } from '@myoon/contracts';
import { useRepositories } from '../../../app/repositories';
import { Button } from '../../../shared/ui/Button';
import { TextAreaField } from '../../../shared/ui/Field';
import { Icon } from '../../../shared/ui/Icon';
import { PageHeader } from '../../../shared/ui/PageHeader';
import { Panel } from '../../../shared/ui/Panel';
import { LoadingState } from '../../../shared/ui/States';
import { useActiveStore } from '../../stores/active-store';
import { canReplyToSupportStatus, canUseSupportCategory, canViewSupport } from '../domain/support-access';
import {
  SUPPORT_ACCOUNT_REASON_LABELS, SUPPORT_CATEGORY_LABELS, SUPPORT_COMPLAINT_REASON_LABELS,
  SUPPORT_LIMITS, SUPPORT_REFERENCE_LABELS, type SupportTicket,
} from '../domain/support-types';
import { normalizeSupportReplyRequest, SupportValidationError } from '../domain/support-validation';
import { supportExpectedScope, useSupportIntent, useSupportScopeKey, useSupportTicket } from '../support-queries';
import { SupportDate, SupportFormError, SupportPreviewNotice, SupportReadError, SupportStatusDot, UnavailableTicket } from './SupportFeedback';
import './support.css';

const ACTOR_LABELS = { seller: 'Seller', support: 'MYOON support (fixture)', system: 'System' } as const;

export function SupportTicketPage() {
  const { basePath, membership } = useActiveStore();
  const { mode } = useRepositories();
  const { ticketId = '' } = useParams();
  const scope = useSupportScopeKey();
  const supportPath = `${basePath}/support`;
  return (
    <div className="support-page support-page--detail">
      <Link to={supportPath} className="back-link support-back">← Help & Support</Link>
      {mode === 'fixtures' && canViewSupport(membership) && ticketId !== '' ? (
        <TicketWorkspace key={`${scope}:${ticketId}`} ticketId={ticketId} />
      ) : (
        <><PageHeader title="Ticket details" /><UnavailableTicket /></>
      )}
    </div>
  );
}

function TicketWorkspace({ ticketId }: { ticketId: string }) {
  const { membership } = useActiveStore();
  const query = useSupportTicket(ticketId);
  const reply = useSupportReply();
  const state: unknown = useLocation().state;
  const created = typeof state === 'object' && state !== null && 'createdSupportRequest' in state && state.createdSupportRequest === true;

  if (query.isError) {
    if (isRepositoryError(query.error) && (query.error.kind === 'not_found' || query.error.kind === 'unauthorised' || query.error.kind === 'unauthenticated')) {
      return <><PageHeader title="Ticket details" /><UnavailableTicket /></>;
    }
    return <><PageHeader title="Ticket details" /><SupportReadError error={query.error} detail onRetry={() => { void query.refetch(); }} /></>;
  }
  if (query.data === undefined) return <><PageHeader title="Ticket details" /><LoadingState label="Loading ticket details" /></>;
  const ticket = query.data;
  if (ticket.id !== ticketId || ticket.storeId !== membership.storeId || !canUseSupportCategory(membership, ticket.category, ticket.accountReason)) {
    return <><PageHeader title="Ticket details" /><UnavailableTicket /></>;
  }

  return (
    <>
      <PageHeader title={ticket.subject} lede={<span className="support-reference">{ticket.reference}</span>}
        actions={<SupportStatusDot status={ticket.status} />} />
      {created && <p className="notice support-success" role="status"><Icon name="check" size={18} />Request recorded in this preview.</p>}
      <SupportPreviewNotice />
      <Panel title="Ticket information" className="support-ticket-info">
        <dl className="support-ticket-meta">
          <div><dt>Category</dt><dd>{SUPPORT_CATEGORY_LABELS[ticket.category]}</dd></div>
          {ticket.accountReason !== undefined && <div><dt>Account reason</dt><dd>{SUPPORT_ACCOUNT_REASON_LABELS[ticket.accountReason]}</dd></div>}
          <div><dt>Created (IST)</dt><dd><SupportDate value={ticket.createdAt} showTime /></dd></div>
          <div><dt>Last updated (IST)</dt><dd><SupportDate value={ticket.updatedAt} showTime /></dd></div>
          {ticket.relatedReference !== undefined && (
            <div><dt>{SUPPORT_REFERENCE_LABELS[ticket.relatedReference.type]}</dt><dd className="support-reference">{ticket.relatedReference.value}</dd></div>
          )}
        </dl>
        {ticket.complaint !== undefined && (
          <dl className="support-ticket-meta support-complaint-meta">
            <div><dt>Complaint origin</dt><dd>{ticket.complaint.origin === 'seller' ? 'Seller raised' : 'Consumer-origin example'}</dd></div>
            <div><dt>Complaint reason</dt><dd>{SUPPORT_COMPLAINT_REASON_LABELS[ticket.complaint.reason]}</dd></div>
            {ticket.complaint.itemDescription !== undefined && <div><dt>Affected item</dt><dd>{ticket.complaint.itemDescription}</dd></div>}
            {ticket.complaint.quantity !== undefined && <div><dt>Quantity</dt><dd>{ticket.complaint.quantity}</dd></div>}
          </dl>
        )}
        <div className="support-original">
          <h3>{ticket.complaint === undefined ? 'Original issue' : 'Seller-visible issue summary'}</h3>
          <p className="support-plain-text">{ticket.description}</p>
        </div>
      </Panel>
      {ticket.outcome !== undefined && (
        <Panel title="Recorded outcome" className="support-outcome">
          <p className="support-quiet">MYOON support (fixture) · <SupportDate value={ticket.outcome.createdAt} showTime /></p>
          <p className="support-plain-text">{ticket.outcome.message}</p>
          {ticket.complaint !== undefined && <p className="support-quiet">This record authorizes no remedy or financial action.</p>}
        </Panel>
      )}
      <Panel title="Conversation" className="support-conversation">
        {ticket.timeline.length === 0 ? <p className="support-quiet">No conversation activity yet.</p> : (
          <ol className="support-timeline">
            {ticket.timeline.map((entry) => (
              <li key={entry.id} data-actor={entry.actor}>
                <div className="support-timeline__meta"><strong>{ACTOR_LABELS[entry.actor]}</strong><SupportDate value={entry.createdAt} showTime /></div>
                <p className="support-plain-text">{entry.message}</p>
              </li>
            ))}
          </ol>
        )}
        {canReplyToSupportStatus(ticket.status) ? <SupportReplyForm ticket={ticket} reply={reply} /> : (
          <p className="support-read-only"><Icon name="lock" size={17} />This ticket is read-only.</p>
        )}
      </Panel>
    </>
  );
}

function useSupportReply() {
  const active = useActiveStore();
  const { membership } = active;
  const { support } = useRepositories();
  const { pending, submit } = useSupportIntent();
  const [draft, setDraft] = useState('');
  const [fieldError, setFieldError] = useState<string>();
  const [failure, setFailure] = useState('');
  const [confirmation, setConfirmation] = useState('');

  async function addReply(event: SubmitEvent<HTMLFormElement>, ticket: SupportTicket) {
    event.preventDefault();
    if (pending) return;
    setFieldError(undefined);
    setFailure('');
    setConfirmation('');
    if (!canReplyToSupportStatus(ticket.status) || !canUseSupportCategory(membership, ticket.category, ticket.accountReason)) {
      setFailure('Replies are unavailable for this ticket.');
      return;
    }
    try {
      const { message } = normalizeSupportReplyRequest({ requestId: 'validation', message: draft });
      const result = await submit({ message }, (requestId, signal) => support.reply(
        membership.storeId, ticket.id, { requestId, message }, signal, supportExpectedScope(active),
      ));
      if (result !== undefined) {
        setDraft('');
        setConfirmation(ticket.status === 'awaiting_seller' ? 'Reply added. The case is awaiting support review of your response.' : 'Reply added.');
      }
    } catch (error) {
      if (error instanceof SupportValidationError) {
        setFieldError(error.fieldErrors.message);
        setFailure('Review your reply and try again.');
      } else {
        const kind = isRepositoryError(error) ? error.kind : 'unknown';
        setFailure(kind === 'not_configured' ? 'Support tickets are unavailable in this environment.' :
          kind === 'unauthorised' || kind === 'unauthenticated' || kind === 'not_found' ? 'Replies are unavailable for this ticket.' :
            'The reply could not be recorded. Your draft is still here. Try adding it again.');
      }
    }
  }

  function updateDraft(value: string) {
    setDraft(value);
    setFailure('');
    setFieldError(undefined);
    setConfirmation('');
  }

  return { draft, pending, fieldError, failure, confirmation, addReply, updateDraft };
}

function SupportReplyForm({ ticket, reply }: { ticket: SupportTicket; reply: ReturnType<typeof useSupportReply> }) {
  const { draft, pending, fieldError, failure, confirmation, addReply, updateDraft } = reply;
  return (
    <form className="support-reply" noValidate autoComplete="off" aria-busy={pending} onSubmit={(event) => { void addReply(event, ticket); }}>
      {failure !== '' && <SupportFormError>{failure}</SupportFormError>}
      <TextAreaField name="reply" label="Your reply" required value={draft} maxLength={SUPPORT_LIMITS.message} rows={4} disabled={pending}
        error={fieldError} hint="Use synthetic information only. Leave out personal information, passwords and payment details."
        onChange={(event) => { updateDraft(event.target.value); }} />
      <div className="support-actions"><Button type="submit" disabled={pending}>{pending ? 'Adding reply…' : 'Add reply'}</Button></div>
      {confirmation !== '' && <p className="support-reply-success" role="status">{confirmation}</p>}
    </form>
  );
}
