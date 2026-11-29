/**
 * Draft model, synthetic sample data, step validation and safe persistence for the preview.
 *
 * Validation reuses the shared contracts wherever a rule already exists (GSTIN pattern and
 * check digit, PIN code, 240-character store address, weekly-hours overlap rules), so this
 * prototype cannot drift from the functional baseline.
 */
import {
  GST_STATES,
  POSTAL_CODE_PATTERN,
  STORE_ADDRESS_MAX,
  formatStoreAddress,
  gstinCheckCharacter,
  isFormatValidGstin,
  validateWeeklyHours,
  type StoreHour,
} from '@myoon/contracts';

export const STEPS = [
  { n: 1, id: 'account', title: 'Create account', short: 'Account' },
  { n: 2, id: 'business', title: 'Business and tax', short: 'Business' },
  { n: 3, id: 'boutique', title: 'Boutique profile', short: 'Boutique' },
  { n: 4, id: 'location', title: 'Location and hours', short: 'Location' },
  { n: 5, id: 'bank', title: 'Bank and payouts', short: 'Payouts' },
  { n: 6, id: 'review', title: 'Agreement and review', short: 'Review' },
  { n: 7, id: 'welcome', title: 'Getting started', short: 'Start' },
] as const;
export const LAST_FORM_STEP = 6;

export interface Interval {
  opensAt: string;
  closesAt: string;
}
export interface DayHours {
  isoWeekday: number;
  open: boolean;
  intervals: Interval[];
}

export type GstRoute = '' | 'gst' | 'non_gst';

/** Everything that may be kept in the browser tab. No bank details, no OTP, no signature strokes. */
export interface Draft {
  mobile: string;
  mobileVerified: boolean;
  email: string;
  termsAccepted: boolean;

  gstRoute: GstRoute;
  gstin: string;
  legalName: string;
  panName: string;
  pan: string;
  enrolmentRef: string;

  storeName: string;
  ownerName: string;
  businessType: string;
  fashionGroups: string[];
  speciality: string;
  description: string;
  logoTone: number;
  photos: (number | null)[];

  addressLine1: string;
  landmark: string;
  city: string;
  stateCode: string;
  postalCode: string;
  pin: { x: number; y: number };
  pinPlaced: boolean;
  pickupFromStore: boolean;
  hours: DayHours[];

  agreementAccepted: boolean;
  signatureMode: 'type' | 'draw';
  signatureTyped: string;

  furthest: number;
  submitted: boolean;
  savedAt: string | null;
}

/** Held in memory only and cleared on reload. Never written to storage, never sent anywhere. */
export interface Sensitive {
  bank: { holder: string; account: string; confirm: string; ifsc: string };
  strokes: { x: number; y: number }[][];
  productDraft: { name: string; group: string; price: string; saved: boolean };
  stockDraft: { units: string; saved: boolean };
}

export type Errors = Record<string, string>;

const defaultHours = (): DayHours[] =>
  [1, 2, 3, 4, 5, 6, 7].map((d) => ({
    isoWeekday: d,
    open: d !== 7,
    intervals: d !== 7 ? [{ opensAt: '10:00', closesAt: '21:00' }] : [],
  }));

export const emptyDraft = (): Draft => ({
  mobile: '',
  mobileVerified: false,
  email: '',
  termsAccepted: false,
  gstRoute: '',
  gstin: '',
  legalName: '',
  panName: '',
  pan: '',
  enrolmentRef: '',
  storeName: '',
  ownerName: '',
  businessType: '',
  fashionGroups: [],
  speciality: '',
  description: '',
  logoTone: 0,
  photos: [null, null, null],
  addressLine1: '',
  landmark: '',
  city: '',
  stateCode: '',
  postalCode: '',
  pin: { x: 54, y: 46 },
  pinPlaced: false,
  pickupFromStore: true,
  hours: defaultHours(),
  agreementAccepted: false,
  signatureMode: 'type',
  signatureTyped: '',
  furthest: 1,
  submitted: false,
  savedAt: null,
});

export const emptySensitive = (): Sensitive => ({
  bank: { holder: '', account: '', confirm: '', ifsc: '' },
  strokes: [],
  productDraft: { name: '', group: '', price: '', saved: false },
  stockDraft: { units: '', saved: false },
});

/** A GSTIN that passes the format and check-digit rule. It is not a registered number. */
export const SAMPLE_GSTIN = (() => {
  const first14 = '33AAKCS1234F1Z';
  return first14 + (gstinCheckCharacter(first14) ?? '0');
})();
/** IFSC prefix reserved for this preview's synthetic bank. */
export const SAMPLE_IFSC = 'MYON0001234';
/** The code the synthetic OTP step accepts. It is shown on screen. */
export const PREVIEW_OTP = '246810';

