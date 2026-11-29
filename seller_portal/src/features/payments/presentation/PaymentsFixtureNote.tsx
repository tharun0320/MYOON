import { useRepositories } from '../../../app/repositories';

/**
 * Discloses plainly that finance records and statements are synthetic browser
 * demonstrations and no commission policy, gateway payout, or bank transfer is active.
 * Left out of non-fixture release builds entirely.
 */
export function PaymentsFixtureNote() {
  const { mode } = useRepositories();
  if (import.meta.env.PROD && import.meta.env.MODE !== 'fixtures') return null;
  if (mode !== 'fixtures') return null;
  return (
    <div className="sim-note" data-testid="payments-fixture-note">
      <p>
        <strong>Preview ledger:</strong> these transactions and statement groupings are derived in this browser from
        preview order records. No payout, bank transfer or commission calculation is active, and unapproved fee rules
        remain shown as Pending MYOON policy.
      </p>
    </div>
  );
}
