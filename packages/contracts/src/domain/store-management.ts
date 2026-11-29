/**
 * Store management domain models (Stage S1B-4A, S0 §7.3, Proposal 026).
 *
 * SQL ground truth vs Proposal 026 / fixture fields:
 * - `public.stores` (20261104060738_home_catalog.sql):
 *   - SQL columns: `id`, `name`, `category_label`, `fashion_groups`, `logo_url` (nullable),
 *     `cover_image_url` (`text NOT NULL DEFAULT ''`), `address` (`text NOT NULL DEFAULT ''`),
 *     `description` (nullable), `location` (nullable geography, omitted from UI),
 *     `location_verified`, `time_zone`, `status`, `is_verified`, `is_demo`, `created_at`, `updated_at`.
 *   - Fixture / Proposal 026 fields NOT YET in SQL: `contactEmail`, `contactPhone`, `revision`.
 * - `public.store_hours` (20261104060738_home_catalog.sql):
 *   - SQL columns: `(store_id, iso_weekday, opens_at)` PK, `closes_at`.
 * - `public.store_hour_exceptions` (20261104060738_home_catalog.sql & 20261105085901_store_hours_exception_fix.sql):
 *   - SQL columns: `(store_id, local_date)` PK, `is_closed`, `opens_at`, `closes_at`, `created_at`.
 *   - Fixture / Proposal 026 field NOT YET in SQL: `reason`.
 * - `public.store_delivery_policies` & `store_serviceable_pincodes` (20261109122703_checkout_quotes.sql)
 * - `public.store_tax_profiles` (20261109122703_checkout_quotes.sql)
 * - Fixture / Proposal 026 concurrency field: `scheduleRevision` on `SellerStoreDetailsSchema`.
 */
import { z } from 'zod';
import { StoreIdSchema, TimestampSchema } from './ids';
import { StoreStatusSchema } from './store';

/** Optimistic concurrency revision token (matching product/inventory revisions). */
export const StoreRevisionSchema = z.number().int().min(1);
export type StoreRevision = z.infer<typeof StoreRevisionSchema>;

/** Time string in 24-hour format (HH:MM or HH:MM:SS). */
export const TimeStringSchema = z
  .string()
  .regex(/^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d)?$/, 'Expected time in HH:MM or HH:MM:SS format');
export type TimeString = z.infer<typeof TimeStringSchema>;

/** Validated contact email (proposed Proposal 026 column; not yet on `public.stores`). */
export const ContactEmailSchema = z
  .string()
  .trim()
  .email('Enter a valid contact email address')
  .max(254);

/** Checks a store contact phone string (accepts Indian +91 / 10-digit or international E.164 digits). */
export function isValidContactPhone(value: string): boolean {
  const trimmed = value.trim();
  if (trimmed.length === 0 || trimmed.length > 30) return false;
  if (/[^\d+\s()-]/.test(trimmed)) return false;
  const compact = trimmed.replace(/[\s()-]/g, '');
  return /^(\+91\d{10}|[6-9]\d{9}|\+\d{10,15})$/.test(compact);
}

/** Validated contact phone (proposed Proposal 026 column; not yet on `public.stores`). */
export const ContactPhoneSchema = z
  .string()
  .trim()
  .max(30)
  .refine(isValidContactPhone, {
    message: 'Enter a valid phone number (10 digits or E.164 with country code, e.g. +91 00000 00000)',
  });

/** ISO weekday smallint: 1 = Monday ... 7 = Sunday (PostgreSQL isodow). */
export const IsoWeekdaySchema = z.number().int().min(1).max(7);
export type IsoWeekday = z.infer<typeof IsoWeekdaySchema>;

export const ISO_WEEKDAY_NAMES: Readonly<Record<number, string>> = {
  1: 'Monday',
  2: 'Tuesday',
  3: 'Wednesday',
  4: 'Thursday',
  5: 'Friday',
  6: 'Saturday',
  7: 'Sunday',
};

export const ISO_WEEKDAY_SHORT_NAMES: Readonly<Record<number, string>> = {
  1: 'Mon',
  2: 'Tue',
  3: 'Wed',
  4: 'Thu',
  5: 'Fri',
  6: 'Sat',
  7: 'Sun',
};

