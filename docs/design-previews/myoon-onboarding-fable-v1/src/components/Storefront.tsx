/**
 * Original MYOON illustration set: the boutique shopfront whose signboard carries the seller's
 * own boutique name, plus the placeholder "photos" and the logo monogram. No stock imagery.
 */

const AWNING = Array.from({ length: 12 }, (_, i) => i);

function Garment({ kind, cx }: { kind: 'dress' | 'shirt' | 'kurta' | 'jacket'; cx: number }) {
  const hook = <path d={`M${cx} 236v10`} stroke="#462A20" strokeWidth="2" strokeLinecap="round" />;
  if (kind === 'dress')
    return (
      <g>
        {hook}
        <path d={`M${cx - 9} 246h18l8 12-7 7 13 60h-46l13-60-7-7z`} fill="#00A8A8" />
      </g>
    );
  const length = kind === 'kurta' ? 76 : 54;
  const fill = kind === 'shirt' ? '#462A20' : kind === 'kurta' ? '#B7B9E6' : '#433B88';
  return (
    <g>
      {hook}
      <path d={`M${cx - 10} 246h20l14 10-6 13-6-4v${length}h-24v-${length}l-6 4-6-13z`} fill={fill} />
      {kind === 'jacket' ? <path d={`M${cx} 248v${length + 10}`} stroke="#B7B9E6" strokeWidth="1.5" /> : null}
    </g>
  );
}

export function Storefront({ name, doorLabel = 'Opening soon', title }: { name: string; doorLabel?: string; title?: string }) {
  const shown = name.trim() === '' ? 'Your boutique name' : name.trim().length > 34 ? `${name.trim().slice(0, 33)}…` : name.trim();
  const size = shown.length <= 14 ? 30 : shown.length <= 20 ? 25 : shown.length <= 27 ? 19 : 15;
  return (
    <svg className="storefront" viewBox="0 0 520 420" role="img" aria-label={title ?? `Illustration of a boutique shopfront with the sign “${shown}”`}>
      <rect x="0" y="380" width="520" height="40" fill="#B7B9E6" opacity="0.35" />
      <rect x="40" y="44" width="440" height="336" fill="#F8F8FC" />
      <rect x="28" y="32" width="464" height="18" rx="4" fill="#B7B9E6" />
      {/* Signboard */}
      <rect x="64" y="68" width="392" height="64" rx="8" fill="#2A2459" />
      <text
        x="260"
        y={100 + size * 0.34}
        textAnchor="middle"
        fontFamily="'Fraunces Variable', Georgia, serif"
        fontSize={size}
        fontWeight="500"
        fill={name.trim() === '' ? '#B7B9E6' : '#F8F8FC'}
        fontStyle={name.trim() === '' ? 'italic' : 'normal'}
      >
        {shown}
      </text>
      {/* Awning */}
      {AWNING.map((i) => (
        <path key={i} d={`M${56 + i * 34} 148h34v34a17 17 0 01-34 0z`} fill={i % 2 === 0 ? '#00A8A8' : '#F8F8FC'} stroke="#DDE3EF" strokeWidth={i % 2 === 0 ? 0 : 1} />
      ))}
      <rect x="52" y="144" width="416" height="8" rx="3" fill="#006B6B" />
      {/* Display window */}
      <rect x="72" y="214" width="232" height="146" rx="6" fill="#E9EDF8" stroke="#433B88" strokeWidth="3" />
      <path d="M92 236h192" stroke="#462A20" strokeWidth="3" strokeLinecap="round" />
      <Garment kind="dress" cx={118} />
      <Garment kind="shirt" cx={168} />
      <Garment kind="kurta" cx={218} />
      <Garment kind="jacket" cx={266} />
      {/* Door */}
      <rect x="336" y="214" width="112" height="166" rx="6" fill="#433B88" />
      <rect x="350" y="228" width="84" height="100" rx="4" fill="#E9EDF8" />
      <path d="M376 228l16 28 16-28" fill="none" stroke="#788397" strokeWidth="1.2" />
      <rect x="352" y="256" width="80" height="26" rx="5" fill="#F8F8FC" stroke="#DDE3EF" />
      <text x="392" y="273.500" textAnchor="middle" fontFamily="'Instrument Sans Variable', system-ui, sans-serif" fontSize="11.500" fontWeight="600" fill="#006B6B">
        {doorLabel}
      </text>
      <circle cx="424" cy="348" r="4" fill="#B7B9E6" />
      <rect x="324" y="376" width="136" height="8" rx="2" fill="#B7B9E6" />
    </svg>
  );
}

