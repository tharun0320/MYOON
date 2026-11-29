import { describe, expect, it } from 'vitest';
import { EMPTY_APPLICATION_CONTENT } from '@myoon/contracts';
import {
  HOURS_NOT_STARTED,
  applyAddress,
  closesNextDay,
  copyMondayToOpenDays,
  daysFromHours,
  gstinStateMismatch,
  hasLocationErrors,
  hoursFromDays,
  validateLocation,
  type AddressValues,
  type DayHours,
} from './location-hours';

const address = (overrides: Partial<AddressValues> = {}): AddressValues => ({
  addressLine1: '12, Sample Street',
  addressLine2: '',
  landmark: '',
  postalCode: '600001',
  city: 'Chennai',
  stateCode: '33',
  ...overrides,
});
const week = (opensAt = '09:00', closesAt = '21:00'): DayHours[] =>
  [1, 2, 3, 4, 5, 6, 7].map((isoWeekday) => ({ isoWeekday, open: true, opensAt, closesAt }));

describe('Screen 4 location and hours rules', () => {
  it('needs line 1, a 6-digit PIN, a city and a state; line 2 and landmark are optional', () => {
    expect(validateLocation(address(), week())).toEqual({});
    const errors = validateLocation(address({ addressLine1: ' ', postalCode: '6001', city: '', stateCode: '' }), week());
    expect(Object.keys(errors).sort()).toEqual(['addressLine1', 'city', 'postalCode', 'stateCode']);
    expect(errors.postalCode).toBe('Enter a 6-digit PIN code.');
    expect(validateLocation(address({ postalCode: '060001' }), week()).postalCode).toBe('Enter a 6-digit PIN code.');
    expect(validateLocation(address({ stateCode: '99' }), week()).stateCode).toBe('Choose the state.');
    expect(validateLocation(address({ landmark: 'x'.repeat(101) }), week()).landmark).toMatch(/100/);
  });

  it('applies the contract limit on the full store address to the line that is set', () => {
    // 200 + ', ' + 30-letter city + ', Tamil Nadu 600001' is over 240.
    const longCity = 'C'.repeat(30);
    expect(validateLocation(address({ addressLine1: 'x'.repeat(200), city: longCity }), week()).addressLine1).toMatch(/at most 240/);
    expect(validateLocation(address({ addressLine1: 'x'.repeat(150), addressLine2: 'y'.repeat(100) }), week()).addressLine2).toMatch(/at most 240/);
    expect(validateLocation(address({ addressLine1: 'x'.repeat(150) }), week())).toEqual({});
  });

  it('gives one schedule message when no times are entered, and per-day messages after', () => {
    const blank = week('', '');
    expect(validateLocation(address(), blank)).toEqual({ hours: HOURS_NOT_STARTED });
    const partly = week().map((day) => (day.isoWeekday === 3 ? { ...day, closesAt: '' } : day));
    expect(validateLocation(address(), partly).days).toEqual({ 3: 'Wednesday: enter opening and closing times, or mark the day closed.' });
    const same = week().map((day) => (day.isoWeekday === 2 ? { ...day, closesAt: '09:00' } : day));
    expect(validateLocation(address(), same).days?.[2]).toMatch(/cannot be the same/);
    expect(hasLocationErrors({ hours: HOURS_NOT_STARTED })).toBe(true);
  });

  it('accepts overnight hours and closed days, and reports an overnight day that runs into the next', () => {
    const days = week().map((day) => (day.isoWeekday === 5 ? { ...day, closesAt: '01:00' } : day.isoWeekday === 7 ? { ...day, open: false } : day));
    expect(validateLocation(address(), days)).toEqual({});
    expect(closesNextDay(days[4] as DayHours)).toBe(true);
    // Monday 18:00 to 10:00 the next morning runs into Tuesday's 09:00 opening.
    const clash = week().map((day) => (day.isoWeekday === 1 ? { ...day, opensAt: '18:00', closesAt: '10:00' } : day));
    const errors = validateLocation(address(), clash);
    expect(errors.days?.[1] ?? errors.days?.[2]).toMatch(/overlap/i);
  });

  it('converts between seven rows and the contract hours, closed days having no rows', () => {
    const days = week().map((day) => (day.isoWeekday === 7 ? { ...day, open: false } : day));
    const hours = hoursFromDays(days);
    expect(hours).toHaveLength(6);
    expect(hours[0]).toEqual({ isoWeekday: 1, opensAt: '09:00', closesAt: '21:00' });
    const back = daysFromHours(hours);
    expect(back[6]).toEqual({ isoWeekday: 7, open: false, opensAt: '', closesAt: '' });
    expect(back[0]).toEqual({ isoWeekday: 1, open: true, opensAt: '09:00', closesAt: '21:00' });
    expect(daysFromHours(null).every((day) => day.open && day.opensAt === '')).toBe(true);
  });

  it('copies Monday to open days only, keeping closed days as they were', () => {
    const days: DayHours[] = [
      { isoWeekday: 1, open: true, opensAt: '08:00', closesAt: '18:00' },
      { isoWeekday: 2, open: true, opensAt: '', closesAt: '' },
      { isoWeekday: 3, open: false, opensAt: '11:00', closesAt: '12:00' },
    ];
    expect(copyMondayToOpenDays(days)).toEqual([
      days[0],
      { isoWeekday: 2, open: true, opensAt: '08:00', closesAt: '18:00' },
      days[2],
    ]);
  });

  it('changes only the five contract address fields', () => {
    const before = { ...EMPTY_APPLICATION_CONTENT, storeName: 'Kept', gstin: '33ABCDE1234F1Z7' };
    expect(applyAddress(before, address({ addressLine1: '  12, Sample Street ', landmark: 'Not in the contract' }))).toEqual({
      ...before,
      addressLine1: '12, Sample Street',
      addressLine2: '',
      city: 'Chennai',
      stateCode: '33',
      postalCode: '600001',
    });
  });

  it('names the GSTIN state only for a registered business whose store is elsewhere', () => {
    const registered = { ...EMPTY_APPLICATION_CONTENT, gstin: '33ABCDE1234F1Z7' };
    expect(gstinStateMismatch(registered, '33')).toBeNull();
    expect(gstinStateMismatch(registered, '29')).toBe('Tamil Nadu');
    expect(gstinStateMismatch({ ...registered, taxpayerType: 'unregistered' }, '29')).toBeNull();
    expect(gstinStateMismatch(EMPTY_APPLICATION_CONTENT, '29')).toBeNull();
  });
});
