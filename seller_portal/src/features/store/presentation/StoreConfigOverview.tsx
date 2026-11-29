import { formatPaise, GST_STATES, paise, type StoreDeliveryPolicySummary, type StoreTaxProfileSummary } from '@myoon/contracts';
import { IS_FIXTURE_BUILD } from '../../../app/config';
import { Icon } from '../../../shared/ui/Icon';
import { SettingsSection, SettingsStatus } from './StoreSettingsUi';

const TAX_STATUS = {
  verified: { label: 'Verified', tone: 'ok' },
  unverified: { label: 'Unverified', tone: 'warning' },
  suspended: { label: 'Suspended', tone: 'danger' },
  rejected: { label: 'Rejected', tone: 'danger' },
} as const;

const TAXPAYER_TYPES = {
  regular: 'Regular',
  composition: 'Composition',
  unregistered: 'Unregistered',
  sez: 'Special economic zone',
} as const;

function amount(value: number | null) {
  return value === null ? 'Not set' : formatPaise(paise(value));
}

export function StoreDeliveryPolicy({ policy }: { policy: StoreDeliveryPolicySummary | null }) {
  return (
    <SettingsSection title="Delivery policy" description="MYOON manages delivery coverage and fees.">
      <div data-testid="delivery-policy-card">
        {policy === null ? <p className="settings-hint">Delivery policy is unavailable.</p> : (
          <dl className="settings-summary">
            <div><dt>Policy status</dt><dd>
              {policy.status === 'ACTIVE' && <SettingsStatus tone="ok">Active</SettingsStatus>}
              {policy.status === 'UNCONFIGURED' && <SettingsStatus tone="muted">Awaiting setup</SettingsStatus>}
              {policy.status === 'SUSPENDED' && <SettingsStatus tone="danger">Suspended</SettingsStatus>}
              {policy.approvalNotes && <span className="settings-hint">{policy.approvalNotes}</span>}
            </dd></div>
            <div><dt>Serviceable PIN codes</dt><dd>{policy.serviceablePincodesCount}</dd></div>
            <div><dt>Base delivery fee</dt><dd>{amount(policy.baseFeePaise)}</dd></div>
            <div><dt>Minimum order</dt><dd>{amount(policy.minOrderPaise)}</dd></div>
            <div><dt>Free delivery threshold</dt><dd>{amount(policy.freeDeliveryThresholdPaise)}</dd></div>
          </dl>
        )}
      </div>
    </SettingsSection>
  );
}

export function StoreBusinessAndTax({ profile, fixture }: { profile: StoreTaxProfileSummary | null; fixture: boolean }) {
  const status = profile ? TAX_STATUS[profile.verificationStatus] : null;
  const gstin = profile?.gstin;
  // A GSTIN embeds a PAN. Show only the state prefix and final three characters.
  const maskedGstin = gstin && /^\d{2}[A-Z0-9]{13}$/i.test(gstin) ? `${gstin.slice(0, 2)}••••••••••${gstin.slice(-3)}` : 'Not provided';
  const state = GST_STATES.find(({ code }) => code === profile?.sellerStateCode)?.name;

  return (
    <SettingsSection title="Business and tax" description="Your registered business details are managed by MYOON.">
      <div data-testid="tax-profile-card" className="settings-fields">
        {profile === null || status === null ? <p className="settings-hint">Business and tax details are unavailable for this store.</p> : (
          <dl className="settings-summary">
            <div><dt>Legal business name</dt><dd>{profile.legalName}<span className="settings-hint">The registered entity used for business and tax.</span></dd></div>
            <div><dt>GST registration</dt><dd>{profile.gstRegistered ? 'Registered' : 'Not registered'}</dd></div>
            {profile.gstRegistered && <div><dt>GSTIN</dt><dd>{maskedGstin}</dd></div>}
            <div><dt>Taxpayer type</dt><dd>{TAXPAYER_TYPES[profile.taxpayerType]}</dd></div>
            <div><dt>Registration state</dt><dd>{state ?? 'Not provided'}</dd></div>
            <div><dt>Verification status</dt><dd><SettingsStatus tone={status.tone}>
              {status.label}{IS_FIXTURE_BUILD && fixture && ' (sample data)'}
            </SettingsStatus></dd></div>
          </dl>
        )}
        <div className="store-alert store-alert--info" role="note">
          <Icon name="lock" size={17} />
          <span>Contact MYOON support to request a correction to registered business information.</span>
        </div>
      </div>
    </SettingsSection>
  );
}
