import { useId, useRef, useState, type DragEvent } from 'react';
import { useFieldArray, useFormContext, useWatch } from 'react-hook-form';
import { MAX_PRODUCT_IMAGES } from '@myoon/contracts';
import { Button } from '../../../shared/ui/Button';
import { Icon } from '../../../shared/ui/Icon';
import {
  getLocalImagePreview,
  registerLocalImagePreview,
  revokeLocalImagePreview,
  validateImageFile,
} from '../local-image-previews';
import type { ProductFormValues } from '../product-form';
import { PLACEHOLDER_TONES } from './product-labels';

interface ImagesEditorProps {
  disabled: boolean;
  /** Optional fixture demo cover thumbnail when editing an existing product without new local files. */
  coverDemoThumb?: string | null;
}

/**
 * Product photo planner & local preview uploader. In preview mode, chosen files
 * stay in browser memory (`local-image-previews`); real server uploads arrive with
 * the MYOON media pipeline (Proposal 028).
 */
export function ImagesEditor({ disabled, coverDemoThumb = null }: ImagesEditorProps) {
  const { control, register, formState } = useFormContext<ProductFormValues>();
  const { fields, append, remove, move } = useFieldArray({ control, name: 'images', keyName: 'key' });
  const watchedImages = useWatch({ control, name: 'images' });
  const uploadId = useId();
  const fileInputRef = useRef<HTMLInputElement>(null);
  const [uploadError, setUploadError] = useState<string | null>(null);
  const [dragActive, setDragActive] = useState(false);

  const error = formState.errors.images?.message;

  const handleFiles = (fileList: FileList | null) => {
    if (disabled || fileList === null || fileList.length === 0) return;
    setUploadError(null);
    let remaining = MAX_PRODUCT_IMAGES - fields.length;
    if (remaining <= 0) {
      setUploadError(`You already have the maximum of ${String(MAX_PRODUCT_IMAGES)} photos.`);
      return;
    }

    const errors: string[] = [];
    const additions: ProductFormValues['images'] = [];
    for (const file of Array.from(fileList)) {
      if (remaining <= 0) {
        errors.push(`Stopped after ${String(MAX_PRODUCT_IMAGES)} photos.`);
        break;
      }
      const problem = validateImageFile(file);
      if (problem !== null) {
        errors.push(problem);
        continue;
      }
      const id = crypto.randomUUID();
      registerLocalImagePreview(id, file);
      const cleanName = file.name.replace(/\.[^.]+$/, '').replace(/[-_]+/g, ' ').trim();
      additions.push({
        id,
        tone: (fields.length + additions.length) % PLACEHOLDER_TONES.length,
        altText: cleanName.slice(0, 120),
      });
      remaining -= 1;
    }

    if (additions.length > 0) append(additions);
    if (errors.length > 0) setUploadError(errors[0] ?? 'Some files could not be added.');
    if (fileInputRef.current !== null) fileInputRef.current.value = '';
  };

  const onDrop = (event: DragEvent<HTMLDivElement>) => {
    event.preventDefault();
    setDragActive(false);
    handleFiles(event.dataTransfer.files);
  };

  return (
    <fieldset className="images-editor" disabled={disabled} aria-describedby="images-help">
      <legend className="visually-hidden">Photos</legend>
      <p id="images-help" className="field__hint">
        Add up to {MAX_PRODUCT_IMAGES} photos (JPEG, PNG or WebP, max 5 MB each). Photo 1 is your Cover photo shown in search and listings.
        Preview photos stay in your browser; uploads arrive with the media pipeline.
      </p>

      <div
        className={dragActive ? 'prd-dropzone prd-dropzone--active' : 'prd-dropzone'}
        onDragOver={(event) => {
          if (!disabled) {
            event.preventDefault();
            setDragActive(true);
          }
        }}
        onDragLeave={() => {
          setDragActive(false);
        }}
        onDrop={onDrop}
      >
        <div className="prd-dropzone__copy">
          <span className="prd-dropzone__icon" aria-hidden="true">
            <Icon name="upload" size={20} />
          </span>
          <div>
            <p className="prd-dropzone__title">Add local preview photos or placeholders</p>
            <p className="prd-dropzone__meta">
              {fields.length} of {MAX_PRODUCT_IMAGES} slots used · Drag and drop supported
            </p>
          </div>
        </div>
        <div className="prd-dropzone__actions">
          <input
            ref={fileInputRef}
            id={uploadId}
            type="file"
            accept="image/jpeg,image/png,image/webp"
            multiple
            disabled={disabled || fields.length >= MAX_PRODUCT_IMAGES}
            className="visually-hidden"
            aria-label="Choose preview photos"
            onChange={(event) => {
              handleFiles(event.target.files);
            }}
          />
          <Button
            variant="secondary"
            size="sm"
            disabled={disabled || fields.length >= MAX_PRODUCT_IMAGES}
            onClick={() => {
              fileInputRef.current?.click();
            }}
          >
            <Icon name="upload" size={15} />
            Upload preview photo
          </Button>
          <Button
            variant="secondary"
            size="sm"
            disabled={disabled || fields.length >= MAX_PRODUCT_IMAGES}
            onClick={() => {
              setUploadError(null);
              append({ id: crypto.randomUUID(), tone: fields.length % PLACEHOLDER_TONES.length, altText: '' });
            }}
          >
            Add photo placeholder
          </Button>
        </div>
      </div>

      {uploadError !== null ? (
        <p className="field__error" role="alert">
          {uploadError}
        </p>
      ) : null}

      {error !== undefined ? (
        <p className="field__error" id="images-error">
          {error}
        </p>
      ) : null}

      {fields.length > 0 ? (
        <ol className="images-editor__grid">
          {fields.map((field, index) => {
            const localSrc = getLocalImagePreview(field.id);
            const fallbackDemo = index === 0 ? coverDemoThumb : null;
            const previewSrc = localSrc ?? fallbackDemo;
            const altLabel = watchedImages[index]?.altText;
            const tileAlt =
              altLabel !== undefined && altLabel.trim() !== '' ? altLabel : `Product photo ${String(index + 1)} preview`;

            return (
              <li key={field.key} className="image-slot">
                <span className="image-slot__tile" style={previewSrc === null ? { backgroundColor: PLACEHOLDER_TONES[field.tone] } : undefined}>
                  {previewSrc !== null ? (
                    <img src={previewSrc} alt={tileAlt} className="image-slot__img" />
                  ) : (
                    <Icon name="products" size={26} />
                  )}
                  {index === 0 ? <span className="image-slot__cover">Cover</span> : null}
                </span>

                <label className="field__label" htmlFor={`image-alt-${field.key}`}>
                  Photo {index + 1} description
                </label>
                <input
                  id={`image-alt-${field.key}`}
                  className="field__control"
                  placeholder="e.g. Front view, indigo"
                  {...register(`images.${index}.altText`)}
                />

                <div className="image-slot__actions">
                  {index > 0 ? (
                    <Button
                      variant="ghost"
                      size="sm"
                      aria-label={`Set photo ${String(index + 1)} as main cover`}
                      onClick={() => {
                        move(index, 0);
                      }}
                    >
                      Set as main
                    </Button>
                  ) : null}
                  <Button
                    variant="ghost"
                    size="sm"
                    disabled={index === 0}
                    aria-label={`Move photo ${String(index + 1)} earlier`}
                    onClick={() => {
                      move(index, index - 1);
                    }}
                  >
                    Earlier
                  </Button>
                  <Button
                    variant="ghost"
                    size="sm"
                    disabled={index === fields.length - 1}
                    aria-label={`Move photo ${String(index + 1)} later`}
                    onClick={() => {
                      move(index, index + 1);
                    }}
                  >
                    Later
                  </Button>
                  <Button
                    variant="ghost"
                    size="sm"
                    aria-label={`Remove photo ${String(index + 1)}`}
                    onClick={() => {
                      revokeLocalImagePreview(field.id);
                      remove(index);
                    }}
                  >
                    Remove
                  </Button>
                </div>
              </li>
            );
          })}
        </ol>
      ) : null}
    </fieldset>
  );
}