/**
 * Weekly hours schedule row in `public.store_hours`.
 * Equal opening and closing times are rejected (use explicit intervals).
 * When `closesAt < opensAt`, the interval crosses midnight into the next day.
 */
export const StoreHourSchema = z
  .object({
    isoWeekday: IsoWeekdaySchema,
    opensAt: TimeStringSchema,
    closesAt: TimeStringSchema,
  })
  .refine((data) => data.opensAt.slice(0, 5) !== data.closesAt.slice(0, 5), {
    message: 'Opening and closing times cannot be equal',
    path: ['closesAt'],
  });
export type StoreHour = z.infer<typeof StoreHourSchema>;

/** Date-specific single-day exception in `public.store_hour_exceptions`. */
export const StoreHourExceptionSchema = z
  .object({
    localDate: z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Expected YYYY-MM-DD date format'),
    isClosed: z.boolean(),
    opensAt: TimeStringSchema.nullable().optional(),
    closesAt: TimeStringSchema.nullable().optional(),
    /** Proposed / UI reason metadata (not yet a SQL column in `public.store_hour_exceptions`). */
    reason: z.string().max(200).nullable().optional(),
  })
  .refine(
    (data) => data.isClosed || (Boolean(data.opensAt) && Boolean(data.closesAt)),
    { message: 'When not closed all day, both opensAt and closesAt are required' }
  )
  .refine(
    (data) =>
      data.isClosed ||
      !data.opensAt ||
      !data.closesAt ||
      data.opensAt.slice(0, 5) !== data.closesAt.slice(0, 5),
    { message: 'Special opening and closing times cannot be equal', path: ['closesAt'] }
  );
export type StoreHourException = z.infer<typeof StoreHourExceptionSchema>;

/**
 * Store profile matching `public.stores` plus Proposal 026 fields (`contactEmail`, `contactPhone`, `revision`).
 * Note SQL nullability: `logo_url` is nullable (`string | null`), while `cover_image_url` is `text NOT NULL DEFAULT ''`.
 */
export const StoreProfileSchema = z.object({
  id: StoreIdSchema,
  name: z.string().min(1).max(120),
  categoryLabel: z.string().max(80),
  fashionGroups: z.array(z.string()),
  logoUrl: z.string().nullable(),
  coverImageUrl: z.string(),
  address: z.string().max(240),
  description: z.string().max(2000).nullable(),
  contactEmail: ContactEmailSchema.nullable().optional(),
  contactPhone: ContactPhoneSchema.nullable().optional(),
  timeZone: z.string().min(1),
  status: StoreStatusSchema,
  isVerified: z.boolean(),
  locationVerified: z.boolean(),
  isDemo: z.boolean(),
  updatedAt: TimestampSchema,
  revision: StoreRevisionSchema,
});
export type StoreProfile = z.infer<typeof StoreProfileSchema>;

/** Store delivery policy summary matching `public.store_delivery_policies`. */
export const StoreDeliveryPolicySummarySchema = z.object({
  status: z.enum(['UNCONFIGURED', 'ACTIVE', 'SUSPENDED']),
  coverageMode: z.enum(['EXPLICIT_PIN_ALLOWLIST', 'POLICY_NOT_READY', 'SUSPENDED']),
  baseFeePaise: z.number().int().nonnegative().nullable(),
  minOrderPaise: z.number().int().nonnegative().nullable(),
  freeDeliveryThresholdPaise: z.number().int().nonnegative().nullable(),
  quoteValiditySeconds: z.number().int().positive(),
  serviceablePincodesCount: z.number().int().nonnegative(),
  samplePincodes: z.array(z.string().regex(/^[1-9][0-9]{5}$/)),
  approvalNotes: z.string().nullable().optional(),
});
export type StoreDeliveryPolicySummary = z.infer<typeof StoreDeliveryPolicySummarySchema>;

