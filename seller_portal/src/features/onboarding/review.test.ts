import { describe, expect, it } from 'vitest';
import { EMPTY_APPLICATION_CONTENT, type SellerApplication } from '@myoon/contracts';
import { buildReview, maskGstin, summariseHours, type ReviewGroup, type ReviewInput } from './review';

// Synthetic values only.
const GSTIN = '33ABCDE1234F1Z7';
const nothing: ReviewInput = { application: null, taxIdentity: null, storeProfile: null, storeLocation: null, bankDetails: null, accountLabel: 'seller@example.invalid' };
const application = (content: Partial<SellerApplication['content']>) => ({ status: 'draft', gstinVerification: null, content: { ...EMPTY_APPLICATION_CONTENT, ...content } }) as unknown as SellerApplication;
const group = (groups: ReviewGroup[], id: ReviewGroup['id']) => {
  const found = groups.find((item) => item.id === id);
  if (found === undefined) throw new Error(id);
  return found;
};
const value = (item: ReviewGroup, label: string) => item.rows.find((row) => row.label === label);

describe('Screen 6 review summary', () => {
  it('hides the PAN inside a GSTIN', () => {
    expect(maskGstin(GSTIN)).toBe('33••••••••••1Z7');
  });

  it('groups days with the same hours, keeps overnight hours and lists closed days', () => {
    const nine = { opensAt: '09:00', closesAt: '21:00' };
    expect(
      summariseHours([
        { isoWeekday: 1, ...nine },
        { isoWeekday: 2, ...nine },
        { isoWeekday: 3, ...nine },
        { isoWeekday: 5, ...nine },
        { isoWeekday: 6, opensAt: '18:00', closesAt: '02:00' },
      ]),
    ).toEqual({
      open: ['Monday to Wednesday: 09:00–21:00', 'Friday: 09:00–21:00', 'Saturday: 18:00–02:00 (next day)'],
      closed: ['Thursday', 'Sunday'],
    });
  });

  it('shows nothing as done when nothing is saved, and says what cannot be read', () => {
    const groups = buildReview(nothing);
    expect(groups.map((item) => [item.id, item.complete])).toEqual([
      ['account', true],
      ['business', false],
      ['store', false],
      ['location', false],
      ['bank', false],
    ]);
    const account = group(groups, 'account');
    expect(account.editTo).toBeNull();
    expect(value(account, 'Mobile number')?.missing).toBe('Not available');
    expect(value(account, 'Email verification')?.missing).toBe('Not available');
    expect(value(account, 'Email')?.lines).toEqual(['seller@example.invalid']);
    expect(value(group(groups, 'bank'), 'Account number')?.missing).toBe('Not provided');
    expect(value(group(groups, 'location'), 'Business hours')?.missing).toBe('Not provided');
  });

  it('a GST-registered business shows the masked GSTIN, its state and an honest verification label', () => {
    const groups = buildReview({ ...nothing, application: application({ gstin: GSTIN, legalName: 'Sample Threads' }) });
    const business = group(groups, 'business');
    expect(business.complete).toBe(true);
    expect(value(business, 'GSTIN')?.lines).toEqual(['33••••••••••1Z7']);
    expect(value(business, 'State of registration')?.lines).toEqual(['Tamil Nadu']);
    expect(value(business, 'GSTIN verification')?.lines).toEqual(['Not yet verified']);
    expect(JSON.stringify(groups)).not.toContain(GSTIN);
  });

  it('a business without GST shows only the masked PAN, and is incomplete until one is saved', () => {
    const withoutPan = buildReview({ ...nothing, application: application({ taxpayerType: 'unregistered' }) });
    expect(group(withoutPan, 'business').complete).toBe(false);
    const groups = buildReview({
      ...nothing,
      application: application({ taxpayerType: 'unregistered' }),
      taxIdentity: { nameAsPerPan: 'Sample Owner', maskedPan: '••••••234F', enrolmentId: '' },
    });
    expect(group(groups, 'business').complete).toBe(true);
    expect(value(group(groups, 'business'), 'PAN')?.lines).toEqual(['••••••234F']);
    // Step 03D: Screen 6 shows the Enrolment ID too.
    expect(value(group(groups, 'business'), 'GST Enrolment ID')?.missing).toBe('Not provided');
    const withId = buildReview({
      ...nothing,
      application: application({ taxpayerType: 'unregistered' }),
      taxIdentity: { nameAsPerPan: 'Sample Owner', maskedPan: '••••••234F', enrolmentId: 'TEST0000000001' },
    });
    expect(value(group(withId, 'business'), 'GST Enrolment ID')?.lines).toEqual(['TEST0000000001']);
  });

  it('marks location complete only with an address and at least one open day; no pickup row', () => {
    const content = application({ addressLine1: '12, Sample Street', city: 'Chennai', stateCode: '33', postalCode: '600001' });
    expect(group(buildReview({ ...nothing, application: content }), 'location').complete).toBe(false);
    const location = group(
      buildReview({ ...nothing, application: content, storeLocation: { landmark: '', weeklyHours: [{ isoWeekday: 1, opensAt: '09:00', closesAt: '21:00' }] } }),
      'location',
    );
    expect(location.complete).toBe(true);
    expect(value(location, 'Closed')?.lines).toEqual(['Tuesday, Wednesday, Thursday, Friday, Saturday, Sunday']);
    expect(value(location, 'Landmark')).toBeUndefined();
    expect(location.rows.some((row) => /pickup/i.test(row.label))).toBe(false);
  });
});
