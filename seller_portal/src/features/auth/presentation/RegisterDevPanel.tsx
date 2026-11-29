import type { FixtureControls } from '../../../app/repositories';

/**
 * Test codes for the simulated registration. Rendered by RegisterPage only when the fixture
 * repositories are active (`fixtureControls` is null with a real backend), so a build that
 * talks to Supabase never contains this panel's values. It sits outside the page layout and
 * starts collapsed, so the seller-facing screen looks the same with or without it.
 */
export function RegisterDevPanel({ registration }: { registration: FixtureControls['registration'] }) {
  if (import.meta.env.PROD && import.meta.env.MODE !== 'fixtures') return null;
  return (
    <aside className="reg-dev" aria-label="Development test codes">
      <details>
        <summary>Development only: test codes</summary>
        <ul>
          <li>
            No SMS is sent and no account is created. Use OTP <code>{registration.otp}</code>.
          </li>
          <li>
            <code>{registration.expiredOtp}</code> acts as an expired OTP.
          </li>
          <li>
            No email is sent. Use email code <code>{registration.emailCode}</code>; <code>{registration.expiredOtp}</code>{' '}
            acts as an expired one.
          </li>
          <li>
            A number ending in {registration.existingNumberEndings.map((ending, index) => (
              <span key={ending}>
                {index > 0 ? ' or ' : null}
                <code>{ending}</code>
              </span>
            ))}{' '}
            acts as an existing seller.
          </li>
        </ul>
      </details>
    </aside>
  );
}
