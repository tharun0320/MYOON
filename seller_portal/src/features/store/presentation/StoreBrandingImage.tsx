import { useEffect, useId, useRef, useState } from 'react';
import { Button } from '../../../shared/ui/Button';
import { Icon } from '../../../shared/ui/Icon';
import { STORE_IMAGE_TYPES, storeImageProblem } from '../../onboarding/domain/store-profile-repository';

export function StoreBrandingImage({ title, slot, savedUrl, canEdit, disabled, onRemove }: {
  title: string;
  slot: 'logo' | 'storefront';
  savedUrl: string;
  canEdit: boolean;
  disabled: boolean;
  onRemove: () => void;
}) {
  const [preview, setPreview] = useState<{ url: string; name: string } | null>(null);
  const [error, setError] = useState<string>();
  const [failedSource, setFailedSource] = useState<string>();
  const fileInput = useRef<HTMLInputElement>(null);
  const rulesId = useId();
  const previewUrl = preview?.url;

  useEffect(() => {
    if (previewUrl === undefined) return;
    return () => { URL.revokeObjectURL(previewUrl); };
  }, [previewUrl]);

  function choose(file: File) {
    const problem = storeImageProblem(file) ?? (file.size === 0 ? 'Choose an image that contains data.' : undefined);
    setError(problem);
    if (!problem) setPreview({ url: URL.createObjectURL(file), name: file.name });
  }

  const source = previewUrl ?? savedUrl;
  const imageUnavailable = source !== '' && source === failedSource;
  const showImage = source !== '' && !imageUnavailable;

  return (
    <div className={`settings-media settings-media--${slot}`}>
      <h3>{title}</h3>
      <div className="settings-media__preview">
        {showImage ? <img src={source} alt={`${title} preview`} onError={() => { setFailedSource(source); }} />
          : <><Icon name={slot === 'logo' ? 'store' : 'products'} size={20} />{imageUnavailable ? 'Preview unavailable' : 'No image'}</>}
      </div>
      {preview && (
        <p className="settings-media__file">
          <strong>{preview.name}</strong>
          <span>Local preview only. This image stays in this tab.</span>
        </p>
      )}
      {canEdit && (
        <>
          <input
            ref={fileInput}
            type="file"
            hidden
            aria-label={`Choose ${title.toLowerCase()} file`}
            disabled={disabled}
            accept={STORE_IMAGE_TYPES.join(',')}
            onChange={(event) => {
              const file = event.currentTarget.files?.[0];
              if (file) choose(file);
              event.currentTarget.value = '';
            }}
          />
          <div className="settings-media__actions">
            <Button variant="secondary" disabled={disabled} aria-describedby={rulesId}
              aria-label={source ? `Replace ${title.toLowerCase()}` : `Choose image for ${title.toLowerCase()}`}
              onClick={() => fileInput.current?.click()}>
              <Icon name="upload" size={15} />
              {source ? 'Replace' : 'Choose image'}
            </Button>
            {source && (
              <Button variant="ghost" disabled={disabled} aria-label={`${preview ? 'Clear preview' : 'Remove'} ${title.toLowerCase()}`} onClick={() => {
                setError(undefined);
                if (preview) setPreview(null);
                else onRemove();
              }}>
                {preview ? 'Clear preview' : 'Remove'}
              </Button>
            )}
          </div>
          <p id={rulesId} className="settings-hint">JPG, PNG or WebP, up to 5 MB.</p>
        </>
      )}
      {error && <p className="field__error" role="alert">{error}</p>}
    </div>
  );
}
