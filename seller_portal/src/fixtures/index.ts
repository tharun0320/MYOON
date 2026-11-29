/**
 * Fixture repositories for Stage S1A. Development data only; see data.ts.
 *
 * These simulate the server's job as the S0 design describes it, so the UI is
 * built against the right behaviour from day one:
 * - membership is resolved on every call from the session, never cached;
 * - a store the caller does not belong to returns not-found, not forbidden;
 * - revenue is omitted (null) for roles without `dashboard.view_revenue`;
 * - every response is parsed with the contract schema, so drift fails loudly.
 */
import {
  ORDER_STATUSES,
  RepositoryError,
  SellerContextSchema,
  SellerDashboardSummarySchema,
  UserIdSchema,
  classifyInventory,
  evaluateStoreOpenState,
  isOrderAwaitingSeller,
  roleHasCapabilityHint,
  variantLabel,
  type OrderStatus,
  type SellerContext,
  type SellerDashboardSummary,
  type StoreId,
  type StoreStatus,
} from '@myoon/contracts';
import type { FixtureControls, FixtureScenario, SellerRepositories } from '../app/repositories';
import { FIXTURE_SCENARIOS } from '../app/repositories';
import { createFixtureAnalyticsRepository } from '../features/analytics/adapters/fixture-analytics-repository';
import type { SellerSession } from '../features/auth/domain/session-repository';
import { createFixtureSupportRepository } from '../features/support/adapters/fixture-support-repository';
import { seedFixtureSupportTickets } from '../features/support/adapters/support-seed';
import { projectFixtureAnalytics } from './analytics-data';
import { FIXTURE_PERSONAS, FIXTURE_RANGE_DAYS, FIXTURE_STORES, type FixturePersona } from './data';
import { getFixtureDemoThumbnail } from './demo-thumbs';
import { buildSalesReport } from './sales-report';
import { createFixtureOrderBackend, createFixtureOrderStore, type FixtureOrderActors } from './orders';
import { createFixtureCatalog, createFixtureProductRepository, type CatalogAccess, type CatalogRecord } from './products';
import { createFixtureInventoryBackend, type FixturePriceReviewer } from './inventory';
import { createFixtureStoreBackend } from './store';
import { createFixtureTeamBackend, type FixtureTeamActors } from './team';
import { createFixturePaymentsRepository, hasFixtureFinanceReference } from './payments';
import { createFixtureApplicationBackend, type FixtureApplicationReviewer } from './applications';
import { FIXTURE_EMAIL_CODE, FIXTURE_EXISTING_NUMBER_ENDINGS, FIXTURE_EXPIRED_OTP, FIXTURE_OTP, createFixtureRegistration } from './registration';
import { FIXTURE_SAMPLE_ACCOUNT, FIXTURE_SAMPLE_IFSC, createFixtureBankDetails } from './bank-details';
import { createFixtureStoreLocation } from './store-location';
import { createFixtureStoreProfile } from './store-profile';
import { FIXTURE_SAMPLE_ENROLMENT_ID, FIXTURE_SAMPLE_GSTIN, FIXTURE_SAMPLE_PAN, createFixtureTaxIdentity } from './tax-identity';

const SESSION_KEY = 'myoon.seller.fixture.persona';
const SCENARIO_KEY = 'myoon.seller.fixture.scenario';
const BASE_LATENCY_MS = 250;
const SLOW_LATENCY_MS = 2_500;

/** sessionStorage can throw (private mode, blocked storage). Fall back to memory. */
function createTabStore() {
  const memory = new Map<string, string>();
  return {
    get(key: string): string | null {
      try {
        return window.sessionStorage.getItem(key);
      } catch {
        return memory.get(key) ?? null;
      }
    },
    set(key: string, value: string | null): void {
      try {
        if (value === null) window.sessionStorage.removeItem(key);
        else window.sessionStorage.setItem(key, value);
      } catch {
        if (value === null) memory.delete(key);
        else memory.set(key, value);
      }
    },
  };
}

export interface FixtureOptions {
  latencyMs?: number;
  now?: () => Date;
}

/** Fixture backend: the seller-facing repositories plus a simulated MYOON reviewer (tests and demos only). */
export interface FixtureBackend {
  readonly repositories: SellerRepositories;
  readonly reviewer: FixturePriceReviewer;
  /** Customer, rider and dispatch steps the seller cannot take (tests and demos only). */
  readonly orderActors: FixtureOrderActors;
  /** External team/platform operations used to test concurrency and auth revocation. */
  readonly teamActors: FixtureTeamActors;
  /** Simulated MYOON application reviewer (admin side). Never reachable from seller screens. */
  readonly applicationReviewer: FixtureApplicationReviewer;
}

