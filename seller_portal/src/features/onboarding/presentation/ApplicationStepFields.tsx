import { useId } from 'react';
import {
  BUSINESS_TYPES,
  GST_STATES,
  PLACEHOLDER_TONE_COUNT,
  STORE_ADDRESS_MAX,
  STORE_FASHION_GROUPS,
  TAXPAYER_TYPES,
  formatStoreAddress,
  type ApplicationContent,
  type ApplicationField,
  type BusinessType,
} from '@myoon/contracts';
import { SelectField, TextAreaField, TextField } from '../../../shared/ui/Field';
import { BUSINESS_TYPE_LABELS, FASHION_GROUP_LABELS, FIELD_LABELS, TAXPAYER_LABELS } from './application-labels';

export type FieldErrors = Partial<Record<ApplicationField, string>>;

export interface StepProps {
  content: ApplicationContent;
  errors: FieldErrors;
  onChange: (patch: Partial<ApplicationContent>) => void;
}


function FieldsetError({ id, message }: { id: string; message: string | undefined }) {
  return message === undefined ? null : (
    <p className="field__error" id={id}>
      {message}
    </p>
  );
}

export function BoutiqueStep({ content, errors, onChange }: StepProps) {
  const groupsErrorId = useId();
  return (
    <div className="apply-fields">
      <TextField
        name="storeName"
        label={FIELD_LABELS.storeName}
        value={content.storeName}
        maxLength={120}
        autoComplete="organization"
        error={errors.storeName}
        hint="Customers see this name on MYOON."
        onChange={(event) => {
          onChange({ storeName: event.target.value });
        }}
      />
      <TextField
        name="categoryLabel"
        label={FIELD_LABELS.categoryLabel}
        value={content.categoryLabel}
        maxLength={80}
        error={errors.categoryLabel}
        hint="A short phrase, such as “Handloom sarees” or “Bridal blouses”."
        onChange={(event) => {
          onChange({ categoryLabel: event.target.value });
        }}
      />
      <fieldset className="apply-choices" aria-describedby={errors.fashionGroups !== undefined ? groupsErrorId : undefined}>
        <legend className="field__label">{FIELD_LABELS.fashionGroups}</legend>
        <div className="apply-choices__grid">
          {STORE_FASHION_GROUPS.map((group) => (
            <label key={group} className="apply-choice">
              <input
                type="checkbox"
                name="fashionGroups"
                checked={content.fashionGroups.includes(group)}
                onChange={(event) => {
                  onChange({
                    fashionGroups: event.target.checked
                      ? [...content.fashionGroups, group]
                      : content.fashionGroups.filter((g) => g !== group),
                  });
                }}
              />
              <span>{FASHION_GROUP_LABELS[group]}</span>
            </label>
          ))}
        </div>
        <FieldsetError id={groupsErrorId} message={errors.fashionGroups} />
      </fieldset>
      <TextAreaField
        name="description"
        label={FIELD_LABELS.description}
        value={content.description}
        rows={5}
        maxLength={2000}
        error={errors.description}
        hint={`What you make or sell, and what makes it yours. ${String(content.description.length)} of 2000 characters.`}
        onChange={(event) => {
          onChange({ description: event.target.value });
        }}
      />
    </div>
  );
}

