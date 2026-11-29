import {
  GST_STATES,
  ISO_WEEKDAY_NAMES,
  POSTAL_CODE_PATTERN,
  STORE_ADDRESS_MAX,
  formatStoreAddress,
  isFormatValidGstin,
  isOvernightInterval,
  validateWeeklyHours,
  type ApplicationContent,
  type StoreHour,
} from '@myoon/contracts';
import { LANDMARK_MAX } from './domain/store-location-repository';

/**
 * Screen 4 (Location and hours) logic, kept apart from the page so it can be tested directly.
 * See docs/superpowers/specs/2026-11-16-onboarding-screen-4-location-hours-design.md.
 */

/** Same limits as the contract's address fields. */
export const ADDRESS_LINE_MAX = 200;
export const CITY_MAX = 100;
export const WEEKDAYS = [1, 2, 3, 4, 5, 6, 7] as const;

export interface AddressValues {
  addressLine1: string;
  addressLine2: string;
  landmark: string;
  postalCode: string;
  city: string;
  stateCode: string;
}

/** One row of the week. Times are kept while a day is closed, so reopening restores them. */
export interface DayHours {
  isoWeekday: number;
  open: boolean;
  opensAt: string;
  closesAt: string;
}

export type AddressField = keyof AddressValues;
export type LocationErrors = Partial<Record<AddressField, string>> & {
  days?: Partial<Record<number, string>>;
  /** One message for the whole schedule, used when no open day has any times yet. */
  hours?: string;
};

export const HOURS_NOT_STARTED = 'Add opening and closing times for the days you are open, or mark days closed.';

export const ADDRESS_FIELD_ORDER: readonly AddressField[] = ['addressLine1', 'addressLine2', 'landmark', 'postalCode', 'city', 'stateCode'];

export function addressFromContent(content: ApplicationContent, landmark: string): AddressValues {
  return {
    addressLine1: content.addressLine1,
    addressLine2: content.addressLine2,
    landmark,
    postalCode: content.postalCode,
    city: content.city,
    stateCode: content.stateCode,
  };
}

/** Seven rows from saved hours. A day with no saved interval starts open with blank times. */
export function daysFromHours(hours: readonly StoreHour[] | null): DayHours[] {
  return WEEKDAYS.map((isoWeekday) => {
    if (hours === null) return { isoWeekday, open: true, opensAt: '', closesAt: '' };
    // This screen edits one interval per day; split shifts stay a Store Settings feature.
    const first = hours.filter((hour) => hour.isoWeekday === isoWeekday).sort((a, b) => a.opensAt.localeCompare(b.opensAt))[0];
    return first === undefined
      ? { isoWeekday, open: false, opensAt: '', closesAt: '' }
      : { isoWeekday, open: true, opensAt: first.opensAt.slice(0, 5), closesAt: first.closesAt.slice(0, 5) };
  });
}

/** The contract shape: one row per open day; closed days have none. */
export function hoursFromDays(days: readonly DayHours[]): StoreHour[] {
  return days.filter((day) => day.open).map((day) => ({ isoWeekday: day.isoWeekday, opensAt: day.opensAt, closesAt: day.closesAt }));
}

/** Monday's times on every open day (closed days keep their own saved times). */
export function copyMondayToOpenDays(days: readonly DayHours[]): DayHours[] {
  const monday = days.find((day) => day.isoWeekday === 1);
  if (monday === undefined || !monday.open || monday.opensAt === '' || monday.closesAt === '') return [...days];
  return days.map((day) => (day.open ? { ...day, opensAt: monday.opensAt, closesAt: monday.closesAt } : day));
}

export function closesNextDay(day: DayHours): boolean {
  return day.open && day.opensAt !== '' && day.closesAt !== '' && isOvernightInterval(day.opensAt, day.closesAt);
}

