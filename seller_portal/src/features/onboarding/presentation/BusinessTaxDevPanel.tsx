import type { FixtureControls } from '../../../app/repositories';

/**
 * Synthetic values for Screen 2's fixture preview. Rendered only with the fixture backend, and
 * the build-time check below is false in a release build, so none of this text ships there.
 */
export function BusinessTaxDevPanel({ values }: { values: FixtureControls['taxIdentity'] }) {
  if (import.meta.env.PROD && import.meta.env.MODE !== 'fixtures') return null;
  return (
    <aside className="bt-dev" aria-label="Development test values">
      <details>
        <summary>Development only: test values</summary>
        <ul>
          <li>
            Synthetic GSTIN: <code>{values.sampleGstin}</code> (Tamil Nadu).
          </li>
          <li>
            Synthetic PAN: <code>{values.samplePan}</code>. Only PANs with Z as the fourth letter are accepted, so a real
            PAN is never kept.
          </li>
          <li>
            Synthetic Enrolment ID: <code>{values.sampleEnrolmentId}</code> (must start with TEST).
          </li>
          <li>PAN details stay in this tab&rsquo;s memory and are forgotten on reload.</li>
        </ul>
      </details>
    </aside>
  );
}
