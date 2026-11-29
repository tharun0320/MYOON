import { useRef, useState, type SyntheticEvent } from 'react';
import {
  ContactEmailSchema,
  ContactPhoneSchema,
  describeRepositoryError,
  GST_STATES,
  isRepositoryError,
  type SellerStoreDetails,
  type StoreId,
  type StoreProfile,
} from '@myoon/contracts';
import { IS_FIXTURE_BUILD } from '../../../app/config';
import { Button } from '../../../shared/ui/Button';
import { TextAreaField, TextField } from '../../../shared/ui/Field';
import { Icon } from '../../../shared/ui/Icon';
import type { StoreProfileUpdateInput } from '../domain/store-repository';
import { useUpdateProfileMutation } from '../store-queries';
import { StoreBrandingImage } from './StoreBrandingImage';
import { SettingsActions, SettingsDraftGuard, SettingsSection, SettingsStatus } from './StoreSettingsUi';

const FIELD_NAMES = {
  name: 'Store name',
  description: 'Store description',
  address: 'Store address',
  contactEmail: 'Business email',
  contactPhone: 'Business mobile number',
  logoUrl: 'Store logo',
  coverImageUrl: 'Storefront photo',
} as const;
type ProfileField = keyof typeof FIELD_NAMES;
type ProfileValues = Partial<Record<ProfileField, string>>;
type ProfileDraft = { base: StoreProfile; changes: ProfileValues };

function prepareProfileUpdate(saved: StoreProfile, changes: ProfileValues): StoreProfileUpdateInput {
  return {
    expectedRevision: saved.revision,
    name: changes.name?.trim() ?? saved.name,
    address: changes.address?.trim() ?? saved.address,
    ...(changes.description !== undefined && { description: changes.description.trim() || null }),
    ...(changes.contactEmail !== undefined && { contactEmail: changes.contactEmail.trim() || null }),
    ...(changes.contactPhone !== undefined && { contactPhone: changes.contactPhone.trim() || null }),
    ...(changes.logoUrl === '' && { logoUrl: null }),
    ...(changes.coverImageUrl === '' && { coverImageUrl: '' }),
  };
}

function validateProfile(input: StoreProfileUpdateInput): ProfileValues {
  const errors: ProfileValues = {};
  if (!input.name.trim()) errors.name = 'Enter a store name.';
  if (!input.address.trim()) errors.address = 'Enter a store address in Location and contact.';
  if (input.contactEmail && !ContactEmailSchema.safeParse(input.contactEmail).success) {
    errors.contactEmail = 'Enter a valid contact email address.';
  }
  if (input.contactPhone && !ContactPhoneSchema.safeParse(input.contactPhone).success) {
    errors.contactPhone = 'Enter a valid phone number.';
  }
  return errors;
}

