import { useState } from 'react';
import type { ProductImage } from '@myoon/contracts';
import { Icon } from '../../../shared/ui/Icon';
import { PLACEHOLDER_TONES } from './product-labels';

interface ProductThumbProps {
  image: ProductImage | null;
  name: string;
  size?: 'sm' | 'md' | 'lg';
  /** Optional local synthetic preview image URL (fixture mode only). */
  previewSrc?: string | null;
}

/**
 * Product image with fallbacks. Published images (https URLs from the future
 * media pipeline) render as <img> and fall back to an initial tile on load error;
 * fixture placeholders render a synthetic preview image when supplied or a tinted
 * initial tile; no image renders a neutral icon tile.
 */
export function ProductThumb({ image, name, size = 'md', previewSrc = null }: ProductThumbProps) {
  const [failedSrc, setFailedSrc] = useState<string | null>(null);
  const className = `thumb thumb--${size}`;
  const initial = name.trim().slice(0, 1).toUpperCase() || '?';

  if (image === null) {
    return (
      <span className={`${className} thumb--empty`} role="img" aria-label={`No photo for ${name}`}>
        <Icon name="products" size={size === 'sm' ? 16 : 22} />
      </span>
    );
  }

  if (image.kind === 'published') {
    if (failedSrc !== image.url) {
      return (
        <img
          className={className}
          src={image.url}
          alt={image.altText ?? name}
          loading="lazy"
          referrerPolicy="no-referrer"
          onError={() => {
            setFailedSrc(image.url);
          }}
        />
      );
    }
    return (
      <span className={`${className} thumb--fallback`} role="img" aria-label={image.altText ?? name}>
        <span aria-hidden="true">{initial}</span>
      </span>
    );
  }

  const activePreview = previewSrc !== null && failedSrc !== previewSrc ? previewSrc : null;
  if (activePreview !== null) {
    return (
      <span className={`${className} thumb--placeholder thumb--preview`}>
        <img
          className="thumb__img"
          src={activePreview}
          alt={`Synthetic preview: ${image.altText ?? name}`}
          onError={() => {
            setFailedSrc(activePreview);
          }}
        />
      </span>
    );
  }

  return (
    <span
      className={`${className} thumb--placeholder`}
      style={{ backgroundColor: PLACEHOLDER_TONES[image.tone] }}
      role="img"
      aria-label={`Placeholder photo: ${image.altText ?? name}`}
    >
      <span aria-hidden="true">{initial}</span>
    </span>
  );
}
