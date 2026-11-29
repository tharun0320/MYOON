import { describe, expect, it } from 'vitest';
import { isRepositoryError } from '@myoon/contracts';
import { assertLocalEndpoint, maskPhone, toE164India } from '.';

const kindOf = (fn: () => unknown) => {
  try {
    fn();
  } catch (error) {
    return isRepositoryError(error) ? error.kind : 'other';
  }
  return 'ok';
};

describe('local Supabase adapter helpers (Step 01B)', () => {
  it('normalises a ten-digit Indian mobile number to E.164', () => {
    expect(toE164India('9000000101')).toBe('+919000000101');
    expect(toE164India('90000 00101')).toBe('+919000000101');
  });

  it('refuses anything that is not an Indian mobile number', () => {
    for (const bad of ['', '12345', '5000000101', '90000001011']) expect(kindOf(() => toE164India(bad))).toBe('invalid');
  });

  it('masks all but the last four digits', () => {
    expect(maskPhone('919000000101')).toBe('+91 ••••• •0101');
    expect(maskPhone(undefined)).toBe('Signed in');
  });

  it('only accepts local http endpoints with a key', () => {
    expect(kindOf(() => assertLocalEndpoint({ url: 'http://127.0.0.1:54321', publishableKey: 'k' }))).toBe('ok');
    expect(kindOf(() => assertLocalEndpoint({ url: 'http://localhost:54321', publishableKey: 'k' }))).toBe('ok');
    expect(kindOf(() => assertLocalEndpoint({ url: 'https://abcdefghijklmnopqrst.supabase.co', publishableKey: 'k' }))).toBe('not_configured');
    expect(kindOf(() => assertLocalEndpoint({ url: 'http://127.0.0.1.example.com', publishableKey: 'k' }))).toBe('not_configured');
    expect(kindOf(() => assertLocalEndpoint({ url: 'http://127.0.0.1:54321', publishableKey: '' }))).toBe('not_configured');
    expect(kindOf(() => assertLocalEndpoint({ url: undefined, publishableKey: 'k' }))).toBe('not_configured');
  });
});
