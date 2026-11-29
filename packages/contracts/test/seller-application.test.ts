import { describe, expect, it } from 'vitest';
import {
  APPLICATION_STATUSES,
  ApplicationContentSchema,
  EMPTY_APPLICATION_CONTENT,
  GSTIN_PATTERN,
  STORE_ADDRESS_MAX,
  formatStoreAddress,
  gstinCheckCharacter,
  isFormatValidGstin,
  GST_STATES,
  SELLER_RPC_CATALOG,
  STORE_FASHION_GROUPS,
  SellerApplicationRpc,
  SellerContextSchema,
  applicationContentIssues,
  isEditableApplication,
  isLiveApplication,
  normaliseApplicationContent,
  stepOfField,
  type ApplicationContent,
} from '../src';

const COMPLETE: ApplicationContent = {
  ...EMPTY_APPLICATION_CONTENT,
  storeName: 'Fixture Weaves',
  categoryLabel: 'Handloom sarees',
  fashionGroups: ['womenswear'],
  description: 'Handwoven cotton and silk sarees from a small family workshop.',
  contactName: 'Fixture Applicant',
  contactEmail: 'applicant@fixture.invalid',
  contactPhone: '+10000000000',
  addressLine1: '1 Sample Street',
  city: 'Chennai',
  stateCode: '33',
  postalCode: '600001',
  legalName: 'Fixture Weaves Private Limited',
  businessType: 'private_limited',
  taxpayerType: 'regular',
  gstin: '33ABCDE1234F1Z7',
  declarationAccepted: true,
};
const fields = (content: ApplicationContent, mode: 'draft' | 'submit') => applicationContentIssues(content, mode).map((i) => i.field);

describe('application content rules (proposed seller_application_save / _submit)', () => {
  it('an empty draft is valid; the same content cannot be submitted', () => {
    expect(applicationContentIssues(EMPTY_APPLICATION_CONTENT, 'draft')).toEqual([]);
    const missing = fields(EMPTY_APPLICATION_CONTENT, 'submit');
    for (const field of ['storeName', 'categoryLabel', 'fashionGroups', 'description', 'contactEmail', 'addressLine1', 'stateCode', 'postalCode', 'legalName', 'taxpayerType', 'declarationAccepted']) {
      expect(missing).toContain(field);
    }
  });

  it('a complete application has no issues', () => {
    expect(applicationContentIssues(COMPLETE, 'submit')).toEqual([]);
  });

  it('drafts still refuse malformed values that are present', () => {
    const bad = { ...EMPTY_APPLICATION_CONTENT, contactEmail: 'not-an-email', postalCode: '01234', gstin: '33abc', registrationNumber: '!!' };
    expect(fields(bad, 'draft').sort()).toEqual(['contactEmail', 'gstin', 'postalCode', 'registrationNumber']);
  });

  it('GSTIN: required when registered, refused when unregistered, state must match the address', () => {
    expect(fields({ ...COMPLETE, gstin: '' }, 'submit')).toEqual(['gstin']);
    expect(fields({ ...COMPLETE, taxpayerType: 'unregistered' }, 'submit')).toEqual(['gstin']);
    expect(applicationContentIssues({ ...COMPLETE, taxpayerType: 'unregistered', gstin: '' }, 'submit')).toEqual([]);
    expect(fields({ ...COMPLETE, stateCode: '29' }, 'submit')).toEqual(['gstin']);
    expect(GSTIN_PATTERN.test('33ABCDE1234F1Z7')).toBe(true);
    expect(GSTIN_PATTERN.test('33ABCDE1234F1Z5')).toBe(true); // pattern only; the checksum below rejects it
    expect(GSTIN_PATTERN.test('33ABCDE1234F0Z5')).toBe(false);
  });

  it('a short description and duplicate groups are refused on submit', () => {
    expect(fields({ ...COMPLETE, description: 'Too short' }, 'submit')).toEqual(['description']);
    expect(fields({ ...COMPLETE, fashionGroups: ['womenswear', 'womenswear'] }, 'submit')).toEqual(['fashionGroups']);
  });

  it('issues point to the wizard step that owns the field', () => {
    expect(stepOfField('gstin')).toBe('business');
    expect(stepOfField('postalCode')).toBe('contact');
    expect(stepOfField('declarationAccepted')).toBe('review');
  });

  it('normalises whitespace, GSTIN case and duplicate groups', () => {
    const n = normaliseApplicationContent({ ...COMPLETE, storeName: '  Fixture Weaves ', gstin: '33abcde1234f1z7', fashionGroups: ['luxury', 'luxury'] });
    expect(n).toMatchObject({ storeName: 'Fixture Weaves', gstin: '33ABCDE1234F1Z7', fashionGroups: ['luxury'] });
  });
});

