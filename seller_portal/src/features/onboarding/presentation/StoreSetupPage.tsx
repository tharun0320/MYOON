import { useEffect, useId, useRef, useState, type SyntheticEvent } from 'react';
import { Link, useNavigate } from 'react-router';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  BUSINESS_TYPES,
  EDITABLE_APPLICATION_STATUSES,
  EMPTY_APPLICATION_CONTENT,
  isRepositoryError,
  type BusinessType,
  type SellerApplication,
} from '@myoon/contracts';
import { useRepositories } from '../../../app/repositories';
import { useRequiredSession } from '../../../app/session-context';
import { Icon } from '../../../shared/ui/Icon';
import { newApplicationRequestId, useEditableApplication, useSaveApplication } from '../application-queries';
import {
  STORE_CATEGORIES,
  STORE_IMAGE_TYPES,
  storeImageProblem,
  type SaveStoreProfileInput,
  type StoreCategoryId,
  type StoreImage,
  type StoreImageSlot,
  type StoreProfileExtras,
} from '../domain/store-profile-repository';
import { describedBy } from '../onboarding-frame';
import {
  OWNER_NAME_MAX,
  STORE_FIELD_ORDER,
  STORE_NAME_MAX,
  applyStoreProfile,
  validateStoreProfile,
  valuesFromContent,
  type StoreProfileErrors,
  type StoreProfileField,
  type StoreProfileValues,
} from '../store-profile';
import { BUSINESS_TYPE_LABELS, describeApplicationError } from './application-labels';
import { ErrorCard, Field, LoadingCard, LockedCard, OnboardingShell, Progress } from './OnboardingFrame';
import { StoreProfileIcon } from './StoreProfileIcons';
import '../../../shared/styles/store-profile.css';

const CURRENT_STEP = 3;
const PREVIOUS_SCREEN = '/onboarding/business';
/** Screen 4: location and business hours. */
const NEXT_SCREEN = '/onboarding/location';

const FIELD_IDS: Record<StoreProfileField, string> = {
  storeName: 'sp-store-name',
  ownerName: 'sp-owner-name',
  businessType: 'sp-business-type',
  categories: 'sp-categories',
  logo: 'sp-logo-button',
  storefront: 'sp-storefront-button',
};

/**
 * Moves focus to a field with a problem. For categories that is the first checkbox that can be
 * ticked (the search box only filters, so it is never the target), or the group if none shows.
 */
function focusField(field: StoreProfileField) {
  const target = document.getElementById(FIELD_IDS[field]);
  if (field === 'categories') {
    const first = target?.querySelector<HTMLInputElement>('.sp-categories__list input[type=checkbox]:not(:disabled)');
    (first ?? target)?.focus();
    return;
  }
  target?.focus();
}

/** What the seller has done to one image on this visit. `previewUrl` is owned by this page. */
type LocalImage = { kind: 'keep' } | { kind: 'remove' } | { kind: 'replace'; file: File; previewUrl: string };

function useStoreProfileExtras() {
  const { storeProfile } = useRepositories();
  const session = useRequiredSession();
  return useQuery({ queryKey: ['store-profile', session.userId], queryFn: () => storeProfile.get(), retry: false });
}

/** `/onboarding/store` — Screen 3 of the seven-screen seller onboarding. */
export function StoreSetupPage() {
  const applicationQuery = useEditableApplication();
  const extrasQuery = useStoreProfileExtras();

  let body;
  if (applicationQuery.isPending || extrasQuery.isPending) {
    body = <LoadingCard />;
  } else if (applicationQuery.isError || extrasQuery.isError) {
    body = (
      <ErrorCard
        message={describeApplicationError(applicationQuery.error ?? extrasQuery.error).message}
        onRetry={() => {
          void applicationQuery.refetch();
          void extrasQuery.refetch();
        }}
      />
    );
  } else if (applicationQuery.data !== null && !(EDITABLE_APPLICATION_STATUSES as readonly string[]).includes(applicationQuery.data.status)) {
    body = <LockedCard title="Store profile" />;
  } else {
    body = <StoreProfileForm application={applicationQuery.data} saved={extrasQuery.data} />;
  }

  return <OnboardingShell step={CURRENT_STEP}>{body}</OnboardingShell>;
}