export const sampleDraft = (): Draft => ({
  ...emptyDraft(),
  mobile: '9876543210',
  mobileVerified: true,
  email: 'hello@kalamcrafthouse.example',
  termsAccepted: true,
  gstRoute: 'gst',
  gstin: SAMPLE_GSTIN,
  legalName: 'Kalam Craft House LLP',
  panName: '',
  pan: '',
  storeName: 'Kalam Craft House',
  ownerName: 'Meenakshi Sundaram',
  businessType: 'llp',
  fashionGroups: ['womenswear', 'accessories'],
  speciality: 'Handloom sarees and block-printed kurtas',
  description:
    'A family-run boutique in Mylapore working directly with weavers from Kanchipuram and Chettinad. Sarees, kurtas and hand-finished accessories, altered in store.',
  logoTone: 0,
  photos: [0, 1, null],
  addressLine1: '14 Kutchery Road, Mylapore',
  landmark: 'Ground floor, opposite the tank',
  city: 'Chennai',
  stateCode: '33',
  postalCode: '600004',
  pin: { x: 58, y: 44 },
  pinPlaced: true,
  pickupFromStore: true,
  hours: [1, 2, 3, 4, 5, 6, 7].map((d) => ({
    isoWeekday: d,
    open: d !== 7,
    intervals:
      d === 7
        ? []
        : d === 6
          ? [
              { opensAt: '10:30', closesAt: '14:00' },
              { opensAt: '17:00', closesAt: '01:00' },
            ]
          : [{ opensAt: '10:30', closesAt: '21:00' }],
  })),
  agreementAccepted: true,
  signatureMode: 'type',
  signatureTyped: 'Meenakshi Sundaram',
  furthest: 6,
});

export const sampleSensitive = (): Sensitive => ({
  ...emptySensitive(),
  bank: { holder: 'Kalam Craft House LLP', account: '000012345678', confirm: '000012345678', ifsc: SAMPLE_IFSC },
});

/* ------------------------------------------------------------------ */
/* Labels                                                              */
/* ------------------------------------------------------------------ */

export const FASHION_GROUPS = [
  { id: 'womenswear', label: 'Womenswear' },
  { id: 'menswear', label: 'Menswear' },
  { id: 'streetwear', label: 'Streetwear' },
  { id: 'footwear', label: 'Footwear' },
  { id: 'luxury', label: 'Luxury' },
  { id: 'accessories', label: 'Accessories' },
] as const;

export const BUSINESS_TYPE_OPTIONS = [
  { value: 'sole_proprietorship', label: 'Sole proprietorship' },
  { value: 'partnership', label: 'Partnership' },
  { value: 'llp', label: 'Limited liability partnership' },
  { value: 'private_limited', label: 'Private limited company' },
  { value: 'other', label: 'Other' },
] as const;

export const WEEKDAYS = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'] as const;

export const stateName = (code: string): string => GST_STATES.find((s) => s.code === code)?.name ?? '';
export const groupLabel = (id: string): string => FASHION_GROUPS.find((g) => g.id === id)?.label ?? id;
export const businessTypeLabel = (v: string): string => BUSINESS_TYPE_OPTIONS.find((o) => o.value === v)?.label ?? '';

/* ------------------------------------------------------------------ */
/* Formatting                                                          */
/* ------------------------------------------------------------------ */

export const digits = (v: string): string => v.replace(/\D/g, '');
export const formatMobile = (v: string): string => {
  const d = digits(v).slice(0, 10);
  return d.length > 5 ? `${d.slice(0, 5)} ${d.slice(5)}` : d;
};
export const maskAccount = (v: string): string => (v.length <= 4 ? v : `${'•'.repeat(Math.min(v.length - 4, 8))} ${v.slice(-4)}`);
export const maskMobile = (v: string): string => (v.length === 10 ? `+91 ${v.slice(0, 2)}••• ••${v.slice(-3)}` : v);

export const fullAddress = (d: Draft): string =>
  formatStoreAddress({ addressLine1: d.addressLine1, addressLine2: d.landmark, city: d.city, stateCode: d.stateCode, postalCode: d.postalCode });

