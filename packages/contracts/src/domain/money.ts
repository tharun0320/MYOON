import { z } from 'zod';

/**
 * Money is always an integer number of paise (1 INR = 100 paise), matching the
 * `*_paise bigint` columns and the `currency = 'INR'` checks in the MYOON schema.
 * Floating-point rupee values are never accepted.
 *
 * PostgREST serialises `bigint` as a JSON number. Values above
 * Number.MAX_SAFE_INTEGER (≈ ₹90 trillion) are rejected rather than rounded.
 */
export const PaiseSchema = z.number().int().safe().brand<'Paise'>();
export type Paise = z.infer<typeof PaiseSchema>;

export const NonNegativePaiseSchema = PaiseSchema.refine((value) => value >= 0, {
  message: 'Amount cannot be negative',
});

/** Strictly positive, as on `product_offers.price_paise` and `order_items.unit_price_paise`. */
export const PositivePaiseSchema = PaiseSchema.refine((value) => value > 0, {
  message: 'Amount must be greater than zero',
});

export const CurrencySchema = z.literal('INR');
export type Currency = z.infer<typeof CurrencySchema>;

export function paise(value: number): Paise {
  return PaiseSchema.parse(value);
}

export function addPaise(...values: readonly Paise[]): Paise {
  return paise(values.reduce<number>((sum, value) => sum + value, 0));
}

const inrFormatter = new Intl.NumberFormat('en-IN', {
  style: 'currency',
  currency: 'INR',
  minimumFractionDigits: 2,
  maximumFractionDigits: 2,
});

const inrWholeFormatter = new Intl.NumberFormat('en-IN', {
  style: 'currency',
  currency: 'INR',
  minimumFractionDigits: 0,
  maximumFractionDigits: 0,
});

/** Largest price a seller may type: ₹10,00,000.00. A UI bound only; the server sets the real one. */
export const MAX_INPUT_PAISE = 100_000_000;

/**
 * Converts what a person typed in rupees ("1,899", "1899.5", "₹1,899.50") to
 * integer paise using string arithmetic only, so no floating-point rounding
 * can creep in. Returns null for anything that is not a plain amount with at
 * most two decimals. This is input parsing, not price calculation: the server
 * still validates and decides every price.
 */
export function parseRupeesToPaise(input: string): Paise | null {
  const cleaned = input.trim().replace(/^₹\s*/, '').replace(/,/g, '');
  const match = /^(\d{1,9})(?:\.(\d{1,2}))?$/.exec(cleaned);
  if (match === null) return null;
  const rupees = match[1] ?? '0';
  const fraction = (match[2] ?? '').padEnd(2, '0');
  const value = Number(rupees) * 100 + Number(fraction);
  return PaiseSchema.safeParse(value).success ? (value as Paise) : null;
}

/** Inverse of parseRupeesToPaise for prefilling inputs: 189950 → "1899.50". */
export function paiseToRupeesInput(value: Paise): string {
  const whole = Math.trunc(value / 100);
  const fraction = String(value % 100).padStart(2, '0');
  return fraction === '00' ? String(whole) : `${String(whole)}.${fraction}`;
}

/**
 * Formats paise for display only. Integer arithmetic stays in paise; the
 * division here never feeds back into a calculation.
 */
export function formatPaise(value: Paise, options: { whole?: boolean } = {}): string {
  const rupees = value / 100;
  if (options.whole === true && value % 100 === 0) {
    return inrWholeFormatter.format(rupees);
  }
  return inrFormatter.format(rupees);
}
