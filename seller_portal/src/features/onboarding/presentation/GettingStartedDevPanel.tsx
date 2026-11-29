import type { FixtureControls } from '../../../app/repositories';
import { useStartFixtureSession } from '../../auth/session-queries';

/**
 * Screen 7's fixture preview: signs in as another synthetic persona so each application status
 * can be seen. It changes no application; each persona already has its own seeded record.
 * Rendered only with the fixture backend; the build-time check is false in a release build.
 */
export function GettingStartedDevPanel({ personas }: { personas: FixtureControls['personas'] }) {
  const start = useStartFixtureSession('/onboarding/status');
  if (import.meta.env.PROD && import.meta.env.MODE !== 'fixtures') return null;
  return (
    <aside className="bt-dev" aria-label="Development status preview">
      <details>
        <summary>Development only: preview another status</summary>
        <ul className="gs-dev">
          {personas.map((persona) => (
            <li key={persona.id}>
              <button
                type="button"
                className="bt-link"
                disabled={start.isPending}
                onClick={() => {
                  start.mutate(persona.id);
                }}
              >
                {persona.label}
              </button>
            </li>
          ))}
        </ul>
      </details>
    </aside>
  );
}
