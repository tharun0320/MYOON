import { useId, useState, type SyntheticEvent } from 'react';
import { Link, useSearchParams } from 'react-router';
import {
  MODERATION_STATUSES,
  PRODUCT_PAGE_SIZES,
  PRODUCT_SORTS,
  ProductListQuerySchema,
  formatPaise,
  type ModerationStatus,
  type ProductListQuery,
  type ProductSort,
  type SellerProductDetail,
  type SellerProductListItem,
} from '@myoon/contracts';

type ProductStockFilter = ProductListQuery['stock'];
import { useRepositories } from '../../../app/repositories';
import { formatDate, pluralise } from '../../../shared/lib/format';
import { useMediaQuery } from '../../../shared/lib/use-media-query';
import { Button, ButtonLink } from '../../../shared/ui/Button';
import { FilterDisclosure } from '../../../shared/ui/FilterDisclosure';
import { Icon } from '../../../shared/ui/Icon';
import { EmptyState, ErrorState, LoadingState } from '../../../shared/ui/States';
import { useActiveStore } from '../../stores/active-store';
import { getLocalImagePreview } from '../local-image-previews';
import {
  newRequestId,
  useCategories,
  useCategoryFilteredProductList,
  useProductCatalogStats,
  useProductDetailsMap,
  useProductList,
  useToggleProductListing,
} from '../product-queries';
import { useCatalogAccess } from './catalog-access';
import { CatalogAccessNotice, SimulatedModerationNote } from './CatalogNotices';
import { ProductActionDialog } from './ProductActionDialog';
import { ProductThumb } from './ProductThumb';
import {
  MODERATION_DOT,
  MODERATION_LABELS,
  MODERATION_TEXT_TONE,
  discountPercent,
  formatProductCode,
  listingLabel,
  primarySkuSummary,
  stockLabel,
} from './product-labels';

// Phase 12B: cards below 1280px. Between 1201px and 1279px the table scrolled inside its panel (V1 +41px).
export const PRODUCT_CARDS_MEDIA_QUERY = '(max-width: 1279px)';

const SORT_LABELS: Readonly<Record<ProductSort, string>> = {
  updated_desc: 'Recently updated',
  name_asc: 'Name (A–Z)',
  price_asc: 'Price: low to high',
  price_desc: 'Price: high to low',
  stock_asc: 'Lowest stock',
};

const STOCK_LABELS: Readonly<Record<ProductStockFilter, string>> = {
  any: 'Any stock',
  low: 'Running low',
  out_of_stock: 'Out of stock',
};

interface StatusTabOption {
  value: 'all' | ModerationStatus;
  label: string;
}

const STATUS_TABS: readonly StatusTabOption[] = [
  { value: 'all', label: 'All' },
  { value: 'approved', label: MODERATION_LABELS.approved },
  { value: 'pending_review', label: MODERATION_LABELS.pending_review },
  { value: 'rejected', label: MODERATION_LABELS.rejected },
  { value: 'draft', label: MODERATION_LABELS.draft },
  { value: 'suspended', label: MODERATION_LABELS.suspended },
];

interface ProductListUrlState extends ProductListQuery {
  category: string;
}

interface PendingListingToggle {
  productId: string;
  offerId: string;
  name: string;
  nextListed: boolean;
}

function useListQuery(validCategoryIds: ReadonlySet<string>): [ProductListUrlState, (patch: Partial<ProductListUrlState>) => void] {
  const [params, setParams] = useSearchParams();
  const parsed = ProductListQuerySchema.safeParse({
    search: params.get('q') ?? undefined,
    status: params.get('status') ?? undefined,
    stock: params.get('stock') ?? undefined,
    sort: params.get('sort') ?? undefined,
    page: params.get('page') ?? undefined,
    pageSize: params.get('pageSize') ?? undefined,
  });
  const baseQuery = parsed.success ? parsed.data : ProductListQuerySchema.parse({});
  const rawCategory = params.get('category') ?? 'all';
  const category = rawCategory !== 'all' && (validCategoryIds.size === 0 || validCategoryIds.has(rawCategory)) ? rawCategory : 'all';
  const query: ProductListUrlState = { ...baseQuery, category };

  const update = (patch: Partial<ProductListUrlState>) => {
    const next = new URLSearchParams(params);
    const merged: ProductListUrlState = {
      ...query,
      ...patch,
      page: patch.page ?? (patch.status !== undefined || patch.stock !== undefined || patch.search !== undefined || patch.sort !== undefined || patch.pageSize !== undefined || patch.category !== undefined ? 1 : query.page),
    };
    const set = (key: string, value: string, fallback: string) => {
      if (value === fallback) next.delete(key);
      else next.set(key, value);
    };
    set('q', merged.search, '');
    set('status', merged.status, 'all');
    set('category', merged.category, 'all');
    set('stock', merged.stock, 'any');
    set('sort', merged.sort, 'updated_desc');
    set('page', String(merged.page), '1');
    set('pageSize', String(merged.pageSize), '10');
    setParams(next);
  };

  return [query, update];
}