function CategoryPicker({
  selected,
  onChange,
  error,
  disabled,
}: {
  selected: readonly StoreCategoryId[];
  onChange: (next: StoreCategoryId[]) => void;
  error: string | undefined;
  disabled: boolean;
}) {
  const [query, setQuery] = useState('');
  const needle = query.trim().toLowerCase();
  const shown = STORE_CATEGORIES.filter((category) => category.label.toLowerCase().includes(needle));
  const chosen = STORE_CATEGORIES.filter((category) => selected.includes(category.id));
  const toggle = (id: StoreCategoryId, on: boolean) => {
    onChange(on ? [...selected, id] : selected.filter((current) => current !== id));
  };
  return (
    <fieldset
      id="sp-categories"
      className="sp-categories"
      tabIndex={-1}
      aria-describedby={error !== undefined ? 'sp-categories-hint sp-categories-error' : 'sp-categories-hint'}
    >
      <legend className="bt-field__label">What will you sell?</legend>
      <p className="bt-field__hint" id="sp-categories-hint">
        Choose all that apply. You can add products from other categories later.
      </p>
      <div className="sp-search">
        <StoreProfileIcon name="search" size={18} />
        <input
          id="sp-category-search"
          type="search"
          className="bt-input sp-search__input"
          placeholder="Search categories"
          aria-label="Search categories"
          autoComplete="off"
          value={query}
          disabled={disabled}
          onChange={(event) => {
            setQuery(event.target.value);
          }}
        />
      </div>
      {shown.length > 0 ? (
        <ul className="sp-categories__list">
          {shown.map((category) => {
            const checked = selected.includes(category.id);
            return (
              <li key={category.id}>
                <label className={checked ? 'sp-category is-checked' : 'sp-category'}>
                  <input
                    type="checkbox"
                    checked={checked}
                    disabled={disabled}
                    aria-describedby={error !== undefined ? 'sp-categories-error' : undefined}
                    onChange={(event) => {
                      toggle(category.id, event.target.checked);
                    }}
                  />
                  <span>{category.label}</span>
                </label>
              </li>
            );
          })}
        </ul>
      ) : (
        <p className="sp-categories__none">No category matches &ldquo;{query.trim()}&rdquo;.</p>
      )}
      <div className="sp-categories__summary" aria-live="polite">
        {chosen.length === 0 ? (
          // While the error shows, it alone says what is missing.
          error === undefined ? <span>No categories chosen yet.</span> : null
        ) : (
          <>
            <span>
              <strong>{chosen.length} selected:</strong> {chosen.map((category) => category.label).join(', ')}
            </span>
            <button
              type="button"
              className="bt-link"
              disabled={disabled}
              onClick={() => {
                onChange([]);
              }}
            >
              Clear
            </button>
          </>
        )}
      </div>
      {error !== undefined ? (
        <p className="bt-field__error" id="sp-categories-error">
          <Icon name="alert" size={16} />
          <span>{error}</span>
        </p>
      ) : null}
    </fieldset>
  );
}

