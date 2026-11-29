import { describe, expect, it } from 'vitest';
import { EMPTY_APPLICATION_CONTENT } from '@myoon/contracts';
import {
  answerFromContent,
  applyBusinessTax,
  gstinStatus,
  gstinVerificationState,
  normaliseId,
  stateOfGstin,
  validateBusinessTax,
  type BusinessTaxValues,
} from './business-tax';

const values = (overrides: Partial<BusinessTaxValues> = {}): BusinessTaxValues => ({
  gstin: '',
  legalName: '',
  nameAsPerPan: '',
  pan: '',
  enrolmentId: '',
  ...overrides,
});

describe('Screen 2 business and tax rules', () => {
  it('reads the answer already on the application', () => {
    expect(answerFromContent(null)).toBe('');
    expect(answerFromContent(EMPTY_APPLICATION_CONTENT)).toBe('');
    expect(answerFromContent({ ...EMPTY_APPLICATION_CONTENT, taxpayerType: 'unregistered' })).toBe('no');
    expect(answerFromContent({ ...EMPTY_APPLICATION_CONTENT, taxpayerType: 'sez' })).toBe('yes');
    expect(answerFromContent({ ...EMPTY_APPLICATION_CONTENT, gstin: '33ABCDE1234F1Z7' })).toBe('yes');
  });

  it('reports GSTIN status while typing, using the contract check digit', () => {
    expect(gstinStatus('')).toBe('empty');
    expect(gstinStatus('33ABC')).toBe('typing');
    expect(gstinStatus('3XABCDE1234F1Z7')).toBe('bad_pattern');
    expect(gstinStatus('33ABCDE1234F1Z5')).toBe('bad_check');
    expect(gstinStatus('33ABCDE1234F1Z7')).toBe('ok');
  });

  it('names the state from the first two digits only when they are a GST state code', () => {
    expect(stateOfGstin('33')).toEqual({ code: '33', name: 'Tamil Nadu' });
    expect(stateOfGstin('3')).toBeNull();
    expect(stateOfGstin('99ABC')).toBeNull();
  });

  it('keeps identifiers to uppercase letters and digits', () => {
    expect(normaliseId(' ab-cz e12 ', 10)).toBe('ABCZE12');
    expect(normaliseId('33abcde1234f1z7XYZ', 15)).toBe('33ABCDE1234F1Z7');
  });

  it('asks only for what the chosen route needs', () => {
    expect(validateBusinessTax('', values(), false)).toEqual({ answer: 'Choose whether your business has a GSTIN.' });
    expect(Object.keys(validateBusinessTax('yes', values(), false))).toEqual(['gstin', 'legalName']);
    expect(Object.keys(validateBusinessTax('no', values(), false))).toEqual(['nameAsPerPan', 'pan']);
    expect(validateBusinessTax('no', values({ nameAsPerPan: 'A' }), true)).toEqual({});
    expect(validateBusinessTax('no', values({ nameAsPerPan: 'A', pan: 'ABC123' }), false).pan).toMatch(/10-character PAN/);
    expect(validateBusinessTax('yes', values({ gstin: '33ABCDE1234F1Z7', legalName: 'x'.repeat(201) }), false).legalName).toMatch(/200/);
  });

  it('changes only the fields Screen 2 owns and never invents a registration type', () => {
    const before = { ...EMPTY_APPLICATION_CONTENT, tradeName: 'Trade', businessType: 'llp' as const, registrationNumber: 'REG-1', taxpayerType: 'unregistered' as const };
    const yes = applyBusinessTax(before, 'yes', values({ gstin: '33ABCDE1234F1Z7', legalName: '  Legal  ' }));
    expect(yes).toEqual({ ...before, gstin: '33ABCDE1234F1Z7', legalName: 'Legal', taxpayerType: '' });

    const regular = applyBusinessTax({ ...before, taxpayerType: 'regular' }, 'yes', values({ gstin: '33ABCDE1234F1Z7', legalName: 'L' }));
    expect(regular.taxpayerType).toBe('regular');

    const no = applyBusinessTax({ ...before, gstin: '33ABCDE1234F1Z7', legalName: 'Keep', taxpayerType: 'regular' }, 'no', values());
    // Step 03D: the GST legal name is cleared too, so a stale one never reaches review.
    expect(no).toEqual({ ...before, gstin: '', legalName: '', taxpayerType: 'unregistered' });
  });

  it('requires the non-GST declaration only when the backend asks for it (Step 03D)', () => {
    const ready = values({ nameAsPerPan: 'A' });
    expect(validateBusinessTax('no', ready, true, true)).toEqual({ declaration: 'Confirm the declaration to continue without a GSTIN.' });
    expect(validateBusinessTax('no', ready, true, false)).toEqual({});
    expect(validateBusinessTax('no', ready, true)).toEqual({});
  });

  it('says pending only once a review has started, and a result only for the GSTIN it was recorded against', () => {
    const gstin = '33ABCDE1234F1Z7';
    const app = (status: 'draft' | 'submitted' | 'changes_requested', gstinVerification: 'unverified' | 'verified' | 'rejected') =>
      ({ status, gstinVerification, content: { ...EMPTY_APPLICATION_CONTENT, gstin } }) as unknown as Parameters<typeof gstinVerificationState>[0];
    expect(gstinVerificationState(null, gstin)).toBe('not_started');
    expect(gstinVerificationState(app('draft', 'unverified'), gstin)).toBe('not_started');
    expect(gstinVerificationState(app('changes_requested', 'unverified'), gstin)).toBe('not_started');
    expect(gstinVerificationState(app('submitted', 'unverified'), gstin)).toBe('pending');
    expect(gstinVerificationState(app('changes_requested', 'verified'), gstin)).toBe('verified');
    expect(gstinVerificationState(app('changes_requested', 'rejected'), gstin)).toBe('failed');
    // Typing a different GSTIN means no result applies to it yet.
    expect(gstinVerificationState(app('changes_requested', 'verified'), '27ABCDE1234F1Z5')).toBe('not_started');
  });
});