/** Store tax profile summary matching `public.store_tax_profiles`. */
export const StoreTaxProfileSummarySchema = z.object({
  legalName: z.string().min(1).max(200),
  tradeName: z.string().max(200).nullable(),
  gstin: z.string().nullable(),
  gstRegistered: z.boolean(),
  sellerStateCode: z.string().length(2),
  taxpayerType: z.enum(['regular', 'composition', 'unregistered', 'sez']),
  taxModel: z.enum(['inclusive', 'exclusive', 'exempt']),
  deliveryTaxRateBasisPoints: z.number().int().nonnegative(),
  taxInvoiceEligible: z.boolean(),
  verificationStatus: z.enum(['unverified', 'verified', 'suspended', 'rejected']),
  verifiedAt: TimestampSchema.nullable().optional(),
  verificationSource: z.string().nullable().optional(),
});
export type StoreTaxProfileSummary = z.infer<typeof StoreTaxProfileSummarySchema>;

/** Composite details returned by `seller_store_get`. */
export const SellerStoreDetailsSchema = z.object({
  profile: StoreProfileSchema,
  weeklyHours: z.array(StoreHourSchema),
  exceptions: z.array(StoreHourExceptionSchema),
  deliveryPolicy: StoreDeliveryPolicySummarySchema.nullable(),
  taxProfile: StoreTaxProfileSummarySchema.nullable(),
  /** Proposed Proposal 026 optimistic-concurrency revision for weeklyHours + exceptions. */
  scheduleRevision: StoreRevisionSchema,
});
export type SellerStoreDetails = z.infer<typeof SellerStoreDetailsSchema>;

// Helper functions

function normalizeHHMM(time: string): string {
  return time.slice(0, 5);
}

function normalizeHHMMSS(time: string): string {
  const hhmm = normalizeHHMM(time);
  return time.length >= 8 ? time.slice(0, 8) : `${hhmm}:00`;
}

function timeToMinutes(time: string): number {
  const [hh, mm] = normalizeHHMM(time).split(':').map(Number);
  return (hh ?? 0) * 60 + (mm ?? 0);
}

/** Returns true if interval spans midnight into the next day (closesAt < opensAt). */
export function isOvernightInterval(opensAt: string, closesAt: string): boolean {
  const normOpen = normalizeHHMM(opensAt);
  const normClose = normalizeHHMM(closesAt);
  return normClose < normOpen;
}

/** Formats a 24-hr time range for presentation (e.g. "10:00 – 21:00" or "18:00 – 02:00 (overnight)"). */
export function formatOperatingHours(opensAt: string, closesAt: string): string {
  const open = normalizeHHMM(opensAt);
  const close = normalizeHHMM(closesAt);
  if (isOvernightInterval(open, close)) {
    return `${open} – ${close} (overnight)`;
  }
  return `${open} – ${close}`;
}

export interface WeeklyHoursValidationIssue {
  readonly isoWeekday: number;
  readonly intervalIndex: number;
  readonly code: 'INVALID_TIME' | 'EQUAL_TIMES' | 'DUPLICATE_START' | 'OVERLAP';
  readonly message: string;
}

export type WeeklyHoursValidationResult =
  | { readonly valid: true; readonly issues: readonly [] }
  | { readonly valid: false; readonly issues: readonly WeeklyHoursValidationIssue[] };

const MINUTES_PER_DAY = 1440;
const MINUTES_PER_WEEK = 7 * MINUTES_PER_DAY;
const HHMM_REGEX = /^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d)?$/;

/**
 * Validates weekly operating hours across all 7 days, including:
 * - valid 24-hour HH:MM values
 * - rejection of equal opening & closing times
 * - rejection of duplicate `(isoWeekday, opensAt)` PK rows
 * - rejection of overlapping intervals within the same day, across midnight, and Sunday -> Monday wrap-around.
 */
