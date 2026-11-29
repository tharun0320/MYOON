/**
 * Line icons used only on /register. Drawn on the same 24px grid and stroke as the portal's
 * shared Icon set, but two-tone: the main shape takes the current colour and the small
 * "action" stroke (the plus, the tick) takes the brand turquoise.
 */
const ICONS = {
  userPlus: {
    main: 'M10 11a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7zM3.5 20c.6-3.6 3.2-6 6.5-6 1.3 0 2.5.35 3.5 1',
    accent: 'M18 13.5v6M15 16.5h6',
  },
  package: {
    main: 'M12 3 20 7.5v9L12 21l-8-4.5v-9zM4 7.5l8 4.5 8-4.5M12 12v9',
    accent: '',
  },
  clipboardCheck: {
    main: 'M9 4.5H7.5A1.5 1.5 0 0 0 6 6v13.5A1.5 1.5 0 0 0 7.5 21h9a1.5 1.5 0 0 0 1.5-1.5V6a1.5 1.5 0 0 0-1.5-1.5H15M9 3h6v3H9z',
    accent: 'm9 13.5 2.2 2.2 4-4.2',
  },
  storePerformance: {
    main: 'M4 4v15a1 1 0 0 0 1 1h15',
    accent: 'm7 14 3.5-3.5 3 2.5 5.5-6M15.5 7H19v3.5',
  },
  storefront: {
    main: 'M4 9.5 5.5 4h13L20 9.5M4 9.5a2.67 2.67 0 0 0 5.33 0 2.67 2.67 0 0 0 5.34 0 2.67 2.67 0 0 0 5.33 0M5.5 12.5V20h13v-7.5M10 20v-4.5h4V20M9.33 9.5 10 4M14.67 9.5 14 4',
    accent: '',
  },
  arrowRight: {
    main: 'M5 12h14M13 6l6 6-6 6',
    accent: '',
  },
} as const;

export type RegisterIconName = keyof typeof ICONS;

export function RegisterIcon({ name, size = 24 }: { name: RegisterIconName; size?: number }) {
  const { main, accent } = ICONS[name];
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth={1.7}
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
      focusable="false"
    >
      <path d={main} />
      {accent !== '' ? <path d={accent} stroke="var(--c-secondary)" /> : null}
    </svg>
  );
}
