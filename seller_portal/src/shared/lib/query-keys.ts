import type { InventoryListQuery, ProductListQuery, SellerOrderListQuery, StoreId, UserId } from '@myoon/contracts';

/**
 * Every cached query is keyed by user (and store where relevant) so that an
 * account or store switch can never show another account's data (S0 §8.5, T8).
 */
export const queryKeys = {
  session: ['session'] as const,
  sellerContext: (userId: UserId) => ['seller-context', userId] as const,
  dashboard: (userId: UserId, storeId: StoreId) => ['dashboard', userId, storeId] as const,
  salesReport: (userId: UserId, storeId: StoreId, range: number) => ['dashboard', userId, storeId, 'sales', range] as const,
  analytics: (userId: UserId, storeId: StoreId) => ['analytics', userId, storeId] as const,
  /** Prefix for everything product-related in one store; invalidated after any catalog mutation. */
  products: (userId: UserId, storeId: StoreId) => ['products', userId, storeId] as const,
  productList: (userId: UserId, storeId: StoreId, query: ProductListQuery) => ['products', userId, storeId, 'list', query] as const,
  product: (userId: UserId, storeId: StoreId, productId: string) => ['products', userId, storeId, 'detail', productId] as const,
  categories: ['categories'] as const,
  /** Prefix for everything inventory-related in one store. */
  inventory: (userId: UserId, storeId: StoreId) => ['inventory', userId, storeId] as const,
  inventoryList: (userId: UserId, storeId: StoreId, query: InventoryListQuery) =>
    ['inventory', userId, storeId, 'list', query] as const,
  inventoryHistory: (userId: UserId, storeId: StoreId, variantId: string) =>
    ['inventory', userId, storeId, 'history', variantId] as const,
  /** Prefix for everything order-related in one store. */
  orders: (userId: UserId, storeId: StoreId) => ['orders', userId, storeId] as const,
  orderList: (userId: UserId, storeId: StoreId, filters: Omit<SellerOrderListQuery, 'cursor'>) =>
    ['orders', userId, storeId, 'list', filters] as const,
  order: (userId: UserId, storeId: StoreId, orderId: string) => ['orders', userId, storeId, 'detail', orderId] as const,
  /** Prefix for everything store-settings-related in one store. */
  store: (userId: UserId, storeId: StoreId) => ['store', userId, storeId] as const,
  storeDetails: (userId: UserId, storeId: StoreId) => ['store', userId, storeId, 'details'] as const,
  /** Prefix for everything team-management-related in one store. */
  team: (userId: UserId, storeId: StoreId) => ['team', userId, storeId] as const,
  teamSnapshot: (userId: UserId, storeId: StoreId) => ['team', userId, storeId, 'snapshot'] as const,
  /** The signed-in user's own seller application. Keyed by user so accounts never share it. */
  application: (userId: UserId) => ['application', userId] as const,
};
