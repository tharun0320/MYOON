import { useState, type SubmitEvent } from 'react';
import { useNavigate } from 'react-router';
import { isRepositoryError } from '@myoon/contracts';
import { useRepositories } from '../../../app/repositories';
import { Button, ButtonLink } from '../../../shared/ui/Button';
import { SelectField, TextAreaField, TextField } from '../../../shared/ui/Field';
import { Icon } from '../../../shared/ui/Icon';
import { PageHeader } from '../../../shared/ui/PageHeader';
import { Panel } from '../../../shared/ui/Panel';
import { EmptyState } from '../../../shared/ui/States';
import { useActiveStore } from '../../stores/active-store';
import { allowedSupportCategories, canUseSupportCategory, canViewSupport } from '../domain/support-access';
import {
  SUPPORT_ACCOUNT_REASONS, SUPPORT_ACCOUNT_REASON_LABELS, SUPPORT_CATEGORY_LABELS, SUPPORT_COMPLAINT_REASONS,
  SUPPORT_COMPLAINT_REASON_LABELS, SUPPORT_LIMITS, SUPPORT_REFERENCE_LABELS, type SupportAccountReason,
  type SupportCategory, type SupportComplaintReason, type SupportReference,
} from '../domain/support-types';
import { normalizeSupportCreateRequest, SupportValidationError, type SupportField } from '../domain/support-validation';
import { supportExpectedScope, useSupportIntent, useSupportScopeKey } from '../support-queries';
import { SupportFormError, SupportPreviewNotice } from './SupportFeedback';
import './support.css';

type Errors = Partial<Record<SupportField, string>>;
type Draft = {
  category: SupportCategory | undefined;
  accountReason: SupportAccountReason | undefined;
  paymentType: 'transaction' | 'settlement' | undefined;
  complaintReason: SupportComplaintReason | undefined;
  reference: string;
  item: string;
  quantity: string;
  subject: string;
  description: string;
};

export function NewSupportTicketPage() {
  const { membership, basePath } = useActiveStore();
  const { mode } = useRepositories();
  const scope = useSupportScopeKey();
  const supportPath = `${basePath}/support`;
  return (
    <div className="support-page support-page--form">
      <PageHeader title="Create a support request" lede="Choose a category and describe the issue." />
      {mode === 'fixtures' && canViewSupport(membership) ? (
        <SupportRequestForm key={scope} supportPath={supportPath} />
      ) : (
        <EmptyState icon="lock" title="Request creation is unavailable"
          detail={<p>{mode === 'fixtures' ? 'Ticket access is unavailable for your role or store status.' : 'Support tickets are unavailable in this environment.'}</p>}
          actions={<ButtonLink to={supportPath} variant="secondary">Back to Help & Support</ButtonLink>} />
      )}
    </div>
  );
}

