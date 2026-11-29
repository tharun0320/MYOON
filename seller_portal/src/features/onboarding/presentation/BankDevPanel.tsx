import type { FixtureControls } from '../../../app/repositories';

/**
 * Synthetic bank details for Screen 5's fixture preview. Rendered only with the fixture
 * backend, and the build-time check below is false in a release build, so none of this ships.
 */
export function BankDevPanel({ values }: { values: FixtureControls['bankDetails'] }) {
  if (import.meta.env.PROD && import.meta.env.MODE !== 'fixtures') return null;
  return (
    <aside className="bt-dev" aria-label="Development bank test values">
      <details>
        <summary>Development only: test values</summary>
        <ul>
          <li>
            Synthetic account number: <code>{values.sampleAccountNumber}</code> (must start with 000000).
          </li>
          <li>
            Synthetic IFSC: <code>{values.sampleIfsc}</code> (bank code ZZZZ is not a real bank).
          </li>
          <li>Real bank details are refused. These stay in this tab&rsquo;s memory and are forgotten on reload.</li>
        </ul>
      </details>
    </aside>
  );
}
