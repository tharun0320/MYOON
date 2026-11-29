import type { ReactNode } from 'react';
import { Icon, type IconName } from './Icon';
import { Button } from './ui';

interface ChecklistItemProps {
  icon: IconName;
  title: string;
  description: ReactNode;
  state: 'done' | 'ready' | 'locked';
  stateLabel: string;
  actionLabel?: string;
  onAction?: () => void;
  expanded?: boolean;
  /** What a real version of this action would need. Always shown, so the preview stays honest. */
  requires: string;
  children?: ReactNode;
}

export function ChecklistItem({ icon, title, description, state, stateLabel, actionLabel, onAction, expanded, requires, children }: ChecklistItemProps) {
  return (
    <li className={`checkitem is-${state}`}>
      <span className="checkitem__mark" aria-hidden="true">
        <Icon name={state === 'done' ? 'check' : state === 'locked' ? 'lock' : icon} size={18} />
      </span>
      <div className="checkitem__body">
        <div className="checkitem__head">
          <h3 className="checkitem__title">{title}</h3>
          <span className="checkitem__state">{stateLabel}</span>
        </div>
        <p className="checkitem__desc">{description}</p>
        <p className="checkitem__requires">
          <Icon name="lock" size={14} />
          <span>{requires}</span>
        </p>
        {actionLabel && onAction ? (
          <Button variant="secondary" size="sm" onClick={onAction} aria-expanded={expanded} disabled={state === 'locked'}>
            {actionLabel}
          </Button>
        ) : null}
        {expanded ? <div className="checkitem__panel">{children}</div> : null}
      </div>
    </li>
  );
}