/** Synthetic stand-ins for storefront photographs. Real uploads are a future integration. */
export function PhotoArt({ kind }: { kind: number }) {
  if (kind % 3 === 0)
    return (
      <svg className="photo-art" viewBox="0 0 160 120" preserveAspectRatio="xMidYMid slice" aria-hidden="true">
        <rect width="160" height="120" fill="#ECEAF7" />
        <rect x="24" y="22" width="112" height="98" fill="#F8F8FC" />
        <rect x="32" y="30" width="96" height="16" rx="3" fill="#2A2459" />
        {[0, 1, 2, 3, 4, 5].map((i) => (
          <path key={i} d={`M${32 + i * 16} 52h16v10a8 8 0 01-16 0z`} fill={i % 2 === 0 ? '#00A8A8' : '#F8F8FC'} />
        ))}
        <rect x="36" y="76" width="52" height="38" rx="2" fill="#E9EDF8" stroke="#433B88" strokeWidth="2" />
        <rect x="98" y="76" width="26" height="44" rx="2" fill="#433B88" />
      </svg>
    );
  if (kind % 3 === 1)
    return (
      <svg className="photo-art" viewBox="0 0 160 120" preserveAspectRatio="xMidYMid slice" aria-hidden="true">
        <rect width="160" height="120" fill="#E9EDF8" />
        <path d="M14 26h132" stroke="#462A20" strokeWidth="3" strokeLinecap="round" />
        {[
          ['#433B88', 28],
          ['#00A8A8', 54],
          ['#B7B9E6', 80],
          ['#462A20', 106],
          ['#006B6B', 132],
        ].map(([fill, x]) => (
          <path key={String(x)} d={`M${Number(x) - 8} 32h16l8 8-4 8-4-3v${Number(x) % 3 === 0 ? 56 : 44}h-16v-${Number(x) % 3 === 0 ? 56 : 44}l-4 3-4-8z`} fill={String(fill)} />
        ))}
        <rect y="104" width="160" height="16" fill="#B7B9E6" opacity="0.5" />
      </svg>
    );
  return (
    <svg className="photo-art" viewBox="0 0 160 120" preserveAspectRatio="xMidYMid slice" aria-hidden="true">
      <rect width="160" height="120" fill="#DCF3F3" />
      {[0, 1, 2, 3].map((r) =>
        [0, 1, 2, 3, 4, 5].map((c) => (
          <path
            key={`${r}-${c}`}
            d={`M${c * 32 + (r % 2) * 16 - 8} ${r * 32 + 16}l8-10 8 10-8 10z`}
            fill={(r + c) % 3 === 0 ? '#006B6B' : (r + c) % 3 === 1 ? '#433B88' : '#00A8A8'}
            opacity="0.85"
          />
        )),
      )}
    </svg>
  );
}

export const LOGO_TONES = [
  { bg: '#433B88', fg: '#F8F8FC', name: 'Blueberry' },
  { bg: '#006B6B', fg: '#F8F8FC', name: 'Deep teal' },
  { bg: '#462A20', fg: '#F8F8FC', name: 'Chocolate' },
  { bg: '#2A2459', fg: '#B7B9E6', name: 'Midnight' },
  { bg: '#B7B9E6', fg: '#2A2459', name: 'Lavender' },
  { bg: '#F8F8FC', fg: '#433B88', name: 'Pearl' },
] as const;

export function initials(name: string): string {
  const words = name.trim().split(/\s+/).filter(Boolean);
  if (words.length === 0) return 'M';
  return words
    .slice(0, 2)
    .map((w) => w.charAt(0).toUpperCase())
    .join('');
}

export function Monogram({ name, tone, size = 56 }: { name: string; tone: number; size?: number }) {
  const t = LOGO_TONES[tone] ?? LOGO_TONES[0];
  return (
    <span className="monogram" style={{ width: size, height: size, background: t.bg, color: t.fg, fontSize: size * 0.4 }} aria-hidden="true">
      {initials(name)}
    </span>
  );
}