export function StoreProfileForm({ details, storeId, section, canEdit, canViewTax, fixture, onReload }: {
  details: SellerStoreDetails;
  storeId: StoreId;
  section: 'profile' | 'location';
  canEdit: boolean;
  canViewTax: boolean;
  fixture: boolean;
  onReload: () => void;
}) {
  const profile = details.profile;
  const update = useUpdateProfileMutation(storeId);
  const [draft, setDraft] = useState<ProfileDraft | null>(null);
  const [errors, setErrors] = useState<ProfileValues>({});
  const [failure, setFailure] = useState<string>();
  const [saved, setSaved] = useState(false);
  const [stale, setStale] = useState(false);
  const saving = useRef(false);
  const busy = update.isPending;
  const disabled = !canEdit || busy;
  const addressRestricted = !fixture && details.taxProfile?.gstRegistered === true;
  const latestAvailable = draft !== null && profile.revision > draft.base.revision;
  const conflict = draft !== null && (stale || (latestAvailable && !busy));
  const state = GST_STATES.find(({ code }) => code === details.taxProfile?.sellerStateCode)?.name;
  const value = (field: ProfileField) => draft?.changes[field] ?? (draft?.base ?? profile)[field] ?? '';

  function change(field: ProfileField, next: string) {
    setErrors((current) => Object.fromEntries(Object.entries(current).filter(([key]) => key !== field)));
    setFailure(undefined);
    setSaved(false);
    setDraft((current) => {
      const base = current?.base ?? profile;
      const changes = Object.fromEntries(Object.entries({ ...current?.changes, [field]: next })
        .filter(([key, edited]) => edited !== (base[key as ProfileField] ?? '')));
      return Object.keys(changes).length ? { base, changes } : null;
    });
  }

  function discard() {
    setDraft(null);
    setErrors({});
    setFailure(undefined);
    setSaved(false);
    setStale(false);
  }

  async function save(useLatest = false) {
    if (!canEdit || saving.current || !draft || (conflict && !(useLatest && latestAvailable))) return;
    const input = prepareProfileUpdate(useLatest ? profile : draft.base, draft.changes);
    const validation = validateProfile(input);
    setErrors(validation);
    setSaved(false);
    setFailure(undefined);
    if (Object.keys(validation).length > 0) return;

    saving.current = true;
    try {
      await update.mutateAsync(input);
      discard();
      setSaved(true);
    } catch (error) {
      if (isRepositoryError(error) && error.code === 'REVISION_MISMATCH') setStale(true);
      else setFailure(isRepositoryError(error) && ['unauthorised', 'unauthenticated', 'unreachable'].includes(error.kind)
        ? describeRepositoryError(error).detail : 'Changes could not be saved. Review your edits and try again.');
    } finally {
      saving.current = false;
    }
  }

  function submit(event: SyntheticEvent) {
    event.preventDefault();
    void save();
  }

  const errorText = failure ?? Object.values(errors).find(Boolean);

  return (
    <form className="settings-form" noValidate onSubmit={submit} data-testid="store-profile-form">
      <SettingsDraftGuard dirty={draft !== null} busy={busy} />
      {section === 'profile' ? (
        <>
          <SettingsSection title="Store profile" description="The name and description customers see on your storefront.">
            <div className="settings-grid">
              <TextField label="Store name" required maxLength={120} value={value('name')} error={errors.name} disabled={disabled}
                onChange={(event) => { change('name', event.target.value); }} />
              <div className="settings-value">
                <span>Store category</span>
                <strong>{profile.categoryLabel || 'Not provided'}</strong>
                {profile.fashionGroups.length > 0 && <p>{profile.fashionGroups.join(', ')}</p>}
              </div>
              <div className="settings-grid__full">
                <TextAreaField label="Store description" rows={3} maxLength={2000} value={value('description')} disabled={disabled}
                  onChange={(event) => { change('description', event.target.value); }} />
              </div>
            </div>
          </SettingsSection>
          <SettingsSection title="Store branding" description={fixture
            ? 'Selected images stay in this tab. Save changes records removals in this preview.'
            : 'The images shown on your storefront. Image storage is unavailable.'}>
            <div className="settings-media-grid">
              <StoreBrandingImage title="Store logo" slot="logo" savedUrl={value('logoUrl')} canEdit={canEdit && fixture}
                disabled={disabled} onRemove={() => { change('logoUrl', ''); }} />
              <StoreBrandingImage title="Storefront photo" slot="storefront" savedUrl={value('coverImageUrl')} canEdit={canEdit && fixture}
                disabled={disabled} onRemove={() => { change('coverImageUrl', ''); }} />
            </div>
          </SettingsSection>
        </>
      ) : (
        <>
          <SettingsSection title="Store location" description="The physical address used for delivery.">
            <div className="settings-fields">
              <TextAreaField label="Store address" required rows={2} maxLength={240} value={value('address')} error={errors.address}
                disabled={disabled || addressRestricted} onChange={(event) => {
                  if (!addressRestricted) change('address', event.target.value);
                }} />
              {canViewTax && details.taxProfile?.gstRegistered && state && (
                <div className="settings-value"><span>GST registration state</span><strong>{state}</strong></div>
              )}
              <div className="settings-value">
                <span>Location verification</span>
                <SettingsStatus tone={profile.locationVerified ? 'ok' : 'muted'}>
                  {profile.locationVerified ? 'Verified' : 'Verification pending'}{IS_FIXTURE_BUILD && fixture && ' (sample data)'}
                </SettingsStatus>
              </div>
              <div className="store-alert store-alert--info" role="note">
                <Icon name="info" size={17} />
                <span>{addressRestricted
                  ? 'Contact MYOON support to update the address for your registered state.'
                  : 'Map pinning is unavailable. For GST-registered stores, keep the address within the registered state.'}</span>
              </div>
              {draft?.changes.address !== undefined && draft.changes.address.trim() !== draft.base.address.trim() && (
                <div className="store-alert store-alert--warning" role="status" data-testid="address-change-warning">
                  Changing the address clears its location verification. MYOON must verify the new location for delivery quotes.
                </div>
              )}
            </div>
          </SettingsSection>
          <SettingsSection title="Business contact">
            <div className="settings-grid">
              <TextField label="Business email" type="email" autoComplete="email" labelNote="optional" value={value('contactEmail')}
                error={errors.contactEmail} disabled={disabled} onChange={(event) => { change('contactEmail', event.target.value); }} />
              <TextField label="Business mobile number" type="tel" autoComplete="tel" labelNote="optional" value={value('contactPhone')}
                error={errors.contactPhone} disabled={disabled} onChange={(event) => { change('contactPhone', event.target.value); }} />
            </div>
          </SettingsSection>
        </>
      )}
      {errorText && <div className="store-alert store-alert--danger settings-feedback" role="alert" data-testid="profile-error-msg">{errorText}</div>}
      {saved && (
        <div className="store-alert store-alert--info settings-feedback" role="status" data-testid="profile-success-msg">
          {fixture ? 'Changes saved in this preview.' : 'Changes saved.'}
        </div>
      )}
      {conflict && (
        <div className="store-alert store-alert--warning settings-feedback settings-feedback--stack" role="alert" data-testid="profile-conflict-alert">
          <strong>Settings changed elsewhere.</strong>
          <span>{latestAvailable
            ? 'Review the latest saved values before applying your edits.'
            : 'Your edits are still here. Reload the latest profile before retrying.'}</span>
          {latestAvailable && (
            <ul>
              {(Object.keys(draft.changes) as ProfileField[]).map((field) => (
                <li key={field}>{FIELD_NAMES[field]} · {field === 'logoUrl' || field === 'coverImageUrl'
                  ? (profile[field] ? 'Image set' : 'No image')
                  : (profile[field] || 'Not provided')}</li>
              ))}
            </ul>
          )}
          <div className="settings-inline-actions">
            <Button variant="secondary" data-testid="load-latest-profile-btn" disabled={busy || !latestAvailable} onClick={discard}>Use saved values</Button>
            {latestAvailable && <Button data-testid="retry-profile-conflict-btn" disabled={busy} onClick={() => void save(true)}>Apply my edits</Button>}
            {!latestAvailable && (
              <Button variant="secondary" disabled={busy} onClick={onReload}>
                Reload saved profile
              </Button>
            )}
          </div>
        </div>
      )}
      {canEdit && <SettingsActions dirty={draft !== null} busy={busy} blocked={conflict} onDiscard={discard} testId="save-profile-btn" />}
    </form>
  );
}
