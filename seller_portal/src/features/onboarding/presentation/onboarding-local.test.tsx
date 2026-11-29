import { describe, expect, it, vi } from 'vitest';
import { screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import {
  EMPTY_APPLICATION_CONTENT,
  SellerApplicationSchema,
  UserIdSchema,
  gstinCheckCharacter,
  type SellerAgreement,
  type SellerApplication,
} from '@myoon/contracts';
import { createNotConfiguredRepositories } from '../../../app/not-configured-repositories';
import type { SellerRepositories } from '../../../app/repositories';
import { renderApp } from '../../../test/render-app';
import { buildReview } from '../review';

const userId = UserIdSchema.parse('00000000-0000-4000-8000-000000000107');
const GSTIN = `33ABCZE1234F1Z${gstinCheckCharacter('33ABCZE1234F1Z') ?? ''}`;
const AGREEMENT: SellerAgreement = { version: 'LOCAL-DRAFT-0', title: 'TEMPORARY LOCAL TEST AGREEMENT', body: 'Test text.', sha256: 'a'.repeat(64), isTemporary: true };

const draft: SellerApplication = SellerApplicationSchema.parse({
  applicationId: '00000000-0000-4000-8000-0000000000a1',
  status: 'draft',
  revision: 4,
  content: {
    ...EMPTY_APPLICATION_CONTENT,
    gstin: GSTIN,
    legalName: 'Synthetic Boutique LLP',
    storeName: 'Synthetic Boutique',
    contactName: 'Test Owner',
    businessType: 'llp',
    addressLine1: '1 Test Street',
    city: 'Chennai',
    stateCode: '33',
    postalCode: '600001',
    contactPhone: '+919000000107',
    contactEmail: 'owner.107@boutique.example',
    storeCategories: ['fashion_apparel'],
    weeklyHours: [{ isoWeekday: 1, opensAt: '10:00', closesAt: '20:00' }],
  },
  gstinVerification: 'unverified',
  locationVerification: 'not_verified',
  feedback: null,
  history: [],
  resultingStoreId: null,
  createdAt: '2026-11-28T10:00:00.000Z',
  updatedAt: '2026-11-28T10:00:00.000Z',
  submittedAt: null,
  decidedAt: null,
  contactVerified: true,
});

function localRepositories(overrides: { agreement?: SellerAgreement | null; submit?: SellerRepositories['applications']['submit'] } = {}): SellerRepositories {
  const base = createNotConfiguredRepositories();
  return {
    ...base,
    mode: 'local-supabase',
    session: { getSession: () => Promise.resolve({ userId, displayLabel: '+91 ••••• •0107', kind: 'supabase' }), signOut: () => Promise.resolve() },
    sellerContext: { getContext: () => Promise.resolve({ userId, memberships: [], application: null, account: { status: 'registered' } }) },
    applications: { ...base.applications, get: () => Promise.resolve(draft), submit: overrides.submit ?? vi.fn() },
    taxIdentity: { get: () => Promise.resolve(null), save: vi.fn(), clear: vi.fn() },
    storeProfile: { get: () => Promise.resolve({ categories: ['fashion_apparel'], logo: null, storefront: null }), save: vi.fn() },
    storeLocation: { get: () => Promise.resolve({ landmark: '', weeklyHours: draft.content.weeklyHours ?? [] }), save: vi.fn() },
    bankDetails: { collection: 'after_approval', get: () => Promise.resolve(null), save: vi.fn() },
    agreements: { current: () => Promise.resolve(overrides.agreement === undefined ? AGREEMENT : overrides.agreement) },
  };
}

describe('Screen 5 when bank details are collected after approval (Step 03B, D7)', () => {
  it('disables every bank input, explains why, and continues without saving', async () => {
    const user = userEvent.setup();
    const repositories = localRepositories();
    const saveBank = vi.fn();
    repositories.bankDetails.save = saveBank;
    const { router } = await renderApp('/onboarding/bank', { repositories });
    expect(await screen.findByText(/collected after your business is approved/)).toBeInTheDocument();
    for (const label of ['Account holder name', 'Bank account number', 'Confirm bank account number', 'IFSC code']) {
      expect(screen.getByLabelText(label)).toBeDisabled();
    }
    await user.click(screen.getByRole('button', { name: 'Continue' }));
    await vi.waitFor(() => {
      expect(router.state.location.pathname).toBe('/onboarding/review');
    });
    expect(saveBank).not.toHaveBeenCalled();
  });
});

describe('Screen 6 with a published agreement (Step 03B, D8)', () => {
  it('submits only after the details are confirmed and that agreement version is accepted', async () => {
    const user = userEvent.setup();
    const submit = vi.fn().mockResolvedValue({ ...draft, status: 'submitted' });
    const { router } = await renderApp('/onboarding/review', { repositories: localRepositories({ submit }) });
    const button = await screen.findByRole('button', { name: 'Submit application' });
    expect(screen.getByText('Temporary test agreement')).toBeInTheDocument();
    expect(button).toBeDisabled();
    await user.click(screen.getByLabelText('I confirm that the information I provided is accurate.'));
    expect(button).toBeDisabled();
    await user.click(screen.getByLabelText('I have read and accept the seller agreement (version LOCAL-DRAFT-0).'));
    expect(button).toBeEnabled();
    await user.click(button);
    expect(submit).toHaveBeenCalledWith(expect.objectContaining({ applicationId: draft.applicationId, expectedRevision: 4, agreementVersion: 'LOCAL-DRAFT-0' }));
    await vi.waitFor(() => {
      expect(router.state.location.pathname).toBe('/onboarding/status');
    });
  });

  it('keeps Submit disabled when no agreement is published', async () => {
    await renderApp('/onboarding/review', { repositories: localRepositories({ agreement: null }) });
    expect(await screen.findByRole('button', { name: 'Submit application' })).toBeDisabled();
    expect(screen.getByText('Seller terms are being finalized')).toBeInTheDocument();
  });
});

describe('review summary (Step 03B)', () => {
  it('shows the verified phone and email, and treats deferred bank details as complete', () => {
    const groups = buildReview({ application: draft, taxIdentity: null, storeProfile: null, storeLocation: null, bankDetails: null, bankDeferred: true, accountLabel: '' });
    const account = groups.find((group) => group.id === 'account');
    expect(account?.rows.map((row) => row.lines.join(''))).toEqual(['+919000000107', 'owner.107@boutique.example', 'Mobile number and email verified']);
    const bank = groups.find((group) => group.id === 'bank');
    expect(bank?.complete).toBe(true);
    expect(bank?.rows[0]?.lines).toEqual(['Collected after your business is approved']);
  });
});
