import type { ReactNode } from 'react';

export function PageHeader({ title, lede, actions }: { title: string; lede?: ReactNode; actions?: ReactNode }) {
  return (
    <header className="page-head">
      <div>
        <h1 className="page-head__title">{title}</h1>
        {lede !== undefined ? <p className="page-head__lede">{lede}</p> : null}
      </div>
      {actions !== undefined ? <div>{actions}</div> : null}
    </header>
  );
}
