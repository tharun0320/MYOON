import { useRepositories } from '../../../app/repositories';

/**
 * Says plainly that applications and reviews are simulated, so nothing looks like a live sign-up.
 * Fixture builds only: the first check is false at build time in a release build, so this text
 * is not in its output at all; the second hides it whenever the fixture backend is not active.
 */
export function ApplicationFixtureNote() {
  const { mode } = useRepositories();
  if (import.meta.env.PROD && import.meta.env.MODE !== 'fixtures') return null;
  if (mode !== 'fixtures') return null;
  return (
    <div className="sim-note">
      <p>
        <strong>Fixture preview:</strong> this application is stored in this browser tab only. No MYOON reviewer sees
        it, nothing is uploaded or verified, and no account, store or team membership is created.
      </p>
    </div>
  );
}