describe('strict input: an applicant cannot set status, verification or approval', () => {
  it('refuses unknown keys in the content', () => {
    for (const extra of [{ status: 'approved' }, { gstinVerification: 'verified' }, { isVerified: true }, { resultingStoreId: 'devfx-x' }]) {
      expect(ApplicationContentSchema.safeParse({ ...COMPLETE, ...extra }).success).toBe(false);
    }
  });

  it('save parameters are strict and tie the revision to the id', () => {
    const save = SellerApplicationRpc.seller_application_save.params;
    const base = { p_content: COMPLETE, p_request_id: '99999999-9999-4999-8999-999999999999' };
    expect(save.safeParse({ ...base, p_application_id: null, p_expected_revision: null }).success).toBe(true);
    expect(save.safeParse({ ...base, p_application_id: null, p_expected_revision: 2 }).success).toBe(false);
    expect(save.safeParse({ ...base, p_application_id: '99999999-9999-4999-8999-999999999998', p_expected_revision: null }).success).toBe(false);
    expect(save.safeParse({ ...base, p_application_id: null, p_expected_revision: null, p_status: 'approved' }).success).toBe(false);
    expect(save.safeParse({ ...base, p_application_id: null, p_expected_revision: null, p_request_id: undefined }).success).toBe(false);
  });

  it('there is no applicant-callable decision RPC', () => {
    expect(Object.keys(SellerApplicationRpc).sort()).toEqual([
      'seller_application_get',
      'seller_application_save',
      'seller_application_submit',
      'seller_application_withdraw',
    ]);
  });
});

describe('workflow vocabulary', () => {
  it('application statuses match the seller context enum and stay separate from store status', () => {
    const contextEnum = SellerContextSchema.shape.application.unwrap().shape.status.options;
    expect([...APPLICATION_STATUSES]).toEqual([...contextEnum]);
    expect(APPLICATION_STATUSES).not.toContain('pending');
    expect(APPLICATION_STATUSES).not.toContain('suspended');
  });

  it('live and editable statuses', () => {
    expect(APPLICATION_STATUSES.filter(isLiveApplication)).toEqual(['draft', 'submitted', 'changes_requested']);
    expect(APPLICATION_STATUSES.filter(isEditableApplication)).toEqual(['draft', 'changes_requested']);
  });

  it('value sets come from deployed SQL', () => {
    expect(STORE_FASHION_GROUPS).toEqual(['womenswear', 'menswear', 'streetwear', 'footwear', 'luxury', 'accessories']);
    expect(GST_STATES.find((s) => s.code === '33')?.name).toBe('Tamil Nadu');
    expect(new Set(GST_STATES.map((s) => s.code)).size).toBe(GST_STATES.length);
  });

  it('every application RPC is proposed, none hosted', () => {
    const rows = SELLER_RPC_CATALOG.filter((entry) => entry.name.startsWith('seller_application_'));
    expect(rows.map((r) => r.name).sort()).toEqual(['seller_application_get', 'seller_application_save', 'seller_application_submit', 'seller_application_withdraw']);
    expect(rows.every((r) => r.stage === 'proposed_s0')).toBe(true);
  });
});

