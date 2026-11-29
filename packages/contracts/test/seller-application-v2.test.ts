import { describe, expect, it } from 'vitest';
import {
  ApplicationContentSchema,
  EMPTY_APPLICATION_CONTENT,
  SellerAgreementSchema,
  SellerApplicationSchema,
  applicationSubmitIssuesV2,
  gstinCheckCharacter,
  type ApplicationContent,
} from '../src';

const gstin = (first14: string) => first14 + (gstinCheckCharacter(first14) ?? '');
const GSTIN_33 = gstin('33ABCZE1234F1Z');

const complete: ApplicationContent = {
  ...EMPTY_APPLICATION_CONTENT,
  storeName: 'Synthetic Boutique',
  contactName: 'Test Owner',
  businessType: 'sole_proprietorship',
  storeCategories: ['fashion_apparel'],
  addressLine1: '1 Test Street',
  city: 'Chennai',
  stateCode: '33',
  postalCode: '600001',
  weeklyHours: [{ isoWeekday: 1, opensAt: '10:00', closesAt: '20:00' }],
  legalName: 'Synthetic Boutique LLP',
  gstin: GSTIN_33,
};

describe('application content v2 (Step 03B, additive)', () => {
  it('still accepts content without the v2 fields', () => {
    expect(ApplicationContentSchema.safeParse(EMPTY_APPLICATION_CONTENT).success).toBe(true);
  });

  it('accepts categories, landmark and weekly hours, and rejects unknown categories', () => {
    expect(ApplicationContentSchema.safeParse(complete).success).toBe(true);
    expect(ApplicationContentSchema.safeParse({ ...complete, storeCategories: ['cars'] }).success).toBe(false);
    expect(ApplicationContentSchema.safeParse({ ...complete, weeklyHours: [{ isoWeekday: 1, opensAt: '10:00', closesAt: '10:00' }] }).success).toBe(false);
  });

  it('still refuses keys an applicant must not send', () => {
    expect(ApplicationContentSchema.safeParse({ ...complete, status: 'approved' }).success).toBe(false);
  });
});

describe('applicationSubmitIssuesV2 (seven screens)', () => {
  it('passes a complete GST-registered application without asking for the old /apply-only fields', () => {
    expect(applicationSubmitIssuesV2(complete, { hasTaxIdentity: false })).toEqual([]);
  });

  it('requires a GST answer, then the GSTIN state to match the store state', () => {
    expect(applicationSubmitIssuesV2({ ...complete, gstin: '' }, { hasTaxIdentity: false }).map((i) => i.field)).toContain('taxpayerType');
    expect(applicationSubmitIssuesV2({ ...complete, stateCode: '29' }, { hasTaxIdentity: false }).map((i) => i.field)).toContain('gstin');
  });

  it('requires PAN details only for businesses without GST', () => {
    const noGst = { ...complete, gstin: '', legalName: '', taxpayerType: 'unregistered' as const };
    expect(applicationSubmitIssuesV2(noGst, { hasTaxIdentity: false }).map((i) => i.field)).toEqual(['pan']);
    expect(applicationSubmitIssuesV2(noGst, { hasTaxIdentity: true })).toEqual([]);
  });

  it('requires a category and opening hours', () => {
    const fields = applicationSubmitIssuesV2({ ...complete, storeCategories: [], weeklyHours: [] }, { hasTaxIdentity: false }).map((i) => i.field);
    expect(fields).toEqual(['storeCategories', 'weeklyHours']);
  });
});

describe('SellerApplicationSchema v2 and the agreement', () => {
  it('accepts an older application without the v2 fields', () => {
    const older = {
      applicationId: '00000000-0000-4000-8000-0000000000a1',
      status: 'draft',
      revision: 1,
      content: EMPTY_APPLICATION_CONTENT,
      gstinVerification: 'unverified',
      locationVerification: 'not_verified',
      feedback: null,
      history: [],
      resultingStoreId: null,
      createdAt: '2026-11-28T10:00:00.000Z',
      updatedAt: '2026-11-28T10:00:00.000Z',
      submittedAt: null,
      decidedAt: null,
    };
    expect(SellerApplicationSchema.safeParse(older).success).toBe(true);
    expect(SellerApplicationSchema.safeParse({ ...older, enrolmentVerification: 'verified', contactVerified: true, agreementVersion: 'LOCAL-DRAFT-0' }).success).toBe(true);
  });

  it('validates the agreement shape', () => {
    expect(SellerAgreementSchema.safeParse({ version: 'LOCAL-DRAFT-0', title: 'T', body: 'B', sha256: 'a'.repeat(64), isTemporary: true }).success).toBe(true);
    expect(SellerAgreementSchema.safeParse({ version: '', title: 'T', body: 'B', sha256: 'x', isTemporary: true }).success).toBe(false);
  });
});