function resolvePreviewSrc(
  item: SellerProductListItem,
  getDemoThumbnail: ((productId: string) => string | null) | undefined,
): string | null {
  if (item.coverImage !== null) {
    const localPreview = getLocalImagePreview(item.coverImage.id);
    if (localPreview !== null) return localPreview;
  }
  return getDemoThumbnail?.(item.productId) ?? null;
}

function ReviewStatusCell({ item }: { item: SellerProductListItem }) {
  const dot = MODERATION_DOT[item.moderationStatus];
  const tone = MODERATION_TEXT_TONE[item.moderationStatus];
  return (
    <span className="prd-status-stack">
      <span className={tone !== undefined ? `prd-status prd-status--${tone}` : 'prd-status'}>
        <span className={`prd-dot prd-dot--${dot}`} aria-hidden="true" />
        {MODERATION_LABELS[item.moderationStatus]}
      </span>
      {item.hasPendingChangeRequest ? (
        <span className="prd-flag prd-flag--warn">
          <Icon name="clock" size={12} />
          <span>Change in review</span>
        </span>
      ) : null}
    </span>
  );
}

function VariantsCell({ item }: { item: SellerProductListItem }) {
  if (item.sizes.length === 0 && item.colors.length === 0) {
    return <span className="prd-muted">One option</span>;
  }
  const summaryParts: string[] = [];
  if (item.sizes.length > 0) summaryParts.push(pluralise(item.sizes.length, 'size'));
  if (item.colors.length > 0) summaryParts.push(pluralise(item.colors.length, 'colour'));
  const detailParts: string[] = [];
  if (item.sizes.length > 0) detailParts.push(item.sizes.slice(0, 4).join(', ') + (item.sizes.length > 4 ? '…' : ''));
  if (item.colors.length > 0) detailParts.push(item.colors.slice(0, 2).join(', ') + (item.colors.length > 2 ? '…' : ''));
  return (
    <span className="prd-cell-stack">
      <span>{summaryParts.join(' · ')}</span>
      <span className="prd-sub">{detailParts.join(' · ')}</span>
    </span>
  );
}

function PriceCell({ item, detail }: { item: SellerProductListItem; detail: SellerProductDetail | undefined }) {
  if (item.pricePaise === null) {
    return <span className="prd-muted">Not set</span>;
  }
  const mrpPaise = detail?.offer.originalPricePaise ?? null;
  const offPct = discountPercent(item.pricePaise, mrpPaise);
  return (
    <span className="prd-price-stack">
      <span className="prd-price-now num">{formatPaise(item.pricePaise)}</span>
      {mrpPaise !== null && mrpPaise > item.pricePaise ? (
        <span className="prd-price-compare num">
          <s>{formatPaise(mrpPaise)}</s>
          {offPct !== null ? <span className="prd-price-off">-{offPct}%</span> : null}
        </span>
      ) : null}
    </span>
  );
}

function AvailabilityCell({ item }: { item: SellerProductListItem }) {
  const stock = stockLabel(item.stock);
  const visibility = listingLabel(item);
  const stockToneClass =
    stock.tone === 'danger' ? 'prd-avail__stock prd-avail__stock--danger' : stock.tone === 'warn' ? 'prd-avail__stock prd-avail__stock--warn' : 'prd-avail__stock';
  const visibilityClass = visibility.label === 'Listed' ? 'prd-avail__vis prd-avail__vis--listed' : 'prd-avail__vis';

  return (
    <span className="prd-cell-stack">
      <span className={stockToneClass}>{stock.text}</span>
      <span className={visibilityClass}>{visibility.label}</span>
    </span>
  );
}