describe('S1B-4B-2 remediation: GSTIN checksum parity (L1)', () => {
  it('matches the deployed checkout_private.validate_gstin check digit', () => {
    // Widely published sample GSTIN, valid under the deployed algorithm.
    expect(isFormatValidGstin('27AAPFU0939F1ZV')).toBe(true);
    expect(gstinCheckCharacter('27AAPFU0939F1Z')).toBe('V');
    for (const valid of ['33ABCDE1234F1Z7', '33FIXWV1234F1ZI', '33SAFFS1234S1ZF', '07NORTH1234N1Z2', '33KALAM1234K1ZD', '29ABCDE1234F1ZW']) {
      expect(isFormatValidGstin(valid)).toBe(true);
    }
    for (const invalid of ['33ABCDE1234F1Z5', '27AAPFU0939F1ZW', '33KALAM1234K1Z2', '33abcde1234f1z8']) {
      expect(isFormatValidGstin(invalid)).toBe(false);
    }
    expect(isFormatValidGstin('33abcde1234f1z7')).toBe(true); // case is normalised, as on save
    expect(gstinCheckCharacter('SHORT')).toBeNull();
  });

  it('a checksum-invalid GSTIN is refused in drafts and submissions with its own message', () => {
    for (const mode of ['draft', 'submit'] as const) {
      const issues = applicationContentIssues({ ...COMPLETE, gstin: '33ABCDE1234F1Z5' }, mode);
      expect(issues).toEqual([expect.objectContaining({ field: 'gstin', message: expect.stringMatching(/check digit/) })]);
    }
  });
});

describe('S1B-4B-2 remediation: GSTIN contradiction in drafts (H2)', () => {
  it('a draft may not say "not registered" and carry a GSTIN', () => {
    const issues = applicationContentIssues({ ...EMPTY_APPLICATION_CONTENT, taxpayerType: 'unregistered', gstin: '33ABCDE1234F1Z7' }, 'draft');
    expect(issues.map((i) => i.field)).toEqual(['gstin']);
    expect(applicationContentIssues({ ...EMPTY_APPLICATION_CONTENT, taxpayerType: 'unregistered', gstin: '' }, 'draft')).toEqual([]);
  });
});

describe('S1B-4B-2 remediation: store address length (M2)', () => {
  it('formats the canonical store address', () => {
    expect(formatStoreAddress({ addressLine1: ' 4 Sample Street ', addressLine2: '', city: 'Chennai', stateCode: '33', postalCode: '600004' })).toBe(
      '4 Sample Street, Chennai, Tamil Nadu 600004',
    );
    expect(formatStoreAddress({ addressLine1: '', addressLine2: '', city: '', stateCode: '', postalCode: '' })).toBe('');
  });

  it('refuses a combined address over the deployed 240 characters, on the field to shorten', () => {
    expect(STORE_ADDRESS_MAX).toBe(240);
    const longLine = 'x'.repeat(200);
    const withLine2 = applicationContentIssues({ ...COMPLETE, addressLine1: longLine, addressLine2: 'y'.repeat(30) }, 'draft');
    expect(withLine2).toEqual([expect.objectContaining({ field: 'addressLine2', message: expect.stringMatching(/at most 240/) })]);
    const oneLine = applicationContentIssues({ ...COMPLETE, addressLine1: longLine, city: 'z'.repeat(40) }, 'submit');
    expect(oneLine.map((i) => i.field)).toEqual(['addressLine1']);
    // Exactly at the limit is accepted.
    const base = formatStoreAddress({ ...COMPLETE, addressLine1: '' }).length + 2;
    const fits = applicationContentIssues({ ...COMPLETE, addressLine1: 'a'.repeat(STORE_ADDRESS_MAX - base) }, 'submit');
    expect(formatStoreAddress({ ...COMPLETE, addressLine1: 'a'.repeat(STORE_ADDRESS_MAX - base) }).length).toBe(STORE_ADDRESS_MAX);
    expect(fits).toEqual([]);
  });
});

describe('SellerContextSchema.account (Step 02B, additive)', () => {
  const base = { userId: '00000000-0000-4000-8000-000000000001', memberships: [], application: null };

  it('still accepts an older response without the field', () => {
    const parsed = SellerContextSchema.parse(base);
    expect(parsed.account ?? null).toBeNull();
  });

  it('accepts null and both statuses', () => {
    expect(SellerContextSchema.parse({ ...base, account: null }).account).toBeNull();
    expect(SellerContextSchema.parse({ ...base, account: { status: 'email_pending' } }).account?.status).toBe('email_pending');
    expect(SellerContextSchema.parse({ ...base, account: { status: 'registered' } }).account?.status).toBe('registered');
  });

  it('rejects an unknown status instead of guessing', () => {
    expect(SellerContextSchema.safeParse({ ...base, account: { status: 'approved' } }).success).toBe(false);
  });
});
