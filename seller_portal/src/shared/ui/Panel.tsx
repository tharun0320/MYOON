import type { HTMLAttributes, ReactNode } from 'react';
import { useId } from 'react';

interface PanelProps extends Omit<HTMLAttributes<HTMLElement>, 'title'> {
  title?: ReactNode;
  aside?: ReactNode;
  footer?: ReactNode;
  children: ReactNode;
  bodyClassName?: string;
}

/** Reusable card surface. Renders a labelled <section> when it has a title. */
export function Panel({ title, aside, footer, children, className, bodyClassName, ...rest }: PanelProps) {
  const headingId = useId();
  const hasTitle = title !== undefined;
  return (
    <section
      className={['panel', className].filter(Boolean).join(' ')}
      aria-labelledby={hasTitle ? headingId : undefined}
      {...rest}
    >
      {hasTitle || aside !== undefined ? (
        <div className="panel__head">
          {hasTitle ? (
            <h2 className="panel__title" id={headingId}>
              {title}
            </h2>
          ) : (
            <span />
          )}
          {aside !== undefined ? <div className="panel__aside">{aside}</div> : null}
        </div>
      ) : null}
      <div className={['panel__body', bodyClassName].filter(Boolean).join(' ')}>{children}</div>
      {footer !== undefined ? <div className="panel__foot">{footer}</div> : null}
    </section>
  );
}
