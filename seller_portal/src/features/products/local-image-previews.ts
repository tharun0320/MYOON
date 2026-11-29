/**
 * Client-only preview registry for local image files selected in the product
 * editor. Preview URLs stay strictly in browser memory for the current session;
 * real uploads arrive when the MYOON media pipeline (Proposal 028) is active.
 */

export const ALLOWED_IMAGE_TYPES = ['image/jpeg', 'image/png', 'image/webp'] as const;
export const MAX_IMAGE_BYTES = 5 * 1024 * 1024;

const localPreviews = new Map<string, string>();

export function validateImageFile(file: File): string | null {
  if (!(ALLOWED_IMAGE_TYPES as readonly string[]).includes(file.type)) {
    return `"${file.name}" is not a JPEG, PNG, or WebP image.`;
  }
  if (file.size === 0) {
    return `"${file.name}" is empty.`;
  }
  if (file.size > MAX_IMAGE_BYTES) {
    return `"${file.name}" exceeds the 5 MB preview limit.`;
  }
  return null;
}

export function registerLocalImagePreview(imageId: string, file: File): string {
  const existing = localPreviews.get(imageId);
  if (existing !== undefined && existing.startsWith('blob:') && typeof URL.revokeObjectURL === 'function') {
    URL.revokeObjectURL(existing);
  }
  const previewUrl =
    typeof URL.createObjectURL === 'function'
      ? URL.createObjectURL(file)
      : `data:${file.type};name=${encodeURIComponent(file.name)},`;
  localPreviews.set(imageId, previewUrl);
  return previewUrl;
}

export function getLocalImagePreview(imageId: string): string | null {
  return localPreviews.get(imageId) ?? null;
}

export function revokeLocalImagePreview(imageId: string): void {
  const existing = localPreviews.get(imageId);
  if (existing !== undefined) {
    if (existing.startsWith('blob:') && typeof URL.revokeObjectURL === 'function') {
      URL.revokeObjectURL(existing);
    }
    localPreviews.delete(imageId);
  }
}

export function clearLocalImagePreviews(): void {
  for (const url of localPreviews.values()) {
    if (url.startsWith('blob:') && typeof URL.revokeObjectURL === 'function') {
      URL.revokeObjectURL(url);
    }
  }
  localPreviews.clear();
}