export function ContactStep({ content, errors, onChange }: StepProps) {
  return (
    <div className="apply-fields">
      <h3 className="apply-subhead">Who MYOON should contact</h3>
      <TextField
        name="contactName"
        label={FIELD_LABELS.contactName}
        value={content.contactName}
        maxLength={100}
        autoComplete="name"
        error={errors.contactName}
        onChange={(event) => {
          onChange({ contactName: event.target.value });
        }}
      />
      <div className="apply-row">
        <TextField
          name="contactEmail"
          label={FIELD_LABELS.contactEmail}
          type="email"
          value={content.contactEmail}
          maxLength={254}
          autoComplete="email"
          error={errors.contactEmail}
          onChange={(event) => {
            onChange({ contactEmail: event.target.value });
          }}
        />
        <TextField
          name="contactPhone"
          label={FIELD_LABELS.contactPhone}
          type="tel"
          value={content.contactPhone}
          maxLength={30}
          autoComplete="tel"
          error={errors.contactPhone}
          hint="10 digits, or with a country code."
          onChange={(event) => {
            onChange({ contactPhone: event.target.value });
          }}
        />
      </div>
      <p className="field__hint">MYOON uses these only to ask about your application. They are not checked in this preview.</p>

      <h3 className="apply-subhead">Boutique address</h3>
      <TextField
        name="addressLine1"
        label={FIELD_LABELS.addressLine1}
        value={content.addressLine1}
        maxLength={200}
        autoComplete="address-line1"
        error={errors.addressLine1}
        onChange={(event) => {
          onChange({ addressLine1: event.target.value });
        }}
      />
      <TextField
        name="addressLine2"
        label={FIELD_LABELS.addressLine2}
        labelNote="optional"
        value={content.addressLine2}
        maxLength={200}
        autoComplete="address-line2"
        error={errors.addressLine2}
        onChange={(event) => {
          onChange({ addressLine2: event.target.value });
        }}
      />
      <div className="apply-row apply-row--three">
        <TextField
          name="city"
          label={FIELD_LABELS.city}
          value={content.city}
          maxLength={100}
          autoComplete="address-level2"
          error={errors.city}
          onChange={(event) => {
            onChange({ city: event.target.value });
          }}
        />
        <SelectField
          name="stateCode"
          label={FIELD_LABELS.stateCode}
          value={content.stateCode}
          error={errors.stateCode}
          options={[{ value: '', label: 'Choose a state' }, ...GST_STATES.map((s) => ({ value: s.code, label: s.name }))]}
          onChange={(event) => {
            onChange({ stateCode: event.target.value });
          }}
        />
        <TextField
          name="postalCode"
          label={FIELD_LABELS.postalCode}
          value={content.postalCode}
          inputMode="numeric"
          maxLength={6}
          autoComplete="postal-code"
          error={errors.postalCode}
          onChange={(event) => {
            onChange({ postalCode: event.target.value });
          }}
        />
      </div>
      <AddressLength content={content} />
      <div className="notice apply-notice" role="note">
        <p>
          <strong>Map location:</strong> MYOON confirms your boutique’s location on the map after approval. Until then
          the store shows “Location not verified”. No location is looked up in this preview.
        </p>
      </div>
    </div>
  );
}

export function BusinessStep({ content, errors, onChange }: StepProps) {
  const taxErrorId = useId();
  const registered = content.taxpayerType !== '' && content.taxpayerType !== 'unregistered';
  return (
    <div className="apply-fields">
      <TextField
        name="legalName"
        label={FIELD_LABELS.legalName}
        value={content.legalName}
        maxLength={200}
        error={errors.legalName}
        hint="As it appears on your registration or GST certificate."
        onChange={(event) => {
          onChange({ legalName: event.target.value });
        }}
      />
      <TextField
        name="tradeName"
        label={FIELD_LABELS.tradeName}
        labelNote="optional"
        value={content.tradeName}
        maxLength={200}
        error={errors.tradeName}
        onChange={(event) => {
          onChange({ tradeName: event.target.value });
        }}
      />
      <div className="apply-row">
        <SelectField
          name="businessType"
          label={FIELD_LABELS.businessType}
          value={content.businessType}
          error={errors.businessType}
          options={[{ value: '', label: 'Choose a type' }, ...BUSINESS_TYPES.map((t) => ({ value: t, label: BUSINESS_TYPE_LABELS[t] }))]}
          onChange={(event) => {
            onChange({ businessType: event.target.value as BusinessType | '' });
          }}
        />
        <TextField
          name="registrationNumber"
          label={FIELD_LABELS.registrationNumber}
          labelNote="optional"
          value={content.registrationNumber}
          maxLength={50}
          error={errors.registrationNumber}
          hint="Udyam, CIN, LLPIN or shop licence number."
          onChange={(event) => {
            onChange({ registrationNumber: event.target.value });
          }}
        />
      </div>
      <fieldset className="apply-choices" aria-describedby={errors.taxpayerType !== undefined ? taxErrorId : undefined}>
        <legend className="field__label">{FIELD_LABELS.taxpayerType}</legend>
        <div className="apply-choices__grid">
          {TAXPAYER_TYPES.map((type) => (
            <label key={type} className="apply-choice">
              <input
                type="radio"
                name="taxpayerType"
                value={type}
                checked={content.taxpayerType === type}
                onChange={() => {
                  // Not registered means no GSTIN: clear it so a hidden value can never block the form (H2).
                  onChange(type === 'unregistered' ? { taxpayerType: type, gstin: '' } : { taxpayerType: type });
                }}
              />
              <span>{TAXPAYER_LABELS[type]}</span>
            </label>
          ))}
        </div>
        <FieldsetError id={taxErrorId} message={errors.taxpayerType} />
      </fieldset>
      {/* Shown whenever it holds a value, so any GSTIN error always has a visible field to fix (H2). */}
      {(content.taxpayerType !== 'unregistered' || content.gstin !== '') && (
        <TextField
          name="gstin"
          label={FIELD_LABELS.gstin}
          labelNote={registered ? undefined : 'if registered'}
          value={content.gstin}
          maxLength={15}
          autoCapitalize="characters"
          spellCheck={false}
          error={errors.gstin}
          hint="15 characters. It stays “Not verified” until MYOON checks it."
          onChange={(event) => {
            onChange({ gstin: event.target.value.toUpperCase() });
          }}
        />
      )}
      <div className="notice apply-notice" role="note">
        <p>
          <strong>Documents:</strong> nothing is uploaded in this preview. After review, MYOON checks your GSTIN and
          registration with you directly.
        </p>
      </div>
    </div>
  );
}

