import { RepositoryError } from '@myoon/contracts';
import type { SellerRepositories } from './repositories';

const NOT_CONNECTED =
  'The seller backend is not connected in this build. Supabase repositories are planned for Stage S6, after the seller SQL proposals are approved.';

function refuse(): Promise<never> {
  return Promise.reject(new RepositoryError('not_configured', NOT_CONNECTED));
}

/**
 * Used when VITE_MYOON_SELLER_BACKEND=supabase. S1A ships no Supabase adapter,
 * so every call fails closed with `not_configured` instead of pretending.
 */
export function createNotConfiguredRepositories(): SellerRepositories {
  return {
    mode: 'supabase',
    session: { getSession: () => Promise.resolve(null), signOut: () => Promise.resolve() },
    signIn: null,
    sellerContext: { getContext: refuse },
    dashboard: { getSummary: refuse },
    salesReport: { getReport: refuse },
    products: {
      list: refuse,
      get: refuse,
      listCategories: refuse,
      createDraft: refuse,
      updateDraft: refuse,
      submit: refuse,
      createChangeRequest: refuse,
      cancelChangeRequest: refuse,
    },
    inventory: {
      list: refuse,
      setStock: refuse,
      adjustStock: refuse,
      setPrice: refuse,
      setActive: refuse,
      getAdjustmentHistory: refuse,
    },
    orders: {
      list: refuse,
      get: refuse,
      advance: refuse,
      cancel: refuse,
      reviewCancellation: refuse,
      acknowledgeHandover: refuse,
    },
    store: {
      getStore: refuse,
      updateProfile: refuse,
      replaceHours: refuse,
      setException: refuse,
      deleteException: refuse,
    },
    team: {
      getTeam: refuse,
      inviteMember: refuse,
      revokeInvitation: refuse,
      acceptInvitation: refuse,
      setMemberRole: refuse,
      removeMember: refuse,
    },
    payments: {
      getOverview: refuse,
      listTransactions: refuse,
      listSettlements: refuse,
      getSettlementDetail: refuse,
    },
    analytics: { getReport: refuse },
    support: { list: refuse, get: refuse, create: refuse, reply: refuse },
    applications: { get: refuse, save: refuse, submit: refuse, withdraw: refuse },
    registration: {
      requestOtp: refuse,
      verifyOtp: refuse,
      requestEmailCode: refuse,
      verifyEmailCode: refuse,
      complete: refuse,
      // No sessions exist in this build, so there is never anything to resume.
      resume: () => Promise.resolve(null),
    },
    taxIdentity: { get: refuse, save: refuse, clear: refuse },
    storeProfile: { get: refuse, save: refuse },
    storeLocation: { get: refuse, save: refuse },
    bankDetails: { get: refuse, save: refuse },
    agreements: { current: () => Promise.resolve(null) },
    fixtureControls: null,
  };
}
