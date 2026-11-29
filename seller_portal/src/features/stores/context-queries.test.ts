import { SellerContextSchema } from '@myoon/contracts';
import { resolveLanding } from './context-queries';

const userId = '00000000-0000-4000-8000-000000000001';
const membership = (storeId: string, isActive = true) => ({
  storeId,
  storeName: 'Store',
  storeStatus: 'approved',
  role: 'owner',
  isActive,
  joinedAt: '2026-11-01T10:00:00+05:30',
});

describe('resolveLanding (S0 §9.4 step 3)', () => {
  it('opens the only store directly', () => {
    const context = SellerContextSchema.parse({ userId, memberships: [membership('a-store')], application: null });
    expect(resolveLanding(context)).toEqual({ kind: 'store', path: '/s/a-store' });
  });

  it('asks which store when there are several', () => {
    const context = SellerContextSchema.parse({ userId, memberships: [membership('a'), membership('b')], application: null });
    expect(resolveLanding(context)).toEqual({ kind: 'select-store' });
  });

  it('ignores inactive memberships', () => {
    const context = SellerContextSchema.parse({ userId, memberships: [membership('a', false)], application: null });
    expect(resolveLanding(context)).toEqual({ kind: 'apply' });
  });

  it('shows application status when an application exists', () => {
    const context = SellerContextSchema.parse({
      userId,
      memberships: [],
      application: { status: 'submitted', proposedStoreName: 'X', updatedAt: '2026-11-10T10:00:00Z' },
    });
    expect(resolveLanding(context)).toEqual({ kind: 'application-status' });
  });
});

describe('resolveLanding: seller account status (Step 02B)', () => {
  const base = { userId, memberships: [], application: null };

  it('resumes registration when the business email is not verified yet', () => {
    expect(resolveLanding(SellerContextSchema.parse({ ...base, account: { status: 'email_pending' } }))).toEqual({ kind: 'resume-registration' });
  });

  it('continues onboarding for a registered account without an application', () => {
    expect(resolveLanding(SellerContextSchema.parse({ ...base, account: { status: 'registered' } }))).toEqual({ kind: 'onboarding' });
  });

  it('treats an older response without the field exactly as before', () => {
    expect(resolveLanding(SellerContextSchema.parse(base))).toEqual({ kind: 'apply' });
  });

  it('never lets an account status outrank a real membership', () => {
    const context = SellerContextSchema.parse({ ...base, memberships: [membership('a-store')], account: { status: 'registered' } });
    expect(resolveLanding(context)).toEqual({ kind: 'store', path: '/s/a-store' });
  });
});
