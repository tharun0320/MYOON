import { useState } from 'react';
import { Link } from 'react-router';
import { useRepositories } from '../../../app/repositories';
import { Button, ButtonLink } from '../../../shared/ui/Button';
import { DataTable, type Column } from '../../../shared/ui/DataTable';
import { SelectField, TextField } from '../../../shared/ui/Field';
import { Icon } from '../../../shared/ui/Icon';
import { PageHeader } from '../../../shared/ui/PageHeader';
import { Panel } from '../../../shared/ui/Panel';
import { EmptyState, LoadingState } from '../../../shared/ui/States';
import { useActiveStore } from '../../stores/active-store';
import { allowedSupportCategories, canReadHelp, canViewSupport } from '../domain/support-access';
import {
  SUPPORT_CATEGORY_LABELS, SUPPORT_LIMITS, SUPPORT_REFERENCE_LABELS, SUPPORT_STATUSES, SUPPORT_STATUS_LABELS,
  type SupportCategory, type SupportStatus, type SupportTicketSummary,
} from '../domain/support-types';
import { useSupportScopeKey, useSupportTickets } from '../support-queries';
import { HelpCenter } from './HelpCenter';
import { SupportDate, SupportPreviewNotice, SupportReadError, SupportStatusDot } from './SupportFeedback';
import './support.css';

export function SupportPage() {
  const { membership, basePath } = useActiveStore();
  const scope = useSupportScopeKey();
  const { mode } = useRepositories();
  if (!canReadHelp(membership)) {
    return <><PageHeader title="Help & support" /><EmptyState icon="lock" title="Help & Support is unavailable" /></>;
  }
  const available = mode === 'fixtures' && canViewSupport(membership);
  const supportPath = `${basePath}/support`;

  return (
    <div className="support-page" key={scope}>
      <PageHeader title="Help & support" lede="Find answers, report issues and get assistance with your MYOON store."
        actions={available ? <ButtonLink to={`${supportPath}/new`}><Icon name="plus" size={18} />Create a support request</ButtonLink> : undefined} />
      <HelpCenter />
      <Panel title="My support tickets" className="support-tickets-panel">
        {available ? (
          <>
            <SupportPreviewNotice />
            {membership.storeStatus !== 'approved' && (
              <div className="notice support-restricted"><Icon name="lock" size={18} /><p><strong>Account and store assistance only.</strong> Your own account and store lifecycle tickets are available for this store.</p></div>
            )}
            <SupportTickets supportPath={supportPath} />
          </>
        ) : mode !== 'fixtures' ? (
          <p className="support-quiet">Support tickets are unavailable in this environment.</p>
        ) : (
          <p className="support-quiet">Your role can use the Help Center. Ticket access is unavailable for your role or store status.</p>
        )}
      </Panel>
      <Panel title="Contact MYOON support" className="support-contact">
        <p>Seller support contact details are currently unavailable.</p>
      </Panel>
    </div>
  );
}

function SupportTickets({ supportPath }: { supportPath: string }) {
  const { membership } = useActiveStore();
  const categories = allowedSupportCategories(membership);
  const [search, setSearch] = useState('');
  const [status, setStatus] = useState<SupportStatus>();
  const [category, setCategory] = useState<SupportCategory>();
  const [page, setPage] = useState(1);
  const query = useSupportTickets({ search, page, ...(status === undefined ? {} : { status }), ...(category === undefined ? {} : { category }) });
  const filtered = search.trim() !== '' || status !== undefined || category !== undefined;

  function clearFilters() {
    setSearch('');
    setStatus(undefined);
    setCategory(undefined);
    setPage(1);
  }

  const columns: Column<SupportTicketSummary>[] = [
    { key: 'ticket', header: 'Ticket', primary: true, render: (row) => (
      <div>
        <Link to={`${supportPath}/${encodeURIComponent(row.id)}`} className="support-ticket-link"><strong>{row.subject}</strong><span>{row.reference}</span></Link>
        {row.relatedReference !== undefined && <div className="support-table-reference">{SUPPORT_REFERENCE_LABELS[row.relatedReference.type]} {row.relatedReference.value}</div>}
      </div>
    ) },
    { key: 'category', header: 'Category', render: (row) => SUPPORT_CATEGORY_LABELS[row.category] },
    { key: 'status', header: 'Status', render: (row) => <SupportStatusDot status={row.status} /> },
    { key: 'created', header: 'Created', render: (row) => <SupportDate value={row.createdAt} /> },
    { key: 'updated', header: 'Last updated', render: (row) => <SupportDate value={row.updatedAt} /> },
  ];

  const rows = query.data?.items.filter((row) => row.storeId === membership.storeId && categories.includes(row.category)) ?? [];
  return (
    <div className="support-tickets">
      <div className="support-ticket-filters" role="group" aria-label="Ticket filters">
        <TextField type="search" label="Search tickets" placeholder="Subject or ticket reference" autoComplete="off" maxLength={SUPPORT_LIMITS.search}
          value={search} onChange={(event) => { setSearch(event.target.value); setPage(1); }} />
        <SelectField label="Status" value={status ?? ''} options={[
          { value: '', label: 'All statuses' }, ...SUPPORT_STATUSES.map((value) => ({ value, label: SUPPORT_STATUS_LABELS[value] })),
        ]} onChange={(event) => { setStatus(SUPPORT_STATUSES.find((value) => value === event.target.value)); setPage(1); }} />
        {categories.length > 1 && (
          <SelectField label="Category" value={category ?? ''} options={[
            { value: '', label: 'All categories' }, ...categories.map((value) => ({ value, label: SUPPORT_CATEGORY_LABELS[value] })),
          ]} onChange={(event) => { setCategory(categories.find((value) => value === event.target.value)); setPage(1); }} />
        )}
        {filtered && <Button size="sm" variant="ghost" onClick={clearFilters}>Clear filters</Button>}
      </div>
      {query.isError ? <SupportReadError error={query.error} onRetry={() => { void query.refetch(); }} /> :
        query.data === undefined ? <LoadingState label="Loading support tickets" /> :
          rows.length === 0 ? <EmptyState title={filtered ? 'No matching tickets' : 'No support tickets yet'}
            detail={<p>{filtered ? 'Try a different search or change the filters.' : 'Requests for this store will appear here as they are recorded.'}</p>}
            actions={page > 1 ? <Button size="sm" variant="secondary" onClick={() => { setPage(1); }}>Return to first page</Button> : undefined} /> : (
            <>
              <DataTable caption="Support tickets for this store" rows={rows} columns={columns} rowKey={(row) => row.id} />
              {query.data.total > query.data.pageSize && (
                <div className="support-pagination" aria-label="Ticket pages" role="group">
                  <p role="status">Page {query.data.page} of {Math.ceil(query.data.total / query.data.pageSize)}</p>
                  <Button size="sm" variant="secondary" disabled={page === 1} onClick={() => { setPage(page - 1); }}>Previous</Button>
                  <Button size="sm" variant="secondary" disabled={page * query.data.pageSize >= query.data.total} onClick={() => { setPage(page + 1); }}>Next</Button>
                </div>
              )}
            </>
          )}
    </div>
  );
}