export function validateWeeklyHours(hours: readonly StoreHour[]): WeeklyHoursValidationResult {
  const issues: WeeklyHoursValidationIssue[] = [];

  interface ProjectedInterval {
    readonly index: number;
    readonly hour: StoreHour;
    readonly segments: readonly [number, number][];
  }

  const projected: ProjectedInterval[] = [];

  hours.forEach((hour, index) => {
    if (!HHMM_REGEX.test(hour.opensAt) || !HHMM_REGEX.test(hour.closesAt)) {
      issues.push({
        isoWeekday: hour.isoWeekday,
        intervalIndex: index,
        code: 'INVALID_TIME',
        message: `${ISO_WEEKDAY_NAMES[hour.isoWeekday] ?? 'Day'}: Enter valid 24-hour times (HH:MM).`,
      });
      return;
    }

    const open = normalizeHHMM(hour.opensAt);
    const close = normalizeHHMM(hour.closesAt);
    if (open === close) {
      issues.push({
        isoWeekday: hour.isoWeekday,
        intervalIndex: index,
        code: 'EQUAL_TIMES',
        message: `${ISO_WEEKDAY_NAMES[hour.isoWeekday] ?? 'Day'}: Opening and closing times cannot be equal (${open}).`,
      });
      return;
    }

    const dayBase = (hour.isoWeekday - 1) * MINUTES_PER_DAY;
    const openMin = timeToMinutes(open);
    const closeMin = timeToMinutes(close);
    const start = dayBase + openMin;
    const end = closeMin < openMin ? dayBase + MINUTES_PER_DAY + closeMin : dayBase + closeMin;

    const segments: [number, number][] =
      end <= MINUTES_PER_WEEK
        ? [[start, end]]
        : [
            [start, MINUTES_PER_WEEK],
            [0, end - MINUTES_PER_WEEK],
          ];

    projected.push({ index, hour, segments });
  });

  for (let i = 0; i < projected.length; i++) {
    const a = projected[i];
    if (!a) continue;
    for (let j = i + 1; j < projected.length; j++) {
      const b = projected[j];
      if (!b) continue;

      const aOpen = normalizeHHMM(a.hour.opensAt);
      const bOpen = normalizeHHMM(b.hour.opensAt);

      if (a.hour.isoWeekday === b.hour.isoWeekday && aOpen === bOpen) {
        issues.push({
          isoWeekday: b.hour.isoWeekday,
          intervalIndex: b.index,
          code: 'DUPLICATE_START',
          message: `${ISO_WEEKDAY_NAMES[b.hour.isoWeekday] ?? 'Day'}: Duplicate interval starting at ${bOpen}.`,
        });
        continue;
      }

      const overlaps = a.segments.some(([a0, a1]) =>
        b.segments.some(([b0, b1]) => a0 < b1 && b0 < a1)
      );
      if (overlaps) {
        if (a.hour.isoWeekday === b.hour.isoWeekday) {
          const dayName = ISO_WEEKDAY_NAMES[a.hour.isoWeekday] ?? 'Day';
          const msg = `${dayName}: ${aOpen} – ${normalizeHHMM(a.hour.closesAt)} overlaps with ${bOpen} – ${normalizeHHMM(b.hour.closesAt)}.`;
          issues.push({ isoWeekday: a.hour.isoWeekday, intervalIndex: a.index, code: 'OVERLAP', message: msg });
          issues.push({ isoWeekday: b.hour.isoWeekday, intervalIndex: b.index, code: 'OVERLAP', message: msg });
        } else {
          // Cross-midnight (including Sunday -> Monday) overlap
          const overnightFirst = isOvernightInterval(a.hour.opensAt, a.hour.closesAt) && ((a.hour.isoWeekday % 7) + 1 === b.hour.isoWeekday);
          const source = overnightFirst ? a : b;
          const next = overnightFirst ? b : a;
          const sourceDay = ISO_WEEKDAY_NAMES[source.hour.isoWeekday] ?? 'Day';
          const nextDay = ISO_WEEKDAY_NAMES[next.hour.isoWeekday] ?? 'Next day';
          const msg = `${sourceDay} overnight (${normalizeHHMM(source.hour.opensAt)} – ${normalizeHHMM(source.hour.closesAt)}) overlaps ${nextDay} (${normalizeHHMM(next.hour.opensAt)} – ${normalizeHHMM(next.hour.closesAt)}).`;
          issues.push({ isoWeekday: source.hour.isoWeekday, intervalIndex: source.index, code: 'OVERLAP', message: msg });
          issues.push({ isoWeekday: next.hour.isoWeekday, intervalIndex: next.index, code: 'OVERLAP', message: msg });
        }
      }
    }
  }

  return issues.length === 0 ? { valid: true, issues: [] } : { valid: false, issues };
}

