import { useRepositories } from '../../../app/repositories';

/**
 * States plainly that orders and actions are simulated, so nothing looks like a live order system.
 * Fixture builds only: left out of release builds entirely, and hidden without the fixture backend.
 */
export function OrdersFixtureNote() {
  const { mode } = useRepositories();
  if (import.meta.env.PROD && import.meta.env.MODE !== 'fixtures') return null;
  if (mode !== 'fixtures') return null;
  return (
    <div className="sim-note">
      <p>
        <strong>Synthetic orders:</strong> every order and action here is simulated in this browser tab. The MYOON
        Orders backend is written but not deployed, so nothing reaches customers, riders or payments.
      </p>
    </div>
  );
}
