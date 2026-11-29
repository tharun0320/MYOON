const PATHS = {
  check: <path d="M5 12.5l4.5 4.5L19 7.5" />,
  back: <path d="M14.5 6l-6 6 6 6" />,
  chevron: <path d="M6 9l6 6 6-6" />,
  lock: (
    <>
      <rect x="5" y="10.5" width="14" height="9.5" rx="2" />
      <path d="M8 10.5V8a4 4 0 018 0v2.5" />
    </>
  ),
  shield: (
    <>
      <path d="M12 3.5l7 2.6v5.4c0 4.2-2.9 7.6-7 9-4.1-1.4-7-4.8-7-9V6.1l7-2.6z" />
      <path d="M9 12l2.2 2.2L15.2 10" />
    </>
  ),
  pin: (
    <>
      <path d="M12 21s6.5-5.6 6.5-11A6.5 6.5 0 005.5 10c0 5.4 6.5 11 6.5 11z" />
      <circle cx="12" cy="10" r="2.3" />
    </>
  ),
  clock: (
    <>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M12 7.5V12l3 2" />
    </>
  ),
  plus: <path d="M12 5.5v13M5.5 12h13" />,
  close: <path d="M6.5 6.5l11 11M17.5 6.5l-11 11" />,
  info: (
    <>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M12 11v5.5M12 7.6v.2" />
    </>
  ),
  alert: (
    <>
      <path d="M12 4l9 15.5H3L12 4z" />
      <path d="M12 10v4.5M12 16.9v.2" />
    </>
  ),
  eye: (
    <>
      <path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z" />
      <circle cx="12" cy="12" r="2.8" />
    </>
  ),
  eyeOff: (
    <>
      <path d="M4 4l16 16M9.9 6A8.600 8.600 0 0112 5.500c6 0 9.500 6.500 9.500 6.500a15.400 15.400 0 01-3 3.700M6.300 7.600A15.200 15.200 0 002.500 12S6 18.500 12 18.500a8.900 8.900 0 003.600-.800" />
    </>
  ),
  edit: <path d="M4.500 19.500l1-4L16 5l3 3L8.500 18.500l-4 1zM14 7l3 3" />,
  store: (
    <>
      <path d="M4 9.500l1.500-5h13l1.500 5M5 9.500V20h14V9.500" />
      <path d="M4 9.500a2.700 2.700 0 005.300 0 2.700 2.700 0 005.400 0 2.700 2.700 0 005.300 0M10 20v-5.500h4V20" />
    </>
  ),
  bank: <path d="M3.500 9.500L12 4l8.500 5.500M5 9.500h14M6.500 9.500V17M10.200 9.500V17M13.800 9.500V17M17.500 9.500V17M4 20h16M5 17h14" />,
  tag: (
    <>
      <path d="M3.500 12.200V4.500h7.700l9.300 9.300-7.700 7.700-9.300-9.300z" />
      <circle cx="8" cy="9" r="1.300" />
    </>
  ),
  box: <path d="M3.500 8L12 3.500 20.500 8v8L12 20.500 3.500 16V8zM3.500 8L12 12.500 20.500 8M12 12.500v8" />,
  doc: <path d="M6 3.500h8l4 4V20.500H6V3.500zM14 3.500v4h4M9 12h6M9 15.500h6" />,
  phone: (
    <>
      <rect x="7" y="3" width="10" height="18" rx="2.200" />
      <path d="M11 17.800h2" />
    </>
  ),
  undo: <path d="M8 7L4 11l4 4M4.500 11H14a5 5 0 010 10h-3" />,
  spark: <path d="M12 4v4M12 16v4M4 12h4M16 12h4M6.500 6.500l2.500 2.500M15 15l2.500 2.500M17.500 6.500L15 9M9 15l-2.500 2.500" />,
} as const;

export type IconName = keyof typeof PATHS;

export function Icon({ name, size = 20 }: { name: IconName; size?: number }) {
  return (
    <svg
      className="icon"
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.75"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
      focusable="false"
    >
      {PATHS[name]}
    </svg>
  );
}