const TONE_NAMES = ['Indigo', 'Teal', 'Saffron', 'Rose', 'Sage', 'Slate'];

function TonePicker({ field, label, value, onPick }: { field: 'logoTone' | 'coverTone'; label: string; value: number | null; onPick: (tone: number | null) => void }) {
  const name = field;
  return (
    <fieldset className="apply-choices">
      <legend className="field__label">{label}</legend>
      <div className="apply-tones">
        <label className="apply-tone apply-tone--none">
          <input
            type="radio"
            name={name}
            checked={value === null}
            onChange={() => {
              onPick(null);
            }}
          />
          <span>None yet</span>
        </label>
        {Array.from({ length: PLACEHOLDER_TONE_COUNT }, (_, tone) => (
          <label key={tone} className={`apply-tone apply-tone--${String(tone)}`}>
            <input
              type="radio"
              name={name}
              checked={value === tone}
              onChange={() => {
                onPick(tone);
              }}
            />
            <span>{TONE_NAMES[tone] ?? `Tone ${String(tone + 1)}`}</span>
          </label>
        ))}
      </div>
    </fieldset>
  );
}

export function BrandingStep({ content, onChange }: StepProps) {
  return (
    <div className="apply-fields">
      <TonePicker
        field="logoTone"
        label="Logo placeholder"
        value={content.logoTone}
        onPick={(tone) => {
          onChange({ logoTone: tone });
        }}
      />
      <TonePicker
        field="coverTone"
        label="Cover image placeholder"
        value={content.coverTone}
        onPick={(tone) => {
          onChange({ coverTone: tone });
        }}
      />
      <div className="apply-preview" aria-hidden="true">
        <div className={`apply-preview__cover apply-tone-bg--${content.coverTone === null ? 'none' : String(content.coverTone)}`} />
        <div className={`apply-preview__logo apply-tone-bg--${content.logoTone === null ? 'none' : String(content.logoTone)}`}>
          {(content.storeName.trim()[0] ?? 'M').toUpperCase()}
        </div>
        <p className="apply-preview__name">{content.storeName.trim() === '' ? 'Your boutique' : content.storeName}</p>
      </div>
      <p className="field__hint">Placeholder artwork only. Uploading your own logo and cover arrives with the media pipeline.</p>
    </div>
  );
}

/** The full store address is one deployed column of at most 240 characters (M2). */
function AddressLength({ content }: { content: ApplicationContent }) {
  const length = formatStoreAddress(content).length;
  const over = length > STORE_ADDRESS_MAX;
  return (
    <p className={over ? 'field__error' : 'field__hint'} aria-live="polite">
      Full store address: {length} of {STORE_ADDRESS_MAX} characters{over ? '. Shorten the street or area.' : '.'}
    </p>
  );
}
