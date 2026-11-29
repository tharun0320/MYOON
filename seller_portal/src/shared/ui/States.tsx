import type { ReactNode } from 'react';
import { describeRepositoryError, isRepositoryError, RepositoryError } from '@myoon/contracts';
import { Button, ButtonLink } from './Button';
import { Icon, type IconName } from './Icon';

interface StateProps {
  icon: IconName;
  title: string;
  detail?: ReactNode;
  actions?: ReactNode;
  tone?: 'neutral' | 'error' | 'denied';
  center?: boolean;
  role?: 'alert' | 'status';
}

function StateBlock({ icon, title, detail, actions, tone = 'neutral', center = false, role }: StateProps) {
  return (
    <div
      className={['state', tone !== 'neutral' ? `state--${tone}` : '', center ? 'state--center' : ''].filter(Boolean).join(' ')}
      role={role}
    >
      <span className="state__icon">
        <Icon name={icon} size={22} />
      </span>
      <p className="state__title">{title}</p>
      {detail !== undefined ? <div className="state__detail">{detail}</div> : null}
      {actions !== undefined ? <div className="state__actions">{actions}</div> : null}
    </div>
  );
}

/** Content-shaped skeleton. `lines` controls height; the label is for screen readers. */
export function LoadingState({ label = 'Loading', lines = 3 }: { label?: string; lines?: number }) {
  return (
    <div role="status" aria-live="polite" className="state" style={{ width: '100%', maxWidth: 'none' }}>
      <span className="visually-hidden">{label}</span>
      {Array.from({ length: lines }, (_, index) => (
        <span key={index} className="skeleton" style={{ height: 14, width: `${String(92 - index * 17)}%` }} />
      ))}
    </div>
  );
}

export function EmptyState({ title, detail, actions, icon = 'inbox' }: { title: string; detail?: ReactNode; actions?: ReactNode; icon?: IconName }) {
  return <StateBlock icon={icon} title={title} detail={detail} actions={actions} role="status" />;
}

export function ErrorState({ error, onRetry, center }: { error: unknown; onRetry?: () => void; center?: boolean }) {
  const repositoryError = isRepositoryError(error) ? error : new RepositoryError('unknown', 'Unexpected error', { cause: error });
  const { title, detail } = describeRepositoryError(repositoryError);
  return (
    <StateBlock
      icon="alert"
      tone="error"
      role="alert"
      center={center ?? false}
      title={title}
      detail={
        <>
          <p>{detail}</p>
          <p>Figures on this screen may be out of date until it loads again.</p>
        </>
      }
      actions={
        onRetry !== undefined ? (
          <Button variant="secondary" size="sm" onClick={onRetry}>
            <Icon name="refresh" size={16} />
            Try again
          </Button>
        ) : undefined
      }
    />
  );
}

export function PermissionDeniedState({ what, storePath }: { what: string; storePath?: string }) {
  return (
    <StateBlock
      icon="lock"
      tone="denied"
      role="alert"
      title={`Your role cannot open ${what}`}
      detail={
        <p>
          Ask the store owner to change your role if you need this. MYOON checks your role again on the server for every action, so
          changing what this page shows does not change what you can do.
        </p>
      }
      actions={
        storePath !== undefined ? (
          <ButtonLink to={storePath} variant="secondary" size="sm">
            Back to dashboard
          </ButtonLink>
        ) : undefined
      }
    />
  );
}

export function AuthRequiredState({ returnTo }: { returnTo?: string }) {
  const search = returnTo !== undefined ? `?returnTo=${encodeURIComponent(returnTo)}` : '';
  return (
    <StateBlock
      icon="lock"
      center
      role="alert"
      title="Sign in to open the seller portal"
      detail={<p>This page belongs to a store account. Sign in with the account your store is registered to.</p>}
      actions={
        <ButtonLink to={`/sign-in${search}`} variant="primary">
          Go to sign-in
        </ButtonLink>
      }
    />
  );
}