export function validateLocation(address: AddressValues, days: readonly DayHours[]): LocationErrors {
  const errors: LocationErrors = {};
  const line1 = address.addressLine1.trim();
  if (line1 === '') errors.addressLine1 = 'Enter the building, street or premises.';
  else if (line1.length > ADDRESS_LINE_MAX) errors.addressLine1 = `Use ${String(ADDRESS_LINE_MAX)} characters or fewer.`;
  if (address.addressLine2.trim().length > ADDRESS_LINE_MAX) errors.addressLine2 = `Use ${String(ADDRESS_LINE_MAX)} characters or fewer.`;
  if (address.landmark.trim().length > LANDMARK_MAX) errors.landmark = `Use ${String(LANDMARK_MAX)} characters or fewer.`;
  const pin = address.postalCode.trim();
  if (pin === '') errors.postalCode = 'Enter the PIN code.';
  else if (!POSTAL_CODE_PATTERN.test(pin)) errors.postalCode = 'Enter a 6-digit PIN code.';
  const city = address.city.trim();
  if (city === '') errors.city = 'Enter the city or town.';
  else if (city.length > CITY_MAX) errors.city = `Use ${String(CITY_MAX)} characters or fewer.`;
  if (address.stateCode === '' || !GST_STATES.some((state) => state.code === address.stateCode)) errors.stateCode = 'Choose the state.';

  // The contract's own limit on the single address string written to the store at approval.
  if (errors.addressLine1 === undefined && errors.addressLine2 === undefined) {
    const full = formatStoreAddress({ ...address, addressLine1: line1, addressLine2: address.addressLine2.trim(), city, postalCode: pin });
    if (full.length > STORE_ADDRESS_MAX) {
      const message = `The full address is ${String(full.length)} characters; a store address can have at most ${String(STORE_ADDRESS_MAX)}. Shorten the street or area.`;
      if (address.addressLine2.trim() !== '') errors.addressLine2 = message;
      else errors.addressLine1 = message;
    }
  }

  // Nothing entered yet on any open day: one message for the schedule, not seven.
  const openDays = days.filter((day) => day.open);
  if (openDays.length > 0 && openDays.every((day) => day.opensAt === '' && day.closesAt === '')) {
    errors.hours = HOURS_NOT_STARTED;
    return errors;
  }

  const dayErrors: Partial<Record<number, string>> = {};
  for (const day of days) {
    if (!day.open) continue;
    const name = ISO_WEEKDAY_NAMES[day.isoWeekday] ?? 'This day';
    if (day.opensAt === '' || day.closesAt === '') dayErrors[day.isoWeekday] = `${name}: enter opening and closing times, or mark the day closed.`;
    else if (day.opensAt === day.closesAt) dayErrors[day.isoWeekday] = `${name}: opening and closing times cannot be the same.`;
  }
  // Overlaps (including an overnight day running into the next) use the store contract's check.
  if (Object.keys(dayErrors).length === 0) {
    const check = validateWeeklyHours(hoursFromDays(days));
    for (const issue of check.issues) dayErrors[issue.isoWeekday] ??= issue.message;
  }
  if (Object.keys(dayErrors).length > 0) errors.days = dayErrors;
  return errors;
}

export function hasLocationErrors(errors: LocationErrors): boolean {
  return (
    ADDRESS_FIELD_ORDER.some((field) => errors[field] !== undefined) ||
    errors.hours !== undefined ||
    (errors.days !== undefined && Object.keys(errors.days).length > 0)
  );
}

/** The application content after this screen: only the five contract address fields change. */
export function applyAddress(content: ApplicationContent, address: AddressValues): ApplicationContent {
  return {
    ...content,
    addressLine1: address.addressLine1.trim(),
    addressLine2: address.addressLine2.trim(),
    city: address.city.trim(),
    stateCode: address.stateCode,
    postalCode: address.postalCode.trim(),
  };
}

/**
 * For a GST-registered business, the contract checks at submission that the store's state is the
 * GSTIN's state. This screen does not block on it; it returns that state's name for a quiet hint.
 */
export function gstinStateMismatch(content: ApplicationContent, stateCode: string): string | null {
  const registered = content.taxpayerType !== 'unregistered';
  if (!registered || content.gstin === '' || !isFormatValidGstin(content.gstin) || stateCode === '') return null;
  const gstState = content.gstin.slice(0, 2);
  if (gstState === stateCode) return null;
  return GST_STATES.find((state) => state.code === gstState)?.name ?? null;
}
