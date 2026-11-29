import type {
  CategoryOption,
  ProductContent,
  ProductDraftInput,
  ProductId,
  ProductListPage,
  ProductListQuery,
  RequestId,
  SellerProductDetail,
  StoreId,
} from '@myoon/contracts';

/**
 * Seller catalog access, backed later by the PROPOSED Proposal 027 RPCs listed
 * in `@myoon/contracts` (`SellerProductRpc`).
 *
 * Store scoping is explicit: every call names the store it acts for. The
 * server treats that id only as a selector, re-checks the caller's membership,
 * role and store status, and answers not-found for a product the store does
 * not sell. Ownership is explicit in every result (`ownerStoreId`): a product
 * owned by the MYOON catalog can be sold but not edited by the store.
 *
 * Every mutation carries a request id so a retry can never apply twice, and
 * every content write carries the revision the seller last saw.
 */
export interface SellerProductRepository {
  list(storeId: StoreId, query: ProductListQuery): Promise<ProductListPage>;
  get(storeId: StoreId, productId: ProductId): Promise<SellerProductDetail>;
  listCategories(): Promise<CategoryOption[]>;
  createDraft(storeId: StoreId, input: ProductDraftInput): Promise<SellerProductDetail>;
  updateDraft(storeId: StoreId, productId: ProductId, expectedRevision: number, input: ProductDraftInput): Promise<SellerProductDetail>;
  submit(storeId: StoreId, productId: ProductId, expectedRevision: number, requestId: RequestId): Promise<SellerProductDetail>;
  createChangeRequest(
    storeId: StoreId,
    productId: ProductId,
    expectedRevision: number,
    content: ProductContent,
    requestId: RequestId,
  ): Promise<SellerProductDetail>;
  cancelChangeRequest(storeId: StoreId, productId: ProductId, changeRequestId: string, requestId: RequestId): Promise<SellerProductDetail>;
}
