import { useRef } from 'react';
import type { FixturePersonaInfo } from '../../../app/repositories';
import { Icon } from '../../../shared/ui/Icon';
import { ErrorState } from '../../../shared/ui/States';

interface SignInDevPanelProps {
  readonly personas: readonly FixturePersonaInfo[];
  readonly isPending: boolean;
  readonly isError: boolean;
  readonly error: unknown;
  onSelectPersona: (personaId: string) => void;
}

/**
 * Fixture-only synthetic account switcher for `/sign-in`. Rendered outside the
 * authentication card and starts collapsed (`<details>`) so the seller-facing
 * login screen matches production cleanly while keeping all preview personas
 * one click away in development/fixture builds.
 */
export function SignInDevPanel({ personas, isPending, isError, error, onSelectPersona }: SignInDevPanelProps) {
  const detailsRef = useRef<HTMLDetailsElement>(null);
  const summaryRef = useRef<HTMLElement>(null);

  if (import.meta.env.PROD && import.meta.env.MODE !== 'fixtures') return null;

  return (
    <aside className="reg-dev signin-dev" aria-label="Fixture preview accounts">
      <details
        ref={detailsRef}
        onKeyDown={(event) => {
          if (event.key === 'Escape' && detailsRef.current?.open === true) {
            event.preventDefault();
            detailsRef.current.open = false;
            summaryRef.current?.focus();
          }
        }}
      >
        <summary ref={summaryRef} className="signin-dev__summary">
          <Icon name="flask" size={16} />
          <span>Open fixture preview</span>
        </summary>
        <div className="signin-dev__body">
          <p className="signin-dev__note">
            Synthetic accounts for reviewing the portal. They are not real users and do not sign in to MYOON.
          </p>
          {isError ? <ErrorState error={error} /> : null}
          <div className="signin-dev__scroll" tabIndex={0} role="region" aria-label="Synthetic preview accounts">
            <ul className="signin-persona-list">
              {personas.map((persona) => (
                <li key={persona.id}>
                  <button
                    type="button"
                    className="signin-persona"
                    disabled={isPending}
                    onClick={() => {
                      onSelectPersona(persona.id);
                    }}
                  >
                    <span className="signin-persona__label">Preview as: {persona.label}</span>
                    <span className="signin-persona__desc">{persona.description}</span>
                    <Icon name="chevronRight" size={18} className="signin-persona__chev" />
                  </button>
                </li>
              ))}
            </ul>
          </div>
        </div>
      </details>
    </aside>
  );
}