function ProductRowActions({
  item,
  basePath,
  canManageCatalog,
  canToggleListing,
  storeApproved,
  onToggleListing,
}: {
  item: SellerProductListItem;
  basePath: string;
  canManageCatalog: boolean;
  canToggleListing: boolean;
  storeApproved: boolean;
  onToggleListing: (pending: PendingListingToggle) => void;
}) {
  const isStoreOwned = item.ownerStoreId === item.storeId;
  const canEditDraft = canManageCatalog && isStoreOwned && (item.moderationStatus === 'draft' || item.moderationStatus === 'rejected');
  const canRequestChanges = canManageCatalog && isStoreOwned && item.moderationStatus === 'approved' && !item.hasPendingChangeRequest;
  const canUnlist = canToggleListing && item.moderationStatus === 'approved' && item.isListed;
  const canRelist = canToggleListing && item.moderationStatus === 'approved' && !item.isListed && storeApproved;

  return (
    <div className="prd-actions">
      {canEditDraft ? (
        <Link to={`${basePath}/${item.productId}/edit`} className="prd-row-btn prd-row-btn--primary" aria-label={`Edit ${item.name}`}>
          Edit
        </Link>
      ) : canRequestChanges ? (
        <Link to={`${basePath}/${item.productId}/edit`} className="prd-row-btn" aria-label={`Request changes for ${item.name}`}>
          Request changes
        </Link>
      ) : null}

      {canUnlist ? (
        <button
          type="button"
          className="prd-row-btn"
          aria-label={`Unlist ${item.name}`}
          onClick={() => {
            onToggleListing({ productId: item.productId, offerId: item.offerId, name: item.name, nextListed: false });
          }}
        >
          Unlist
        </button>
      ) : canRelist ? (
        <button
          type="button"
          className="prd-row-btn prd-row-btn--teal"
          aria-label={`Re-list ${item.name}`}
          onClick={() => {
            onToggleListing({ productId: item.productId, offerId: item.offerId, name: item.name, nextListed: true });
          }}
        >
          Re-list
        </button>
      ) : null}

      <Link to={`${basePath}/${item.productId}`} className="prd-row-btn" aria-label={`View ${item.name}`}>
        View
      </Link>
    </div>
  );
}

