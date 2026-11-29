import type { ReactNode } from 'react';
import { Icon, type IconName } from './Icon';
import { Button, Status } from './ui';

export interface SummaryRow {
  label: string;
  value: ReactNode;
}

export function ReviewSummary({ title, icon, rows, onEdit, editId, incomplete, children }: { title: string; icon: IconName; rows: SummaryRow[]; onEdit?: () => void; editId?: string; incomplete?: boolean; children?: ReactNode }) {
  return (
    <section className={incomplete ? 'summary is-incomplete' : 'summary'}>
      <div className="summary__head">
        <span className="summary__icon">
          <Icon name={icon} size={20} />
        </span>
        <h3 className="summary__title">{title}</h3>
        {incomplete ? <Status tone="danger">Needs details</Status> : null}
        {onEdit ? (
          <Button variant="link" size="sm" onClick={onEdit} id={editId}>
            Edit<span className="sr-only"> {title}</span>
          </Button>
        ) : null}
      </div>
      <dl className="summary__rows">
        {rows.map((r) => (
          <div className="summary__row" key={r.label}>
            <dt>{r.label}</dt>
            <dd>{r.value}</dd>
          </div>
        ))}
      </dl>
      {children}
    </section>
  );
}
