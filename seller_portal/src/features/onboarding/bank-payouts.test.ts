import { describe, expect, it } from 'vitest';
import { normaliseAccountNumber, normaliseIfsc, validateBank, type BankValues } from './bank-payouts';
import { maskAccountNumber } from './domain/bank-details-repository';

// Synthetic values only.
const ACCOUNT = '000000123456';
const values = (overrides: Partial<BankValues> = {}): BankValues => ({
  accountHolderName: 'Sample Threads Private Limited',
  accountNumber: ACCOUNT,
  confirmAccountNumber: ACCOUNT,
  ifsc: 'ZZZZ0000001',
  ...overrides,
});

describe('Screen 5 bank rules', () => {
  it('cleans account numbers and IFSC codes as typed', () => {
    expect(normaliseAccountNumber(' 0000 0012-3456 ')).toBe(ACCOUNT);
    expect(normaliseAccountNumber('1'.repeat(25))).toHaveLength(18);
    expect(normaliseIfsc('zzzz 0000-001')).toBe('ZZZZ0000001');
    expect(normaliseIfsc('zzzz0000001extra')).toBe('ZZZZ0000001');
  });

  it('needs every field, one message each', () => {
    expect(validateBank(values(), false)).toEqual({});
    expect(validateBank({ accountHolderName: ' ', accountNumber: '', confirmAccountNumber: '', ifsc: '' }, false)).toEqual({
      accountHolderName: 'Enter the account holder name.',
      accountNumber: 'Enter your bank account number.',
      confirmAccountNumber: 'Re-enter your bank account number.',
      ifsc: 'Enter your IFSC code.',
    });
  });

  it('checks the account number length and the confirmation', () => {
    expect(validateBank(values({ accountNumber: '00000012', confirmAccountNumber: '00000012' }), false).accountNumber).toBe('Enter a bank account number of 9 to 18 digits.');
    expect(validateBank(values({ confirmAccountNumber: '000000123465' }), false)).toEqual({ confirmAccountNumber: 'Account numbers do not match.' });
    // A mismatch is not reported on top of an invalid first number.
    expect(validateBank(values({ accountNumber: '12', confirmAccountNumber: '34' }), false).confirmAccountNumber).toBeUndefined();
  });

  it('checks the IFSC shape: four letters, 0, then six letters or digits', () => {
    expect(validateBank(values({ ifsc: 'ZZZZ1000001' }), false).ifsc).toMatch(/valid IFSC/);
    expect(validateBank(values({ ifsc: 'ZZZ00000001' }), false).ifsc).toMatch(/valid IFSC/);
    expect(validateBank(values({ ifsc: 'ZZZZ000001' }), false).ifsc).toMatch(/valid IFSC/);
    expect(validateBank(values({ ifsc: 'ZZZZ0AB12C3' }), false)).toEqual({});
  });

  it('keeps a saved number when both number fields are left blank', () => {
    expect(validateBank(values({ accountNumber: '', confirmAccountNumber: '' }), true)).toEqual({});
    expect(validateBank(values({ accountNumber: '', confirmAccountNumber: '' }), false).accountNumber).toBeDefined();
    expect(validateBank(values({ accountNumber: ACCOUNT, confirmAccountNumber: '' }), true).confirmAccountNumber).toBeDefined();
  });

  it('never puts the account number in a message', () => {
    const all = Object.values(validateBank(values({ confirmAccountNumber: '000000999999' }), false)).join(' ');
    expect(all).not.toContain(ACCOUNT);
    expect(all).not.toContain('000000999999');
    expect(maskAccountNumber(ACCOUNT)).toBe('•••• 3456');
  });
});