function ImageUploadBox({
  slot,
  title,
  description,
  actionLabel,
  saved,
  local,
  onSelect,
  onRemove,
  error,
  disabled,
  uploadsAvailable,
}: {
  slot: StoreImageSlot;
  title: string;
  description: string;
  actionLabel: string;
  saved: StoreImage | null;
  local: LocalImage;
  onSelect: (file: File) => void;
  onRemove: () => void;
  error: string | undefined;
  disabled: boolean;
  uploadsAvailable: boolean;
}) {
  const inputRef = useRef<HTMLInputElement>(null);
  const headingId = useId();
  const shown = local.kind === 'replace' ? { url: local.previewUrl, fileName: local.file.name } : local.kind === 'keep' ? saved : null;
  const buttonId = FIELD_IDS[slot];
  const open = () => inputRef.current?.click();

  return (
    <section className={`sp-upload sp-upload--${slot}${error === undefined ? '' : ' has-error'}`} aria-labelledby={headingId}>
      <div className="sp-upload__preview">
        {shown !== null ? (
          <img src={shown.url} alt={`${title} preview`} />
        ) : (
          <span className="sp-upload__placeholder" aria-hidden="true">
            <StoreProfileIcon name="image" size={28} />
          </span>
        )}
      </div>
      <div className="sp-upload__body">
        <h3 className="sp-upload__title" id={headingId}>
          {title}
        </h3>
        <p className="sp-upload__desc">{description}</p>
        {uploadsAvailable ? (
          <>
            <input
              ref={inputRef}
              className="sp-upload__input"
              type="file"
              accept={STORE_IMAGE_TYPES.join(',')}
              tabIndex={-1}
              aria-hidden="true"
              onChange={(event) => {
                const file = event.target.files?.[0];
                event.target.value = '';
                if (file !== undefined) onSelect(file);
              }}
            />
            {shown === null ? (
              <button id={buttonId} type="button" className="sp-upload__button" disabled={disabled} onClick={open} aria-describedby={`${buttonId}-rules`}>
                {actionLabel}
              </button>
            ) : (
              <div className="sp-upload__file">
                <span className="sp-upload__name" title={shown.fileName}>
                  {shown.fileName}
                </span>
                {/* The fixture wording is compiled out of release builds. */}
                {!import.meta.env.PROD || import.meta.env.MODE === 'fixtures' ? (
                  <span className="sp-upload__state">Preview only — not uploaded</span>
                ) : local.kind === 'replace' ? (
                  <span className="sp-upload__state">Not saved yet</span>
                ) : null}
                <span className="sp-upload__actions">
                  <button id={buttonId} type="button" className="bt-link" disabled={disabled} onClick={open} aria-label={`Replace ${title.toLowerCase()}`}>
                    Replace
                  </button>
                  <button type="button" className="bt-link sp-upload__remove" disabled={disabled} onClick={onRemove} aria-label={`Remove ${title.toLowerCase()}`}>
                    Remove
                  </button>
                </span>
              </div>
            )}
            <p className="sp-upload__rules" id={`${buttonId}-rules`}>
              JPG, PNG or WebP, up to 5 MB.
            </p>
          </>
        ) : (
          <p className="sp-upload__rules">Photo uploads are not available yet. You can add them once they are.</p>
        )}
        {error !== undefined ? (
          <p className="bt-field__error" id={`${buttonId}-error`} role="alert">
            <Icon name="alert" size={16} />
            <span>{error}</span>
          </p>
        ) : null}
      </div>
    </section>
  );
}

function BusinessTypeSelect({ value, onChange, error, disabled }: { value: BusinessType | ''; onChange: (next: BusinessType | '') => void; error: string | undefined; disabled: boolean }) {
  return (
    <Field id="sp-business-type" label="Business type" error={error}>
      <select
        id="sp-business-type"
        name="businessType"
        className="bt-input sp-select"
        value={value}
        disabled={disabled}
        aria-invalid={error !== undefined || undefined}
        aria-describedby={describedBy('sp-business-type', error, false)}
        onChange={(event) => {
          const next = event.target.value;
          onChange((BUSINESS_TYPES as readonly string[]).includes(next) ? (next as BusinessType) : '');
        }}
      >
        <option value="">Choose your business type</option>
        {BUSINESS_TYPES.map((type) => (
          <option key={type} value={type}>
            {BUSINESS_TYPE_LABELS[type]}
          </option>
        ))}
      </select>
    </Field>
  );
}