function ProductTable({
  items,
  basePath,
  details,
  getDemoThumbnail,
  canManageCatalog,
  canToggleListing,
  storeApproved,
  onToggleListing,
}: {
  items: readonly SellerProductListItem[];
  basePath: string;
  details: ReadonlyMap<SellerProductListItem['productId'], SellerProductDetail>;
  getDemoThumbnail: ((productId: string) => string | null) | undefined;
  canManageCatalog: boolean;
  canToggleListing: boolean;
  storeApproved: boolean;
  onToggleListing: (pending: PendingListingToggle) => void;
}) {
  return (
    <div className="prd-table-wrap">
      <table className="prd-table">
        <caption className="visually-hidden">Products in this store</caption>
        <thead>
          <tr>
            <th scope="col">Product</th>
            <th scope="col">Variants</th>
            <th scope="col" className="prd-num">
              Price / MRP
            </th>
            <th scope="col">Availability</th>
            <th scope="col">Review status</th>
            <th scope="col" className="prd-col-act">
              Actions
            </th>
          </tr>
        </thead>
        <tbody>
          {items.map((item) => {
            const detail = details.get(item.productId);
            const sku = primarySkuSummary(detail);
            const metaParts = [sku.primary !== null ? `SKU ${sku.primary}` : `ID ${formatProductCode(item.productId)}`];
            if (sku.extraCount > 0) metaParts.push(`+${String(sku.extraCount)} SKUs`);
            if (item.brand !== '') metaParts.push(item.brand);
            return (
              <tr key={item.productId}>
                <td>
                  <div className="prd-prod">
                    <ProductThumb
                      image={item.coverImage}
                      name={item.name}
                      size="sm"
                      previewSrc={resolvePreviewSrc(item, getDemoThumbnail)}
                    />
                    <div className="prd-prod__text">
                      <div className="prd-prod__title-row">
                        <Link to={`${basePath}/${item.productId}`} className="prd-name">
                          {item.name}
                        </Link>
                        {item.ownerStoreId === null ? <span className="prd-tag">MYOON catalog</span> : null}
                      </div>
                      {/* Category sits with the product (one column fewer at laptop widths; nothing dropped). */}
                      <span className="prd-sub">
                        <span className="prd-category">{item.categoryName ?? 'Uncategorised'}</span>
                        {/* Each part stays whole: a code like "CK-WHITM" never breaks at its hyphen. */}
                        {metaParts.flatMap((part, index) => [
                          ' · ',
                          <span key={`meta-${String(index)}`} className="prd-meta-part">
                            {part}
                          </span>,
                        ])}
                      </span>
                    </div>
                  </div>
                </td>
                <td>
                  <VariantsCell item={item} />
                </td>
                <td className="prd-num">
                  <PriceCell item={item} detail={detail} />
                </td>
                <td>
                  <AvailabilityCell item={item} />
                </td>
                <td>
                  <span className="prd-cell-stack">
                    <ReviewStatusCell item={item} />
                    <span className="prd-updated">
                      Updated <time dateTime={item.updatedAt}>{formatDate(item.updatedAt)}</time>
                    </span>
                  </span>
                </td>
                <td className="prd-col-act">
                  <ProductRowActions
                    item={item}
                    basePath={basePath}
                    canManageCatalog={canManageCatalog}
                    canToggleListing={canToggleListing}
                    storeApproved={storeApproved}
                    onToggleListing={onToggleListing}
                  />
                </td>
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}

function ProductCards({
  items,
  basePath,
  details,
  getDemoThumbnail,
  canManageCatalog,
  canToggleListing,
  storeApproved,
  onToggleListing,
}: {
  items: readonly SellerProductListItem[];
  basePath: string;
  details: ReadonlyMap<SellerProductListItem['productId'], SellerProductDetail>;
  getDemoThumbnail: ((productId: string) => string | null) | undefined;
  canManageCatalog: boolean;
  canToggleListing: boolean;
  storeApproved: boolean;
  onToggleListing: (pending: PendingListingToggle) => void;
}) {
  return (
    <ul className="prd-cards" aria-label="Products in this store">
      {items.map((item) => {
        const detail = details.get(item.productId);
        const sku = primarySkuSummary(detail);
        const subtitle = [item.categoryName ?? 'Uncategorised', item.brand !== '' ? item.brand : null, sku.primary !== null ? `SKU ${sku.primary}` : `ID ${formatProductCode(item.productId)}`]
          .filter((part): part is string => part !== null)
          .join(' · ');

        return (
          <li key={item.productId} className="prd-mobile-card">
            <div className="prd-mobile-card__head">
              <div className="prd-prod">
                <ProductThumb
                  image={item.coverImage}
                  name={item.name}
                  size="md"
                  previewSrc={resolvePreviewSrc(item, getDemoThumbnail)}
                />
                <div className="prd-prod__text">
                  <Link to={`${basePath}/${item.productId}`} className="prd-name">
                    {item.name}
                  </Link>
                  <span className="prd-sub">{subtitle}</span>
                  {item.ownerStoreId === null ? <span className="prd-tag">MYOON catalog</span> : null}
                </div>
              </div>
              <ReviewStatusCell item={item} />
            </div>

            <dl className="prd-mobile-card__facts">
              <div>
                <dt>Price / MRP</dt>
                <dd>
                  <PriceCell item={item} detail={detail} />
                </dd>
              </div>
              <div>
                <dt>Variants</dt>
                <dd>
                  <VariantsCell item={item} />
                </dd>
              </div>
              <div>
                <dt>Availability</dt>
                <dd>
                  <AvailabilityCell item={item} />
                </dd>
              </div>
              <div>
                <dt>Updated</dt>
                <dd className="prd-updated">
                  <time dateTime={item.updatedAt}>{formatDate(item.updatedAt)}</time>
                </dd>
              </div>
            </dl>

            <div className="prd-mobile-card__foot">
              <ProductRowActions
                item={item}
                basePath={basePath}
                canManageCatalog={canManageCatalog}
                canToggleListing={canToggleListing}
                storeApproved={storeApproved}
                onToggleListing={onToggleListing}
              />
            </div>
          </li>
        );
      })}
    </ul>
  );
}

function Pagination({ page, pageSize, total, onPage }: { page: number; pageSize: number; total: number; onPage: (page: number) => void }) {
  const pages = Math.max(1, Math.ceil(total / pageSize));
  const first = total === 0 ? 0 : (page - 1) * pageSize + 1;
  const last = Math.min(total, page * pageSize);
  return (
    <nav className="pager" aria-label="Product pages">
      <p className="pager__summary" aria-live="polite">
        Showing {first}–{last} of {total}
      </p>
      <div className="pager__controls">
        <Button
          variant="secondary"
          size="sm"
          disabled={page <= 1}
          onClick={() => {
            onPage(page - 1);
          }}
        >
          Previous
        </Button>
        <ol className="pager__pages">
          {Array.from({ length: pages }, (_, i) => i + 1).map((n) => (
            <li key={n}>
              <button
                type="button"
                className={n === page ? 'pager__page is-current' : 'pager__page'}
                aria-current={n === page ? 'page' : undefined}
                aria-label={`Page ${String(n)}`}
                onClick={() => {
                  onPage(n);
                }}
              >
                {n}
              </button>
            </li>
          ))}
        </ol>
        <Button
          variant="secondary"
          size="sm"
          disabled={page >= pages}
          onClick={() => {
            onPage(page + 1);
          }}
        >
          Next
        </Button>
      </div>
    </nav>
  );
}

export function ProductListPage() {
  const { fixtureControls } = useRepositories();
  const { basePath, membership, can } = useActiveStore();
  const access = useCatalogAccess();
  const categories = useCategories();
  const validCategoryIds = new Set((categories.data ?? []).map((c) => c.id));
  const [query, update] = useListQuery(validCategoryIds);

  const selectedCategoryName = query.category !== 'all' ? (categories.data?.find((c) => c.id === query.category)?.name ?? null) : null;
  const serverList = useProductList(
    {
      search: query.search,
      status: query.status,
      stock: query.stock,
      sort: query.sort,
      page: query.page,
      pageSize: query.pageSize,
    },
    selectedCategoryName === null,
  );
  const categoryFilteredList = useCategoryFilteredProductList(
    {
      search: query.search,
      status: query.status,
      stock: query.stock,
      sort: query.sort,
    },
    selectedCategoryName,
  );
  const stats = useProductCatalogStats();
  const compact = useMediaQuery(PRODUCT_CARDS_MEDIA_QUERY);

  const activeItems =
    selectedCategoryName !== null
      ? (categoryFilteredList.data ?? []).slice((query.page - 1) * query.pageSize, query.page * query.pageSize)
      : (serverList.data?.items ?? []);
  const totalCount = selectedCategoryName !== null ? (categoryFilteredList.data?.length ?? 0) : (serverList.data?.totalCount ?? 0);
  const isLoading = selectedCategoryName !== null ? categoryFilteredList.isLoading : serverList.isLoading;
  const isError = selectedCategoryName !== null ? categoryFilteredList.isError : serverList.isError;
  const activeError = selectedCategoryName !== null ? categoryFilteredList.error : serverList.error;
  const isFetching = selectedCategoryName !== null ? categoryFilteredList.isFetching : serverList.isFetching;

  const detailsMap = useProductDetailsMap(activeItems.map((item) => item.productId));

  const [searchText, setSearchText] = useState(query.search);
  const [prevUrlSearch, setPrevUrlSearch] = useState(query.search);
  if (query.search !== prevUrlSearch) {
    setPrevUrlSearch(query.search);
    setSearchText(query.search);
  }

  const [pendingToggle, setPendingToggle] = useState<PendingListingToggle | null>(null);
  const [toggleError, setToggleError] = useState<string | null>(null);
  const [flash, setFlash] = useState<string | null>(null);
  const toggleListing = useToggleProductListing();

  const ids = { search: useId(), category: useId(), status: useId(), stock: useId(), sort: useId(), size: useId() };
  const productsPath = `${basePath}/products`;
  const filtered = query.search !== '' || query.status !== 'all' || query.stock !== 'any' || query.category !== 'all';

  const canManageCatalog = access === 'manage';
  const canToggleListing = can('offers.price_and_activation') && membership.storeStatus !== 'suspended';
  const storeApproved = membership.storeStatus === 'approved';

  const onSearch = (event: SyntheticEvent<HTMLFormElement>) => {
    event.preventDefault();
    update({ search: searchText.trim() });
  };

  const clearFilters = () => {
    setSearchText('');
    update({ search: '', status: 'all', stock: 'any', category: 'all', page: 1 });
    // The reset control unmounts once nothing is filtered; keep focus on the always-visible search box.
    document.getElementById(ids.search)?.focus();
  };

  const refreshAll = () => {
    void stats.refetch();
    if (selectedCategoryName !== null) void categoryFilteredList.refetch();
    else void serverList.refetch();
  };

  const confirmListingToggle = () => {
    if (pendingToggle === null) return;
    setToggleError(null);
    toggleListing.mutate(
      {
        productId: pendingToggle.productId,
        offerId: pendingToggle.offerId,
        isActive: pendingToggle.nextListed,
        requestId: newRequestId(),
      },
      {
        onSuccess: () => {
          const actionText = pendingToggle.nextListed ? 'is now listed to customers' : 'has been unlisted from customers';
          setFlash(`${pendingToggle.name} ${actionText}.`);
          setPendingToggle(null);
        },
        onError: (err) => {
          setToggleError(err instanceof Error ? err.message : 'Could not update listing status.');
        },
      },
    );
  };

  const tabCountFor = (value: StatusTabOption['value']): number | undefined => {
    if (stats.data === undefined) return undefined;
    switch (value) {
      case 'all':
        return stats.data.total;
      case 'approved':
        return stats.data.approved;
      case 'pending_review':
        return stats.data.pendingReview;
      case 'rejected':
        return stats.data.rejected;
      case 'draft':
        return stats.data.draft;
      case 'suspended':
        return stats.data.suspended;
    }
  };

  return (
    <div className="prd">
      <div className="prd-action-strip">
        <p className="prd-action-strip__summary">
          {stats.data !== undefined
            ? `${String(stats.data.activeListed)} listed · ${String(stats.data.pendingReview)} awaiting review`
            : `Store catalog for ${membership.storeName}`}
        </p>
        <div className="prd-action-strip__btns">
          <ButtonLink to={`${basePath}/inventory`} variant="secondary" size="sm">
            Inventory &amp; pricing
          </ButtonLink>
          {canManageCatalog ? (
            <ButtonLink to={`${productsPath}/new`} variant="primary" size="sm">
              <Icon name="plus" size={16} />
              New product
            </ButtonLink>
          ) : null}
        </div>
      </div>

      <CatalogAccessNotice />

      {flash !== null ? (
        <div className="flash prd-flash" role="status">
          <Icon name="check" size={18} />
          <span>{flash}</span>
          <button
            type="button"
            className="prd-flash__close"
            aria-label="Dismiss message"
            onClick={() => {
              setFlash(null);
            }}
          >
            <Icon name="close" size={16} />
          </button>
        </div>
      ) : null}

      <section className="prd-kpis kpi-strip" aria-label="Catalog summary">
        <article className="prd-kpi kpi-strip__cell">
          <span className="prd-kpi__icon kpi-strip__icon" aria-hidden="true">
            <Icon name="products" size={16} />
          </span>
          <div className="prd-kpi__body kpi-strip__body">
            <p className="prd-kpi__label kpi-strip__label">Total products</p>
            <p className="prd-kpi__value kpi-strip__value num">{stats.data !== undefined ? stats.data.total : '—'}</p>
            <p className="prd-kpi__note kpi-strip__note">All store catalog items</p>
          </div>
        </article>

        <article className="prd-kpi kpi-strip__cell">
          <span className="prd-kpi__icon kpi-strip__icon" aria-hidden="true">
            <Icon name="check" size={16} />
          </span>
          <div className="prd-kpi__body kpi-strip__body">
            <p className="prd-kpi__label kpi-strip__label">Active products</p>
            <p className="prd-kpi__value kpi-strip__value num">{stats.data !== undefined ? stats.data.activeListed : '—'}</p>
            <p className="prd-kpi__note kpi-strip__note">
              {stats.data !== undefined && stats.data.approvedUnlisted > 0
                ? `${String(stats.data.approvedUnlisted)} approved unlisted`
                : 'Listed to customers'}
            </p>
          </div>
        </article>

        <article className="prd-kpi kpi-strip__cell">
          <span className="prd-kpi__icon kpi-strip__icon kpi-strip__icon--warn" aria-hidden="true">
            <Icon name="clock" size={16} />
          </span>
          <div className="prd-kpi__body kpi-strip__body">
            <p className="prd-kpi__label kpi-strip__label">Pending MYOON review</p>
            <p className={`prd-kpi__value kpi-strip__value num${(stats.data?.pendingReview ?? 0) > 0 ? ' kpi-strip__value--warn' : ''}`}>{stats.data !== undefined ? stats.data.pendingReview : '—'}</p>
            <p className="prd-kpi__note kpi-strip__note">
              {stats.data !== undefined && stats.data.pendingChangeRequests > 0
                ? `+ ${pluralise(stats.data.pendingChangeRequests, 'change request')} in review`
                : 'Awaiting approval'}
            </p>
          </div>
        </article>

        <article className="prd-kpi kpi-strip__cell">
          <span className="prd-kpi__icon kpi-strip__icon kpi-strip__icon--danger" aria-hidden="true">
            <Icon name="alert" size={16} />
          </span>
          <div className="prd-kpi__body kpi-strip__body">
            <p className="prd-kpi__label kpi-strip__label">Changes requested</p>
            <p className={`prd-kpi__value kpi-strip__value num${(stats.data?.rejected ?? 0) > 0 ? ' kpi-strip__value--danger' : ''}`}>{stats.data !== undefined ? stats.data.rejected : '—'}</p>
            <p className="prd-kpi__note kpi-strip__note">
              {stats.data !== undefined && stats.data.suspended > 0
                ? `+ ${String(stats.data.suspended)} suspended`
                : 'Returned for fixes'}
            </p>
          </div>
        </article>

        <article className="prd-kpi kpi-strip__cell">
          <span className="prd-kpi__icon kpi-strip__icon" aria-hidden="true">
            <Icon name="edit" size={16} />
          </span>
          <div className="prd-kpi__body kpi-strip__body">
            <p className="prd-kpi__label kpi-strip__label">Draft products</p>
            <p className="prd-kpi__value kpi-strip__value num">{stats.data !== undefined ? stats.data.draft : '—'}</p>
            <p className="prd-kpi__note kpi-strip__note">Not yet submitted</p>
          </div>
        </article>
      </section>

      <section className="prd-card prd-panel" aria-label="Find and manage products">
        <div className="prd-tabs" role="group" aria-label="Quick status tabs">
          {STATUS_TABS.map((tab) => {
            const active = query.status === tab.value;
            const count = tabCountFor(tab.value);
            return (
              <button
                key={tab.value}
                type="button"
                className={active ? 'prd-tab prd-tab--active' : 'prd-tab'}
                aria-pressed={active}
                onClick={() => {
                  update({ status: tab.value });
                }}
              >
                <span>{tab.label}</span>
                {count !== undefined ? <span className="prd-tab__count num">{count}</span> : null}
              </button>
            );
          })}
        </div>

        <div className="prd-toolbar">
          <form className="prd-search" role="search" onSubmit={onSearch}>
            <label htmlFor={ids.search} className="visually-hidden">
              Search products
            </label>
            <div className="prd-search__box">
              <span className="prd-search__icon" aria-hidden="true">
                <Icon name="search" size={16} />
              </span>
              <input
                id={ids.search}
                className="prd-search__input"
                type="search"
                placeholder="Search name, brand or category"
                value={searchText}
                onChange={(event) => {
                  setSearchText(event.target.value);
                }}
              />
              {searchText !== '' ? (
                <button
                  type="button"
                  className="prd-search__clear"
                  aria-label="Clear search text"
                  onClick={() => {
                    setSearchText('');
                    if (query.search !== '') update({ search: '' });
                  }}
                >
                  <Icon name="close" size={14} />
                </button>
              ) : null}
            </div>
            <Button type="submit" variant="secondary" size="sm">
              Search
            </Button>
          </form>

          <FilterDisclosure
            className="prd-filters"
            activeCount={[query.category !== 'all', query.status !== 'all', query.stock !== 'any', query.sort !== 'updated_desc'].filter(Boolean).length}
          >
            <label className="prd-filter" htmlFor={ids.category}>
              <span>Category</span>
              <select
                id={ids.category}
                className="prd-select"
                value={query.category}
                disabled={categories.isLoading}
                onChange={(event) => {
                  update({ category: event.target.value });
                }}
              >
                <option value="all">All categories</option>
                {(categories.data ?? []).map((cat) => (
                  <option key={cat.id} value={cat.id}>
                    {cat.name}
                  </option>
                ))}
              </select>
            </label>

            <label className="prd-filter" htmlFor={ids.status}>
              <span>Review status</span>
              <select
                id={ids.status}
                className="prd-select"
                value={query.status}
                onChange={(event) => {
                  update({ status: event.target.value as ProductListQuery['status'] });
                }}
              >
                <option value="all">All statuses</option>
                {MODERATION_STATUSES.map((status) => (
                  <option key={status} value={status}>
                    {MODERATION_LABELS[status]}
                  </option>
                ))}
              </select>
            </label>

            <label className="prd-filter" htmlFor={ids.stock}>
              <span>Stock</span>
              <select
                id={ids.stock}
                className="prd-select"
                value={query.stock}
                onChange={(event) => {
                  update({ stock: event.target.value as ProductStockFilter });
                }}
              >
                {Object.entries(STOCK_LABELS).map(([value, label]) => (
                  <option key={value} value={value}>
                    {label}
                  </option>
                ))}
              </select>
            </label>

            <label className="prd-filter" htmlFor={ids.sort}>
              <span>Sort by</span>
              <select
                id={ids.sort}
                className="prd-select"
                value={query.sort}
                onChange={(event) => {
                  update({ sort: event.target.value as ProductSort });
                }}
              >
                {PRODUCT_SORTS.map((sort) => (
                  <option key={sort} value={sort}>
                    {SORT_LABELS[sort]}
                  </option>
                ))}
              </select>
            </label>

            <button
              type="button"
              className="prd-refresh-btn"
              aria-label="Refresh products"
              title="Refresh products"
              disabled={isFetching}
              onClick={refreshAll}
            >
              <Icon name="refresh" size={16} />
            </button>
          </FilterDisclosure>
        </div>

        {filtered ? (
          <div className="prd-chips" aria-label="Active filters">
            {query.search !== '' ? (
              <button
                type="button"
                className="prd-chip"
                onClick={() => {
                  setSearchText('');
                  update({ search: '' });
                }}
              >
                Search: “{query.search}” ×
              </button>
            ) : null}
            {query.category !== 'all' && selectedCategoryName !== null ? (
              <button
                type="button"
                className="prd-chip"
                onClick={() => {
                  update({ category: 'all' });
                }}
              >
                Category: {selectedCategoryName} ×
              </button>
            ) : null}
            {query.status !== 'all' ? (
              <button
                type="button"
                className="prd-chip"
                onClick={() => {
                  update({ status: 'all' });
                }}
              >
                Status: {MODERATION_LABELS[query.status]} ×
              </button>
            ) : null}
            {query.stock !== 'any' ? (
              <button
                type="button"
                className="prd-chip"
                onClick={() => {
                  update({ stock: 'any' });
                }}
              >
                Stock: {STOCK_LABELS[query.stock]} ×
              </button>
            ) : null}
            <button type="button" className="prd-chip prd-chip--reset" onClick={clearFilters}>
              Reset all
            </button>
          </div>
        ) : null}

        <div className="prd-results">
          {isLoading ? (
            <LoadingState label="Loading products" lines={6} />
          ) : isError ? (
            <ErrorState error={activeError} onRetry={refreshAll} />
          ) : totalCount === 0 && !filtered ? (
            <EmptyState
              icon="products"
              title="No products yet"
              detail={<p>Products you add appear here with their photos, sizes, price and MYOON review state.</p>}
              actions={
                canManageCatalog ? (
                  <ButtonLink to={`${productsPath}/new`}>Add your first product</ButtonLink>
                ) : undefined
              }
            />
          ) : totalCount === 0 ? (
            <EmptyState
              icon="search"
              title="No products match"
              detail={<p>Try clearing one of the filters or searching with fewer words.</p>}
              actions={
                <Button variant="secondary" onClick={clearFilters}>
                  Clear filters
                </Button>
              }
            />
          ) : activeItems.length === 0 ? (
            <EmptyState
              icon="products"
              title="Nothing on this page"
              actions={
                <Button
                  variant="secondary"
                  onClick={() => {
                    update({ page: 1 });
                  }}
                >
                  Back to page 1
                </Button>
              }
            />
          ) : compact ? (
            <ProductCards
              items={activeItems}
              basePath={productsPath}
              details={detailsMap}
              getDemoThumbnail={fixtureControls?.getDemoThumbnail}
              canManageCatalog={canManageCatalog}
              canToggleListing={canToggleListing}
              storeApproved={storeApproved}
              onToggleListing={(pending) => {
                setToggleError(null);
                setPendingToggle(pending);
              }}
            />
          ) : (
            <ProductTable
              items={activeItems}
              basePath={productsPath}
              details={detailsMap}
              getDemoThumbnail={fixtureControls?.getDemoThumbnail}
              canManageCatalog={canManageCatalog}
              canToggleListing={canToggleListing}
              storeApproved={storeApproved}
              onToggleListing={(pending) => {
                setToggleError(null);
                setPendingToggle(pending);
              }}
            />
          )}
        </div>

        {totalCount > 0 ? (
          <div className="prd-footer">
            <Pagination
              page={query.page}
              pageSize={query.pageSize}
              total={totalCount}
              onPage={(page) => {
                update({ page });
              }}
            />
            <label className="prd-filter" htmlFor={ids.size}>
              <span>Per page</span>
              <select
                id={ids.size}
                className="prd-select"
                value={query.pageSize}
                onChange={(event) => {
                  update({ pageSize: Number(event.target.value), page: 1 });
                }}
              >
                {PRODUCT_PAGE_SIZES.map((size) => (
                  <option key={size} value={size}>
                    {size}
                  </option>
                ))}
              </select>
            </label>
          </div>
        ) : null}
      </section>

      <SimulatedModerationNote />

      {pendingToggle !== null ? (
        <ProductActionDialog
          title={pendingToggle.nextListed ? 'Re-list product' : 'Unlist product'}
          subtitle={pendingToggle.name}
          confirmLabel={pendingToggle.nextListed ? 'Re-list product' : 'Unlist product'}
          pending={toggleListing.isPending}
          error={toggleError}
          onConfirm={confirmListingToggle}
          onClose={() => {
            setPendingToggle(null);
            setToggleError(null);
          }}
        >
          <p>
            {pendingToggle.nextListed
              ? 'Customers in approved stores will be able to find and order this product again.'
              : 'Hides this product from customer search and checkout while keeping all details, variants, and MYOON approval intact.'}
          </p>
        </ProductActionDialog>
      ) : null}
    </div>
  );
}