export const StoreHoursReplaceSchema = z.array(StoreHourSchema).superRefine((hours, ctx) => {
  const result = validateWeeklyHours(hours);
  if (!result.valid) {
    const seen = new Set<string>();
    for (const issue of result.issues) {
      if (seen.has(issue.message)) continue;
      seen.add(issue.message);
      ctx.addIssue({
        code: 'custom',
        message: issue.message,
        path: [issue.intervalIndex],
      });
    }
  }
});

export interface StoreLocalDateTimeParts {
  readonly localDate: string;
  readonly previousLocalDate: string;
  readonly localTime: string; // HH:MM:SS
  readonly isoWeekday: IsoWeekday;
}

/** Formats calendar date +/- days using pure UTC calendar math (YYYY-MM-DD). */
export function addDaysToLocalDate(localDate: string, days: number): string {
  const [y, m, d] = localDate.split('-').map(Number);
  const dt = new Date(Date.UTC(y ?? 2026, (m ?? 1) - 1, (d ?? 1) + days));
  return dt.toISOString().slice(0, 10);
}

/** Converts an instant `at` into the store's `timeZone` (e.g. `Asia/Kolkata`), independent of host TZ. */
export function getLocalPartsInTimeZone(at: Date, timeZone: string): StoreLocalDateTimeParts {
  const formatter = new Intl.DateTimeFormat('en-CA', {
    timeZone,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hourCycle: 'h23',
  });
  const parts = formatter.formatToParts(at);
  const get = (type: Intl.DateTimeFormatPartTypes) => parts.find((p) => p.type === type)?.value ?? '00';
  const year = get('year');
  const month = get('month');
  const day = get('day');
  const hourRaw = get('hour');
  const hour = hourRaw === '24' ? '00' : hourRaw;
  const minute = get('minute');
  const second = get('second');

  const localDate = `${year}-${month}-${day}`;
  const previousLocalDate = addDaysToLocalDate(localDate, -1);
  const utcDay = new Date(Date.UTC(Number(year), Number(month) - 1, Number(day))).getUTCDay();
  const isoWeekday = (utcDay === 0 ? 7 : utcDay) as IsoWeekday;

  return {
    localDate,
    previousLocalDate,
    localTime: `${hour}:${minute}:${second}`,
    isoWeekday,
  };
}

/** Returns YYYY-MM-DD in the given IANA timezone. */
export function getLocalDateInTimeZone(at: Date, timeZone: string): string {
  return getLocalPartsInTimeZone(at, timeZone).localDate;
}

export interface StoreOpenEvaluation {
  readonly state: 'open' | 'closed' | 'unknown';
  readonly localDate: string;
  readonly previousLocalDate: string;
  readonly localTime: string;
  readonly isoWeekday: IsoWeekday;
  readonly todayIntervals: readonly StoreHour[];
  readonly todayException: StoreHourException | null;
  readonly previousException: StoreHourException | null;
  readonly todayScheduleLabel: string | null;
  readonly exceptionNote: string | null;
}

function matchesSqlWindow(localTime: string, opensAt: string, closesAt: string): boolean {
  const open = normalizeHHMMSS(opensAt);
  const close = normalizeHHMMSS(closesAt);
  return localTime >= open && (close <= open || localTime < close);
}

/**
 * Evaluates live store open/closed/unknown status in exact parity with SQL
 * `public.store_open_state(p_store_id, p_at)` (migration 20261105085901_store_hours_exception_fix.sql).
 */