function StoreProfileForm({ application, saved }: { application: SellerApplication | null; saved: StoreProfileExtras | null }) {
  const { storeProfile, mode } = useRepositories();
  const session = useRequiredSession();
  const queryClient = useQueryClient();
  const navigate = useNavigate();
  const content = application?.content ?? EMPTY_APPLICATION_CONTENT;
  // Uploads exist only in the fixture preview until a storage backend is approved.
  const uploadsAvailable = mode === 'fixtures';

  const [values, setValues] = useState<StoreProfileValues>(() => valuesFromContent(content, saved?.categories ?? []));
  const [logo, setLogo] = useState<LocalImage>({ kind: 'keep' });
  const [storefront, setStorefront] = useState<LocalImage>({ kind: 'keep' });
  const [errors, setErrors] = useState<StoreProfileErrors>({});
  const [problem, setProblem] = useState<string | null>(null);
  const inFlight = useRef(false);
  const pendingFocus = useRef<StoreProfileField | null>(null);

  // Object URLs for files chosen on this visit are revoked when replaced (in the handlers) and on leaving.
  const previews = useRef<string[]>([]);
  useEffect(() => {
    const owned = previews.current;
    return () => {
      for (const url of owned) URL.revokeObjectURL(url);
    };
  }, []);

  const saveApplication = useSaveApplication();
  const saveExtras = useMutation({
    mutationFn: (input: SaveStoreProfileInput) => storeProfile.save(input),
    onSettled: () => queryClient.invalidateQueries({ queryKey: ['store-profile', session.userId] }),
  });
  const busy = saveApplication.isPending || saveExtras.isPending;

  useEffect(() => {
    if (busy || pendingFocus.current === null) return;
    focusField(pendingFocus.current);
    pendingFocus.current = null;
  });

  const set = <K extends keyof StoreProfileValues>(field: K, value: StoreProfileValues[K]) => {
    setValues((current) => ({ ...current, [field]: value }));
    if (errors[field] !== undefined) setErrors((current) => ({ ...current, [field]: undefined }));
  };

  const release = (image: LocalImage) => {
    if (image.kind === 'replace') {
      URL.revokeObjectURL(image.previewUrl);
      previews.current = previews.current.filter((url) => url !== image.previewUrl);
    }
  };

  const chooseImage = (slot: StoreImageSlot, current: LocalImage, setImage: (next: LocalImage) => void, file: File) => {
    const problemText = storeImageProblem(file);
    if (problemText !== undefined) {
      setErrors((existing) => ({ ...existing, [slot]: problemText }));
      return;
    }
    release(current);
    const previewUrl = URL.createObjectURL(file);
    previews.current.push(previewUrl);
    setImage({ kind: 'replace', file, previewUrl });
    setErrors((existing) => ({ ...existing, [slot]: undefined }));
  };

  const removeImage = (slot: StoreImageSlot, current: LocalImage, setImage: (next: LocalImage) => void) => {
    release(current);
    setImage({ kind: 'remove' });
    setErrors((existing) => ({ ...existing, [slot]: undefined }));
    pendingFocus.current = slot;
  };

  const save = async () => {
    const found = validateStoreProfile(values);
    if (Object.keys(found).length > 0) {
      setErrors(found);
      setProblem(null);
      const first = STORE_FIELD_ORDER.find((field) => found[field] !== undefined);
      if (first !== undefined) focusField(first);
      return;
    }
    setErrors({});
    setProblem(null);
    try {
      await saveExtras.mutateAsync({
        categories: values.categories,
        logo: logo.kind === 'replace' ? { kind: 'replace', file: logo.file } : logo,
        storefront: storefront.kind === 'replace' ? { kind: 'replace', file: storefront.file } : storefront,
      });
    } catch (error) {
      if (isRepositoryError(error) && error.kind === 'not_configured') {
        setProblem('Store categories and photos cannot be saved in this build yet, so nothing was kept.');
      } else if (isRepositoryError(error) && error.kind === 'invalid') {
        setProblem(error.message);
      } else {
        setProblem(describeApplicationError(error).message);
      }
      return;
    }
    try {
      await saveApplication.mutateAsync({
        applicationId: application?.applicationId ?? null,
        expectedRevision: application?.revision ?? null,
        content: applyStoreProfile(content, values),
        requestId: newApplicationRequestId(),
      });
      await navigate(NEXT_SCREEN);
    } catch (error) {
      setProblem(describeApplicationError(error).message);
    }
  };

  const onSubmit = (event: SyntheticEvent) => {
    event.preventDefault();
    if (inFlight.current) return;
    inFlight.current = true;
    void save().finally(() => {
      inFlight.current = false;
    });
  };

  return (
    <section className="bt-card" aria-labelledby="sp-title">
      <h1 className="bt-title" id="sp-title">
        Set up your store
      </h1>
      <Progress step={CURRENT_STEP} />
      <p className="bt-lede">Add the details customers will see when they shop from your store on MYOON.</p>

      {problem !== null ? (
        <div className="bt-alert" role="alert">
          <Icon name="alert" size={18} />
          <p>{problem}</p>
        </div>
      ) : null}

      <form className="bt-form" noValidate onSubmit={onSubmit}>
        <div className="bt-branch">
          <h2 className="bt-branch__title">Store information</h2>
          <Field
            id="sp-store-name"
            label="Store name"
            error={errors.storeName}
            hint="This is the name customers will see on MYOON. It can be different from your legal business name."
          >
            <input
              id="sp-store-name"
              name="storeName"
              className="bt-input"
              placeholder="Enter your store name"
              autoComplete="off"
              maxLength={STORE_NAME_MAX}
              value={values.storeName}
              disabled={busy}
              aria-invalid={errors.storeName !== undefined || undefined}
              aria-describedby={describedBy('sp-store-name', errors.storeName, true)}
              onChange={(event) => {
                set('storeName', event.target.value);
              }}
            />
          </Field>
          <div className="bt-grid">
            <Field id="sp-owner-name" label="Store owner name" error={errors.ownerName}>
              <input
                id="sp-owner-name"
                name="ownerName"
                className="bt-input"
                placeholder="Enter the owner's full name"
                autoComplete="name"
                maxLength={OWNER_NAME_MAX}
                value={values.ownerName}
                disabled={busy}
                aria-invalid={errors.ownerName !== undefined || undefined}
                aria-describedby={describedBy('sp-owner-name', errors.ownerName, false)}
                onChange={(event) => {
                  set('ownerName', event.target.value);
                }}
              />
            </Field>
            <BusinessTypeSelect
              value={values.businessType}
              error={errors.businessType}
              disabled={busy}
              onChange={(next) => {
                set('businessType', next);
              }}
            />
          </div>
          <CategoryPicker
            selected={values.categories}
            error={errors.categories}
            disabled={busy}
            onChange={(next) => {
              set('categories', next);
            }}
          />
        </div>

        <div className="bt-branch">
          <h2 className="bt-branch__title">Store images</h2>
          <p className="bt-branch__desc">
            Optional. Add them now or later, before you submit.
            {uploadsAvailable && (!import.meta.env.PROD || import.meta.env.MODE === 'fixtures')
              ? ' In this preview, images stay in this browser tab and are not uploaded.'
              : null}
          </p>
          <div className="sp-uploads">
            <ImageUploadBox
              slot="logo"
              title="Store logo"
              description="Your logo appears on your store profile and listings."
              actionLabel="Upload logo"
              saved={saved?.logo ?? null}
              local={logo}
              error={errors.logo}
              disabled={busy}
              uploadsAvailable={uploadsAvailable}
              onSelect={(file) => {
                chooseImage('logo', logo, setLogo, file);
              }}
              onRemove={() => {
                removeImage('logo', logo, setLogo);
              }}
            />
            <ImageUploadBox
              slot="storefront"
              title="Storefront photo"
              description="Show customers what your store looks like."
              actionLabel="Upload photo"
              saved={saved?.storefront ?? null}
              local={storefront}
              error={errors.storefront}
              disabled={busy}
              uploadsAvailable={uploadsAvailable}
              onSelect={(file) => {
                chooseImage('storefront', storefront, setStorefront, file);
              }}
              onRemove={() => {
                removeImage('storefront', storefront, setStorefront);
              }}
            />
          </div>
        </div>

        <div className="bt-actions">
          <button type="submit" className="bt-btn" disabled={busy} aria-busy={busy || undefined}>
            {busy ? <span className="bt-spinner" aria-hidden="true" /> : null}
            <span>{busy ? 'Saving' : 'Save and continue'}</span>
          </button>
          <Link className="bt-btn bt-btn--secondary sp-back" to={PREVIOUS_SCREEN} aria-disabled={busy || undefined}>
            Back
          </Link>
          <span className="bt-actions__rule" aria-hidden="true" />
          <p className="bt-actions__note">You can change these details until you submit your application.</p>
        </div>
      </form>
    </section>
  );
}