export const to12h = (t: string): string => {
  const [h = 0, m = 0] = t.split(':').map(Number);
  const suffix = h >= 12 ? 'pm' : 'am';
  const hour = h % 12 === 0 ? 12 : h % 12;
  return m === 0 ? `${hour} ${suffix}` : `${hour}:${String(m).padStart(2, '0')} ${suffix}`;
};
export const minutes = (t: string): number => {
  const [h = 0, m = 0] = t.split(':').map(Number);
  return h * 60 + m;
};
export const isOvernight = (i: Interval): boolean => minutes(i.closesAt) < minutes(i.opensAt);

export const flatHours = (hours: DayHours[]): StoreHour[] =>
  hours.flatMap((d) => (d.open ? d.intervals.map((i) => ({ isoWeekday: d.isoWeekday, opensAt: i.opensAt, closesAt: i.closesAt })) : []));

/** "Mon–Fri 10:30 am – 9 pm" style lines, grouping consecutive days with identical hours. */
export function summariseHours(hours: DayHours[]): { days: string; text: string }[] {
  const key = (d: DayHours) =>
    d.open && d.intervals.length > 0
      ? d.intervals.map((i) => `${to12h(i.opensAt)} – ${to12h(i.closesAt)}${isOvernight(i) ? ' (next day)' : ''}`).join(', ')
      : 'Closed';
  const out: { from: number; to: number; text: string }[] = [];
  for (const d of hours) {
    const last = out[out.length - 1];
    const text = key(d);
    if (last && last.text === text) last.to = d.isoWeekday;
    else out.push({ from: d.isoWeekday, to: d.isoWeekday, text });
  }
  const short = (n: number) => (WEEKDAYS[n - 1] ?? '').slice(0, 3);
  return out.map((g) => ({ days: g.from === g.to ? short(g.from) : `${short(g.from)} – ${short(g.to)}`, text: g.text }));
}

/* ------------------------------------------------------------------ */
/* Validation                                                          */
/* ------------------------------------------------------------------ */

const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
export const PAN_PATTERN = /^[A-Z]{5}[0-9]{4}[A-Z]$/;
export const IFSC_PATTERN = /^[A-Z]{4}0[A-Z0-9]{6}$/;
export const DESCRIPTION_MIN = 30;

export type GstinState = 'empty' | 'typing' | 'bad_pattern' | 'bad_check' | 'format_ok';
export function gstinState(value: string): GstinState {
  const v = value.trim().toUpperCase();
  if (v === '') return 'empty';
  if (v.length < 15) return 'typing';
  if (isFormatValidGstin(v)) return 'format_ok';
  return /^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$/.test(v) ? 'bad_check' : 'bad_pattern';
}

