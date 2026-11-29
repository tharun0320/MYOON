import { describe, expect, it } from 'vitest';
import { APPLICATION_STATUSES, type SellerApplication, type SellerMembership } from '@myoon/contracts';
import { completedSteps, fixLinkFor, hasBeenSubmitted, statusView, storeReadyActions } from './getting-started';
import type { ReviewGroup } from './review';

const application = (status: SellerApplication['status'], submittedAt: string | null) => ({ status, submittedAt }) as unknown as SellerApplication;
const group = (id: ReviewGroup['id'], complete: boolean) => ({ id, complete }) as ReviewGroup;

describe('Screen 7 status logic', () => {
  it('has a view for every contract status and for no application', () => {
    for (const status of APPLICATION_STATUSES) expect(statusView(status).heading).not.toBe('');
    expect(statusView(null).heading).toBe('Your application is not submitted yet');
    expect(statusView('submitted').heading).toBe('Your application is under review');
    expect(statusView('changes_requested').heading).toBe('Your application needs some updates');
    expect(statusView('approved').heading).toBe('Your seller application has been approved');
    expect(statusView('rejected').heading).toBe('Your application was not approved');
  });

  it('marks steps 1–6 done only after a submission; a draft gets only its complete screens', () => {
    expect(completedSteps(null, null)).toEqual([1]);
    expect(completedSteps(application('submitted', '2026-11-18T10:00:00Z'), null)).toEqual([1, 2, 3, 4, 5, 6]);
    expect(completedSteps(application('withdrawn', null), null)).toEqual([1]);
    expect(
      completedSteps(application('draft', null), [group('account', true), group('business', true), group('store', false), group('location', true), group('bank', false)]),
    ).toEqual([1, 2, 4]);
  });

  it('sends a field issue to its onboarding screen, or to the existing form for fields no screen edits', () => {
    expect(fixLinkFor('addressLine1')).toEqual({ to: '/onboarding/location', label: 'Edit' });
    expect(fixLinkFor('legalName')).toEqual({ to: '/onboarding/business', label: 'Edit' });
    expect(fixLinkFor('description')).toEqual({ to: '/apply?step=boutique', label: 'Edit in application form' });
    // Step 03D: PAN details and the v2 fields have their own screens.
    expect(fixLinkFor('pan')).toEqual({ to: '/onboarding/business', label: 'Edit' });
    expect(fixLinkFor('enrolmentId')).toEqual({ to: '/onboarding/business', label: 'Edit' });
    expect(fixLinkFor('storeCategories')).toEqual({ to: '/onboarding/store', label: 'Edit' });
    expect(fixLinkFor('weeklyHours')).toEqual({ to: '/onboarding/location', label: 'Edit' });
  });

  it('keeps the final-step presentation only after a submission', () => {
    expect(hasBeenSubmitted(null)).toBe(false);
    expect(hasBeenSubmitted(application('draft', null))).toBe(false);
    expect(hasBeenSubmitted(application('withdrawn', '2026-11-18T10:00:00Z'))).toBe(true);
  });

  it('offers only the store actions the role may take for the store status', () => {
    const member = (role: SellerMembership['role'], storeStatus: SellerMembership['storeStatus']) => ({ storeId: 'devfx-s', role, storeStatus }) as SellerMembership;
    const labels = (m: SellerMembership) => storeReadyActions(m).map((action) => action.label);
    expect(storeReadyActions(member('owner', 'pending')).map((action) => action.to)).toEqual([
      '/s/devfx-s/store',
      '/s/devfx-s/store/hours',
      '/s/devfx-s/products/new',
      '/s/devfx-s/inventory',
    ]);
    expect(labels(member('staff', 'approved'))).toEqual(['Check your inventory']);
    expect(labels(member('owner', 'suspended'))).toEqual([]);
  });
});
