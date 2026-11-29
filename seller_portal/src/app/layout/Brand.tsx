export function BrandMark({ inverse = false }: { inverse?: boolean }) {
  return (
    <span className={inverse ? 'brand brand--inverse' : 'brand'}>
      <svg width="28" height="28" viewBox="0 0 32 32" aria-hidden="true" focusable="false">
        {/* Owner-supplied MYOON mark (public/myoon-mark.png). Kept inside the svg so every page's
            existing `.brand svg` size rule still applies. */}
        <image href={`${import.meta.env.BASE_URL}myoon-mark.png`} width="32" height="32" />
      </svg>
      <span className="brand__word">MYOON</span>{' '}
      <span className="brand__suffix">Seller</span>
    </span>
  );
}