export function validateStep(step: number, d: Draft, s: Sensitive): Errors {
  const e: Errors = {};
  const has = (v: string) => v.trim() !== '';

  if (step === 1) {
    if (!/^[6-9][0-9]{9}$/.test(d.mobile)) e.mobile = 'Enter a 10-digit Indian mobile number.';
    else if (!d.mobileVerified) e.otp = 'Confirm your mobile number with the 6-digit code.';
    if (!has(d.email)) e.email = 'Enter your email address.';
    else if (!EMAIL.test(d.email.trim())) e.email = 'Enter an email address like name@shop.in.';
    if (!d.termsAccepted) e.terms = 'Agree to the Seller Terms and Privacy Policy to continue.';
  }

  if (step === 2) {
    if (d.gstRoute === '') e.gstRoute = 'Choose whether your business is GST-registered.';
    if (d.gstRoute === 'gst') {
      const st = gstinState(d.gstin);
      if (st === 'empty') e.gstin = 'Enter your 15-character GSTIN.';
      else if (st === 'typing' || st === 'bad_pattern') e.gstin = `Enter a 15-character GSTIN, such as ${SAMPLE_GSTIN}.`;
      else if (st === 'bad_check') e.gstin = 'The last character does not match this GSTIN’s check digit. Look for a typing mistake.';
      if (!has(d.legalName)) e.legalName = 'Enter the legal name on your GST certificate.';
    }
    if (d.gstRoute === 'non_gst') {
      if (!has(d.panName)) e.panName = 'Enter the name exactly as it appears on the PAN card.';
      if (!has(d.pan)) e.pan = 'Enter the 10-character PAN.';
      else if (!PAN_PATTERN.test(d.pan)) e.pan = 'A PAN has 5 letters, 4 digits and 1 letter, such as ABCDE1234F.';
    }
  }

  if (step === 3) {
    if (!has(d.storeName)) e.storeName = 'Enter your boutique name.';
    if (!has(d.ownerName)) e.ownerName = 'Enter the name of the owner or main contact.';
    if (d.businessType === '') e.businessType = 'Choose your business type.';
    if (d.fashionGroups.length === 0) e.fashionGroups = 'Choose at least one category you sell.';
    if (!has(d.description)) e.description = 'Describe your boutique for customers.';
    else if (d.description.trim().length < DESCRIPTION_MIN)
      e.description = `Write at least ${DESCRIPTION_MIN} characters so customers know what you sell.`;
  }

  if (step === 4) {
    if (!has(d.addressLine1)) e.addressLine1 = 'Enter the street address of your boutique.';
    if (!has(d.city)) e.city = 'Enter the city.';
    if (d.stateCode === '') e.stateCode = 'Choose the state.';
    else if (d.gstRoute === 'gst' && gstinState(d.gstin) === 'format_ok' && d.gstin.slice(0, 2) !== d.stateCode)
      e.stateCode = `Your GSTIN is registered in ${stateName(d.gstin.slice(0, 2))}. The boutique address must be in the same state.`;
    if (!has(d.postalCode)) e.postalCode = 'Enter the 6-digit PIN code.';
    else if (!POSTAL_CODE_PATTERN.test(d.postalCode)) e.postalCode = 'A PIN code has 6 digits and does not start with 0.';
    const length = fullAddress(d).length;
    if (length > STORE_ADDRESS_MAX)
      e.addressLine1 = `The full address is ${length} characters. A store address can have at most ${STORE_ADDRESS_MAX}. Shorten the street or landmark.`;
    if (!d.pinPlaced) e.pin = 'Place the pin where your boutique entrance is.';
    const flat = flatHours(d.hours);
    const emptyOpenDay = d.hours.find((day) => day.open && day.intervals.length === 0);
    if (flat.length === 0) e.hours = 'Add opening hours for at least one day.';
    else if (emptyOpenDay) e.hours = `${WEEKDAYS[emptyOpenDay.isoWeekday - 1]} is marked open but has no hours. Add hours or mark it closed.`;
    else {
      const result = validateWeeklyHours(flat);
      if (!result.valid) e.hours = result.issues[0]?.message ?? 'Check the opening hours.';
    }
  }

  if (step === 5) {
    const b = s.bank;
    if (!has(b.holder)) e.holder = 'Enter the account holder name as the bank has it.';
    if (!has(b.account)) e.account = 'Enter the account number.';
    else if (!/^[0-9]{9,18}$/.test(b.account)) e.account = 'An account number has 9 to 18 digits.';
    if (!has(b.confirm)) e.confirm = 'Enter the account number again.';
    else if (b.confirm !== b.account) e.confirm = 'The two account numbers do not match.';
    if (!has(b.ifsc)) e.ifsc = 'Enter the 11-character IFSC.';
    else if (!IFSC_PATTERN.test(b.ifsc)) e.ifsc = 'An IFSC has 4 letters, a zero, then 6 letters or digits.';
  }

  if (step === 6) {
    if (!d.agreementAccepted) e.agreement = 'Confirm that you have read the agreement.';
    if (d.signatureMode === 'type' && !has(d.signatureTyped)) e.signature = 'Type your full name to sign.';
    if (d.signatureMode === 'draw' && s.strokes.length === 0) e.signature = 'Draw your signature in the box.';
  }
  return e;
}

/** First step (1–6) that still has problems, for the final submit and for deep links. */
export function firstIncompleteStep(d: Draft, s: Sensitive): number | null {
  for (let n = 1; n <= LAST_FORM_STEP; n += 1) if (Object.keys(validateStep(n, d, s)).length > 0) return n;
  return null;
}

/* ------------------------------------------------------------------ */
/* Persistence: this browser tab only, non-sensitive fields only        */
/* ------------------------------------------------------------------ */

const KEY = 'myoon-onboarding-preview-v1';

export function loadDraft(): Draft | null {
  try {
    const raw = window.sessionStorage.getItem(KEY);
    if (!raw) return null;
    const parsed = JSON.parse(raw) as Partial<Draft>;
    return { ...emptyDraft(), ...parsed };
  } catch {
    return null;
  }
}
export function storeDraft(d: Draft): boolean {
  try {
    window.sessionStorage.setItem(KEY, JSON.stringify(d));
    return true;
  } catch {
    return false;
  }
}
export function clearDraft(): void {
  try {
    window.sessionStorage.removeItem(KEY);
  } catch {
    /* storage unavailable: nothing to clear */
  }
}

export { GST_STATES, STORE_ADDRESS_MAX };
