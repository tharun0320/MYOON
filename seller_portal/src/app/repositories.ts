import { createContext, use } from 'react';
import type { AnalyticsRepository } from '../features/analytics/domain/analytics-types';
import type { SellerDashboardRepository } from '../features/dashboard/domain/dashboard-repository';
import type { SalesReportRepository } from '../features/dashboard/domain/sales-report-repository';
import type { RegistrationRepository } from '../features/auth/domain/registration-repository';
import type { BankDetailsRepository } from '../features/onboarding/domain/bank-details-repository';
import type { StoreLocationRepository } from '../features/onboarding/domain/store-location-repository';
import type { StoreProfileRepository } from '../features/onboarding/domain/store-profile-repository';
import type { TaxIdentityRepository } from '../features/onboarding/domain/tax-identity-repository';
import type { SessionRepository } from '../features/auth/domain/session-repository';
import type { SignInRepository } from '../features/auth/domain/sign-in-repository';
import type { SellerAgreementRepository } from '../features/onboarding/domain/agreement-repository';
import type { SellerProductRepository } from '../features/products/domain/product-repository';
import type { SellerInventoryRepository } from '../features/inventory/domain/inventory-repository';
import type { SellerOrderRepository } from '../features/orders/domain/order-repository';
import type { SellerApplicationRepository } from '../features/onboarding/domain/application-repository';
import type { SellerStoreRepository } from '../features/store/domain/store-repository';
import type { SellerContextRepository } from '../features/stores/domain/seller-context-repository';
import type { SellerTeamRepository } from '../features/team/domain/team-repository';
import type { SellerPaymentsRepository } from '../features/payments/domain/payments-repository';
import type { SupportRepository } from '../features/support/domain/support-types';
import type { BackendMode } from './config';

export const FIXTURE_SCENARIOS = ['ready', 'empty', 'error', 'slow'] as const;
export type FixtureScenario = (typeof FIXTURE_SCENARIOS)[number];

export interface FixturePersonaInfo {
  readonly id: string;
  readonly label: string;
  readonly description: string;
}

/** Developer-only controls, present only when the fixture backend is active. */
export interface FixtureControls {
  readonly personas: readonly FixturePersonaInfo[];
  startSession(personaId: string): Promise<void>;
  getScenario(): FixtureScenario;
  setScenario(scenario: FixtureScenario): void;
  /** What the simulated registration accepts, so the screen can say so. */
  readonly registration: {
    readonly otp: string;
    readonly expiredOtp: string;
    /** Last two digits that make a number behave as an existing account. */
    readonly existingNumberEndings: readonly string[];
    /** The synthetic email verification code. */
    readonly emailCode: string;
  };
  /** Synthetic values the simulated tax identity (Screen 2) accepts, so the screen can say so. */
  readonly taxIdentity: {
    readonly sampleGstin: string;
    readonly samplePan: string;
    readonly sampleEnrolmentId: string;
  };
  /** Synthetic bank details the simulated bank-details port (Screen 5) accepts. */
  readonly bankDetails: {
    readonly sampleAccountNumber: string;
    readonly sampleIfsc: string;
  };
  /** Synthetic product preview thumbnails for fixture mode only (null when none). */
  readonly getDemoThumbnail?: (productId: string) => string | null;
}

export interface SellerRepositories {
  readonly mode: BackendMode;
  readonly session: SessionRepository;
  /** Returning-seller mobile OTP sign-in. Null when this build has no sign-in backend (the form stays disabled). */
  readonly signIn: SignInRepository | null;
  /** PROPOSED registration by mobile number. Simulated in fixture mode, refused otherwise. */
  readonly registration: RegistrationRepository;
  /** PROPOSED, not deployed: PAN details for sellers without GST. Simulated in fixture mode, refused otherwise. */
  readonly taxIdentity: TaxIdentityRepository;
  /** PROPOSED, not deployed: store categories, logo and storefront photo. Simulated in fixture mode, refused otherwise. */
  readonly storeProfile: StoreProfileRepository;
  /** PROPOSED, not deployed: landmark and weekly hours. Simulated in fixture mode, refused otherwise. */
  readonly storeLocation: StoreLocationRepository;
  /** PROPOSED, not deployed: the payout bank account. Simulated with synthetic values in fixture mode, refused otherwise. */
  readonly bankDetails: BankDetailsRepository;
  /** The current seller agreement (Step 03B). Null when none is published: Screen 6 keeps Submit disabled. */
  readonly agreements: SellerAgreementRepository;
  readonly sellerContext: SellerContextRepository;
  readonly dashboard: SellerDashboardRepository;
  /** PROPOSED, not deployed: delivered sales per day for the dashboard chart. Simulated in fixture mode, refused otherwise. */
  readonly salesReport: SalesReportRepository;
  readonly products: SellerProductRepository;
  readonly inventory: SellerInventoryRepository;
  readonly orders: SellerOrderRepository;
  readonly applications: SellerApplicationRepository;
  readonly store: SellerStoreRepository;
  readonly team: SellerTeamRepository;
  /** PROPOSED, not deployed: seller finance ledger and statements. Simulated in fixture mode, refused otherwise. */
  readonly payments: SellerPaymentsRepository;
  readonly analytics: AnalyticsRepository;
  readonly support: SupportRepository;
  readonly fixtureControls: FixtureControls | null;
}

export const RepositoriesContext = createContext<SellerRepositories | null>(null);

export function useRepositories(): SellerRepositories {
  const value = use(RepositoriesContext);
  if (value === null) throw new Error('RepositoriesContext is missing. Wrap the app in <AppProviders>.');
  return value;
}