function SupportRequestForm({ supportPath }: { supportPath: string }) {
  const active = useActiveStore();
  const { membership } = active;
  const { support } = useRepositories();
  const navigate = useNavigate();
  const { pending, submit } = useSupportIntent();
  const categories = allowedSupportCategories(membership);
  const accountReasons = SUPPORT_ACCOUNT_REASONS.filter((reason) => canUseSupportCategory(membership, 'account', reason));
  const [draft, setDraft] = useState<Draft>(() => ({
    category: categories.length === 1 ? categories[0] : undefined,
    accountReason: undefined, paymentType: undefined, complaintReason: undefined,
    reference: '', item: '', quantity: '', subject: '', description: '',
  }));
  const [errors, setErrors] = useState<Errors>({});
  const [failure, setFailure] = useState('');
  const { category } = draft;
  const accountReason = draft.accountReason ?? (accountReasons.length === 1 ? accountReasons[0] : undefined);

  function updateDraft(patch: Partial<Draft>) {
    setDraft((current) => ({ ...current, ...patch }));
    setErrors({});
    setFailure('');
  }

  async function createRequest(event: SubmitEvent<HTMLFormElement>) {
    event.preventDefault();
    if (pending) return;
    setErrors({});
    setFailure('');

    const fields: Errors = {};
    if (category === undefined) fields.category = 'Choose a support category.';
    if (category === 'exceptional' && draft.complaintReason === undefined) fields.complaintReason = 'Choose a complaint reason.';
    if (category === 'account' && accountReason === undefined) fields.accountReason = 'Choose an account reason.';
    if (category === 'payments' && draft.paymentType === undefined && draft.reference.trim() !== '') {
      fields.relatedReference = 'Choose the reference type for this payment reference.';
    }

    let reference: SupportReference | undefined;
    if (category === 'orders' || category === 'exceptional') {
      if (draft.reference.trim() !== '') reference = { type: 'order', value: draft.reference };
    } else if (category === 'payments' && draft.paymentType !== undefined && draft.reference.trim() !== '') {
      reference = { type: draft.paymentType, value: draft.reference };
    }

    try {
      // Use the same length, format and category validation as the repository. The real request ID is assigned at submit.
      const normalized = normalizeSupportCreateRequest({
        requestId: 'validation', category: category ?? 'technical', subject: draft.subject, description: draft.description,
        ...(category === 'account' && accountReason !== undefined ? { accountReason } : {}),
        ...(reference === undefined ? {} : { relatedReference: reference }),
        ...(category === 'exceptional' && draft.complaintReason !== undefined ? { complaint: {
          reason: draft.complaintReason,
          ...(draft.item.trim() === '' ? {} : { itemDescription: draft.item }),
          ...(draft.quantity.trim() === '' ? {} : { quantity: Number(draft.quantity) }),
        } } : {}),
      });
      if (Object.keys(fields).length > 0 || category === undefined) {
        setErrors(fields);
        return;
      }
      if (!canUseSupportCategory(membership, category, category === 'account' ? accountReason : undefined)) {
        setFailure('This category is unavailable for your current store or account.');
        return;
      }
      const result = await submit(normalized, (requestId, signal) => support.create(membership.storeId, {
        ...normalized, requestId,
      }, signal, supportExpectedScope(active)));
      if (result !== undefined) await navigate(`${supportPath}/${encodeURIComponent(result.id)}`, { replace: true, state: { createdSupportRequest: true } });
    } catch (error) {
      if (error instanceof SupportValidationError) {
        setErrors({ ...error.fieldErrors, ...fields });
      } else {
        const kind = isRepositoryError(error) ? error.kind : 'unknown';
        setFailure(kind === 'not_configured' ? 'Support tickets are unavailable in this environment.' :
          kind === 'unauthorised' || kind === 'unauthenticated' || kind === 'not_found' ? 'Request creation is unavailable for your current store or account.' :
            'The request could not be recorded. Your draft is still here. Try submitting it again.');
      }
    }
  }

  return (
    <>
      <SupportPreviewNotice writing />
      {membership.storeStatus !== 'approved' && (
        <div className="notice support-restricted"><Icon name="lock" size={18} /><p><strong>Account and store assistance only.</strong> Use this form for your own account, approval or store status issue.</p></div>
      )}
      <Panel title="Request details" className="support-form-panel">
        <form className="support-form" noValidate autoComplete="off" onSubmit={(event) => { void createRequest(event); }} aria-busy={pending}>
          {failure !== '' || Object.keys(errors).length > 0 ? <SupportFormError>{failure || 'Review the highlighted fields and submit your request again.'}</SupportFormError> : null}
          <div className="support-form-grid">
            <SelectField name="category" label="Category" required value={category ?? ''} disabled={pending} error={errors.category}
              options={[
                ...(categories.length === 1 ? [] : [{ value: '', label: 'Choose a category' }]),
                ...categories.map((value) => ({ value, label: SUPPORT_CATEGORY_LABELS[value] })),
              ]} onChange={(event) => {
                const next = categories.find((value) => value === event.target.value);
                updateDraft({ category: next, accountReason: undefined, paymentType: undefined, complaintReason: undefined, reference: '', item: '', quantity: '' });
              }} />
            {category === 'account' && (
              <SelectField name="account-reason" label="Account reason" required disabled={pending} value={accountReason ?? ''} error={errors.accountReason}
                options={[
                  ...(accountReasons.length === 1 ? [] : [{ value: '', label: 'Choose a reason' }]),
                  ...accountReasons.map((value) => ({ value, label: SUPPORT_ACCOUNT_REASON_LABELS[value] })),
                ]} onChange={(event) => {
                  const reason = accountReasons.find((value) => value === event.target.value);
                  updateDraft({ accountReason: reason });
                }} />
            )}
            {(category === 'orders' || category === 'exceptional') && (
              <TextField name="order-reference" label="Order reference" required={category === 'exceptional'} disabled={pending}
                labelNote={category === 'orders' ? 'optional' : undefined} value={draft.reference} maxLength={SUPPORT_LIMITS.relatedReference}
                error={errors.relatedReference} hint="Use the reference from an order in this store."
                onChange={(event) => { updateDraft({ reference: event.target.value }); }} />
            )}
            {category === 'payments' && (
              <>
                <SelectField name="payment-reference-type" label="Reference type" labelNote="optional" value={draft.paymentType ?? ''}
                  disabled={pending} error={draft.paymentType === undefined ? errors.relatedReference : undefined} options={[
                    { value: '', label: 'Choose a type' }, { value: 'transaction', label: SUPPORT_REFERENCE_LABELS.transaction },
                    { value: 'settlement', label: SUPPORT_REFERENCE_LABELS.settlement },
                  ]} onChange={(event) => {
                    const paymentType = event.target.value;
                    updateDraft({ paymentType: paymentType === 'transaction' || paymentType === 'settlement' ? paymentType : undefined });
                  }} />
                <TextField name="payment-reference" label="Payment reference" labelNote="optional" disabled={pending}
                  value={draft.reference} maxLength={SUPPORT_LIMITS.relatedReference} error={draft.paymentType === undefined ? undefined : errors.relatedReference}
                  hint="Use a transaction or settlement reference from this store."
                  onChange={(event) => { updateDraft({ reference: event.target.value }); }} />
              </>
            )}
            {category === 'exceptional' && (
              <>
                <SelectField name="complaint-reason" label="Complaint reason" required disabled={pending} value={draft.complaintReason ?? ''} error={errors.complaintReason}
                  options={[{ value: '', label: 'Choose a reason' }, ...SUPPORT_COMPLAINT_REASONS.map((value) => ({ value, label: SUPPORT_COMPLAINT_REASON_LABELS[value] }))]}
                  onChange={(event) => {
                    const reason = SUPPORT_COMPLAINT_REASONS.find((value) => value === event.target.value);
                    updateDraft({ complaintReason: reason });
                  }} />
                <TextField name="affected-item" label="Affected item" disabled={pending} value={draft.item}
                  hint="For an order with multiple items, enter the exact product or variant label shown in the order, or a line number such as Line 1."
                  maxLength={SUPPORT_LIMITS.itemDescription} error={errors.itemDescription}
                  onChange={(event) => { updateDraft({ item: event.target.value }); }} />
                <TextField name="quantity" label="Quantity" labelNote="if known" type="number" min={1} max={SUPPORT_LIMITS.quantity} step={1}
                  disabled={pending} value={draft.quantity} error={errors.quantity}
                  onChange={(event) => { updateDraft({ quantity: event.target.value }); }} />
              </>
            )}
          </div>
          {category === 'exceptional' && <p className="support-quiet">This preview records a seller-origin complaint for review. Ticket activity authorizes no refunds, replacements or other remedies.</p>}
          <TextField name="subject" label="Subject" required value={draft.subject} maxLength={SUPPORT_LIMITS.subject} disabled={pending} error={errors.subject}
            onChange={(event) => { updateDraft({ subject: event.target.value }); }} />
          <TextAreaField name="description" label="Description" required value={draft.description} rows={5} maxLength={SUPPORT_LIMITS.description} disabled={pending}
            error={errors.description} hint="Describe what happened and what you expected, using synthetic details."
            onChange={(event) => { updateDraft({ description: event.target.value }); }} />
          <div className="support-actions">
            <Button type="submit" disabled={pending}>{pending ? 'Submitting request…' : 'Submit request'}</Button>
            <ButtonLink to={supportPath} variant="secondary">Cancel</ButtonLink>
          </div>
        </form>
      </Panel>
    </>
  );
}