export function evaluateStoreOpenState(input: {
  readonly timeZone: string;
  readonly weeklyHours: readonly StoreHour[];
  readonly exceptions: readonly StoreHourException[];
  readonly at?: Date;
}): StoreOpenEvaluation {
  const { timeZone, weeklyHours, exceptions, at = new Date() } = input;
  const { localDate, previousLocalDate, localTime, isoWeekday } = getLocalPartsInTimeZone(at, timeZone);

  const todayIntervals = weeklyHours
    .filter((h) => h.isoWeekday === isoWeekday)
    .slice()
    .sort((a, b) => normalizeHHMM(a.opensAt).localeCompare(normalizeHHMM(b.opensAt)));

  const weeklyLabel =
    todayIntervals.length > 0
      ? todayIntervals.map((h) => formatOperatingHours(h.opensAt, h.closesAt)).join(', ')
      : null;

  const todayException = exceptions.find((e) => e.localDate === localDate) ?? null;
  const previousException = exceptions.find((e) => e.localDate === previousLocalDate) ?? null;

  // 1. Today's date exception overrides weekly schedule
  if (todayException !== null) {
    if (todayException.isClosed) {
      return {
        state: 'closed',
        localDate,
        previousLocalDate,
        localTime,
        isoWeekday,
        todayIntervals,
        todayException,
        previousException,
        todayScheduleLabel: null,
        exceptionNote: todayException.reason ?? 'Closed today',
      };
    }

    const excOpen = todayException.opensAt;
    const excClose = todayException.closesAt;
    const specialLabel = excOpen && excClose ? formatOperatingHours(excOpen, excClose) : null;
    const isOpen = Boolean(excOpen && excClose && matchesSqlWindow(localTime, excOpen, excClose));

    return {
      state: isOpen ? 'open' : 'closed',
      localDate,
      previousLocalDate,
      localTime,
      isoWeekday,
      todayIntervals,
      todayException,
      previousException,
      todayScheduleLabel: specialLabel,
      exceptionNote: todayException.reason
        ? specialLabel
          ? `${todayException.reason} (${specialLabel})`
          : todayException.reason
        : specialLabel
          ? `Special hours: ${specialLabel}`
          : null,
    };
  }

  // 2. Yesterday's overnight special-hours exception carrying past midnight into today
  if (
    previousException !== null &&
    !previousException.isClosed &&
    previousException.opensAt &&
    previousException.closesAt &&
    normalizeHHMMSS(previousException.closesAt) <= normalizeHHMMSS(previousException.opensAt) &&
    localTime < normalizeHHMMSS(previousException.closesAt)
  ) {
    return {
      state: 'open',
      localDate,
      previousLocalDate,
      localTime,
      isoWeekday,
      todayIntervals,
      todayException: null,
      previousException,
      todayScheduleLabel: weeklyLabel,
      exceptionNote: `Open until ${normalizeHHMM(previousException.closesAt)} (${previousException.reason ?? 'special overnight hours'})`,
    };
  }

  // 3. No regular weekly hours configured -> 'unknown' (matching SQL store_open_state)
  if (weeklyHours.length === 0) {
    return {
      state: 'unknown',
      localDate,
      previousLocalDate,
      localTime,
      isoWeekday,
      todayIntervals,
      todayException: null,
      previousException,
      todayScheduleLabel: null,
      exceptionNote: null,
    };
  }

  // 4. Today's weekly schedule OR yesterday's overnight weekly schedule (only when yesterday had no exception)
  const previousIsoWeekday = isoWeekday === 1 ? 7 : isoWeekday - 1;
  const openTodayWeekly = todayIntervals.some((h) => matchesSqlWindow(localTime, h.opensAt, h.closesAt));
  const openFromYesterdayWeekly =
    previousException === null &&
    weeklyHours.some(
      (h) =>
        h.isoWeekday === previousIsoWeekday &&
        normalizeHHMMSS(h.closesAt) <= normalizeHHMMSS(h.opensAt) &&
        localTime < normalizeHHMMSS(h.closesAt)
    );

  return {
    state: openTodayWeekly || openFromYesterdayWeekly ? 'open' : 'closed',
    localDate,
    previousLocalDate,
    localTime,
    isoWeekday,
    todayIntervals,
    todayException: null,
    previousException,
    todayScheduleLabel: weeklyLabel,
    exceptionNote: null,
  };
}