export function createFixtureRepositories(options: FixtureOptions = {}): SellerRepositories {
  return createFixtureBackend(options).repositories;
}

export function createFixtureBackend(options: FixtureOptions = {}): FixtureBackend {
  const store = createTabStore();
  const now = options.now ?? (() => new Date());
  const baseLatency = options.latencyMs ?? BASE_LATENCY_MS;
  let sessionGeneration = 0;

  function setPersona(personaId: string | null) {
    store.set(SESSION_KEY, personaId);
    sessionGeneration++;
  }

  const scenario = (): FixtureScenario => {
    const raw = store.get(SCENARIO_KEY);
    return (FIXTURE_SCENARIOS as readonly string[]).includes(raw ?? '') ? (raw as FixtureScenario) : 'ready';
  };

  const wait = (ms: number) =>
    new Promise<void>((resolve) => {
      setTimeout(resolve, ms);
    });

  /** Latency and failure simulation for data reads (not for session or context). */
  async function simulateDataCall(): Promise<FixtureScenario> {
    const current = scenario();
    await wait(current === 'slow' ? SLOW_LATENCY_MS : baseLatency);
    if (current === 'error') {
      throw new RepositoryError('unreachable', 'Fixture scenario "error": simulated network failure.');
    }
    return current;
  }

  function currentPersona(): FixturePersona | null {
    const id = store.get(SESSION_KEY);
    return FIXTURE_PERSONAS.find((persona) => persona.id === id) ?? null;
  }

  function requirePersona(): FixturePersona {
    const persona = currentPersona();
    if (persona === null) throw new RepositoryError('unauthenticated', 'No fixture session.');
    return persona;
  }

  const minutesAgoIso = (minutes: number) => new Date(now().getTime() - minutes * 60_000).toISOString();

  // One mutable catalog per repository instance (per page load). Product screens and
  // the dashboard read the same records, so a saved draft shows up everywhere.
  const storeStatusOverrides = new Map<StoreId, StoreStatus>();
  const getStoreStatus = (storeId: StoreId): StoreStatus | undefined => {
    const overridden = storeStatusOverrides.get(storeId);
    if (overridden !== undefined) return overridden;
    return FIXTURE_STORES.find((s) => s.id === storeId)?.status;
  };
  const setStoreStatus = (storeId: StoreId, status: StoreStatus): void => {
    storeStatusOverrides.set(storeId, status);
  };

  const catalog = createFixtureCatalog(now());
  const teamBackend = createFixtureTeamBackend({
    getPersona: currentPersona,
    simulate: simulateDataCall,
    now,
    getStoreStatus,
    setStoreStatus,
  });

  const catalogAccess: CatalogAccess = {
    membership(storeId) {
      const persona = requirePersona();
      const membership = teamBackend.getMembershipsForUser(persona.userId).find((m) => m.storeId === storeId);
      const fixtureStore = FIXTURE_STORES.find((s) => s.id === storeId);
      if (membership === undefined || fixtureStore === undefined) throw new RepositoryError('not_found', 'Store not found.');
      return { role: membership.role, storeStatus: getStoreStatus(fixtureStore.id as StoreId) ?? fixtureStore.status };
    },
    simulate: simulateDataCall,
    now,
    actor() {
      const persona = requirePersona();
      return { userId: UserIdSchema.parse(persona.userId), displayName: persona.displayName };
    },
  };

  const orderStore = createFixtureOrderStore(catalog, now());
  const supportRequester = FIXTURE_PERSONAS.find((persona) => persona.id === 'owner-multi');
  const hasInjectedClock = options.now !== undefined;
  const storeBackend = createFixtureStoreBackend({
    getPersona: currentPersona,
    getScenario: scenario,
    delay: () => wait(baseLatency),
    now,
    getMemberships: (userId) => teamBackend.getMembershipsForUser(userId),
  });

  const applicationBackend = createFixtureApplicationBackend({
    getPersona: currentPersona,
    simulate: simulateDataCall,
    now,
    getMemberships: (userId) => teamBackend.getMembershipsForUser(userId),
  });

  function buildContext(persona: FixturePersona): SellerContext {
    return SellerContextSchema.parse({
      userId: persona.userId,
      memberships: teamBackend.getMembershipsForUser(persona.userId).flatMap((membership) => {
        const fixtureStore = FIXTURE_STORES.find((s) => s.id === membership.storeId);
        if (fixtureStore === undefined) return [];
        const liveStore = storeBackend.getLiveStore(fixtureStore.id as StoreId);
        return [
          {
            storeId: fixtureStore.id,
            storeName: liveStore?.profile.name ?? fixtureStore.name,
            storeStatus: getStoreStatus(fixtureStore.id as StoreId) ?? fixtureStore.status,
            role: membership.role,
            isActive: membership.isActive,
            joinedAt: membership.joinedAt,
          },
        ];
      }),
      // Latest application from the (proposed) seller_applications record, not a static persona field.
      application: applicationBackend.contextSummary(persona.userId),
    });
  }

  function buildSummary(persona: FixturePersona, storeId: StoreId, empty: boolean): SellerDashboardSummary {
    // Server-side membership check: not-found for stores the caller does not belong to.
    const membership = teamBackend.getMembershipsForUser(persona.userId).find((m) => m.storeId === storeId);
    const fixtureStore = FIXTURE_STORES.find((s) => s.id === storeId);
    if (membership === undefined || fixtureStore === undefined) {
      throw new RepositoryError('not_found', 'Store not found.');
    }

    const rangeMinutes = FIXTURE_RANGE_DAYS * 1_440;
    // Same order records the order screens change, so the dashboard follows every action.
    const rangeStart = new Date(now().getTime() - rangeMinutes * 60_000).toISOString();
    const orders = empty
      ? []
      : orderStore.forStore(storeId).filter((o) => o.placedAt >= rangeStart).map((o) => ({
          id: o.id,
          reference: o.reference,
          storeId: o.storeId,
          status: o.status,
          paymentMethod: o.payment.method,
          paymentStatus: o.payment.status,
          itemCount: o.items.reduce((sum, item) => sum + item.quantity, 0),
          totalPaise: o.totals.totalPayablePaise,
          placedAt: o.placedAt,
          hasOpenCancellationRequest: o.requests.some((r) => r.status === 'pending' || r.status === 'escalated'),
        }));
    const products = empty ? [] : catalog.forStore(storeId);

    const countsByStatus = Object.fromEntries(ORDER_STATUSES.map((s) => [s, 0])) as Record<OrderStatus, number>;
    for (const o of orders) countsByStatus[o.status] += 1;

    const canSeeRevenue = roleHasCapabilityHint(membership.role, 'dashboard.view_revenue', fixtureStore.status);
    const deliveredRevenue = orders.filter((o) => o.status === 'delivered').reduce((sum, o) => sum + o.totalPaise, 0);

    interface StockRow {
      product: CatalogRecord;
      variantId: string | null;
      label: string | null;
      stock: number | null;
    }
    // Warnings cover products customers can buy (approved), from the same catalog the product screens edit.
    const inventoryWarnings = products
      .filter((product) => product.moderation.status === 'approved')
      .flatMap((product): StockRow[] => {
        if (!product.content.hasVariants) {
          return [{ product, variantId: null, label: null, stock: product.content.baseStockQuantity }];
        }
        return product.content.variants.map((variant) => ({
          product,
          variantId: variant.variantId,
          label: variantLabel(variant),
          stock: variant.stockQuantity,
        }));
      })
      .map((row) => ({ ...row, inventory: { stockQuantity: row.stock, inStock: row.stock === null || row.stock > 0 } }))
      .filter((row) => {
        const level = classifyInventory(row.inventory);
        return level === 'low' || level === 'out_of_stock';
      })
      .sort((a, b) => (a.inventory.stockQuantity ?? 0) - (b.inventory.stockQuantity ?? 0))
      .slice(0, 6)
      .map((row) => ({
        productId: row.product.productId,
        offerId: row.product.offerId,
        variantId: row.variantId,
        productName: row.product.content.name,
        variantLabel: row.label,
        inventory: row.inventory,
      }));

    const recentOrders = [...orders]
      .sort((a, b) => b.placedAt.localeCompare(a.placedAt))
      .slice(0, 6)
      .map((o) => ({
        orderId: o.id,
        orderReference: o.reference,
        storeId: o.storeId,
        status: o.status,
        paymentMethod: o.paymentMethod,
        paymentStatus: o.paymentStatus,
        itemCount: o.itemCount,
        totalPayablePaise: o.totalPaise,
        placedAt: o.placedAt,
        hasOpenCancellationRequest: o.hasOpenCancellationRequest,
      }));

    // `products.is_active` follows moderation (S0 §9.3): only approved products are visible to customers.
    const approved = (p: CatalogRecord) => p.moderation.status === 'approved';
    const listed = products.filter((p) => approved(p) && p.offer.isListed).length;
    const hiddenByModeration = products.filter((p) => !approved(p)).length;

    const liveStore = storeBackend.getLiveStore(storeId);
    const useDynamicOpenState =
      liveStore !== undefined && (hasInjectedClock || storeBackend.hasScheduleMutated(storeId));
    const openEval = useDynamicOpenState
      ? evaluateStoreOpenState({
          timeZone: liveStore.profile.timeZone,
          weeklyHours: liveStore.weeklyHours,
          exceptions: liveStore.exceptions,
          at: now(),
        })
      : null;

    return SellerDashboardSummarySchema.parse({
      store: {
        id: fixtureStore.id,
        name: liveStore?.profile.name ?? fixtureStore.name,
        status: fixtureStore.status,
        address: liveStore?.profile.address ?? fixtureStore.address,
        logoUrl: null,
        isVerified: fixtureStore.isVerified,
        locationVerified: liveStore?.profile.locationVerified ?? fixtureStore.locationVerified,
        timeZone: liveStore?.profile.timeZone ?? 'Asia/Kolkata',
        isDemo: true,
      },
      openState: openEval !== null
        ? {
            isOpenNow: openEval.state === 'open',
            todayHours: openEval.todayScheduleLabel,
            exceptionNote: openEval.exceptionNote,
          }
        : {
            isOpenNow: fixtureStore.isOpenNow,
            todayHours: fixtureStore.todayHours,
            exceptionNote: fixtureStore.exceptionNote,
          },
      range: { from: minutesAgoIso(rangeMinutes), to: now().toISOString() },
      orders: {
        countsByStatus,
        awaitingAction: orders.filter((o) => isOrderAwaitingSeller(o.status)).length,
        openCancellationRequests: orders.filter((o) => o.hasOpenCancellationRequest).length,
        deliveredRevenuePaise: canSeeRevenue ? deliveredRevenue : null,
      },
      products: {
        total: products.length,
        listed,
        unlisted: products.length - listed - hiddenByModeration,
        hiddenByModeration,
      },
      inventoryWarnings,
      recentOrders,
      generatedAt: now().toISOString(),
    });
  }

  const fixtureControls: FixtureControls = {
    personas: FIXTURE_PERSONAS.map(({ id, label, description }) => ({ id, label, description })),
    startSession(personaId) {
      if (!FIXTURE_PERSONAS.some((persona) => persona.id === personaId)) {
        return Promise.reject(new RepositoryError('invalid', 'Unknown fixture persona.'));
      }
      setPersona(personaId);
      return Promise.resolve();
    },
    getScenario: scenario,
    setScenario(next) {
      store.set(SCENARIO_KEY, next);
    },
    registration: { otp: FIXTURE_OTP, expiredOtp: FIXTURE_EXPIRED_OTP, existingNumberEndings: Object.keys(FIXTURE_EXISTING_NUMBER_ENDINGS), emailCode: FIXTURE_EMAIL_CODE },
    taxIdentity: { sampleGstin: FIXTURE_SAMPLE_GSTIN, samplePan: FIXTURE_SAMPLE_PAN, sampleEnrolmentId: FIXTURE_SAMPLE_ENROLMENT_ID },
    bankDetails: { sampleAccountNumber: FIXTURE_SAMPLE_ACCOUNT, sampleIfsc: FIXTURE_SAMPLE_IFSC },
    getDemoThumbnail: getFixtureDemoThumbnail,
  };

  const inventoryBackend = createFixtureInventoryBackend(catalog, catalogAccess);
  const orderBackend = createFixtureOrderBackend(orderStore, catalog, catalogAccess);
  const repositories: SellerRepositories = {
    mode: 'fixtures',
    // Fixture sign-in goes through the persona panel; the OTP form stays disabled.
    signIn: null,
    session: {
      getSession(): Promise<SellerSession | null> {
        const persona = currentPersona();
        return Promise.resolve(
          persona === null
            ? null
            : { userId: SellerContextSchema.shape.userId.parse(persona.userId), displayLabel: persona.displayLabel, kind: 'fixture' },
        );
      },
      signOut() {
        setPersona(null);
        return Promise.resolve();
      },
    },
    sellerContext: {
      async getContext() {
        await wait(baseLatency);
        return buildContext(requirePersona());
      },
    },
    dashboard: {
      async getSummary(storeId) {
        const current = await simulateDataCall();
        return buildSummary(requirePersona(), storeId, current === 'empty');
      },
    },
    salesReport: {
      async getReport(storeId, range) {
        const current = await simulateDataCall();
        const persona = requirePersona();
        // Same checks as the summary: membership, then the revenue capability.
        const membership = teamBackend.getMembershipsForUser(persona.userId).find((m) => m.storeId === storeId);
        const fixtureStore = FIXTURE_STORES.find((s) => s.id === storeId);
        if (membership === undefined || fixtureStore === undefined) throw new RepositoryError('not_found', 'Store not found.');
        if (!roleHasCapabilityHint(membership.role, 'dashboard.view_revenue', fixtureStore.status)) {
          throw new RepositoryError('unauthorised', 'Sales figures are visible to owners and managers.');
        }
        const orders =
          current === 'empty'
            ? []
            : orderStore.forStore(storeId).map((o) => ({ status: o.status, placedAt: o.placedAt, totalPaise: o.totals.totalPayablePaise }));
        return buildSalesReport(orders, now(), range);
      },
    },
    products: createFixtureProductRepository(catalog, catalogAccess),
    inventory: inventoryBackend.repository,
    orders: orderBackend.repository,
    store: storeBackend.repository,
    team: teamBackend.repository,
    payments: createFixturePaymentsRepository({
      orderStore,
      getPersona: currentPersona,
      getMemberships: (userId) => teamBackend.getMembershipsForUser(userId),
      getStoreStatus,
      simulate: simulateDataCall,
      now,
    }),
    analytics: createFixtureAnalyticsRepository({
      session() {
        const persona = currentPersona();
        return persona === null ? null : { userId: persona.userId, generation: sessionGeneration };
      },
      membership(userId, storeId) {
        const membership = teamBackend.getMembershipsForUser(userId).find((member) => member.storeId === storeId);
        const storeStatus = getStoreStatus(storeId);
        return membership === undefined || storeStatus === undefined ? null : { ...membership, storeStatus };
      },
      waitForData: simulateDataCall,
      readStore: (storeId, empty) => projectFixtureAnalytics(
        empty ? [] : orderStore.forStore(storeId),
        empty ? [] : catalog.forStore(storeId),
      ),
      now,
    }),
    support: createFixtureSupportRepository({
      session() {
        const persona = currentPersona();
        return persona === null ? null : { userId: persona.userId, generation: sessionGeneration };
      },
      membership(userId, storeId) {
        const membership = teamBackend.getMembershipsForUser(userId).find((member) => member.storeId === storeId);
        const storeStatus = getStoreStatus(storeId);
        return membership === undefined || storeStatus === undefined ? null : { ...membership, storeStatus };
      },
      waitForData: simulateDataCall,
      readReference(storeId, reference) {
        const orders = orderStore.forStore(storeId);
        if (reference.type === 'order') {
          const order = orders.find((record) => record.reference === reference.value);
          if (order === undefined) return null;
          return { itemLabels: order.items.map((item) => {
            const variant = variantLabel({ colorName: item.color, sizeLabel: item.size });
            return variant === '' ? item.name : `${item.name} (${variant})`;
          }) };
        }
        return getStoreStatus(storeId) === 'approved' && hasFixtureFinanceReference(storeId, orders, reference.type, reference.value, now())
          ? {}
          : null;
      },
      seedTickets: supportRequester === undefined ? [] : seedFixtureSupportTickets({
        requesterUserId: supportRequester.userId,
        now: now(),
        orderReference(storeId, sequence) {
          const suffix = `-FX${String(sequence).padStart(2, '0')}`;
          return orderStore.forStore(storeId).find((order) => order.reference.endsWith(suffix))?.reference;
        },
      }),
      now,
    }),
    applications: applicationBackend.repository,
    registration: createFixtureRegistration({
      now,
      wait: () => wait(baseLatency),
      startSession: (personaId) => {
        setPersona(personaId);
      },
    }),
    // The fixture preview has no published seller agreement, so Screen 6 keeps Submit disabled as approved.
    agreements: { current: () => Promise.resolve(null) },
    bankDetails: createFixtureBankDetails({
      wait: () => wait(baseLatency),
      currentUserId: () => requirePersona().userId,
    }),
    storeLocation: createFixtureStoreLocation({
      wait: () => wait(baseLatency),
      currentUserId: () => requirePersona().userId,
    }),
    storeProfile: createFixtureStoreProfile({
      wait: () => wait(baseLatency),
      currentUserId: () => requirePersona().userId,
    }),
    taxIdentity: createFixtureTaxIdentity({
      wait: () => wait(baseLatency),
      currentUserId: () => requirePersona().userId,
    }),
    fixtureControls,
  };
  return { repositories, reviewer: inventoryBackend.reviewer, orderActors: orderBackend.actors, teamActors: teamBackend.actors,
    applicationReviewer: applicationBackend.reviewer,
  };
}
